import CuentiaCore
import Foundation

/// Lo que necesita el mapa de gastos y la sección de ubicación al editar un movimiento: qué compras se dibujan, en
/// qué zonas se agrupan, y los textos y reglas de esas pantallas. El agrupar en zonas lo hace el núcleo
/// (`ZonasDeGasto`); aquí solo se escogen las compras y se arman los textos.
enum MapaApp {
    /// Un gasto de más de esto se pinta con el color de alerta. $ 200.000 en pesos enteros.
    static let topeDeAlerta: Pesos = 200_000

    /// Cuántas zonas se listan bajo el mapa ("Dónde gastas más").
    static let zonasQueSeMuestran = 5

    static let textoSinUbicaciones = "Todavía no hay compras con ubicación. Llegan con el atajo del SMS."

    // MARK: Qué se dibuja

    /// Las compras del mes de `mes` (calendario de Bogotá) que se pueden poner en el mapa: solo la clase `.gasto` y con
    /// latitud y longitud. Salen de la más vieja a la más nueva, para que las zonas se formen siempre igual.
    static func delMes(_ movimientos: [Movimiento], mes: Date) -> [Movimiento] {
        let clave = mesClave(mes)
        return movimientos
            .filter { movimiento in
                movimiento.clase == .gasto
                    && movimiento.latitud != nil && movimiento.longitud != nil
                    && mesClave(movimiento.fecha) == clave
            }
            .sorted { $0.fecha < $1.fecha }
    }

    /// Una `PuntoDeGasto` por cada compra de `delMes`. El nombre es el del lugar cercano y, si no hay, el del comercio.
    static func puntos(_ movimientos: [Movimiento], mes: Date) -> [PuntoDeGasto] {
        delMes(movimientos, mes: mes).compactMap { movimiento in
            guard let latitud = movimiento.latitud, let longitud = movimiento.longitud else { return nil }
            return PuntoDeGasto(
                latitud: latitud, longitud: longitud, monto: movimiento.monto, nombre: nombre(movimiento)
            )
        }
    }

    /// Las 5 zonas donde más se gastó en el mes, de mayor a menor total.
    static func zonas(_ movimientos: [Movimiento], mes: Date) -> [ZonaDeGasto] {
        Array(ZonasDeGasto.agrupar(puntos(movimientos, mes: mes)).prefix(zonasQueSeMuestran))
    }

    /// Cómo se llama la compra en el mapa: el lugar cercano si lo hay; si no, el nombre que se le muestra al comercio
    /// (y, si ese está vacío, el que llegó del banco).
    static func nombre(_ movimiento: Movimiento) -> String {
        let lugar = limpio(movimiento.lugarCercano)
        return lugar.isEmpty ? GestorMovimientos.nombreActual(movimiento) : lugar
    }

    static func esMontoAlto(_ monto: Pesos) -> Bool { monto > topeDeAlerta }

    // MARK: El selector de mes

    /// El primer día, en Bogotá, del mes que queda `meses` meses antes (negativo) o después de `mes`. Se parte del primer
    /// día para no caer en el mes de más cuando el día no existe (31 de enero + 1 mes).
    static func desplazar(_ mes: Date, meses: Int) -> Date {
        let calendario = Bogota.calendario
        let inicio = calendario.dateInterval(of: .month, for: mes)?.start ?? mes
        return calendario.date(byAdding: .month, value: meses, to: inicio) ?? inicio
    }

    /// `false` en el mes de `hoy` (o después): no hay nada que ver en un mes que no ha llegado.
    static func sePuedeAvanzar(desde mes: Date, hoy: Date) -> Bool {
        mesClave(mes) < mesClave(hoy)
    }

    // MARK: Textos

    /// "1 compra", "3 compras".
    static func compras(_ cantidad: Int) -> String {
        cantidad == 1 ? "1 compra" : "\(cantidad) compras"
    }

    /// Debajo del mapa pequeño de Editar: qué tan buena es la ubicación. Todo lo que no es `PrecisionDeUbicacion.exacta` se dice aproximado.
    static func etiquetaUbicacion(_ ubicacionRaw: String?) -> String {
        ubicacionRaw == PrecisionDeUbicacion.exacta ? "Ubicación exacta" : "Ubicación aproximada"
    }

    // MARK: "¿Fue aquí?"

    /// El nombre del lugar que se le ofrece a la persona para la tienda, o `nil` si no hay nada que ofrecer: no hay lugar
    /// cercano, ya es el nombre que se le muestra al comercio, o ya es lo que está escrito en el campo.
    /// - Parameter escrito: lo que hay ahora en el campo de la tienda.
    static func sugerencia(para movimiento: Movimiento, escrito: String) -> String? {
        let lugar = limpio(movimiento.lugarCercano)
        guard !lugar.isEmpty, lugar != limpio(movimiento.comercioMostrado), lugar != limpio(escrito) else { return nil }
        return lugar
    }

    /// "¿Fue aquí? Usar «Café Central»".
    static func textoDelBotonFueAqui(_ lugar: String) -> String { "¿Fue aquí? Usar «\(lugar)»" }

    private static func limpio(_ texto: String?) -> String {
        (texto ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
