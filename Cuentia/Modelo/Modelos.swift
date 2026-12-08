import CuentiaCore
import Foundation
import SwiftData

// Los modelos de la base de datos. Deben seguir siendo compatibles con CloudKit: toda propiedad guardada es
// opcional o tiene un valor por defecto, no hay `@Attribute(.unique)` y toda relación es opcional y tiene inversa.
// Los valores de un enum se guardan como su `String` (`medioRaw`, `claseRaw`, `tipoRaw`) y se leen con una
// propiedad calculada que, ante un valor que esta versión no conoce, cae en un respaldo en lugar de fallar.

/// Una compra, un pago o cualquier movimiento de plata. Los montos son pesos enteros.
@Model
final class Movimiento {
    var id: UUID = UUID()
    var fecha: Date = Date.now
    var monto: Int = 0
    /// Si el cobro fue en dólares, lo cobrado en centavos de dólar; `monto` queda en pesos.
    var montoUSDCentavos: Int? = nil
    /// El nombre del comercio tal como llegó del banco.
    var comercioOriginal: String = ""
    /// El nombre que se le muestra a la persona (el real, si ya se aprendió un alias).
    var comercioMostrado: String = ""
    var categoriaID: String = "otros"
    var medioRaw: String = "debito"
    var cuenta: String? = nil
    /// De dónde salió: `sms`, `correo`, `wallet`, `manual` o `pantallazo`.
    var fuenteRaw: String = "manual"
    var claseRaw: String = "gasto"
    var porRevisar: Bool = false
    /// El `id` del `GastoFijo` que este movimiento pagó, si lo hizo.
    var fijoID: String? = nil
    // Lo que se agregó con la captura por SMS. Todo es opcional o trae un valor por defecto: así la base que ya estaba
    // instalada se abre sin perder nada (migración liviana) y sigue siendo compatible con CloudKit.
    /// Dónde estaba la persona al llegar el aviso, si se supo. Latitud y longitud van juntas.
    var latitud: Double? = nil
    var longitud: Double? = nil
    /// Qué tan buena es esa ubicación: `"exacta"` (la del SMS, al instante) o `"aproximada"` (la del correo, que llega tarde).
    var ubicacionRaw: String? = nil
    /// El nombre del sitio más cercano a esa ubicación (un café, una tienda), si se encontró.
    var lugarCercano: String? = nil
    /// `true` si `fecha` es la hora que dice el texto del aviso; `false` si el texto no la traía y se usó la de llegada.
    var horaExacta: Bool = true
    /// La segunda fuente que confirmó este mismo movimiento: `"sms"` o `"correo"`. `nil` si llegó por una sola.
    var confirmadoPor: String? = nil

    init() {}

    var medio: Medio {
        get { Medio(rawValue: medioRaw) ?? .debito }
        set { medioRaw = newValue.rawValue }
    }

    var clase: Clase {
        get { Clase(rawValue: claseRaw) ?? .gasto }
        set { claseRaw = newValue.rawValue }
    }
}

/// Las dos fuentes de un aviso del banco. Se guardan tal cual en `Movimiento.fuenteRaw` y `Movimiento.confirmadoPor`: el
/// valor de cada una no se puede cambiar, porque ya está en la base del teléfono.
enum FuenteDeAviso {
    static let sms = "sms"
    static let correo = "correo"
}

/// Qué tan buena es la ubicación de un movimiento (`Movimiento.ubicacionRaw`). Igual que `FuenteDeAviso`, los valores ya están
/// guardados en el teléfono y no cambian.
enum PrecisionDeUbicacion {
    static let exacta = "exacta"
    static let aproximada = "aproximada"
}

/// Una categoría de la lista de la persona: las 13 que trae la app y las que cree.
@Model
final class CategoriaGuardada {
    var id: String = ""
    var nombre: String = ""
    var orden: Int = 0
    var esPorDefecto: Bool = false
    /// Tope mensual de la categoría; 0 es que no tiene tope.
    var tope: Int = 0

    init() {}
}

/// Lo que la persona aprendió de un comercio: el nombre real y, si quiere, su categoría.
@Model
final class AliasComercio {
    /// Siempre `Texto.normalizar(descriptor)`, el descriptor tal como llega del banco.
    var clave: String = ""
    var nombreReal: String = ""
    var categoriaID: String? = nil

    init() {}
}

/// Un gasto fijo mensual (arriendo, servicios…) con la regla para reconocerlo en el banco.
@Model
final class GastoFijo {
    var id: String = ""
    var nombre: String = ""
    var valor: Int = 0
    /// Día del mes en que se paga, si se conoce.
    var dia: Int? = nil
    var reglaTexto: String? = nil
    var reglaMonto: Int? = nil
    var tolerancia: Double = 0.10
    var entraEnTopeTotal: Bool = false
    var orden: Int = 0
    @Relationship(deleteRule: .cascade, inverse: \PagoFijo.fijo) var pagos: [PagoFijo]? = []

