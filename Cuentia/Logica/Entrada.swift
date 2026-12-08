import Foundation

/// Lo que la persona escribe en un campo de monto.
enum Entrada {
    /// Lo más que se acepta en un campo de pesos: $ 999.999.999.999. Con más, las sumas de la app (lo gastado, el
    /// patrimonio) podrían desbordar un entero.
    static let maximoPesos = 999_999_999_999
    /// Lo más que se acepta en un campo de dólares: US$ 999.999.999 (en pesos, a cualquier tasa razonable, cabe de sobra).
    static let maximoDolares = 999_999_999

    /// Los pesos de un texto escrito a mano: "1.500.000", "$ 54.300", "54300", "  2,500 " o "54.300,00".
    ///
    /// - Si el texto termina en `,` o `.` y exactamente 2 dígitos ("54.300,00"), eso son centavos: se botan.
    ///   Con 3 dígitos ("2,500", "1.500") el separador es de miles.
    /// - Todo lo que no es un dígito se ignora: símbolos, espacios, puntos de miles y letras.
    /// - Devuelve `nil` si no queda ningún dígito, si el monto es 0 o si pasa de `maximoPesos`.
    static func pesos(_ texto: String) -> Int? {
        saldo(texto).flatMap { $0 > 0 ? $0 : nil }
    }

    /// Como `pesos`, pero el 0 sí vale (el saldo de una cuenta puede quedar en cero); sigue sin pasar de `maximoPesos`.
    static func saldo(_ texto: String) -> Int? {
        var caracteres = Array(texto.trimmingCharacters(in: .whitespacesAndNewlines))
        if caracteres.count >= 3,
           caracteres[caracteres.count - 3] == "." || caracteres[caracteres.count - 3] == ",",
           caracteres.suffix(2).allSatisfy(esDigito) {
            caracteres.removeLast(3)
        }
        guard let pesos = Int(String(caracteres.filter(esDigito))), pesos <= maximoPesos else { return nil }
        return pesos
    }

    /// El tope de una categoría escrito a mano: un campo vacío es "sin tope" (`0`); si no, un monto válido (`pesos`).
    /// Devuelve `nil` si escribió algo que no es un monto: así quien lo guarda puede negarse en vez de borrar el tope
    /// en silencio.
    static func tope(_ texto: String) -> Int? {
        texto.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0 : pesos(texto)
    }

    /// Solo `0` a `9`, no los dígitos de otras escrituras.
    private static func esDigito(_ c: Character) -> Bool {
        ("0"..."9").contains(c)
    }

    /// Los dólares de un texto, en centavos de dólar: "800,99" (o "800.99", o "US$ 1.234,05") son 80099 y 123405.
    ///
    /// - Si el texto termina en `,` o `.` y 1 o 2 dígitos, eso son los centavos ("800,5" son 80050). Con 3 o más
    ///   dígitos ("1.500") el separador es de miles; sin dígitos ("200,") no hay centavos.
    /// - Todo lo que no es un dígito ni un separador se ignora: `US$`, espacios y letras.
    /// - Devuelve `nil` si no queda ningún dígito o si pasa de `maximoDolares`. El 0 vale.
    static func centavosUSD(_ texto: String) -> Int? {
        let util = texto.filter { esDigito($0) || $0 == "," || $0 == "." }
        var enteros = util
        var centavos = ""
        if let ultimo = util.lastIndex(where: { $0 == "," || $0 == "." }) {
            let despues = util[util.index(after: ultimo)...]
            if (1...2).contains(despues.count) {
                enteros = String(util[..<ultimo])
                centavos = String(despues) + (despues.count == 1 ? "0" : "")
            }
        }
        let digitosEnteros = enteros.filter(esDigito)
        guard !digitosEnteros.isEmpty || !centavos.isEmpty else { return nil }
        guard let dolares = Int(digitosEnteros.isEmpty ? "0" : digitosEnteros), dolares <= maximoDolares else {
            return nil
        }
        return dolares * 100 + (Int(centavos) ?? 0)
    }
}
