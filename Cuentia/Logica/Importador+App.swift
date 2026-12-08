import CuentiaCore
import Foundation
import os
import SwiftData

// Importar los avisos de Bancolombia a la base de datos. Leer cada aviso, decidir su clase y su categoría y saber si ya
// estaba lo hace el núcleo (`Importador`); aquí solo se junta lo que ya hay en la base, se guarda y se marcan los gastos
// fijos. La entrada es una lista de `AvisoCorreo` (fecha del correo, texto), venga de un archivo o, más adelante, de Gmail.

/// Lo que pasó al importar.
struct ResumenDeImportacion: Equatable {
    /// Los movimientos nuevos que se guardaron.
    var guardados: Int
    /// Los que ya estaban y no se volvieron a guardar.
    var repetidos: Int
    /// Avisos que no son un movimiento (tarjeta encendida o apagada, una compra que no fue exitosa).
    var ignorados: Int
    /// Avisos que no se entendieron, con su texto, para que la persona los vea.
    var noLeidos: [AvisoCorreo]
    /// Los nombres de los gastos fijos que se marcaron como pagados, en el orden en que se pagaron.
    var fijosMarcados: [String]
}

@MainActor
enum ImportadorApp {
    private static let registro = Logger(subsystem: "com.ejemplo.cuentia", category: "importador")

    /// Lo que ya está guardado, para saber si un aviso ya estaba: cada movimiento y su huella (en el mismo orden, de
    /// más viejo a más nuevo). La huella lleva si la hora del movimiento es la del texto del aviso (`horaExacta`): un
    /// movimiento que solo tiene la hora de llegada se empareja con una ventana ancha (`HuellaMovimiento`).
    static func existentes(en contexto: ModelContext) throws -> (movimientos: [Movimiento], huellas: [HuellaGuardada]) {
        let movimientos = try contexto.fetch(FetchDescriptor<Movimiento>(sortBy: [SortDescriptor(\.fecha)]))
        let huellas = movimientos.map { movimiento in
            HuellaGuardada(
                huella: HuellaMovimiento(
                    cuenta: movimiento.cuenta, monto: movimiento.monto, fecha: movimiento.fecha, camposConDato: 0,
                    horaExacta: movimiento.horaExacta
                ),
                esIngreso: Importador.esEntradaGuardada(clase: movimiento.clase, comercio: movimiento.comercioOriginal)
            )
        }
        return (movimientos, huellas)
    }

    /// Lo que se guardaría al importar `avisos`, sin guardar nada: es la vista previa. Compara contra todo lo que ya
    /// está en la base (`HuellaMovimiento` + `Deduplicador` del núcleo), así que un archivo que se solapa con otro ya
    /// importado, o el mismo archivo dos veces, da los avisos viejos como repetidos.
    static func planear(_ avisos: [AvisoCorreo], en contexto: ModelContext) throws -> PlanDeImportacion {
        let alias = try contexto.fetch(FetchDescriptor<AliasComercio>())
        return planear(avisos, huellas: try existentes(en: contexto).huellas, alias: alias)
    }

    private static func planear(
        _ avisos: [AvisoCorreo], huellas: [HuellaGuardada], alias: [AliasComercio]
    ) -> PlanDeImportacion {
        Importador.planear(
            avisos, existentes: huellas, cuentasPropias: .titular, categorizador: Clasificador.categorizador(alias: alias)
        )
    }

