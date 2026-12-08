import Foundation

/// Lo que deja abonar las primas de junio y diciembre al crédito: cuánto baja la cuota año a año.
public struct ResultadoAbonos: Hashable, Sendable {
    /// Cuota mensual con la que arranca cada año del crédito; un año por entrada.
    /// Solo aparecen los años en que todavía había deuda.
    public let cuotaPorAno: [Pesos]
    /// Intereses que se dejan de pagar frente al mismo crédito sin abonos.
    public let interesesAhorrados: Pesos
    /// `true` si el crédito se acaba antes de llegar al último año del plazo.
    public let terminaAntes: Bool

    public init(cuotaPorAno: [Pesos], interesesAhorrados: Pesos, terminaAntes: Bool) {
        self.cuotaPorAno = cuotaPorAno
        self.interesesAhorrados = interesesAhorrados
        self.terminaAntes = terminaAntes
    }
}

public enum Finanzas {
    /// Tasa mensual equivalente a una tasa efectiva anual: `(1 + ea)^(1/12) − 1`.
    public static func tasaMensual(ea: Double) -> Double {
        pow(1 + ea, 1.0 / 12.0) - 1
    }

    /// Cuota fija mensual de un crédito de cuotas iguales. Es 0 sin plazo (`meses <= 0`)
    /// o sin monto financiado (`financiado <= 0`); con tasa 0 reparte el monto en partes iguales.
    public static func cuota(financiado: Double, ea: Double, meses: Int) -> Double {
        guard meses > 0, financiado > 0 else { return 0 }
        let i = tasaMensual(ea: ea)
        guard i != 0 else { return financiado / Double(meses) }
        return financiado * i / (1 - pow(1 + i, -Double(meses)))
    }

    /// Simula abonar la prima completa al crédito cada junio y cada diciembre. Tras cada abono
    /// la deuda baja y la cuota se recalcula para el plazo que queda, así que la cuota baja
    /// y el plazo no cambia.
    ///
    /// - Parameters:
    ///   - mesCompra: mes en que se compra el carro, de 1 (enero) a 12 (diciembre); la primera
    ///     cuota cae el mes siguiente. Por defecto julio. Cualquier entero vale y se lee como un mes del año:
    ///     13 es enero, 0 es diciembre y −5 es julio.
    ///   - prima: lo que se abona en cada junio y diciembre; una prima negativa cuenta como 0.
    /// - Returns: sin plazo o sin monto financiado, un resultado vacío.
    public static func simularConPrimas(
        financiado: Double, ea: Double, meses: Int, prima: Double, mesCompra: Int = 7
    ) -> ResultadoAbonos {
        guard meses > 0, financiado > 0 else {
            return ResultadoAbonos(cuotaPorAno: [], interesesAhorrados: 0, terminaAntes: false)
        }
        let prima = max(prima, 0)
        let mesDeLaCompra = ((mesCompra - 1) % 12 + 12) % 12  // 0 = enero
        let i = tasaMensual(ea: ea)
        let cuotaSinAbonos = cuota(financiado: financiado, ea: ea, meses: meses)
        var saldo = financiado
        var c = cuotaSinAbonos
        var interesesPagados = 0.0
        var cuotaPorAno: [Pesos] = []

        for k in 1...meses {
            guard saldo > 0.5 else { break }
            if (k - 1) % 12 == 0 { cuotaPorAno.append(Pesos(c.rounded())) }
            let interes = saldo * i
            interesesPagados += interes
            saldo -= c - interes
            let mes = (mesDeLaCompra + k) % 12  // 0 = enero
            if (mes == 5 || mes == 11) && saldo > 0 {
                saldo -= min(prima, saldo)
                c = cuota(financiado: saldo, ea: ea, meses: meses - k)
            }
        }

        let interesesSinAbonos = cuotaSinAbonos * Double(meses) - financiado
        let anosDelPlazo = (meses + 11) / 12
        return ResultadoAbonos(
            cuotaPorAno: cuotaPorAno,
            interesesAhorrados: Pesos((interesesSinAbonos - interesesPagados).rounded()),
            terminaAntes: cuotaPorAno.count < anosDelPlazo
        )
    }
}
