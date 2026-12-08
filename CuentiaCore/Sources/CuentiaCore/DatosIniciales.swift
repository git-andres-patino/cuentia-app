import Foundation

/// Un gasto fijo mensual con la regla para reconocerlo en el banco.
public struct FijoInicial: Sendable {
    public var id: String
    public var nombre: String
    public var valor: Pesos
    /// Día del mes en que se paga, si se conoce.
    public var dia: Int?
    public var regla: ReglaFijo
    /// `true` si el fijo suma al tope total de Inicio (tope de tarjeta + tope de débito + fijos del tope).
    public var entraEnTopeTotal: Bool

    public init(id: String, nombre: String, valor: Pesos, dia: Int? = nil, regla: ReglaFijo, entraEnTopeTotal: Bool) {
        self.id = id
        self.nombre = nombre
        self.valor = valor
        self.dia = dia
        self.regla = regla
        self.entraEnTopeTotal = entraEnTopeTotal
    }
}

public enum TipoCredito: String, Codable, Sendable {
    case prestamo, tarjeta, compraACuotas
}

public struct CreditoInicial: Sendable {
    public var nombre: String
    public var entidad: String
    public var tipo: TipoCredito
    public var saldo: Pesos
    /// Lo que se debe en dólares, en centavos de dólar.
    public var saldoUSDCentavos: Int
    public var cuota: Pesos
    /// Tasa efectiva anual como fracción: 22 % es `0.22`.
    public var tasaEA: Double?
    public var cuotasTotales: Int?
    public var cuotasPagadas: Int?
    public var diaPago: Int?
    public var cupo: Pesos?

    public init(
        nombre: String,
        entidad: String,
        tipo: TipoCredito,
        saldo: Pesos,
        saldoUSDCentavos: Int,
        cuota: Pesos,
        tasaEA: Double? = nil,
        cuotasTotales: Int? = nil,
        cuotasPagadas: Int? = nil,
        diaPago: Int? = nil,
        cupo: Pesos? = nil
    ) {
        self.nombre = nombre
        self.entidad = entidad
        self.tipo = tipo
        self.saldo = saldo
        self.saldoUSDCentavos = saldoUSDCentavos
        self.cuota = cuota
        self.tasaEA = tasaEA
        self.cuotasTotales = cuotasTotales
        self.cuotasPagadas = cuotasPagadas
        self.diaPago = diaPago
        self.cupo = cupo
    }
}

public struct AhorroInicial: Sendable {
    public var nombre: String
    /// `"COP"` o `"USD"`.
    public var moneda: String
    /// Pesos si la moneda es COP; centavos de dólar si es USD.
    public var saldo: Int
    /// `true` si el saldo se actualiza a mano, porque la app no ve los movimientos de esa cuenta.
    public var manual: Bool

    public init(nombre: String, moneda: String, saldo: Int, manual: Bool) {
        self.nombre = nombre
        self.moneda = moneda
        self.saldo = saldo
        self.manual = manual
    }
}

public enum TipoBien: String, Codable, Sendable, CaseIterable {
    case vehiculo, inmueble, otro
}

/// Algo que se tiene y vale plata (una moto, un lote) y que suma a los activos del patrimonio.
public struct BienInicial: Hashable, Codable, Sendable {
    public var nombre: String
    public var tipo: TipoBien
    /// Lo que vale hoy.
    public var valor: Pesos

    public init(nombre: String, tipo: TipoBien, valor: Pesos) {
        self.nombre = nombre
        self.tipo = tipo
        self.valor = valor
    }

    /// Lee lo guardado aunque falte un campo: sin `nombre` queda en blanco, sin `valor` en 0 y sin `tipo`
    /// (o con un tipo que esta versión no conoce) en `.otro`.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        nombre = try c.decodeIfPresent(String.self, forKey: .nombre) ?? ""
        tipo = (try? c.decodeIfPresent(TipoBien.self, forKey: .tipo)) ?? .otro
        valor = try c.decodeIfPresent(Pesos.self, forKey: .valor) ?? 0
    }
}

public struct PrestamoInicial: Sendable {
    public var aQuien: String
    public var concepto: String
    public var prestado: Pesos
    public var abonos: [(fecha: Date, valor: Pesos, como: String)]

    public init(aQuien: String, concepto: String, prestado: Pesos, abonos: [(fecha: Date, valor: Pesos, como: String)]) {
        self.aQuien = aQuien
        self.concepto = concepto
        self.prestado = prestado
        self.abonos = abonos
    }

