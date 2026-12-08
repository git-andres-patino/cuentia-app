import CuentiaCore
import SwiftData
import SwiftUI

/// Agregar un bien (la moto, un lote) o editar uno que ya está: nombre, tipo y cuánto vale hoy.
struct BienView: View {
    /// El bien que se edita; `nil` es que se está agregando uno.
    let bien: Bien?

    @Environment(\.modelContext) private var contexto
    @Environment(\.dismiss) private var cerrar

    @State private var nombre: String
    @State private var tipo: TipoBien
    @State private var valorTexto: String
    @State private var noSePudoGuardar = false
    @FocusState private var enfocandoNombre: Bool

    init(bien: Bien?) {
        self.bien = bien
        _nombre = State(initialValue: bien?.nombre ?? "")
        _tipo = State(initialValue: bien?.tipo ?? .otro)
        _valorTexto = State(initialValue: bien.map { String($0.valor) } ?? "")
    }

    private var valor: Int? { Entrada.pesos(valorTexto) }
    private var sePuedeGuardar: Bool {
        !nombre.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && valor != nil
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Nombre") {
                    TextField("Ej: Moto", text: $nombre)
                        .textInputAutocapitalization(.sentences)
                        .focused($enfocandoNombre)
                }
                .listRowBackground(Color("Tarjeta"))

                Section("Tipo") {
                    Picker("Tipo", selection: $tipo) {
                        ForEach(TipoBien.allCases, id: \.self) { tipo in
                            Text(TextosAhorros.tipo(tipo)).tag(tipo)
                        }
                    }
                    .pickerStyle(.segmented)
                }
                .listRowBackground(Color("Tarjeta"))

                Section {
                    HStack(spacing: 6) {
                        Text("$")
                            .font(.system(.title3, design: .rounded, weight: .bold))
                            .foregroundStyle(Color("TextoSuave"))
                        TextField("0", text: $valorTexto)
                            .font(.system(.title3, design: .rounded, weight: .bold))
                            .foregroundStyle(Color("Texto"))
                            .keyboardType(.numberPad)
                            .accessibilityLabel("Valor en pesos")
                    }
                } header: {
                    Text("Cuánto vale hoy")
                } footer: {
                    Text(valor.map { "Se guarda como \(Montos.formato($0))" } ?? "Escribe el valor en pesos.")
                }
                .listRowBackground(Color("Tarjeta"))
            }
            .scrollContentBackground(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .background(Color("Fondo").ignoresSafeArea())
            .navigationTitle(bien == nil ? "Agregar bien" : "Editar bien")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { cerrar() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") { guardar() }
                        .fontWeight(.bold)
                        .disabled(!sePuedeGuardar)
                }
            }
            .alert("No se pudo guardar", isPresented: $noSePudoGuardar) {
                Button("Entendido", role: .cancel) {}
            } message: {
                Text("Revisa los datos e inténtalo de nuevo.")
            }
            .onAppear { enfocandoNombre = bien == nil }
        }
    }

    private func guardar() {
        guard let valor else { return }
        let guardado: Bool
        if let bien {
            guardado = GestorBienes.actualizar(bien, nombre: nombre, tipo: tipo, valor: valor, en: contexto)
        } else {
            guardado = GestorBienes.agregar(nombre: nombre, tipo: tipo, valor: valor, en: contexto) != nil
        }
        if guardado { cerrar() } else { noSePudoGuardar = true }
    }
}
