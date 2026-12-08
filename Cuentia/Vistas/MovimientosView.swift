import CuentiaCore
import SwiftData
import SwiftUI

/// Movimientos: todo lo que ha pasado, por día, con filtro Crédito / Débito y búsqueda por comercio.
/// Desde aquí se agrega un movimiento a mano ("+"), se edita uno (tocándolo), se borra uno (deslizándolo), se ve el
/// gasto por categoría y el mapa de dónde se compra.
struct MovimientosView: View {
    @Environment(\.modelContext) private var contexto
    @Query(sort: \Movimiento.fecha, order: .reverse) private var movimientos: [Movimiento]
    @Query(sort: \CategoriaGuardada.orden) private var categorias: [CategoriaGuardada]

    @State private var filtro = TextosMovimientos.Filtro.todos
    @State private var busqueda = ""
    @State private var agregando = false
    @State private var viendoCategorias = false
    @State private var viendoMapa = false
    /// El movimiento que se abrió para editar.
    @State private var editando: Movimiento?
    /// El movimiento que se está por borrar, a la espera de que la persona confirme.
    @State private var porBorrar: Movimiento?
    @State private var noSePudoGuardar = false
    /// El "ahora" con el que se arma la pantalla (`hoyVigente` lo mantiene al día).
    @State private var hoy = Date.now

    var body: some View {
        let visibles = TextosMovimientos.filtrar(movimientos, filtro: filtro, busqueda: busqueda)
        let dias = TextosMovimientos.agrupar(visibles, hoy: hoy)

        NavigationStack {
            List {
                Section {
                    Cabecera(hoy: hoy, alVerCategorias: { viendoCategorias = true })
                    Picker("Medio", selection: $filtro) {
                        ForEach(TextosMovimientos.Filtro.allCases) { opcion in
                            Text(opcion.nombre).tag(opcion)
                        }
                    }
                    .pickerStyle(.segmented)
                }
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
                .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))

                if dias.isEmpty {
                    Section {
                        SinMovimientos(hayMovimientos: !movimientos.isEmpty)
                    }
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                } else {
                    ForEach(dias) { dia in
                        DiaDeMovimientos(
                            dia: dia, categorias: categorias,
                            alAbrir: { editando = $0 },
                            alBorrar: { porBorrar = $0 }
                        )
                    }
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(Color("Fondo").ignoresSafeArea())
            .navigationTitle("Movimientos")
            .searchable(text: $busqueda, placement: .navigationBarDrawer(displayMode: .always), prompt: "Buscar comercio")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        viendoMapa = true
                    } label: {
                        Image(systemName: "map")
                    }
                    .accessibilityLabel("Mapa")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        agregando = true
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("Nuevo movimiento")
                }
            }
            .navigationDestination(item: $editando) { movimiento in
                EditarMovimientoView(movimiento: movimiento)
            }
            .navigationDestination(isPresented: $viendoCategorias) {
                GastoPorCategoriaView()
            }
            .navigationDestination(isPresented: $viendoMapa) {
                MapaGastosView()
            }
            .sheet(isPresented: $agregando) {
                NuevoMovimientoView()
            }
            .confirmationDialog(
                "¿Eliminar este movimiento?",
                isPresented: Binding(get: { porBorrar != nil }, set: { if !$0 { porBorrar = nil } }),
                titleVisibility: .visible,
                presenting: porBorrar
            ) { movimiento in
                Button("Eliminar", role: .destructive) { eliminar(movimiento) }
                Button("Cancelar", role: .cancel) {}
            } message: { movimiento in
                Text(TextosMovimientos.avisoAlEliminar(movimiento))
            }
            .alert("No se pudo guardar", isPresented: $noSePudoGuardar) {
                Button("Entendido", role: .cancel) {}
            } message: {
                Text("Revisa los datos e inténtalo de nuevo.")
            }
        }
        .hoyVigente($hoy)
    }

    private func eliminar(_ movimiento: Movimiento) {
        if !GestorMovimientos.eliminar(movimiento, en: contexto) { noSePudoGuardar = true }
    }
}

// MARK: - Piezas

private struct Cabecera: View {
    let hoy: Date
    let alVerCategorias: () -> Void

    @Environment(\.dynamicTypeSize) private var tamañoDeTexto

    var body: some View {
        // Con letra muy grande el mes y el enlace no caben uno al lado del otro: se apilan.
        let layout = tamañoDeTexto.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout())
        layout {
            Text(TextosInicio.mesYAño(hoy))
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Color("TextoSuave"))
            if !tamañoDeTexto.isAccessibilitySize { Spacer() }
            Button(action: alVerCategorias) {
                Text("Por categoría ›")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color("Acento"))
                    .frame(minHeight: 44)
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 4)
    }
}

private struct SinMovimientos: View {
    let hayMovimientos: Bool

    var body: some View {
        ContentUnavailableView {
            Label(
                hayMovimientos ? "Sin resultados" : "Aún no hay movimientos",
                systemImage: hayMovimientos ? "magnifyingglass" : "list.bullet"
            )
        } description: {
            Text(hayMovimientos ? "Prueba con otro filtro o con otra búsqueda." : "Toca + para agregar uno.")
        }
        .foregroundStyle(Color("TextoSuave"))
        .padding(.top, 40)
    }
}

private struct DiaDeMovimientos: View {
    let dia: TextosMovimientos.GrupoDia
    let categorias: [CategoriaGuardada]
    let alAbrir: (Movimiento) -> Void
    let alBorrar: (Movimiento) -> Void

    @Environment(\.dynamicTypeSize) private var tamañoDeTexto

    var body: some View {
        Section {
            ForEach(dia.movimientos) { movimiento in
                Button {
                    alAbrir(movimiento)
                } label: {
                    FilaDeMovimiento(
                        movimiento: movimiento,
                        categoria: TextosInicio.categoria(movimiento.categoriaID, en: categorias)
                    )
                }
                .buttonStyle(.plain)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color("Tarjeta"))
                .listRowSeparatorTint(Color("Borde"))
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    Button("Eliminar", systemImage: "trash", role: .destructive) { alBorrar(movimiento) }
                        .tint(Color("Alerta"))
                }
            }
        } header: {
            let layout = tamañoDeTexto.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
                : AnyLayout(HStackLayout())
            layout {
                Text(dia.etiqueta)
                if !tamañoDeTexto.isAccessibilitySize { Spacer() }
                Text(dia.cuantos)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Color("TextoSuave"))
            .textCase(nil)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
        }
    }
}