    /// Lo que todavía se debe; nunca baja de 0.
    public var saldo: Pesos {
        max(0, prestado - abonos.reduce(0) { $0 + $1.valor })
    }
}

public struct PasoInicial: Sendable {
    public var titulo: String
    public var detalle: String
    /// Cuánto libera o ahorra el paso cada mes.
    public var impactoMensual: Pesos

    public init(titulo: String, detalle: String, impactoMensual: Pesos) {
        self.titulo = titulo
        self.detalle = detalle
        self.impactoMensual = impactoMensual
    }
}

/// Los datos de ejemplo con los que arranca la app; la primera vez se copian a la base de datos.
/// Son inventados (la persona los cambia desde la app por los suyos): salario de $ 6.500.000, un arriendo de
/// $ 1.500.000 y créditos con entidades de ejemplo.
public enum DatosIniciales {
    public static let salario: Pesos = 6_500_000

    public static let fijos: [FijoInicial] = [
        FijoInicial(
            id: "arriendo", nombre: "Arriendo", valor: 1_500_000,
            regla: ReglaFijo(texto: "ARRENDAMIENTOS", monto: 1_500_000), entraEnTopeTotal: true
        ),
        // La factura de los servicios públicos varía cada mes, por eso se reconoce solo por el texto: reconocerla por
        // monto marcaba cualquier cobro cercano a 180.000.
        FijoInicial(
            id: "servicios", nombre: "Servicios públicos", valor: 180_000,
            regla: ReglaFijo(texto: "SERVICIOS PUBLICOS"), entraEnTopeTotal: true
        ),
        // La factura de internet cambia cada mes, igual que la de los servicios públicos: se reconoce solo por el texto,
        // y `valor` es solo una referencia (130.000 fue el último cobro; antes eran 110.000). Lo que cuenta es lo que
        // de verdad se cobró: el pago del fijo guarda el monto del movimiento.
        FijoInicial(
            id: "internet", nombre: "Internet hogar", valor: 130_000,
            regla: ReglaFijo(texto: "INTERNET HOGAR"), entraEnTopeTotal: true
        ),
        FijoInicial(
            id: "cuota-celular", nombre: "Cuota celular", valor: 120_000,
            regla: ReglaFijo(texto: "BILLETERA DIGITAL", monto: 120_000), entraEnTopeTotal: true
        ),
        FijoInicial(
            id: "cuota-prestamo", nombre: "Cooperativa Ejemplo", valor: 600_000,
            regla: ReglaFijo(texto: "COOPERATIVA EJEMPLO"), entraEnTopeTotal: false
        ),
        // Seguros Ejemplo es UN solo pago mensual: el plan de salud. La factura llega a nombre de "Seguros Ejemplo Vida
        // S.A", y por eso un análisis ingenuo lo contaría dos veces (un "seguro de vida" que no existe).
        // Se reconoce por el texto y por el monto con la tolerancia de siempre de `ReglaFijo` (10 %, la de por defecto):
        // la prima sube cada año y una subida normal (hasta 275.000) no debe dejar el fijo sin reconocer.
        FijoInicial(
            id: "salud", nombre: "Salud Seguros Ejemplo", valor: 250_000,
            regla: ReglaFijo(texto: "SEGUROS EJEMPLO", monto: 250_000), entraEnTopeTotal: false
        )
    ]

    public static let creditos: [CreditoInicial] = [
        CreditoInicial(
            nombre: "MasterCard Banco Uno *9876", entidad: "Banco Uno", tipo: .tarjeta,
            saldo: 3_800_000, saldoUSDCentavos: 50_000, cuota: 0, cupo: 12_000_000
        ),
        CreditoInicial(
            nombre: "Cooperativa Ejemplo libre inversión", entidad: "Cooperativa Ejemplo", tipo: .prestamo,
            saldo: 12_000_000, saldoUSDCentavos: 0, cuota: 446_000,
            tasaEA: 0.22, cuotasTotales: 36, cuotasPagadas: 0
        ),
        CreditoInicial(
            nombre: "Billetera Digital celular", entidad: "Billetera Digital", tipo: .compraACuotas,
            saldo: 2_800_000, saldoUSDCentavos: 0, cuota: 120_000,
            tasaEA: 0.24, cuotasTotales: 36, cuotasPagadas: 5, diaPago: 3
        ),
        CreditoInicial(
            nombre: "Tarjeta Tienda Ejemplo", entidad: "Tienda Ejemplo", tipo: .tarjeta,
            saldo: 0, saldoUSDCentavos: 0, cuota: 0
        )
    ]

