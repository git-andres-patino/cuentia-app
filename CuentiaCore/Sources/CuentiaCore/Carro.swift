import Foundation

/// Lo que cuesta tener el carro cada mes, fuera de la cuota del crédito. Valores por defecto
/// de la camioneta del diseño aprobado.
public struct CostosCarro: Codable, Hashable, Sendable {
    public var precio: Pesos
    public var kmMes: Int
    public var precioGalon: Pesos
    public var kmPorGalon: Double
    /// Fracción del precio que cuesta el seguro al año (0,03 = 3 %).
    public var seguroAnual: Double
    public var soatAnual: Pesos
    /// Fracción del precio que se paga de impuesto al año (0,01 = 1 %).
    public var impuestoAnual: Double
    public var mantenimientoAnual: Pesos
    /// Precio de un juego de llantas; se cambia cada `mesesLlantas`.
    public var llantas: Pesos
    public var mesesLlantas: Int
    public var otrosMes: Pesos

    public init(
        precio: Pesos = 112_000_000,
        kmMes: Int = 1000,
        precioGalon: Pesos = 16_251,
        kmPorGalon: Double = 55,
        seguroAnual: Double = 0.03,
        soatAnual: Pesos = 792_800,
        impuestoAnual: Double = 0.01,
        mantenimientoAnual: Pesos = 1_200_000,
        llantas: Pesos = 2_800_000,
        mesesLlantas: Int = 36,
        otrosMes: Pesos = 150_000
    ) {
        self.precio = precio
        self.kmMes = kmMes
        self.precioGalon = precioGalon
        self.kmPorGalon = kmPorGalon
        self.seguroAnual = seguroAnual
        self.soatAnual = soatAnual
        self.impuestoAnual = impuestoAnual
        self.mantenimientoAnual = mantenimientoAnual
        self.llantas = llantas
        self.mesesLlantas = mesesLlantas
        self.otrosMes = otrosMes
    }

    /// Lee lo guardado aunque falte un campo: lo que no está toma el valor por defecto de `init`.
    public init(from decoder: Decoder) throws {
        let porDefecto = CostosCarro()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        precio = try c.decodeIfPresent(Pesos.self, forKey: .precio) ?? porDefecto.precio
        kmMes = try c.decodeIfPresent(Int.self, forKey: .kmMes) ?? porDefecto.kmMes
        precioGalon = try c.decodeIfPresent(Pesos.self, forKey: .precioGalon) ?? porDefecto.precioGalon
        kmPorGalon = try c.decodeIfPresent(Double.self, forKey: .kmPorGalon) ?? porDefecto.kmPorGalon
        seguroAnual = try c.decodeIfPresent(Double.self, forKey: .seguroAnual) ?? porDefecto.seguroAnual
        soatAnual = try c.decodeIfPresent(Pesos.self, forKey: .soatAnual) ?? porDefecto.soatAnual
        impuestoAnual = try c.decodeIfPresent(Double.self, forKey: .impuestoAnual) ?? porDefecto.impuestoAnual
        mantenimientoAnual = try c.decodeIfPresent(Pesos.self, forKey: .mantenimientoAnual) ?? porDefecto.mantenimientoAnual
        llantas = try c.decodeIfPresent(Pesos.self, forKey: .llantas) ?? porDefecto.llantas
        mesesLlantas = try c.decodeIfPresent(Int.self, forKey: .mesesLlantas) ?? porDefecto.mesesLlantas
        otrosMes = try c.decodeIfPresent(Pesos.self, forKey: .otrosMes) ?? porDefecto.otrosMes
    }

    /// Gasolina + seguro + SOAT + impuesto + mantenimiento + llantas + otros, por mes.
    /// Se suma en decimales y se redondea una sola vez al final. Sin rendimiento (`kmPorGalon`)
    /// o sin vida útil de llantas (`mesesLlantas`) esas dos partes cuentan 0.
    public func totalMensual() -> Pesos {
        let gasolina = kmPorGalon > 0 ? Double(kmMes) / kmPorGalon * Double(precioGalon) : 0
        let seguro = Double(precio) * seguroAnual / 12
        let soat = Double(soatAnual) / 12
        let impuesto = Double(precio) * impuestoAnual / 12
        let mantenimiento = Double(mantenimientoAnual) / 12
        let juegoDeLlantas = mesesLlantas > 0 ? Double(llantas) / Double(mesesLlantas) : 0
        let total = gasolina + seguro + soat + impuesto + mantenimiento + juegoDeLlantas + Double(otrosMes)
        return Pesos(total.rounded())
    }
}

