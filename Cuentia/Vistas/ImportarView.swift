import CuentiaCore
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// Importar movimientos: la persona elige un archivo de texto con los avisos de Bancolombia (un aviso por línea, con la
/// fecha del correo al principio), ve una vista previa de lo que se guardaría y confirma. Antes de confirmar no se
/// guarda nada. Leer, decidir qué es cada aviso y no duplicar lo hace el núcleo (`Importador`); aquí solo se muestra.
struct ImportarView: View {
    @Environment(\.modelContext) private var contexto
    @Query(sort: \CategoriaGuardada.orden) private var categorias: [CategoriaGuardada]

    @State private var fase = Fase.inicio
    @State private var eligiendo = false
    @State private var mensajeDeError: String?

    private enum Fase {
        case inicio
        case vistaPrevia(archivo: String, avisos: [AvisoCorreo], plan: PlanDeImportacion)
        case listo(ResumenDeImportacion)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                switch fase {
                case .inicio:
                    Instrucciones(alElegir: { eligiendo = true })
                case let .vistaPrevia(archivo, _, plan):
                    VistaPrevia(archivo: archivo, plan: plan, nombreDeCategoria: nombreDeCategoria)
                case let .listo(resumen):
                    Resultado(resumen: resumen, alImportarOtro: { eligiendo = true })
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
        }
        .background(Color("Fondo").ignoresSafeArea())
        .navigationTitle("Importar movimientos")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            if case let .vistaPrevia(_, avisos, plan) = fase {
                BarraDeConfirmacion(
                    cuantos: plan.nuevos.count,
                    alImportar: { importar(avisos) },
                    alElegirOtro: { eligiendo = true }
                )
            }
        }
        .fileImporter(isPresented: $eligiendo, allowedContentTypes: [.plainText, .text]) { resultado in
            switch resultado {
            case let .success(url): leer(url)
            case .failure: mensajeDeError = "No se pudo abrir el archivo."
            }
        }
        .alert(
            "No se pudo importar",
            isPresented: Binding(get: { mensajeDeError != nil }, set: { if !$0 { mensajeDeError = nil } })
        ) {
            Button("Entendido", role: .cancel) {}
        } message: {
            Text(mensajeDeError ?? "")
        }
    }

    // MARK: Acciones

    /// Lee el archivo y arma la vista previa. No guarda nada.
    private func leer(_ url: URL) {
        let conAcceso = url.startAccessingSecurityScopedResource()
        defer { if conAcceso { url.stopAccessingSecurityScopedResource() } }

        guard let datos = try? Data(contentsOf: url),
              let texto = String(data: datos, encoding: .utf8) ?? String(data: datos, encoding: .isoLatin1) else {
            mensajeDeError = "No se pudo leer el archivo. Tiene que ser un archivo de texto (.txt)."
            return
        }
        let avisos = Importador.avisos(desdeArchivo: texto)
        guard !avisos.isEmpty else {
            mensajeDeError = "El archivo no tiene ningún aviso."
            return
        }
        do {
            let plan = try ImportadorApp.planear(avisos, en: contexto)
            fase = .vistaPrevia(archivo: url.lastPathComponent, avisos: avisos, plan: plan)
        } catch {
            mensajeDeError = "No se pudo revisar lo que ya tienes guardado. Inténtalo de nuevo."
        }
    }

    /// Guarda los nuevos. Si no se puede guardar, no queda ninguno y la vista previa sigue ahí.
    private func importar(_ avisos: [AvisoCorreo]) {
        do {
            fase = .listo(try ImportadorApp.importar(avisos, en: contexto))
        } catch {
            mensajeDeError = "No se guardó ningún movimiento. Inténtalo de nuevo."
        }
    }

    /// El nombre de la categoría tal como la persona la tiene; si ya no existe, "Otros".
    private func nombreDeCategoria(_ categoria: Categoria) -> String {
        categorias.first { $0.id == categoria.id }?.nombre ?? Categoria.otros.nombre
    }
}

// MARK: - Piezas

/// Lo primero que se ve: qué archivo sirve y el botón para elegirlo.
private struct Instrucciones: View {
    let alElegir: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Trae tus avisos de Bancolombia")
                    .font(.headline)
                    .foregroundStyle(Color("Texto"))
                Text("Elige un archivo de texto con un aviso por línea: la fecha del correo, un tab y el texto del aviso. Antes de guardar nada verás qué se va a importar.")
                    .font(.subheadline)
                    .foregroundStyle(Color("TextoSuave"))
                Text("Los avisos que ya importaste no se repiten, así que puedes elegir un archivo que se cruce con otro.")
                    .font(.subheadline)
                    .foregroundStyle(Color("TextoSuave"))
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fondoDeTarjeta()

