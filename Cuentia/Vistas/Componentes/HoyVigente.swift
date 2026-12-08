import SwiftUI

extension View {
    /// Mantiene `hoy` al día: lo renueva cada vez que la app vuelve a estar activa y cuando cambia el día,
    /// para que el mes y las etiquetas "Hoy" / "Ayer" no se queden viejos si la app sigue abierta en segundo plano.
    func hoyVigente(_ hoy: Binding<Date>) -> some View {
        modifier(HoyVigente(hoy: hoy))
    }
}

private struct HoyVigente: ViewModifier {
    @Binding var hoy: Date
    @Environment(\.scenePhase) private var fase

    func body(content: Content) -> some View {
        content
            .onChange(of: fase) { _, nueva in
                if nueva == .active { hoy = .now }
            }
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
                hoy = .now
            }
    }
}