    /// Guarda los movimientos nuevos de `avisos` y marca los gastos fijos que pagan.
    ///
    /// Los movimientos se guardan todos juntos, en un solo `save()`: si falla, no queda ninguno (`rollback()`) y el
    /// error sube. Ya guardados, los gastos se revisan del más viejo al más nuevo con `MarcadorFijos.detectar`, pasando
    /// la fecha de cada movimiento como "hoy": un cobro de noviembre marca el fijo de noviembre. Un fijo que la persona ya
    /// había marcado a mano ese mes adopta el pago real (`adoptandoPagosAMano`) en lugar de contarse dos veces; uno que ya
    /// lo pagó otro cobro no se marca otra vez.
    ///
    /// - `fuenteRaw` es `"correo"`. El modelo no tiene dónde guardar el texto del aviso; el nombre que llegó del banco
    ///   queda en `comercioOriginal`.
    /// - Un aviso que ya estaba (`repetidos`) completa el movimiento guardado (`completar`): si ese había llegado por
    ///   SMS, queda confirmado por el correo. No crea otro.
    /// - Al final se revisan los topes una sola vez (`AvisosApp.revisar`), con el gasto de antes de importar.
    ///
    /// - Parameters:
    ///   - hoy: el momento para los avisos de topes (el mes y los días que faltan).
    ///   - defaults: dónde se recuerdan los avisos de topes ya enviados; las pruebas usan uno propio.
    ///   - enviar: cómo se manda un aviso de tope; las pruebas lo capturan.
    @discardableResult
    static func importar(
        _ avisos: [AvisoCorreo], en contexto: ModelContext, hoy: Date = .now,
        defaults: UserDefaults = .standard, enviar: (AvisoTope) -> Void = AvisosApp.programar
    ) throws -> ResumenDeImportacion {
        let guardados = try existentes(en: contexto)
        let alias = try contexto.fetch(FetchDescriptor<AliasComercio>())
        let plan = planear(avisos, huellas: guardados.huellas, alias: alias)
        let antes = try? AvisosApp.resumenDelMes(en: contexto, hoy: hoy)
        let categorias = try contexto.fetch(FetchDescriptor<CategoriaGuardada>())
        let fijos = try contexto.fetch(FetchDescriptor<GastoFijo>(sortBy: [SortDescriptor(\.orden)]))

        // Del más viejo al más nuevo (y, a igual fecha, en el orden de los avisos).
        let ordenados = plan.nuevos.enumerated()
            .sorted { ($0.element.fecha, $0.offset) < ($1.element.fecha, $1.offset) }
            .map(\.element)

        var creados: [Movimiento] = []
        do {
            for nuevo in ordenados {
                let movimiento = Movimiento.importado(nuevo, categorias: categorias, alias: alias)
                contexto.insert(movimiento)
                creados.append(movimiento)
            }
            for repetido in plan.repetidos {
                // Uno repetido dentro de la misma lista no tiene un guardado que completar.
                guard let lugar = Importador.coincidencia(repetido, en: guardados.huellas) else { continue }
                completar(guardados.movimientos[lugar], con: repetido, fuente: FuenteDeAviso.correo, ubicacion: nil, alias: alias)
            }
            try contexto.save()
        } catch {
            registro.error("No se pudieron guardar los movimientos importados: \(error)")
            contexto.rollback()
            throw error
        }

        var fijosMarcados: [String] = []
        for movimiento in creados where movimiento.clase == .gasto {
            if let fijo = MarcadorFijos.detectar(
                movimiento, fijos: fijos, hoy: movimiento.fecha, adoptandoPagosAMano: true, en: contexto
            ) {
                fijosMarcados.append(fijo.nombre)
            }
        }

        if let antes { AvisosApp.revisar(antes: antes, en: contexto, hoy: hoy, defaults: defaults, enviar: enviar) }

        return ResumenDeImportacion(
            guardados: creados.count,
            repetidos: plan.repetidos.count,
            ignorados: plan.ignorados.count,
            noLeidos: plan.noLeidos,
            fijosMarcados: fijosMarcados
        )
    }

    // MARK: - Un aviso que ya estaba

    private static let sinNombre = "Sin nombre"

