import CuentiaCore
import Foundation
import os
import SwiftData

// Agregar, editar y borrar movimientos a mano. Los gastos fijos que un movimiento pagó se sueltan aquí (con
// `MarcadorFijos.soltar`) siempre que el movimiento cambia de cobro, de clase o se borra, para que una misma
// compra no se cuente dos veces ni deje un fijo pagado por un movimiento que ya no existe.

/// Lo que la persona puede cambiar de un movimiento en su pantalla de edición.
struct EdicionDeMovimiento: Equatable {
    var tienda: String
    var categoriaID: String
    var monto: Int
    var fecha: Date
    var medio: Medio
    /// `true` para que la app recuerde el nombre y la categoría de esta tienda para las próximas veces.
    var recordar: Bool
}

extension Movimiento {
    /// Un movimiento escrito a mano: siempre `manual` y de clase `gasto` (el reconocimiento de un gasto fijo lo hace
    /// `MarcadorFijos.detectar` después de guardarlo). Una categoría que no está en la lista pasa a `otros`.
    static func manual(
        monto: Int, tienda: String, medio: Medio, fecha: Date, categoriaID: String, categorias: [CategoriaGuardada]
    ) -> Movimiento {
        let nombre = tienda.trimmingCharacters(in: .whitespacesAndNewlines)
        let movimiento = Movimiento()
        movimiento.fecha = fecha
        movimiento.monto = monto
        movimiento.comercioOriginal = nombre
        movimiento.comercioMostrado = nombre
        movimiento.categoriaID = GestorMovimientos.categoriaValida(categoriaID, en: categorias)
        movimiento.medio = medio
        movimiento.fuenteRaw = "manual"
        movimiento.claseRaw = Clase.gasto.rawValue
        return movimiento
    }
}

@MainActor
enum GestorMovimientos {
    private static let registro = Logger(subsystem: "com.ejemplo.cuentia", category: "movimientos")

    /// `id` si está en la lista de categorías; si no (por ejemplo, una que se eliminó), `otros`.
    nonisolated static func categoriaValida(_ id: String, en categorias: [CategoriaGuardada]) -> String {
        categorias.contains { $0.id == id } ? id : Categoria.otros.id
    }

    /// El nombre que se le muestra hoy; si no hay, el que llegó del banco (sin espacios de más).
    nonisolated static func nombreActual(_ movimiento: Movimiento) -> String {
        let mostrado = movimiento.comercioMostrado.trimmingCharacters(in: .whitespacesAndNewlines)
        return mostrado.isEmpty ? movimiento.comercioOriginal.trimmingCharacters(in: .whitespacesAndNewlines) : mostrado
    }

    /// Agrega un movimiento escrito a mano y lo guarda; si el cobro paga un gasto fijo de este mes, se marca solo.
    /// Si con él el gasto del mes cruza un tope, se avisa (`AvisosApp.revisar`).
    /// Devuelve `nil` si no se pudo guardar (y no queda nada a medias).
    ///
    /// - Parameters:
    ///   - defaults: dónde se recuerdan los avisos de topes ya enviados; las pruebas usan uno propio.
    ///   - enviar: cómo se manda un aviso de tope; las pruebas lo capturan.
    @discardableResult
    static func agregarManual(
        monto: Int, tienda: String, medio: Medio, fecha: Date, categoriaID: String,
        categorias: [CategoriaGuardada], fijos: [GastoFijo], hoy: Date = .now, en contexto: ModelContext,
        defaults: UserDefaults = .standard, enviar: (AvisoTope) -> Void = AvisosApp.programar
    ) -> Movimiento? {
        let antes = try? AvisosApp.resumenDelMes(en: contexto, hoy: hoy)
        let movimiento = Movimiento.manual(
            monto: monto, tienda: tienda, medio: medio, fecha: fecha, categoriaID: categoriaID, categorias: categorias
        )
        contexto.insert(movimiento)
        guard guardar(contexto, "el movimiento") else { return nil }
        MarcadorFijos.detectar(movimiento, fijos: fijos, hoy: hoy, en: contexto)
        if let antes { AvisosApp.revisar(antes: antes, en: contexto, hoy: hoy, defaults: defaults, enviar: enviar) }
        return movimiento
    }

