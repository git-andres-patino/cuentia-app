public typealias Pesos = Int

public enum Montos {
    /// Texto en formato colombiano ("COP1.186.400,00"): punto de miles, coma decimal.
    public static func desdeCOP(_ s: String) -> Pesos? {
        analizar(s, prefijo: "COP", miles: ".", decimal: ",")
    }

    /// Texto en formato estadounidense ("$1,500,000.00"): coma de miles, punto decimal.
    public static func desdeDolarComa(_ s: String) -> Pesos? {
        analizar(s, prefijo: "$", miles: ",", decimal: ".")
    }

    /// Convierte centavos de dólar a pesos, redondeando el medio peso hacia arriba.
    public static func usdACop(centavosUSD: Int, tasa: Pesos = 3450) -> Pesos {
        let (pesos, resto) = (centavosUSD * tasa).quotientAndRemainder(dividingBy: 100)
        guard resto.magnitude >= 50 else { return pesos }
        return resto > 0 ? pesos + 1 : pesos - 1
    }

    /// "$ 54.300"; los negativos van como "−$ 500" (U+2212).
    public static func formato(_ v: Pesos) -> String {
        let digitos = Array(String(v.magnitude))
        var texto = ""
        for (i, d) in digitos.enumerated() {
            if i > 0, (digitos.count - i) % 3 == 0 { texto.append(".") }
            texto.append(d)
        }
        return (v < 0 ? "−$ " : "$ ") + texto
    }

    /// Los centavos se redondean hacia arriba desde ",50". Si hay separadores de miles, la parte entera
    /// debe venir en grupos bien formados: el primero de 1 a 3 dígitos y los demás de exactamente 3
    /// ("54.30", "1.2.3" y "1,50,000" no son montos). Sin separadores, cualquier cantidad de dígitos.
    private static func analizar(_ texto: String, prefijo: String, miles: Character, decimal: Character) -> Pesos? {
        var s = texto.filter { !$0.isWhitespace }
        if s.hasPrefix(prefijo) { s.removeFirst(prefijo.count) }

        let partes = s.split(separator: decimal, maxSplits: 1, omittingEmptySubsequences: false)
        let grupos = partes[0].split(separator: miles, omittingEmptySubsequences: false)
        guard gruposDeMilesValidos(grupos) else { return nil }
        let enteros = grupos.joined()
        guard let pesos = Int(enteros), enteros.allSatisfy({ ("0"..."9").contains($0) }) else { return nil }

        guard partes.count == 2 else { return pesos }
        let centavos = partes[1]
        guard !centavos.isEmpty, centavos.allSatisfy({ ("0"..."9").contains($0) }) else { return nil }
        guard centavos.first! >= "5" else { return pesos }
        let (redondeado, desborde) = pesos.addingReportingOverflow(1)
        return desborde ? nil : redondeado
    }

    /// Un solo grupo (sin separador) es válido tal cual; con varios, el primero de 1 a 3 dígitos y el resto de 3.
    private static func gruposDeMilesValidos(_ grupos: [Substring]) -> Bool {
        guard grupos.count > 1 else { return true }
        return (1...3).contains(grupos[0].count) && grupos.dropFirst().allSatisfy { $0.count == 3 }
    }
}
