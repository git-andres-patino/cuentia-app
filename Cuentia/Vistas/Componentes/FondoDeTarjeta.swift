import SwiftUI

extension View {
    /// El fondo blanco (en oscuro, azul pizarra) con borde fino que usan las tarjetas de la app.
    func fondoDeTarjeta() -> some View {
        background(Color("Tarjeta"), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color("Borde"))
            }
    }
}