            Button(action: alElegir) {
                Label("Elegir archivo", systemImage: "doc.text")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color("TextoEnAcento"))
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(Color("Acento"), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(.plain)

            Text("Si el archivo está en tu computador, cópialo a la carpeta de Cuentia en Archivos → En mi iPhone.")
                .font(.footnote)
                .foregroundStyle(Color("TextoSuave"))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 4)
        }
        .padding(.top, 8)
    }
}

/// Cuántos hay de cada cosa y la lista de lo nuevo, antes de guardar.
private struct VistaPrevia: View {
    let archivo: String
    let plan: PlanDeImportacion
    let nombreDeCategoria: (Categoria) -> String

    var body: some View {
        VStack(spacing: 14) {
            Text(archivo)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Color("TextoSuave"))
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: .infinity, alignment: .leading)

            Cuentas(plan: plan)

            if !plan.noLeidos.isEmpty {
                NoLeidos(avisos: plan.noLeidos)
            }

            if plan.nuevos.isEmpty {
                Text("No hay movimientos nuevos para importar.")
                    .font(.subheadline)
                    .foregroundStyle(Color("TextoSuave"))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 4)
            } else {
                Text(TextosImportar.tituloDeLosNuevos(plan.nuevos.count))
                    .font(.headline)
                    .foregroundStyle(Color("Texto"))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 4)

                VStack(spacing: 0) {
                    ForEach(Array(plan.nuevos.enumerated()), id: \.offset) { posicion, nuevo in
                        if posicion > 0 { Divider().overlay(Color("Borde")) }
                        FilaDeNuevo(movimiento: nuevo, categoria: nombreDeCategoria(nuevo.categoria))
                    }
                }
                .fondoDeTarjeta()
            }

            if !plan.repetidos.isEmpty {
                Text(TextosImportar.tituloDeLosRepetidos(plan.repetidos.count))
                    .font(.headline)
                    .foregroundStyle(Color("Texto"))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 4)
                Text("Ya están guardados: no se vuelven a guardar.")
                    .font(.footnote)
                    .foregroundStyle(Color("TextoSuave"))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 4)

                VStack(spacing: 0) {
                    ForEach(Array(plan.repetidos.enumerated()), id: \.offset) { posicion, repetido in
                        if posicion > 0 { Divider().overlay(Color("Borde")) }
                        FilaDeNuevo(movimiento: repetido, categoria: nombreDeCategoria(repetido.categoria))
                    }
                }
                .fondoDeTarjeta()
                .opacity(0.7)
            }
        }
        .padding(.top, 8)
    }
}

/// Los cuatro números: nuevos, repetidos, ignorados y no leídos.
private struct Cuentas: View {
    let plan: PlanDeImportacion

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Numero(valor: plan.nuevos.count, titulo: "Nuevos", destacado: true)
                Numero(valor: plan.repetidos.count, titulo: "Repetidos")
            }
            Divider().overlay(Color("Borde"))
            HStack(spacing: 0) {
                Numero(valor: plan.ignorados.count, titulo: "Ignorados")
                Numero(valor: plan.noLeidos.count, titulo: "No leídos", alerta: !plan.noLeidos.isEmpty)
            }
        }
        .fondoDeTarjeta()
        .accessibilityElement(children: .combine)
    }

    private struct Numero: View {
        let valor: Int
        let titulo: String
        var destacado = false
        var alerta = false

        var body: some View {
            VStack(spacing: 2) {
                Text("\(valor)")
                    .font(.system(.title2, design: .rounded, weight: .bold))
                    .foregroundStyle(alerta ? Color("AlertaTexto") : destacado ? Color("Exito") : Color("Texto"))
                Text(titulo)
                    .font(.footnote)
                    .foregroundStyle(Color("TextoSuave"))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
        }
    }
}

/// Los avisos que no se entendieron, con su texto, para que la persona los vea. No se guardan.
private struct NoLeidos: View {
    let avisos: [AvisoCorreo]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("No se pudieron leer (\(avisos.count))")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color("AlertaTexto"))
            Text("Estos avisos no se guardan. Revísalos y, si es un movimiento tuyo, agrégalo a mano.")
                .font(.footnote)
                .foregroundStyle(Color("TextoSuave"))
            ForEach(Array(avisos.enumerated()), id: \.offset) { _, aviso in
                Text(aviso.texto)
                    .font(.caption)
                    .foregroundStyle(Color("Texto"))
                    .textSelection(.enabled)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color("Fondo"), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fondoDeTarjeta()
    }
}