    public static let ahorros: [AhorroInicial] = [
        AhorroInicial(nombre: "Nu", moneda: "COP", saldo: 15_000_000, manual: false),
        AhorroInicial(nombre: "Banco Uno", moneda: "COP", saldo: 1_000_000, manual: true),
        AhorroInicial(nombre: "USDs", moneda: "USD", saldo: 80_000, manual: false),
        AhorroInicial(nombre: "Efectivo en dólares", moneda: "USD", saldo: 30_000, manual: false),
        AhorroInicial(nombre: "Cesantías", moneda: "COP", saldo: 6_000_000, manual: false),
        AhorroInicial(nombre: "Aportes cooperativa", moneda: "COP", saldo: 1_500_000, manual: false)
    ]

    public static let prestamos: [PrestamoInicial] = [
        PrestamoInicial(
            aQuien: "Papá",
            concepto: "Nevera y lavadora · MasterCard, 25 oct 2026",
            prestado: 4_000_000,
            abonos: [
                (fecha: fecha(2026, 11, 4), valor: 1_000_000, como: "transferencia"),
                (fecha: fecha(2026, 11, 25), valor: 500_000, como: "consignación")
            ]
        )
    ]

    public static let bienes: [BienInicial] = [
        BienInicial(nombre: "Moto", tipo: .vehiculo, valor: 9_000_000)
    ]

    public static let pasos: [PasoInicial] = [
        PasoInicial(
            titulo: "Pagar el crédito de la cooperativa con Nu",
            detalle: "Libera $ 600.000 al mes y ahorra unos $ 4.056.000 en intereses.",
            impactoMensual: 600_000
        ),
        PasoInicial(
            titulo: "Pagar los US$ 500 de la MasterCard con Nu",
            detalle: "Hazlo antes del próximo corte de la tarjeta.",
            impactoMensual: 0
        ),
        PasoInicial(
            titulo: "Tope de $ 2.000.000 en tarjeta",
            detalle: "Hoy el promedio es $ 2.700.000; con el tope liberas $ 700.000.",
            impactoMensual: 700_000
        ),
        PasoInicial(
            titulo: "Tope de $ 1.000.000 en débito y efectivo",
            detalle: "Hoy el promedio es $ 1.400.000; con el tope liberas $ 400.000.",
            impactoMensual: 400_000
        ),
        PasoInicial(
            titulo: "Ahorro automático de $ 1.300.000 a Nu",
            detalle: "Se transfiere el día de la nómina: el 20 % del salario ya contando la cuota del celular.",
            impactoMensual: 1_300_000
        )
    ]

    /// Los topes de arranque: $ 2.000.000 en tarjeta y $ 1.000.000 en débito y efectivo; lo demás, los valores por defecto.
    public static let topes = Topes(tarjeta: 2_000_000, debito: 1_000_000)

    /// Lo que se tiene (ahorros, dólares, lo que le prestaste a tu papá y los bienes, como la moto) contra lo
    /// que se debe (créditos y tarjetas, dólares incluidos). Cada monto en dólares se convierte por separado
    /// con `Montos.usdACop`. Sin argumentos usa los datos iniciales; la app pasa sus datos vivos.
    public static func patrimonio(
        ahorros: [AhorroInicial] = ahorros,
        creditos: [CreditoInicial] = creditos,
        prestamos: [PrestamoInicial] = prestamos,
        bienes: [BienInicial] = bienes,
        tasaUSD: Pesos = 3450
    ) -> (activos: Pesos, deudas: Pesos, neto: Pesos) {
        let ahorrado = ahorros.reduce(0) { suma, ahorro in
            suma + (ahorro.moneda == "USD" ? Montos.usdACop(centavosUSD: ahorro.saldo, tasa: tasaUSD) : ahorro.saldo)
        }
        let prestado = prestamos.reduce(0) { $0 + $1.saldo }
        let deudas = creditos.reduce(0) { suma, credito in
            suma + credito.saldo + Montos.usdACop(centavosUSD: credito.saldoUSDCentavos, tasa: tasaUSD)
        }
        let valorDeLosBienes = bienes.reduce(0) { $0 + $1.valor }
        let activos = ahorrado + prestado + valorDeLosBienes
        return (activos: activos, deudas: deudas, neto: activos - deudas)
    }

    /// Medianoche de Bogotá del día indicado.
    private static func fecha(_ año: Int, _ mes: Int, _ día: Int) -> Date {
        Bogota.calendario.date(from: DateComponents(year: año, month: mes, day: día))!
    }
}
