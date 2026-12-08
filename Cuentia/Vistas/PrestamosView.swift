import CuentiaCore
import SwiftData
import SwiftUI

/// Préstamos que hizo la persona: lo que todavía le deben y lo que ya le pagaron, y una tarjeta por préstamo con sus
/// abonos. Desde aquí se anota un abono a mano y se agrega otro préstamo.
struct PrestamosView: View {
    @Environment(\.modelContext) private var contexto
    @Query private var prestamos: [PrestamoHecho]

    @State private var creando = false
    @State private var noSePudoGuardar = false

    var body: some View {
        let resumen = ResumenPrestamos.calcular(prestamos)

        ScrollViewReader { lector in
            ScrollView {
                VStack(spacing: 14) {
                    TarjetaDeResumen(resumen: resumen)

                    if prestamos.isEmpty && !creando {
                        ContentUnavailableView {
                            Label("Aún no has prestado plata", systemImage: "person.2")
                        }
                        .foregroundStyle(Color("TextoSuave"))
                        .padding(.top, 20)
                    }

                    ForEach(ResumenPrestamos.ordenar(prestamos)) { prestamo in
                        TarjetaDePrestamo(prestamo: prestamo, alFallar: { noSePudoGuardar = true })
                    }

                    if creando {
                        FormularioDePrestamo(
                            alCancelar: { creando = false },
                            alGuardar: { quien, concepto, cuanto in
                                if GestorPrestamos.nuevo(
                                    aQuien: quien, concepto: concepto, prestado: cuanto, en: contexto
                                ) != nil {
                                    creando = false
                                } else {
                                    noSePudoGuardar = true
                                }
                            }
                        )
                        .id(Self.formulario)
                    } else {
                        Button { creando = true } label: {
                            Label(
                                prestamos.isEmpty ? "Agregar préstamo" : "Agregar otro préstamo",
                                systemImage: "plus"
                            )
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color("TextoEnAcento"))
                            .frame(maxWidth: .infinity, minHeight: 50)
                            .background(Color("Acento"), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: creando) { _, ahora in
                // Que el formulario se vea completo cuando aparece, debajo de las demás tarjetas.
                guard ahora else { return }
                withAnimation { lector.scrollTo(Self.formulario, anchor: .top) }
            }
        }
        .background(Color("Fondo").ignoresSafeArea())
        .navigationTitle("Préstamos")
        .alert("No se pudo guardar", isPresented: $noSePudoGuardar) {
            Button("Entendido", role: .cancel) {}
        } message: {
            Text("Revisa los datos e inténtalo de nuevo.")
        }
    }

    private static let formulario = "formulario-de-prestamo"
}

// MARK: - Piezas

/// Lo que te deben y lo que ya te pagaron. Va sobre `AcentoFuerte`, así que su texto usa los colores `...SobreAcento`.
private struct TarjetaDeResumen: View {
    let resumen: ResumenPrestamos

    @Environment(\.dynamicTypeSize) private var tamañoDeTexto

    var body: some View {
        let layout = tamañoDeTexto.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 14))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
        layout {
            Dato(titulo: "Te deben", monto: resumen.teDeben)
            Dato(titulo: "Ya te pagaron", monto: resumen.yaPagaron)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color("AcentoFuerte"), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private struct Dato: View {
        let titulo: String
        let monto: Int

        var body: some View {
            VStack(alignment: .leading, spacing: 4) {
                Text(titulo)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Color("TextoSobreAcentoSuave"))
                Text(Montos.formato(monto))
                    .font(.system(.title2, design: .rounded, weight: .bold))
                    .foregroundStyle(Color("TextoSobreAcento"))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// Un préstamo: a quién, para qué, lo que todavía te debe, el avance, los abonos y el campo para anotar otro.
/// Un abono mal escrito se quita con su botón de basura y el préstamo entero con "Eliminar préstamo"; los dos piden
/// confirmación.
private struct TarjetaDePrestamo: View {
    let prestamo: PrestamoHecho
    /// Se llama si no se pudo guardar el abono.
    let alFallar: () -> Void

    @Environment(\.modelContext) private var contexto
    @Environment(\.dynamicTypeSize) private var tamañoDeTexto
    @State private var abonoTexto = ""
    @State private var abonoPorQuitar: Abono?
    @State private var confirmandoEliminar = false
    @FocusState private var enfocando: Bool

    private var saldo: Int { prestamo.saldo }
    private var valorDelAbono: Int? { Entrada.pesos(abonoTexto) }
    /// Un abono de más de lo que se debe no tiene sentido: el botón se apaga.
    private var sePasa: Bool { (valorDelAbono ?? 0) > saldo }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            encabezado

            // Pagar de más es bueno: la barra no pasa a color de alerta.
            BarraProgreso(
                valor: prestamo.pagado, tope: prestamo.prestado,
                color: Color("Exito"), colorDeAlerta: Color("Exito"), alto: 8
            )
            .accessibilityHidden(true)

            Text(TextosPrestamos.progreso(prestamo))
                .font(.caption)
                .foregroundStyle(Color("TextoSuave"))

            if !prestamo.abonosPorFecha.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(prestamo.abonosPorFecha.enumerated()), id: \.offset) { posicion, abono in
                        if posicion > 0 { Divider().overlay(Color("Borde")) }
                        FilaDeAbono(abono: abono, alQuitar: { abonoPorQuitar = abono })
                    }
                }
                .overlay(alignment: .top) { Divider().overlay(Color("Borde")) }
                .confirmationDialog(
                    "¿Quitar este abono?",
                    isPresented: Binding(get: { abonoPorQuitar != nil }, set: { if !$0 { abonoPorQuitar = nil } }),
                    titleVisibility: .visible,
                    presenting: abonoPorQuitar
                ) { abono in
                    Button("Quitar abono", role: .destructive) { quitar(abono) }
                    Button("Cancelar", role: .cancel) {}
                } message: { abono in
                    Text(
                        "\(TextosFijos.diaYMes(abono.fecha)) · \(Montos.formato(abono.valor)). "
                            + "Lo que te debe \(prestamo.aQuien) vuelve a subir."
                    )
                }
            }

            if saldo > 0 { campoDeAbono }

            botonEliminar
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fondoDeTarjeta()
    }

    private var encabezado: some View {
        let layout = tamañoDeTexto.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 8))
        return layout {
            VStack(alignment: .leading, spacing: 2) {
                Text(prestamo.aQuien)
                    .font(.headline)
                    .foregroundStyle(Color("Texto"))
                Text(TextosPrestamos.concepto(prestamo))
                    .font(.caption)
                    .foregroundStyle(Color("TextoSuave"))
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if saldo == 0 {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Color("Exito"))
                        .accessibilityHidden(true)
                    Text("Pagado completo")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color("Texto"))
                }
            } else {
                VStack(alignment: tamañoDeTexto.isAccessibilitySize ? .leading : .trailing, spacing: 0) {
                    Text("Te debe")
                        .font(.caption2)
                        .foregroundStyle(Color("TextoSuave"))
                    Text(Montos.formato(saldo))
                        .font(.system(.title3, design: .rounded, weight: .bold))
                        .foregroundStyle(Color("Texto"))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// El campo para escribir cuánto abonó y el botón. Con letra muy grande el botón va debajo del campo.
    private var campoDeAbono: some View {
        let layout = tamañoDeTexto.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 8))
        return VStack(alignment: .leading, spacing: 6) {
            layout {
                TextField("Valor del abono", text: $abonoTexto)
                    .font(.system(.subheadline, design: .rounded, weight: .semibold))
                    .foregroundStyle(Color("Texto"))
                    .keyboardType(.numberPad)
                    .focused($enfocando)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 44)
                    .background(Color("Fondo"), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color("Borde"))
                    }
                    .accessibilityLabel("Valor del abono de \(prestamo.aQuien)")

                Button(action: abonar) {
                    Text("Agregar abono")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color("TextoEnAcento"))
                        .padding(.horizontal, 14)
                        .frame(maxWidth: tamañoDeTexto.isAccessibilitySize ? .infinity : nil, minHeight: 44)
                        .background(Color("Acento"), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .opacity(valorDelAbono == nil || sePasa ? 0.4 : 1)
                }
                .buttonStyle(.plain)
                .disabled(valorDelAbono == nil || sePasa)
            }