    /// Guarda lo que la persona cambió de un movimiento.
    ///
    /// Si el movimiento había pagado un gasto fijo y cambia lo que lo hace ser ese pago (el monto, la fecha o la clase),
    /// primero se suelta el fijo (`MarcadorFijos.soltar`) y, ya guardado el cambio, se vuelve a reconocer
    /// (`MarcadorFijos.detectar`) si sigue siendo un gasto de este mes. Cambiar solo el nombre, la categoría o el medio
    /// no toca los fijos, y un fijo que la persona desmarcó a mano no se vuelve a marcar por editar otra cosa.
    ///
    /// Si el cambio hace que el gasto del mes cruce un tope, se avisa (`AvisosApp.revisar`).
    ///
    /// - Parameters:
    ///   - clase: si viene, el movimiento pasa a esa clase (préstamo, no es mío, gasto). En ese caso no se
    ///     le enseña nada a la app sobre el comercio. Volver a `gasto` lo deja contar de nuevo, y si paga un fijo, vuelve
    ///     a ser su pago.
    ///   - defaults: dónde se recuerdan los avisos de topes ya enviados; las pruebas usan uno propio.
    ///   - enviar: cómo se manda un aviso de tope; las pruebas lo capturan.
    /// - Returns: `false` si no se pudo guardar (y no queda nada cambiado).
    @discardableResult
    static func guardar(
        _ m: Movimiento, edicion e: EdicionDeMovimiento, clase: Clase? = nil,
        fijos: [GastoFijo], hoy: Date = .now, en contexto: ModelContext,
        defaults: UserDefaults = .standard, enviar: (AvisoTope) -> Void = AvisosApp.programar
    ) -> Bool {
        let antes = try? AvisosApp.resumenDelMes(en: contexto, hoy: hoy)
        let nombre = e.tienda.trimmingCharacters(in: .whitespacesAndNewlines)
        let nombreAnterior = nombreActual(m)
        let cambioAlgo = (!nombre.isEmpty && nombre != nombreAnterior) || e.categoriaID != m.categoriaID
        let cambioElCobro = e.monto != m.monto || e.fecha != m.fecha
        let cambioLaClase = clase.map { $0 != m.clase } ?? false
        let hayQueReevaluar = cambioElCobro || cambioLaClase

        do {
            // Antes de tocar la fecha: el pago del fijo es del mes que el movimiento tenía.
            if hayQueReevaluar { try MarcadorFijos.soltar(m, en: contexto) }
        } catch {
            registro.error("No se pudo soltar el gasto fijo del movimiento: \(error)")
            contexto.rollback()
            return false
        }

        if !nombre.isEmpty { m.comercioMostrado = nombre }
        m.categoriaID = e.categoriaID
        m.monto = e.monto
        m.fecha = e.fecha
        m.medio = e.medio
        if let clase {
            m.clase = clase
        } else if e.recordar, cambioAlgo {
            Clasificador.recordar(
                comercioOriginal: m.comercioOriginal,
                nombreReal: nombre.isEmpty ? nombreAnterior : nombre,
                categoriaID: e.categoriaID,
                en: contexto
            )
        }
        guard guardar(contexto, "el movimiento") else { return false }

        if hayQueReevaluar, m.clase == .gasto {
            MarcadorFijos.detectar(m, fijos: fijos, hoy: hoy, en: contexto)
        }
        if let antes { AvisosApp.revisar(antes: antes, en: contexto, hoy: hoy, defaults: defaults, enviar: enviar) }
        return true
    }

    /// Borra un movimiento. Si había pagado un gasto fijo, el fijo queda sin pagar. Todo en un solo guardado.
    /// - Returns: `false` si no se pudo guardar (y el movimiento sigue como estaba).
    @discardableResult
    static func eliminar(_ m: Movimiento, en contexto: ModelContext) -> Bool {
        do {
            try MarcadorFijos.soltar(m, en: contexto)
        } catch {
            registro.error("No se pudo soltar el gasto fijo del movimiento: \(error)")
            contexto.rollback()
            return false
        }
        contexto.delete(m)
        return guardar(contexto, "el borrado del movimiento")
    }

    /// Guarda; si falla lo deja en el registro y deshace los cambios sin guardar.
    private static func guardar(_ contexto: ModelContext, _ cambio: String) -> Bool {
        do {
            try contexto.save()
            return true
        } catch {
            registro.error("No se pudo guardar \(cambio, privacy: .public): \(error)")
            contexto.rollback()
            return false
        }
    }
}