/// Un movimiento nuevo: el comercio, la fecha y la categoría, y el monto.
private struct FilaDeNuevo: View {
    let movimiento: MovimientoImportable
    let categoria: String

    @Environment(\.dynamicTypeSize) private var tamañoDeTexto

    var body: some View {
        let detalle = TextosImportar.detalle(movimiento, categoria: categoria)
        let importe = TextosImportar.importe(movimiento)
        let layout = tamañoDeTexto.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(spacing: 12))

        layout {
            VStack(alignment: .leading, spacing: 2) {
                Text(movimiento.comercio)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color("Texto"))
                    .lineLimit(2)
                Text(detalle)
                    .font(.caption)
                    .foregroundStyle(Color("TextoSuave"))
                    .lineLimit(2)
            }
            if !tamañoDeTexto.isAccessibilitySize { Spacer(minLength: 8) }
            Text(importe)
                .font(.system(.subheadline, design: .rounded, weight: .semibold))
                .foregroundStyle(movimiento.clase == .ingreso ? Color("Exito") : Color("Texto"))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(movimiento.comercio), \(detalle), \(importe)")
    }
}

/// El botón de importar, siempre a la vista debajo de la lista, y el de elegir otro archivo.
private struct BarraDeConfirmacion: View {
    let cuantos: Int
    let alImportar: () -> Void
    let alElegirOtro: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            Button(action: alImportar) {
                Text(cuantos == 0 ? "No hay nada para importar" : TextosImportar.botonImportar(cuantos))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(cuantos == 0 ? Color("TextoSuave") : Color("TextoEnAcento"))
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(
                        cuantos == 0 ? Color("Borde") : Color("Acento"),
                        in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                    )
            }
            .buttonStyle(.plain)
            .disabled(cuantos == 0)

            Button("Elegir otro archivo", action: alElegirOtro)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color("TextoSuave"))
        }
        .padding(.horizontal, 20)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .background(Color("Fondo"))
    }
}

/// Lo que pasó después de importar.
private struct Resultado: View {
    let resumen: ResumenDeImportacion
    let alImportarOtro: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            VStack(spacing: 8) {
                Image(systemName: resumen.guardados > 0 ? "checkmark.circle.fill" : "minus.circle.fill")
                    .font(.system(size: 44))
                    .foregroundStyle(resumen.guardados > 0 ? Color("Exito") : Color("TextoSuave"))
                    .accessibilityHidden(true)
                Text(TextosImportar.tituloDelResumen(resumen))
                    .font(.system(.title3, design: .rounded, weight: .bold))
                    .foregroundStyle(Color("Texto"))
                    .multilineTextAlignment(.center)
                Text(TextosImportar.subtituloDelResumen(resumen))
                    .font(.subheadline)
                    .foregroundStyle(Color("TextoSuave"))
                    .multilineTextAlignment(.center)
            }
            .padding(20)
            .frame(maxWidth: .infinity)
            .fondoDeTarjeta()

            VStack(spacing: 0) {
                Linea(titulo: "Guardados", valor: resumen.guardados)
                Divider().overlay(Color("Borde"))
                Linea(titulo: "Ya estaban", valor: resumen.repetidos)
                Divider().overlay(Color("Borde"))
                Linea(titulo: "Ignorados", valor: resumen.ignorados)
                Divider().overlay(Color("Borde"))
                Linea(titulo: "No leídos", valor: resumen.noLeidos.count, alerta: !resumen.noLeidos.isEmpty)
            }
            .fondoDeTarjeta()

            if !resumen.fijosMarcados.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Gastos fijos marcados como pagados")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color("Texto"))
                    Text(TextosImportar.lista(resumen.fijosMarcados))
                        .font(.subheadline)
                        .foregroundStyle(Color("TextoSuave"))
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fondoDeTarjeta()
            }

            if !resumen.noLeidos.isEmpty {
                NoLeidos(avisos: resumen.noLeidos)
            }

            Button(action: alImportarOtro) {
                Label("Importar otro archivo", systemImage: "doc.text")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color("TextoEnAcento"))
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(Color("Acento"), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(.plain)
        }
        .padding(.top, 8)
    }

    private struct Linea: View {
        let titulo: String
        let valor: Int
        var alerta = false

        var body: some View {
            HStack {
                Text(titulo)
                    .font(.subheadline)
                    .foregroundStyle(Color("Texto"))
                Spacer()
                Text("\(valor)")
                    .font(.system(.subheadline, design: .rounded, weight: .semibold))
                    .foregroundStyle(alerta ? Color("AlertaTexto") : Color("Texto"))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .accessibilityElement(children: .combine)
        }
    }
}
