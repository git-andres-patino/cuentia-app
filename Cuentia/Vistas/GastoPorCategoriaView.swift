import CuentiaCore
import os
import SwiftData
import SwiftUI

/// Gasto por categoría: cuánto se lleva gastado este mes en cada una, con su tope.
/// Aquí también se crean, renombran y eliminan las categorías propias y se les pone tope.
struct GastoPorCategoriaView: View {
    private static let registro = Logger(subsystem: "com.ejemplo.cuentia", category: "categorias")

    @Environment(\.modelContext) private var contexto
    @Query private var movimientos: [Movimiento]
    @Query(sort: \CategoriaGuardada.orden) private var categorias: [CategoriaGuardada]
    @Query private var preferencias: [Preferencias]

    /// El "ahora" con el que se arma la pantalla (`hoyVigente` lo mantiene al día).
    @State private var hoy = Date.now
    @State private var accion: Accion?
    @State private var texto = ""
    @State private var fallo: String?

    /// Lo que se le puede hacer a una categoría desde esta pantalla.
    private enum Accion {
        case nueva
        case renombrar(CategoriaGuardada)
        case tope(CategoriaGuardada)
        case eliminar(CategoriaGuardada)
    }

    var body: some View {
        let mes = GastoPorCategoria.calcular(
            movimientos: movimientos,
            categorias: categorias,
            topes: preferencias.first?.topes ?? Topes(),
            hoy: hoy
        )
        let mayor = mes.conGasto.map(\.gastado).max() ?? 0

        List {
            Section {
                TarjetaTotal(mes: mes, hoy: hoy)
            } footer: {
                Text(
                    "Las compras con tarjeta se cuentan aquí por mes calendario. El Crédito de Inicio sigue el ciclo de "
                        + "la tarjeta (corte el día \(corteDeLaTarjeta)), así que cerca del corte los dos números pueden "
                        + "ser distintos."
                )
                .padding(.horizontal, 16)
            }
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)

            if !mes.conGasto.isEmpty {
                Section {
                    ForEach(mes.conGasto) { fila in
                        filaDeCategoria(fila) {
                            FilaConGasto(fila: fila, mayor: mayor)
                        }
                    }
                } header: {
                    Text("Este mes")
                } footer: {
                    Text("Toca una categoría para ponerle tope. Desliza para renombrarla o eliminarla.")
                }
                .listRowBackground(Color("Tarjeta"))
            }

            if !mes.sinGasto.isEmpty {
                Section("Sin gastos este mes") {
                    ForEach(mes.sinGasto) { fila in
                        filaDeCategoria(fila) {
                            FilaSinGasto(fila: fila)
                        }
                    }
                }
                .listRowBackground(Color("Tarjeta"))
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color("Fondo").ignoresSafeArea())
        .navigationTitle("Gasto por categoría")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Nueva categoría") {
                    texto = ""
                    accion = .nueva
                }
            }
        }
        .alert(
            titulo(de: accion),
            isPresented: Binding(get: { accion != nil }, set: { if !$0 { accion = nil } }),
            presenting: accion
        ) { accion in
            contenido(de: accion)
        } message: { accion in
            Text(mensaje(de: accion))
        }
        .alert(
            "No se pudo guardar",
            isPresented: Binding(get: { fallo != nil }, set: { if !$0 { fallo = nil } }),
            presenting: fallo
        ) { _ in
            Button("Entendido", role: .cancel) {}
        } message: { mensaje in
            Text(mensaje)
        }
        .hoyVigente($hoy)
    }

    /// El día del mes en que corta la tarjeta, de los topes de la persona.
    private var corteDeLaTarjeta: Int {
        (preferencias.first?.topes ?? Topes()).diaCorteTarjeta
    }

    // MARK: Filas

    /// Una fila tocable (pone el tope) con sus acciones al deslizar.
    private func filaDeCategoria<Fila: View>(_ fila: FilaCategoria, @ViewBuilder contenido: () -> Fila) -> some View {
        let categoria = categorias.first { $0.id == fila.id }
        return Button {
            guard let categoria else { return }
            texto = categoria.tope > 0 ? String(categoria.tope) : ""
            accion = .tope(categoria)
        } label: {
            contenido()
        }
        .buttonStyle(.plain)
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            if let categoria {
                if !categoria.esPorDefecto {
                    Button("Eliminar", role: .destructive) { accion = .eliminar(categoria) }
                        .tint(Color("Alerta"))
                }
                Button("Renombrar") {
                    texto = categoria.nombre
                    accion = .renombrar(categoria)
                }
                .tint(Color("AcentoFuerte"))
            }
        }
    }

    // MARK: Alerta

    private func titulo(de accion: Accion?) -> String {
        switch accion {
        case .nueva: "Nueva categoría"
        case .renombrar: "Renombrar categoría"
        case .tope(let categoria): "Tope de \(categoria.nombre)"
        case .eliminar(let categoria): "¿Eliminar “\(categoria.nombre)”?"
        case nil: ""
        }
    }

    private func mensaje(de accion: Accion) -> String {
        switch accion {
        case .nueva:
            return "Ponle un nombre."
        case .renombrar:
            return "Sus movimientos siguen en ella."
        case .tope:
            return "Pesos al mes. Déjalo vacío para quitar el tope."
        case .eliminar(let categoria):
            let cuantos = movimientos.filter { $0.categoriaID == categoria.id }.count
            switch cuantos {
            case 0: return "No tiene movimientos."
            case 1: return "Su movimiento pasará a Otros."
            default: return "Sus \(cuantos) movimientos pasarán a Otros."
            }
        }
    }

    @ViewBuilder
    private func contenido(de accion: Accion) -> some View {
        switch accion {
        case .nueva:
            TextField("Nombre", text: $texto)
                .textInputAutocapitalization(.sentences)
            Button("Cancelar", role: .cancel) {}
            Button("Crear") { intentar { _ = try GestorCategorias.crear(nombre: texto, en: contexto) } }
        case .renombrar(let categoria):
            TextField("Nombre", text: $texto)
                .textInputAutocapitalization(.sentences)
            Button("Cancelar", role: .cancel) {}
            Button("Guardar") {
                intentar {
                    GestorCategorias.renombrar(categoria, a: texto)
                    try contexto.save()
                }
            }
        case .tope(let categoria):
            TextField("Sin tope", text: $texto)
                .keyboardType(.numberPad)
            Button("Cancelar", role: .cancel) {}
            // Solo un campo vacío quita el tope. Si lo escrito no es un monto, "Guardar" no hace nada: el tope no se toca.
            let nuevoTope = Entrada.tope(texto)
            Button("Guardar") {
                guard let nuevoTope else { return }
                intentar {
                    categoria.tope = nuevoTope
                    try GestorCategorias.reconstruirTopes(en: contexto)
                }
            }
            .disabled(nuevoTope == nil)
        case .eliminar(let categoria):
            Button("Cancelar", role: .cancel) {}
            Button("Eliminar", role: .destructive) { intentar { try GestorCategorias.eliminar(categoria, en: contexto) } }
        }
    }

    /// Hace el cambio; si falla, lo deja en el registro, deshace lo que quedó a medias y le avisa a la persona.
    private func intentar(_ cambio: () throws -> Void) {
        do {
            try cambio()
        } catch let error as ErrorDeCategoria {
            contexto.rollback()
            fallo = error.localizedDescription
        } catch {
            Self.registro.error("No se pudo cambiar la categoría: \(error)")
            contexto.rollback()
            fallo = "Inténtalo de nuevo."
        }
    }
}

