import CuentiaCore
import Foundation
import os
import SwiftData

// La captura de un aviso del banco que llega por SMS (con el atajo de iOS, tarea 5) o por correo: un solo camino, y la
// misma compra, venga por donde venga y en el orden que llegue, queda en UN movimiento. Leer el aviso, decidir su
// categoría y saber si ya estaba lo hace el núcleo (`Importador`, `CategoriaPorLugar`); aquí se junta con lo que hay en
// la base, se guarda y se avisan los topes.

/// Dónde estaba la persona cuando llegó el aviso, y los sitios que había cerca.
struct UbicacionCaptura: Sendable {
    var latitud: Double
    var longitud: Double
    /// `true` si es la del SMS, al instante; `false` si es una aproximada (la del correo, que llega tarde).
    var exacta: Bool
    var lugares: [LugarCercano]
}

/// Lo que pasó con un aviso capturado.
enum ResultadoCaptura: Equatable {
    /// Se guardó un movimiento nuevo. `categoria` es el nombre de la categoría, como se muestra, no su `id`.
    case nuevo(comercio: String, monto: Int, categoria: String)
    /// Esa compra ya estaba (por el correo o por un SMS anterior): solo se completó el movimiento guardado.
    case completado(comercio: String)
    /// El aviso es válido pero no es un movimiento (tarjeta encendida o apagada, una compra que no fue exitosa).
    case ignorado
    /// No se entendió el aviso: no se guardó nada.
    case noLeido
}

@MainActor
enum CapturaApp {
    private static let registro = Logger(subsystem: "com.ejemplo.cuentia", category: "captura")

    /// Guarda un aviso de SMS (o de otra fuente) como un movimiento, sin duplicar lo que ya llegó por otro lado.
    ///
    /// Si ya había un movimiento de la misma tarjeta, el mismo monto y la misma hora del texto (`Importador.coincidencia`),
    /// el aviso solo lo completa (`ImportadorApp.completar`): la ubicación, la hora exacta, `confirmadoPor`. Si no, se
    /// guarda uno nuevo con la ubicación, la categoría afinada por el lugar (`CategoriaPorLugar`, que nunca pisa un alias
    /// de la persona) y el gasto fijo que pague. Un aviso que no se entiende no guarda nada.
    ///
    /// - Parameters:
    ///   - llegada: cuándo llegó el aviso; solo se usa si el texto no trae una hora legible.
    ///   - fuente: de dónde viene (`FuenteDeAviso.sms`). Queda como `fuenteRaw` del movimiento nuevo.
    ///   - ubicacion: dónde estaba la persona, si se supo.
    ///   - hoy: el momento para los avisos de topes (el mes y los días que faltan).
    ///   - defaults: dónde se recuerdan los avisos de topes ya enviados; las pruebas usan uno propio.
    ///   - enviar: cómo se manda un aviso de tope; las pruebas lo capturan.
    /// - Throws: si no se pudo leer o guardar la base; en ese caso no queda nada a medias.
    static func registrar(
        texto: String, llegada: Date, fuente: String, ubicacion: UbicacionCaptura?, en contexto: ModelContext,
        hoy: Date = .now, defaults: UserDefaults = .standard, enviar: (AvisoTope) -> Void = AvisosApp.programar
    ) throws -> ResultadoCaptura {
        let guardados = try ImportadorApp.existentes(en: contexto)
        let alias = try contexto.fetch(FetchDescriptor<AliasComercio>())
        let plan = Importador.planear(
            [AvisoCorreo(fecha: llegada, texto: texto)],
            existentes: guardados.huellas,
            cuentasPropias: .titular,
            categorizador: Clasificador.categorizador(alias: alias)
        )
        if !plan.noLeidos.isEmpty { return .noLeido }
        if !plan.ignorados.isEmpty { return .ignorado }

        // El gasto del mes antes de tocar nada, para saber qué topes cruza este aviso.
        let antes = try? AvisosApp.resumenDelMes(en: contexto, hoy: hoy)
        let resultado: ResultadoCaptura

        if let repetido = plan.repetidos.first {
            guard let lugar = Importador.coincidencia(repetido, en: guardados.huellas) else { return .ignorado }
            let guardado = guardados.movimientos[lugar]
            try guardar(contexto) {
                ImportadorApp.completar(guardado, con: repetido, fuente: fuente, ubicacion: ubicacion, alias: alias)
            }
            resultado = .completado(comercio: GestorMovimientos.nombreActual(guardado))
        } else if let nuevo = plan.nuevos.first {
            resultado = try guardarNuevo(
                nuevo, fuente: fuente, ubicacion: ubicacion, alias: alias, en: contexto
            )
        } else {
            return .ignorado
        }

        if let antes { AvisosApp.revisar(antes: antes, en: contexto, hoy: hoy, defaults: defaults, enviar: enviar) }
        return resultado
    }

    /// Un movimiento nuevo desde `nuevo`: con la fuente, la ubicación, la categoría afinada por el lugar y, ya guardado,
    /// el gasto fijo que pague.
    private static func guardarNuevo(
        _ nuevo: MovimientoImportable, fuente: String, ubicacion: UbicacionCaptura?, alias: [AliasComercio],
        en contexto: ModelContext
    ) throws -> ResultadoCaptura {
        let categorias = try contexto.fetch(FetchDescriptor<CategoriaGuardada>())
        let fijos = try contexto.fetch(FetchDescriptor<GastoFijo>(sortBy: [SortDescriptor(\.orden)]))

        let movimiento = Movimiento.importado(nuevo, categorias: categorias, alias: alias)
        movimiento.fuenteRaw = fuente
        if let ubicacion {
            let ajuste = CategoriaPorLugar.ajustar(
                nuevo.categoria,
                tieneAlias: Movimiento.tieneAliasConCategoria(nuevo.comercio, alias: alias),
                lugares: ubicacion.lugares
            )
            // El lugar solo afina un gasto (no una entrada ni una transferencia a una cuenta propia), y solo a una
            // categoría que la persona tenga en su lista.
            if nuevo.clase == .gasto, ajuste.categoria != nuevo.categoria,
               categorias.contains(where: { $0.id == ajuste.categoria.id }) {
                movimiento.categoriaID = ajuste.categoria.id
            }
            movimiento.poner(ubicacion, lugar: ajuste.lugar)
        }

        try guardar(contexto) { contexto.insert(movimiento) }
        if movimiento.clase == .gasto {
            MarcadorFijos.detectar(
                movimiento, fijos: fijos, hoy: movimiento.fecha, adoptandoPagosAMano: true, en: contexto
            )
        }

        return .nuevo(
            comercio: GestorMovimientos.nombreActual(movimiento), monto: movimiento.monto,
            categoria: Categoria.nombreGuardado(de: movimiento.categoriaID, en: categorias)
        )
    }

    /// Hace `cambios` y guarda; si falla, deshace todo y deja subir el error.
    private static func guardar(_ contexto: ModelContext, _ cambios: () -> Void) throws {
        cambios()
        do {
            try contexto.save()
        } catch {
            registro.error("No se pudo guardar el aviso capturado: \(error)")
            contexto.rollback()
            throw error
        }
    }
}
