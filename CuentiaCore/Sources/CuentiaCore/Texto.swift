import Foundation

public enum Texto {
    /// Mayúsculas, sin tildes (`Ñ` → `N`), espacios colapsados y sin espacios en los extremos.
    public static func normalizar(_ s: String) -> String {
        s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
            .uppercased()
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
    }
}