    init() {}

    var regla: ReglaFijo {
        ReglaFijo(texto: reglaTexto, monto: reglaMonto, tolerancia: tolerancia)
    }
}

/// El pago de un gasto fijo en un mes.
@Model
final class PagoFijo {
    /// El mes en Bogotá, como `"2026-12"` (ver `mesClave`).
    var mes: String = ""
    var fecha: Date = Date.now
    var monto: Int = 0
    /// `true` si la persona lo marcó a mano; `false` si la app lo reconoció en un movimiento.
    var manual: Bool = true
    var fijo: GastoFijo? = nil

    init() {}
}

/// Una deuda de la persona: préstamo, tarjeta o compra a cuotas.
@Model
final class Credito {
    var nombre: String = ""
    var entidad: String = ""
    var tipoRaw: String = "prestamo"
    var saldo: Int = 0
    /// Lo que se debe en dólares, en centavos de dólar.
    var saldoUSDCentavos: Int = 0
    var cuota: Int = 0
    /// Tasa efectiva anual como fracción: 22 % es `0.22`.
    var tasaEA: Double? = nil
    var cuotasTotales: Int? = nil
    var cuotasPagadas: Int? = nil
    var diaPago: Int? = nil
    var cupo: Int? = nil
    var orden: Int = 0

    init() {}

    var tipo: TipoCredito {
        get { TipoCredito(rawValue: tipoRaw) ?? .prestamo }
        set { tipoRaw = newValue.rawValue }
    }
}

/// Una cuenta donde la persona tiene ahorros.
@Model
final class CuentaAhorro {
    var nombre: String = ""
    /// `"COP"` o `"USD"`.
    var moneda: String = "COP"
    /// Pesos si la moneda es COP; centavos de dólar si es USD.
    var saldo: Int = 0
    /// `true` si el saldo se actualiza a mano, porque la app no ve los movimientos de esa cuenta.
    var manual: Bool = false
    var orden: Int = 0

    init() {}
}

/// Algo que se tiene y vale plata (una moto, un lote).
@Model
final class Bien {
    var id: UUID = UUID()
    var nombre: String = ""
    var tipoRaw: String = "otro"
    var valor: Int = 0

    init() {}

    var tipo: TipoBien {
        get { TipoBien(rawValue: tipoRaw) ?? .otro }
        set { tipoRaw = newValue.rawValue }
    }
}

/// Plata que la persona le prestó a alguien, con lo que ya le han abonado.
@Model
final class PrestamoHecho {
    var id: UUID = UUID()
    var aQuien: String = ""
    var concepto: String = ""
    var prestado: Int = 0
    @Relationship(deleteRule: .cascade, inverse: \Abono.prestamo) var abonos: [Abono]? = []

    init() {}

    /// Lo que todavía se debe; nunca baja de 0.
    var saldo: Int {
        max(0, prestado - (abonos ?? []).reduce(0) { $0 + $1.valor })
    }
}

@Model
final class Abono {
    var fecha: Date = Date.now
    var valor: Int = 0
    var como: String = "a mano"
    var prestamo: PrestamoHecho? = nil

    init() {}
}

/// Un paso del plan financiero.
@Model
final class PasoPlan {
    var titulo: String = ""
    var detalle: String = ""
    /// Cuánto libera o ahorra el paso cada mes.
    var impactoMensual: Int = 0
    var hecho: Bool = false
    var orden: Int = 0

    init() {}
}

/// Los ajustes de la persona. Hay una sola fila.
@Model
final class Preferencias {
    var salario: Int = 0
    /// Los `Topes` codificados como JSON; `nil` es que se usan los de por defecto.
    var topesJSON: Data? = nil

    init() {}

    var topes: Topes {
        get { topesJSON.flatMap { try? JSONDecoder().decode(Topes.self, from: $0) } ?? Topes() }
        set {
            let codificador = JSONEncoder()
            // Con las llaves en orden, los mismos topes dan siempre los mismos bytes.
            codificador.outputFormatting = .sortedKeys
            topesJSON = try? codificador.encode(newValue)
        }
    }
}

enum Esquema {
    static let modelos: [any PersistentModel.Type] = [
        Movimiento.self, CategoriaGuardada.self, AliasComercio.self, GastoFijo.self, PagoFijo.self,
        Credito.self, CuentaAhorro.self, Bien.self, PrestamoHecho.self, Abono.self, PasoPlan.self,
        Preferencias.self
    ]
}
