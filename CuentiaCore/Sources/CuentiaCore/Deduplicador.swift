import Foundation

/// Lo mínimo de un movimiento para saber si dos avisos (SMS y correo) son la misma compra.
public struct HuellaMovimiento: Hashable, Sendable {
    public let cuenta: String?
    public let monto: Pesos
    public let fecha: Date
    /// Cuántos campos útiles trajo el aviso (comercio, cuota, saldo…); el más completo gana.
    public let camposConDato: Int
    /// `true` si la `fecha` es la hora de la compra que dice el texto del aviso; `false` si es solo la de llegada del
    /// correo o del SMS (el texto no traía una hora legible), que puede ir horas detrás de la compra.
    public let horaExacta: Bool

    public init(cuenta: String?, monto: Pesos, fecha: Date, camposConDato: Int, horaExacta: Bool = true) {
        self.cuenta = cuenta
        self.monto = monto
        self.fecha = fecha
        self.camposConDato = camposConDato
        self.horaExacta = horaExacta
    }

    /// La huella de un aviso ya leído: su cuenta (`MensajeLeido.cuenta`), monto y fecha.
    /// - Returns: `nil` si el aviso no trae fecha o es `.ignorar`, porque no es un movimiento. La fecha sale del texto
    ///   del aviso, así que la hora es exacta.
    public init?(_ mensaje: MensajeLeido, camposConDato: Int) {
        guard mensaje.tipo != .ignorar, let fecha = mensaje.fecha else { return nil }
        self.init(
            cuenta: mensaje.cuenta, monto: mensaje.monto, fecha: fecha, camposConDato: camposConDato, horaExacta: true
        )
    }
}

public enum Deduplicador {
    /// Ventana máxima entre dos avisos de una misma compra cuando los dos traen la hora del texto: 10 minutos, inclusive.
    static let ventanaSegundos: TimeInterval = 600
    /// Ventana cuando alguno no trae la hora del texto y usa la de llegada: 6 horas, inclusive.
    static let ventanaAnchaSegundos: TimeInterval = 21_600

    /// Misma tarjeta, mismo monto y a no más de 10 minutos si los dos traen la hora del texto, o a no más de 6 horas si
    /// alguno solo trae la de llegada. Sin tarjeta nunca se fusiona.
    public static func esElMismo(_ a: HuellaMovimiento, _ b: HuellaMovimiento) -> Bool {
        guard let cuentaA = a.cuenta, let cuentaB = b.cuenta else { return false }
        let ventana = a.horaExacta && b.horaExacta ? ventanaSegundos : ventanaAnchaSegundos
        return cuentaA == cuentaB
            && a.monto == b.monto
            && abs(a.fecha.timeIntervalSince(b.fecha)) <= ventana
    }

    /// Entre dos avisos de la misma compra, el que trae más datos; si empatan, el más antiguo.
    public static func conservar(_ a: HuellaMovimiento, _ b: HuellaMovimiento) -> HuellaMovimiento {
        if a.camposConDato != b.camposConDato {
            return a.camposConDato > b.camposConDato ? a : b
        }
        return a.fecha <= b.fecha ? a : b
    }
}