            if sePasa {
                Text("Es más de lo que te debe: \(Montos.formato(saldo)).")
                    .font(.caption)
                    .foregroundStyle(Color("TextoSuave"))
            } else {
                Text("Lo escribes a mano cada vez que te abonen.")
                    .font(.caption)
                    .foregroundStyle(Color("TextoSuave"))
            }
        }
    }

    /// "Eliminar préstamo", en el color de texto de alerta, con su confirmación.
    private var botonEliminar: some View {
        Button(role: .destructive) {
            confirmandoEliminar = true
        } label: {
            Text("Eliminar préstamo")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color("AlertaTexto"))
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .confirmationDialog(
            "¿Eliminar el préstamo de \(prestamo.aQuien)?",
            isPresented: $confirmandoEliminar,
            titleVisibility: .visible
        ) {
            Button("Eliminar préstamo", role: .destructive) { eliminar() }
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text(TextosPrestamos.avisoAlEliminar(prestamo))
        }
    }

    private func quitar(_ abono: Abono) {
        if !GestorPrestamos.eliminarAbono(abono, en: contexto) { alFallar() }
    }

    private func eliminar() {
        if !GestorPrestamos.eliminar(prestamo, en: contexto) { alFallar() }
    }

    private func abonar() {
        guard let valor = valorDelAbono, !sePasa else { return }
        if GestorPrestamos.abonar(prestamo, valor: valor, en: contexto) {
            abonoTexto = ""
            enfocando = false
        } else {
            alFallar()
        }
    }
}

