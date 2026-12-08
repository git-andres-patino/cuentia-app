import SwiftUI

/// Todas las categorías en una cuadrícula de 3 columnas (1 con letra muy grande) para escoger una.
/// La elegida va en `Acento` con texto `TextoEnAcento`, que se lee en claro y en oscuro.
struct CuadriculaCategorias: View {
    let categorias: [CategoriaGuardada]
    /// El `id` de la categoría elegida.
    @Binding var seleccionada: String

    @Environment(\.dynamicTypeSize) private var tamañoDeTexto

    var body: some View {
        let columnas = Array(
            repeating: GridItem(.flexible(), spacing: 6),
            count: tamañoDeTexto.isAccessibilitySize ? 1 : 3
        )
        LazyVGrid(columns: columnas, spacing: 6) {
            ForEach(categorias, id: \.id) { categoria in
                let elegida = categoria.id == seleccionada
                Button {
                    seleccionada = categoria.id
                } label: {
                    Text(categoria.nombre)
                        .font(.caption.weight(.semibold))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(elegida ? Color("TextoEnAcento") : Color("Texto"))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 4)
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .background(
                            elegida ? Color("Acento") : Color("Fondo"),
                            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                        )
                        .overlay {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(elegida ? Color.clear : Color("Borde"))
                        }
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(elegida ? .isSelected : [])
            }
        }
    }
}
