import Foundation

public enum Medio: String, Codable, CaseIterable, Sendable {
    case credito, debito, efectivo, nequi, transferencia
}

public enum TipoMensaje: Equatable, Sendable {
    /// Una compra con la tarjeta o con la cuenta (`Compraste ...`).
    case compra
    /// Una transferencia que sale de la cuenta, a una llave o a otra cuenta.
    case transferenciaSaliente
    /// Un pago con código QR desde la cuenta. El aviso trae la llave del comercio, no su nombre.
    case pagoQR
    /// El pago de una factura o servicio desde la cuenta (`Pagaste $X a servicios públicos ... desde tu producto 1234`).
    case pagoFactura
    /// Plata que entra a la cuenta: un pago o una transferencia recibida.
    case entrada
    /// Un aviso que no es un movimiento (la tarjeta se encendió o se apagó, una compra que no fue exitosa).
    case ignorar
}

/// Lo que se pudo leer de una alerta del banco.
public struct MensajeLeido: Equatable, Sendable {
    public var tipo: TipoMensaje
    public var monto: Pesos
    public var comercio: String?
    public var ultimos4: String?
    public var medio: Medio
    public var fecha: Date?
    public var destinatario: String?
    public var llave: String?
    public var cuentaOrigen: String?
    /// En una entrada, quién mandó la plata.
    public var remitente: String?
    /// En una entrada, la cuenta que la recibió: sus últimos 4 dígitos ("1234") o el tipo de cuenta ("AHORROS").
    public var cuentaDestino: String?

    /// La cuenta del movimiento: los últimos 4 de la tarjeta, la cuenta de la que sale la plata (transferencias y
    /// pagos) o, en una entrada, la cuenta que la recibió.
    public var cuenta: String? { ultimos4 ?? cuentaOrigen ?? cuentaDestino }

    public init(
        tipo: TipoMensaje,
        monto: Pesos,
        comercio: String? = nil,
        ultimos4: String? = nil,
        medio: Medio,
        fecha: Date? = nil,
        destinatario: String? = nil,
        llave: String? = nil,
        cuentaOrigen: String? = nil,
        remitente: String? = nil,
        cuentaDestino: String? = nil
    ) {
        self.tipo = tipo
        self.monto = monto
        self.comercio = comercio
        self.ultimos4 = ultimos4
        self.medio = medio
        self.fecha = fecha
        self.destinatario = destinatario
        self.llave = llave
        self.cuentaOrigen = cuentaOrigen
        self.remitente = remitente
        self.cuentaDestino = cuentaDestino
    }
}