/// Un abono: el día y cómo se pagó, lo que se pagó y el botón para quitarlo.
private struct FilaDeAbono: View {
    let abono: Abono
    let alQuitar: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                (Text(TextosFijos.diaYMes(abono.fecha)).fontWeight(.semibold)
                    + Text(" · \(abono.como)").foregroundStyle(Color("TextoSuave")))
                    .font(.footnote)
                    .foregroundStyle(Color("Texto"))
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("+\(Montos.formato(abono.valor))")
                    .font(.system(.footnote, design: .rounded, weight: .semibold))
                    .foregroundStyle(Color("Texto"))
                    .lineLimit(1)
            }
            .accessibilityElement(children: .combine)

            Button(action: alQuitar) {
                Image(systemName: "trash")
                    .font(.footnote)
                    .foregroundStyle(Color("TextoSuave"))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Quitar el abono del \(TextosFijos.diaYMes(abono.fecha))")
        }
    }
}

/// El formulario de un préstamo nuevo: a quién, para qué (opcional) y cuánto.
private struct FormularioDePrestamo: View {
    let alCancelar: () -> Void
    /// Recibe el nombre, el concepto y lo prestado.
    let alGuardar: (String, String, Int) -> Void

    @State private var quien = ""
    @State private var concepto = ""
    @State private var cuantoTexto = ""
    @FocusState private var enfocandoNombre: Bool

    private var cuanto: Int? { Entrada.pesos(cuantoTexto) }
    private var sePuedeGuardar: Bool {
        !quien.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && cuanto != nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Nuevo préstamo")
                .font(.headline)
                .foregroundStyle(Color("Texto"))

            campo("A quién le prestaste") {
                TextField("Ej: Mi hermana", text: $quien)
                    .textInputAutocapitalization(.words)
                    .focused($enfocandoNombre)
            }
            campo("Para qué fue (opcional)") {
                TextField("Ej: Arreglo del carro", text: $concepto)
                    .textInputAutocapitalization(.sentences)
            }
            campo("Cuánto le prestaste") {
                TextField("$ 0", text: $cuantoTexto)
                    .font(.system(.body, design: .rounded, weight: .semibold))
                    .keyboardType(.numberPad)
            }

            HStack(spacing: 8) {
                Button(action: alCancelar) {
                    Text("Cancelar")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color("Texto"))
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(Color("Tarjeta"), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color("Borde"))
                        }
                }
                .buttonStyle(.plain)

                Button {
                    if let cuanto { alGuardar(quien, concepto, cuanto) }
                } label: {
                    Text("Guardar préstamo")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color("TextoEnAcento"))
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(Color("Acento"), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .opacity(sePuedeGuardar ? 1 : 0.4)
                }
                .buttonStyle(.plain)
                .disabled(!sePuedeGuardar)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color("Tarjeta"), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color("Acento"), lineWidth: 2)
        }
        .onAppear { enfocandoNombre = true }
    }

    private func campo<Contenido: View>(_ titulo: String, @ViewBuilder contenido: () -> Contenido) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(titulo)
                .font(.footnote)
                .foregroundStyle(Color("TextoSuave"))
            contenido()
                .foregroundStyle(Color("Texto"))
                .padding(.horizontal, 12)
                .frame(minHeight: 44)
                .background(Color("Fondo"), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color("Borde"))
                }
        }
    }
}
