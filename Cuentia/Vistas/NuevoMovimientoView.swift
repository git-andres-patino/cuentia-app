import CuentiaCore
import SwiftData
import SwiftUI

/// Agregar un movimiento a mano: monto, tienda, medio, fecha y categoría.
/// La categoría se sugiere con el categorizador a partir de la tienda que se escribe (con los alias que la persona
/// ya enseñó); si la persona escoge una, esa manda.
struct NuevoMovimientoView: View {
    @Environment(\.modelContext) private var contexto
    @Environment(\.dismiss) private var cerrar
    @Query(sort: \CategoriaGuardada.orden) private var categorias: [CategoriaGuardada]
    @Query private var alias: [AliasComercio]
    @Query(sort: \GastoFijo.orden) private var fijos: [GastoFijo]

    @State private var montoTexto = ""
    @State private var tienda = ""
    @State private var medio = Medio.credito
    @State private var fecha = Date.now
    /// La categoría que la persona escogió; `nil` es que va la que sugiere la tienda.
    @State private var categoriaEscogida: String?
    @State private var noSePudoGuardar = false
    @FocusState private var enfocandoMonto: Bool

    private var monto: Int? { Entrada.pesos(montoTexto) }

    /// La categoría que sugiere el categorizador para la tienda escrita.
    private var categoriaSugerida: String {
        Clasificador.categorizador(alias: alias).categoria(para: tienda).id
    }

    /// La categoría con la que se guarda. Si la elegida ya no está en la lista, `otros`.
    private var categoriaFinal: String {
        GestorMovimientos.categoriaValida(categoriaEscogida ?? categoriaSugerida, en: categorias)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 6) {
                        Text("$")
                            .font(.system(.title, design: .rounded, weight: .bold))
                            .foregroundStyle(Color("TextoSuave"))
                        TextField("0", text: $montoTexto)
                            .font(.system(.title, design: .rounded, weight: .bold))
                            .foregroundStyle(Color("Texto"))
                            .keyboardType(.numberPad)
                            .focused($enfocandoMonto)
                            .accessibilityLabel("Monto en pesos")
                    }
                } header: {
                    Text("Monto")
                } footer: {
                    Text(monto.map { "Se guarda como \(Montos.formato($0))" } ?? "Escribe cuánto fue, en pesos.")
                }
                .listRowBackground(Color("Tarjeta"))

                Section("Tienda") {
                    TextField("Nombre de la tienda", text: $tienda)
                        .textInputAutocapitalization(.words)
                }
                .listRowBackground(Color("Tarjeta"))

                Section {
                    Picker("Medio", selection: $medio) {
                        ForEach(Medio.allCases, id: \.self) { medio in
                            Text(TextosMovimientos.nombre(medio)).tag(medio)
                        }
                    }
                    DatePicker("Fecha", selection: $fecha, displayedComponents: [.date, .hourAndMinute])
                        .environment(\.calendar, Bogota.calendario)
                        .environment(\.timeZone, Bogota.zona)
                        .environment(\.locale, Locale(identifier: "es_CO"))
                }
                .listRowBackground(Color("Tarjeta"))

                Section {
                    CuadriculaCategorias(
                        categorias: categorias,
                        seleccionada: Binding(
                            get: { categoriaFinal },
                            set: { categoriaEscogida = $0 }
                        )
                    )
                    .padding(.vertical, 4)
                } header: {
                    Text("Categoría")
                } footer: {
                    if categoriaEscogida == nil, !tienda.trimmingCharacters(in: .whitespaces).isEmpty {
                        Text("Sugerida por la tienda. Toca otra para cambiarla.")
                    }
                }
                .listRowBackground(Color("Tarjeta"))
            }
            .scrollContentBackground(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .background(Color("Fondo").ignoresSafeArea())
            .navigationTitle("Nuevo movimiento")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { cerrar() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") { guardar() }
                        .disabled(monto == nil)
                }
            }
            .alert("No se pudo guardar", isPresented: $noSePudoGuardar) {
                Button("Entendido", role: .cancel) {}
            } message: {
                Text("Revisa los datos e inténtalo de nuevo.")
            }
            .onAppear { enfocandoMonto = true }
        }
    }

    /// El único lugar donde se guarda un movimiento escrito a mano. Si el cobro paga un gasto fijo de este mes, se
    /// marca solo y el movimiento deja de contarse como gasto suelto.
    private func guardar() {
        guard let monto else { return }
        let guardado = GestorMovimientos.agregarManual(
            monto: monto, tienda: tienda, medio: medio, fecha: fecha, categoriaID: categoriaFinal,
            categorias: categorias, fijos: fijos, en: contexto
        )
        if guardado == nil {
            noSePudoGuardar = true
        } else {
            cerrar()
        }
    }
}
