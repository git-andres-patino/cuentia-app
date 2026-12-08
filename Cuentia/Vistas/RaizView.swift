import SwiftUI

/// La barra de pestañas de la app. Aquí también se aplica la apariencia que eligió la persona.
struct RaizView: View {
    @AppStorage(Apariencia.clave) private var apariencia: Apariencia = .porDefecto

    var body: some View {
        TabView {
            InicioView()
                .tabItem { Label("Inicio", systemImage: "house") }
            MovimientosView()
                .tabItem { Label("Movimientos", systemImage: "list.bullet") }
            FijosView()
                .tabItem { Label("Fijos", systemImage: "checkmark.circle") }
            CreditosView()
                .tabItem { Label("Créditos", systemImage: "creditcard") }
            MasView()
                .tabItem { Label("Más", systemImage: "ellipsis.circle") }
        }
        .tint(Color("Acento"))
        .preferredColorScheme(apariencia.esquema)
        // Una sola vez al abrir la app (el sistema pregunta solo la primera): son para los avisos de topes.
        .task { await AvisosApp.pedirPermiso() }
    }
}
