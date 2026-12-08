import CuentiaCore
import SwiftData
import SwiftUI

/// Captura automática (SMS): los pasos para armar en Atajos la automatización que manda cada SMS de Bancolombia a Cuentia,
/// y un campo para probar cómo se leería un aviso. La captura la hace el atajo (`RegistrarMensajeIntent`); esta pantalla
/// solo explica cómo armarlo y, al probar, no guarda nada.
struct CapturaView: View {
    @Query(sort: \CategoriaGuardada.orden) private var categorias: [CategoriaGuardada]
    @Query private var alias: [AliasComercio]

    @State private var prueba = ""

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                Presentacion()
                Pasos(pasos: TextosCaptura.pasos)
                Text("La primera vez, Atajos te pide permiso para usar tu ubicación: dile que sí. Cuentia no te pide ese permiso.")
                    .font(.footnote)
                    .foregroundStyle(Color("TextoSuave"))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 4)
                Prueba(texto: $prueba, resultado: resultado)
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color("Fondo").ignoresSafeArea())
        .navigationTitle("Captura automática")
        .navigationBarTitleDisplayMode(.inline)
    }

    /// Lo que se leería del aviso que se está probando; `nil` mientras el campo está vacío.
    private var resultado: String? {
        guard !prueba.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return TextosCaptura.vistaPrevia(
            prueba, categorizador: Clasificador.categorizador(alias: alias), nombreDeCategoria: nombreDeCategoria
        )
    }

    /// El nombre de la categoría tal como la persona la tiene.
    private func nombreDeCategoria(_ categoria: Categoria) -> String {
        Categoria.nombreGuardado(de: categoria.id, en: categorias)
    }
}

// MARK: - Piezas

/// Para qué sirve, en dos frases.
private struct Presentacion: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Anota tus compras al llegar el SMS")
                .font(.headline)
                .foregroundStyle(Color("Texto"))
            Text("Cuando el banco te manda el mensaje de una compra, Cuentia la anota sola, con el lugar donde estabas. Se arma una sola vez en la app Atajos del iPhone.")
                .font(.subheadline)
                .foregroundStyle(Color("TextoSuave"))
            Link(destination: URL(string: "shortcuts://")!) {
                Label("Abrir Atajos", systemImage: "arrow.up.forward.app")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color("Acento"))
            }
            .padding(.top, 2)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fondoDeTarjeta()
    }
}

/// Los pasos numerados.
private struct Pasos: View {
    let pasos: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            ForEach(Array(pasos.enumerated()), id: \.offset) { posicion, paso in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text("\(posicion + 1)")
                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                        .foregroundStyle(Color("TextoEnAcento"))
                        .frame(width: 28, height: 28)
                        .background(Color("Acento"), in: Circle())
                    Text(LocalizedStringKey(paso))
                        .font(.subheadline)
                        .foregroundStyle(Color("Texto"))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fondoDeTarjeta()
    }
}

/// El campo para pegar un aviso y ver cómo se leería. No guarda nada.
private struct Prueba: View {
    @Binding var texto: String
    let resultado: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Probar un aviso")
                .font(.headline)
                .foregroundStyle(Color("Texto"))
            Text("Pega aquí el texto de un aviso del banco y mira cómo lo leería Cuentia. No se guarda nada.")
                .font(.subheadline)
                .foregroundStyle(Color("TextoSuave"))

            TextField("Pega el aviso aquí", text: $texto, axis: .vertical)
                .lineLimit(3...6)
                .font(.subheadline)
                .foregroundStyle(Color("Texto"))
                .padding(12)
                .background(Color("Fondo"), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color("Borde"))
                }

            if let resultado {
                let entendido = resultado != TextosCaptura.noLoEntendi
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Image(systemName: entendido ? "checkmark.circle.fill" : "questionmark.circle.fill")
                        .foregroundStyle(entendido ? Color("Exito") : Color("AlertaTexto"))
                        .accessibilityHidden(true)
                    Text(resultado)
                        .font(.subheadline)
                        .foregroundStyle(Color("Texto"))
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                }
                .padding(.top, 2)
                .accessibilityElement(children: .combine)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fondoDeTarjeta()
    }
}