// MARK: - Piezas

/// El total del mes y cuántas categorías ya pasaron su tope. Va sobre `AcentoFuerte`, como la tarjeta de Inicio.
private struct TarjetaTotal: View {
    let mes: GastoDelMes
    let hoy: Date

    var body: some View {
        HStack(alignment: .bottom, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Total de \(TextosInicio.mesYAño(hoy))")
                    .font(.caption)
                    .foregroundStyle(Color("TextoSobreAcentoSuave"))
                Text(Montos.formato(mes.total))
                    .font(.system(.title, design: .rounded, weight: .bold))
                    .foregroundStyle(Color("TextoSobreAcento"))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            Spacer(minLength: 8)
            if mes.excedidas > 0 {
                Text(
                    mes.excedidas == 1
                        ? "1 categoría por encima de su tope"
                        : "\(mes.excedidas) categorías por encima de su tope"
                )
                .font(.caption)
                .foregroundStyle(Color("AlertaSobreAcento"))
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 150, alignment: .trailing)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color("AcentoFuerte"), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// Una categoría con gasto: nombre, monto, una barra (frente a la categoría que más gastó) y su tope.
private struct FilaConGasto: View {
    let fila: FilaCategoria
    let mayor: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(fila.nombre)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color("Texto"))
                Spacer(minLength: 8)
                Text(Montos.formato(fila.gastado))
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                    .foregroundStyle(Color("Texto"))
                    .lineLimit(1)
            }
            Barra(fraccion: mayor > 0 ? Double(fila.gastado) / Double(mayor) : 0, excedida: fila.excedido)
            Text(GastoPorCategoria.nota(fila))
                .font(.caption)
                .fontWeight(fila.excedido ? .semibold : .regular)
                .foregroundStyle(fila.excedido ? Color("AlertaTexto") : Color("TextoSuave"))
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(fila.nombre), \(Montos.formato(fila.gastado)), \(GastoPorCategoria.nota(fila))")
    }
}

/// Una categoría sin gasto este mes: solo el nombre y su tope.
private struct FilaSinGasto: View {
    let fila: FilaCategoria

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(fila.nombre)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color("Texto"))
            Spacer(minLength: 8)
            Text(fila.tope > 0 ? "Tope \(Montos.formato(fila.tope))" : "Sin tope")
                .font(.caption)
                .foregroundStyle(Color("TextoSuave"))
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(fila.nombre), sin gastos este mes, \(GastoPorCategoria.nota(fila))")
    }
}

/// La barra de una categoría: qué tanto pesa frente a la que más gastó. En `Alerta` si se pasó de su tope.
private struct Barra: View {
    let fraccion: Double
    let excedida: Bool

    var body: some View {
        GeometryReader { medida in
            ZStack(alignment: .leading) {
                Capsule().fill(Color("Borde"))
                Capsule()
                    .fill(excedida ? Color("Alerta") : Color("Acento"))
                    .frame(width: medida.size.width * max(0.03, min(1, fraccion)))
            }
        }
        .frame(height: 8)
        .accessibilityHidden(true)
    }
}
