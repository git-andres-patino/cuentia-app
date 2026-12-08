import Foundation

/// Cómo se reconoce en el banco un gasto fijo (arriendo, servicios…): por una parte del
/// nombre del comercio, por el monto (con tolerancia) o por ambos.
public struct ReglaFijo: Codable, Hashable, Sendable {
    public var texto: String?
    public var monto: Pesos?
    /// Fracción del `monto` que se acepta de diferencia, por arriba o por abajo (0,10 = 10 %).
    public var tolerancia: Double

    public init(texto: String? = nil, monto: Pesos? = nil, tolerancia: Double = 0.10) {
        self.texto = texto
        self.monto = monto
        self.tolerancia = tolerancia
    }

    /// Lee lo guardado aunque falte un campo: lo que no está toma el valor por defecto de `init`.
    public init(from decoder: Decoder) throws {
        let porDefecto = ReglaFijo()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        texto = try c.decodeIfPresent(String.self, forKey: .texto) ?? porDefecto.texto
        monto = try c.decodeIfPresent(Pesos.self, forKey: .monto) ?? porDefecto.monto
        tolerancia = try c.decodeIfPresent(Double.self, forKey: .tolerancia) ?? porDefecto.tolerancia
    }

    /// - Returns: `true` si el cobro cumple todo lo que la regla define. Con texto y monto,
    ///   deben coincidir los dos; con uno solo, ese decide; sin ninguno, nunca coincide.
    ///   El texto se compara normalizado (`Texto.normalizar`) con `contains`; un texto en blanco
    ///   cuenta como no definido. Un `comercio` nulo no coincide con una regla que tiene texto.
    ///   El monto coincide si `abs(monto − regla.monto) ≤ regla.monto × tolerancia`, borde incluido.
    public func coincide(comercio: String?, monto cobro: Pesos) -> Bool {
        let patron = texto.map(Texto.normalizar) ?? ""
        let tieneTexto = !patron.isEmpty
        guard tieneTexto || monto != nil else { return false }

        if tieneTexto {
            guard let comercio, Texto.normalizar(comercio).contains(patron) else { return false }
        }
        if let monto {
            guard montoDentroDeTolerancia(cobro, de: monto) else { return false }
        }
        return true
    }

    /// La diferencia se calcula en enteros; el único `Double` es el tope, con una holgura de 1e-9
    /// para que el borde exacto (100.000 con 10 % → 110.000) no se pierda por el redondeo binario.
    private func montoDentroDeTolerancia(_ cobro: Pesos, de esperado: Pesos) -> Bool {
        let (diferencia, desborde) = cobro.subtractingReportingOverflow(esperado)
        guard !desborde else { return false }
        return Double(diferencia.magnitude) <= Double(esperado) * tolerancia + 1e-9
    }
}

public enum DetectorFijos {
    /// - Parameters:
    ///   - comercio: comercio del cobro, si el banco lo trae.
    ///   - reglas: gastos fijos con su `id`, en orden de prioridad.
    ///   - yaPagados: `id` de los fijos que ya se marcaron como pagados este mes.
    /// - Returns: el `id` del primer fijo sin pagar cuya regla coincide con el cobro, o `nil`.
    public static func fijoPagado(
        por comercio: String?,
        monto: Pesos,
        reglas: [(id: String, regla: ReglaFijo)],
        yaPagados: Set<String>
    ) -> String? {
        reglas.first { !yaPagados.contains($0.id) && $0.regla.coincide(comercio: comercio, monto: monto) }?.id
    }
}
