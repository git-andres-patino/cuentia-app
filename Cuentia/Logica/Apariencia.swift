import SwiftUI

/// Cómo se ve la app: igual que el teléfono, siempre clara o siempre oscura.
/// Se guarda con `@AppStorage(Apariencia.clave)`; mientras no haya nada guardado, es `Apariencia.porDefecto` (`.automatico`).
enum Apariencia: String, CaseIterable {
    case automatico, claro, oscuro

    /// La llave de `UserDefaults` donde se guarda la elección.
    static let clave = "apariencia"

    /// Lo que se usa mientras no haya nada guardado.
    static let porDefecto = Apariencia.automatico

    /// El esquema que se le pide a SwiftUI; `nil` deja que mande el del teléfono.
    var esquema: ColorScheme? {
        switch self {
        case .automatico: nil
        case .claro: .light
        case .oscuro: .dark
        }
    }

    var nombre: String {
        switch self {
        case .automatico: "Automático"
        case .claro: "Claro"
        case .oscuro: "Oscuro"
        }
    }
}