    /// Completa un movimiento ya guardado con otro aviso de la misma compra (el SMS que llega después del correo, o al
    /// revés). No crea nada nuevo: solo llena lo que al guardado le falta y deja lo demás como está.
    ///
    /// - El nombre del comercio, solo si el guardado no lo tiene ("" o "Sin nombre").
    /// - La hora: si el guardado solo tenía la de llegada (`horaExacta == false`) y este aviso trae la del texto, el
    ///   guardado pasa a esa hora. Si ya pagaba un gasto fijo y el cambio lo llevaría a otro mes, no se toca.
    /// - La ubicación, solo si el guardado no tiene ninguna (`latitud == nil`); el lugar cercano sale con la categoría que
    ///   el guardado ya tiene.
    /// - `confirmadoPor = fuente`, solo si `fuente` es otra distinta de la que lo guardó (`fuenteRaw`).
    ///
    /// La categoría, el monto, la clase y el resto nunca cambian: la persona pudo haberlos corregido. No guarda: lo hace
    /// quien la llama.
    static func completar(
        _ guardado: Movimiento, con aviso: MovimientoImportable, fuente: String, ubicacion: UbicacionCaptura?,
        alias: [AliasComercio]
    ) {
        let nombre = aviso.comercio.trimmingCharacters(in: .whitespacesAndNewlines)
        if !nombre.isEmpty, nombre != sinNombre {
            if faltaElNombre(guardado.comercioOriginal) { guardado.comercioOriginal = aviso.comercio }
            if faltaElNombre(guardado.comercioMostrado) {
                guardado.comercioMostrado = Movimiento.nombreMostrado(de: aviso.comercio, alias: alias)
            }
        }

        let cambiaDeMes = guardado.fijoID != nil && mesClave(guardado.fecha) != mesClave(aviso.fecha)
        if !guardado.horaExacta, aviso.horaExacta, !cambiaDeMes {
            guardado.fecha = aviso.fecha
            guardado.horaExacta = true
        }

        if guardado.latitud == nil, let ubicacion {
            let tieneAlias = Movimiento.tieneAliasConCategoria(aviso.comercio, alias: alias)
            let lugar = CategoriaPorLugar.ajustar(
                Categoria(id: guardado.categoriaID, nombre: guardado.categoriaID), tieneAlias: tieneAlias,
                lugares: ubicacion.lugares
            ).lugar
            guardado.poner(ubicacion, lugar: lugar)
        }

        if fuente != guardado.fuenteRaw { guardado.confirmadoPor = fuente }
    }

    private static func faltaElNombre(_ texto: String) -> Bool {
        let limpio = texto.trimmingCharacters(in: .whitespacesAndNewlines)
        return limpio.isEmpty || limpio == sinNombre
    }
}

extension Movimiento {
    /// Un movimiento que salió de un aviso del correo. Una categoría que no está en la lista de la persona (por ejemplo,
    /// una que se eliminó) pasa a `otros`. Si la persona ya le puso un nombre real a ese comercio (un alias), ese es el
    /// que se muestra; el que llegó del banco queda en `comercioOriginal`.
    static func importado(
        _ nuevo: MovimientoImportable, categorias: [CategoriaGuardada], alias: [AliasComercio]
    ) -> Movimiento {
        let movimiento = Movimiento()
        movimiento.fecha = nuevo.fecha
        movimiento.monto = nuevo.monto
        movimiento.comercioOriginal = nuevo.comercio
        movimiento.comercioMostrado = nombreMostrado(de: nuevo.comercio, alias: alias)
        movimiento.categoriaID = GestorMovimientos.categoriaValida(nuevo.categoria.id, en: categorias)
        movimiento.medio = nuevo.medio
        movimiento.cuenta = nuevo.cuenta
        movimiento.fuenteRaw = FuenteDeAviso.correo
        movimiento.clase = nuevo.clase
        movimiento.horaExacta = nuevo.horaExacta
        return movimiento
    }

    /// El nombre que se le muestra a un comercio: el que la persona le puso (alias) o, si no hay, el que llegó del banco.
    static func nombreMostrado(de comercio: String, alias: [AliasComercio]) -> String {
        let clave = Texto.normalizar(comercio)
        let nombreReal = alias.first { $0.clave == clave }?.nombreReal.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return nombreReal.isEmpty ? comercio : nombreReal
    }

    /// `true` si la persona ya le dio una categoría a ese comercio (un alias con `categoriaID`): el lugar no la pisa.
    static func tieneAliasConCategoria(_ comercio: String, alias: [AliasComercio]) -> Bool {
        let clave = Texto.normalizar(comercio)
        return alias.contains { $0.clave == clave && $0.categoriaID != nil }
    }

    /// Guarda dónde estaba la persona cuando llegó el aviso, y el sitio más cercano si se encontró.
    func poner(_ ubicacion: UbicacionCaptura, lugar: String?) {
        latitud = ubicacion.latitud
        longitud = ubicacion.longitud
        ubicacionRaw = ubicacion.exacta ? PrecisionDeUbicacion.exacta : PrecisionDeUbicacion.aproximada
        lugarCercano = lugar
    }
}
