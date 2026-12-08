import Foundation

/// Cuentas del propio titular. Una transferencia a una de ellas (por ejemplo a Nu)
/// es ahorro, no gasto. Se reconocen por variantes del nombre del destinatario o por
/// una llave guardada.
public struct CuentasPropias: Codable, Hashable, Sendable {
    public var nombres: [String]
    public var llaves: Set<String>

    public init(nombres: [String], llaves: Set<String>) {
        self.nombres = nombres
        self.llaves = llaves
    }

    /// Lee lo guardado aunque falte un campo: sin `nombres` toma los del titular; sin `llaves`, ninguna.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        nombres = try c.decodeIfPresent([String].self, forKey: .nombres) ?? Self.titular.nombres
        llaves = try c.decodeIfPresent(Set<String>.self, forKey: .llaves) ?? []
    }

    public static let titular = CuentasPropias(
        nombres: [
            "JUAN PEREZ",
            "PEREZ GOMEZ JUAN CARLOS"
        ],
        llaves: []
    )

    /// - Parameters:
    ///   - destinatario: nombre del destinatario tal como lo muestra el banco.
    ///   - llave: llave de la transferencia, si la hay. Se compara exacta, sin espacios en los extremos.
    /// - Returns: `true` si el destinatario, ya normalizado, es igual a una variante del nombre
    ///   del titular o es esa variante seguida de un espacio y una sola inicial (A-Z), como
    ///   `JUAN PEREZ G`; o si la llave está guardada. `JUAN PEREZ GOMEZ`, `JUAN PEREZ JR`
    ///   y `JUAN PEREZZ` no cuentan.
    public func esPropia(destinatario: String?, llave: String?) -> Bool {
        coincideNombre(destinatario) || coincideLlave(llave)
    }

    private func coincideNombre(_ destinatario: String?) -> Bool {
        guard let destinatario else { return false }
        let destino = Texto.normalizar(destinatario)
        guard !destino.isEmpty else { return false }
        return nombres.contains { nombre in
            let variante = Texto.normalizar(nombre)
            guard !variante.isEmpty else { return false }
            return destino == variante || esVarianteConUnaInicial(destino, variante)
        }
    }

    /// `destino` es `variante` + " " + exactamente una letra A-Z (ambos ya normalizados).
    private func esVarianteConUnaInicial(_ destino: String, _ variante: String) -> Bool {
        guard destino.count == variante.count + 2,
              destino.hasPrefix(variante + " "),
              let inicial = destino.last else { return false }
        return inicial.isASCII && inicial.isUppercase
    }

    private func coincideLlave(_ llave: String?) -> Bool {
        guard let llave else { return false }
        let buscada = llave.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !buscada.isEmpty else { return false }
        return llaves.contains { $0.trimmingCharacters(in: .whitespacesAndNewlines) == buscada }
    }
}