/// La meta de juntar la cuota inicial del carro. El mes 0 es el mes de hoy (`mesActual`).
public struct MetaCarro: Codable, Hashable, Sendable {
    public var cuotaInicial: Pesos
    public var ahorroActual: Pesos
    public var aporteMensual: Pesos
    /// Rendimiento efectivo anual del ahorro (0,0935 = 9,35 %).
    public var rendimientoEA: Double
    public var prima: Pesos
    /// Si es `true`, las primas de cada junio y diciembre se suman al ahorro (y la del mes 0 también,
    /// si es junio o diciembre y `primaDelMesPendiente`).
    public var usarPrimas: Bool
    /// El mes de hoy en Bogotá, de 1 (enero) a 12 (diciembre). Es el mes 0 de la meta.
    public var mesActual: Int
    /// `true` si la prima de este mes (junio o diciembre) todavía no entró al ahorro. Con `false`, ya está
    /// dentro de `ahorroActual` y no se vuelve a sumar. No hace nada en los demás meses.
    public var primaDelMesPendiente: Bool

    public init(
        cuotaInicial: Pesos,
        ahorroActual: Pesos = 12_000_000,
        aporteMensual: Pesos = 1_300_000,
        rendimientoEA: Double = 0.0935,
        prima: Pesos = 3_250_000,
        usarPrimas: Bool,
        mesActual: Int = 12,
        primaDelMesPendiente: Bool = true
    ) {
        self.cuotaInicial = cuotaInicial
        self.ahorroActual = ahorroActual
        self.aporteMensual = aporteMensual
        self.rendimientoEA = rendimientoEA
        self.prima = prima
        self.usarPrimas = usarPrimas
        self.mesActual = mesActual
        self.primaDelMesPendiente = primaDelMesPendiente
    }

    /// Lee lo guardado aunque falte un campo: lo que no está toma el valor por defecto de `init`.
    /// `cuotaInicial` y `usarPrimas` no tienen valor por defecto: si faltan, la lectura falla.
    public init(from decoder: Decoder) throws {
        let porDefecto = MetaCarro(cuotaInicial: 0, usarPrimas: false)
        let c = try decoder.container(keyedBy: CodingKeys.self)
        cuotaInicial = try c.decode(Pesos.self, forKey: .cuotaInicial)
        usarPrimas = try c.decode(Bool.self, forKey: .usarPrimas)
        ahorroActual = try c.decodeIfPresent(Pesos.self, forKey: .ahorroActual) ?? porDefecto.ahorroActual
        aporteMensual = try c.decodeIfPresent(Pesos.self, forKey: .aporteMensual) ?? porDefecto.aporteMensual
        rendimientoEA = try c.decodeIfPresent(Double.self, forKey: .rendimientoEA) ?? porDefecto.rendimientoEA
        prima = try c.decodeIfPresent(Pesos.self, forKey: .prima) ?? porDefecto.prima
        mesActual = try c.decodeIfPresent(Int.self, forKey: .mesActual) ?? porDefecto.mesActual
        primaDelMesPendiente = try c.decodeIfPresent(Bool.self, forKey: .primaDelMesPendiente) ?? porDefecto.primaDelMesPendiente
    }

    /// Meses desde el mes de hoy hasta juntar la cuota inicial: 0 si ya se tiene (con hoy en
    /// diciembre, 3 es marzo). `nil` si en 20 años (240 meses) no se alcanza.
    ///
    /// Con `usarPrimas`, la prima del mes 0 entra de una vez solo si hoy es junio o diciembre y
    /// `primaDelMesPendiente`; después, la prima llega cada junio y cada diciembre.
    public func mesesParaCompletar() -> Int? {
        let r = Finanzas.tasaMensual(ea: rendimientoEA)
        let meta = Double(cuotaInicial)
        let hoy = ((mesActual - 1) % 12 + 12) % 12  // 0 = enero
        let esMesDePrima = { (mes: Int) in mes == 5 || mes == 11 }
        var ahorro = Double(ahorroActual)
        if usarPrimas && esMesDePrima(hoy) && primaDelMesPendiente { ahorro += Double(prima) }
        var meses = 0
        while ahorro < meta && meses < 240 {
            meses += 1
            ahorro = ahorro * (1 + r) + Double(aporteMensual)
            if usarPrimas && esMesDePrima((hoy + meses) % 12) { ahorro += Double(prima) }
        }
        return ahorro >= meta ? meses : nil
    }
}
