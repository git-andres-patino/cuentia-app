import CuentiaCore
import SwiftData
import SwiftUI

/// Ahorros y patrimonio: lo que se tiene, lo que se debe y la diferencia; las cuentas de ahorro (se toca una para cambiar
/// su saldo), los bienes (la moto, un lote) y, al final, la plata que le prestaste a alguien.
struct AhorrosView: View {
    @Environment(\.modelContext) private var contexto
    @Query(sort: \CuentaAhorro.orden) private var cuentas: [CuentaAhorro]
    @Query private var creditos: [Credito]
    @Query private var prestamos: [PrestamoHecho]
    @Query(sort: \Bien.nombre) private var bienes: [Bien]

    /// La cuenta cuyo saldo se está cambiando, y lo que se lleva escrito.
    @State private var cuentaEnEdicion: CuentaAhorro?
    @State private var texto = ""
    @State private var bienEnEdicion: Bien?
    @State private var agregandoBien = false
    @State private var noSePudoGuardar = false

    var body: some View {
        let patrimonio = PatrimonioApp.calcular(
            cuentas: cuentas, creditos: creditos, prestamos: prestamos, bienes: bienes
        )
        let dolares = DolaresEnCuentas.calcular(cuentas)
        let enPesos = cuentas.filter { $0.moneda != "USD" }
        let enDolares = cuentas.filter { $0.moneda == "USD" }
        let resumenPrestamos = ResumenPrestamos.calcular(prestamos)

        List {
            Section {
                TarjetaDePatrimonio(activos: patrimonio.activos, deudas: patrimonio.deudas, neto: patrimonio.neto)
            }
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)

            if !enPesos.isEmpty {
                Section {
                    ForEach(enPesos) { cuenta in
                        Button { editar(cuenta) } label: {
                            FilaDeDato(
                                titulo: cuenta.nombre,
                                nota: cuenta.manual ? "Lo actualizas a mano" : nil,
                                valor: Montos.formato(cuenta.saldo)
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Toca para cambiar el saldo")
                    }
                } header: {
                    EncabezadoDeSeccion(titulo: "En pesos")
                }
                .listRowBackground(Color("Tarjeta"))
            }

            if !enDolares.isEmpty {
                Section {
                    ForEach(enDolares) { cuenta in
                        Button { editar(cuenta) } label: {
                            FilaDeDato(
                                titulo: cuenta.nombre,
                                nota: TextosAhorros.equivalencia(centavos: cuenta.saldo),
                                valor: TextosAhorros.dolares(cuenta.saldo)
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Toca para cambiar el saldo")
                    }
                } header: {
                    EncabezadoDeSeccion(
                        titulo: "En dólares",
                        detalle: "\(TextosAhorros.dolares(dolares.centavos)) ≈ \(Montos.formato(dolares.enPesos))"
                    )
                }
                .listRowBackground(Color("Tarjeta"))
            }

            Section {
                ForEach(bienes) { bien in
                    Button { bienEnEdicion = bien } label: {
                        FilaDeDato(
                            titulo: bien.nombre,
                            nota: TextosAhorros.tipo(bien.tipo),
                            valor: Montos.formato(bien.valor)
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Toca para editarlo")
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        Button("Eliminar", role: .destructive) { eliminar(bien) }
                            .tint(Color("Alerta"))
                    }
                }

                Button { agregandoBien = true } label: {
                    Label("Agregar bien", systemImage: "plus.circle.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color("Acento"))
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            } header: {
                EncabezadoDeSeccion(titulo: "Bienes")
            } footer: {
                if !bienes.isEmpty { Text("Desliza un bien para eliminarlo.") }
            }
            .listRowBackground(Color("Tarjeta"))

            Section {
                NavigationLink {
                    PrestamosView()
                } label: {
                    FilaDeDato(
                        titulo: "Plata prestada",
                        nota: TextosPrestamos.resumenEnAhorros(prestamos),
                        valor: Montos.formato(resumenPrestamos.teDeben)
                    )
                }
                .accessibilityHint("Toca para ver los préstamos y abonar")
            } footer: {
                Text(
                    "Los dólares se cuentan a \(Montos.formato(PatrimonioApp.tasaUSD)) por dólar. "
                        + "La pensión obligatoria no se suma porque no puedes usarla hoy."
                )
            }
            .listRowBackground(Color("Tarjeta"))
        }
        .scrollContentBackground(.hidden)
        .background(Color("Fondo").ignoresSafeArea())
        .navigationTitle("Ahorros y patrimonio")
        .sheet(isPresented: $agregandoBien) {
            BienView(bien: nil)
        }
        .sheet(item: $bienEnEdicion) { bien in
            BienView(bien: bien)
        }
        .alert(
            "Saldo de \(cuentaEnEdicion?.nombre ?? "")",
            isPresented: Binding(get: { cuentaEnEdicion != nil }, set: { if !$0 { cuentaEnEdicion = nil } }),
            presenting: cuentaEnEdicion
        ) { cuenta in
            let esDolar = cuenta.moneda == "USD"
            TextField(esDolar ? "US$ 0,00" : "$ 0", text: $texto)
                .keyboardType(esDolar ? .decimalPad : .numberPad)
            Button("Cancelar", role: .cancel) {}
            // Con un texto que no es un saldo no se puede guardar: el botón se apaga en vez de abrir otro aviso.
            Button("Guardar") { guardarSaldo(de: cuenta) }
                .disabled(saldoEscrito(para: cuenta) == nil)
        } message: { cuenta in
            Text(cuenta.moneda == "USD" ? "En dólares, con centavos. Por ejemplo: 800,50." : "En pesos.")
        }
        .alert("No se pudo guardar", isPresented: $noSePudoGuardar) {
            Button("Entendido", role: .cancel) {}
        } message: {
            Text("Revisa los datos e inténtalo de nuevo.")
        }
    }

    // MARK: Acciones

    private func editar(_ cuenta: CuentaAhorro) {
        texto = cuenta.moneda == "USD" ? TextosAhorros.dolaresParaEditar(cuenta.saldo) : String(cuenta.saldo)
        cuentaEnEdicion = cuenta
    }

    /// El saldo que la persona escribió: pesos, o centavos de dólar si la cuenta es en dólares; `nil` si no es un monto.
    private func saldoEscrito(para cuenta: CuentaAhorro) -> Int? {
        cuenta.moneda == "USD" ? Entrada.centavosUSD(texto) : Entrada.saldo(texto)
    }

    /// Guarda el saldo escrito. Con un texto que no es un saldo el botón está apagado y la cuenta no se toca.
    private func guardarSaldo(de cuenta: CuentaAhorro) {
        guard let saldo = saldoEscrito(para: cuenta) else { return }
        if !GestorAhorros.fijarSaldo(cuenta, a: saldo, en: contexto) { noSePudoGuardar = true }
    }

    private func eliminar(_ bien: Bien) {
        if !GestorBienes.eliminar(bien, en: contexto) { noSePudoGuardar = true }
    }
}

// MARK: - Piezas

/// Lo que se tiene, lo que se debe y el patrimonio. Va sobre `AcentoFuerte`, así que su texto usa los colores
/// `...SobreAcento`, que no cambian con el modo.
private struct TarjetaDePatrimonio: View {
    let activos: Int
    let deudas: Int
    let neto: Int

    @Environment(\.dynamicTypeSize) private var tamañoDeTexto

    var body: some View {
        let layout = tamañoDeTexto.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 12))

        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Lo que tienes")
                    .font(.footnote)
                    .foregroundStyle(Color("TextoSobreAcentoSuave"))
                Text(Montos.formato(activos))
                    .font(.system(.largeTitle, design: .rounded, weight: .bold))
                    .foregroundStyle(Color("TextoSobreAcento"))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
            }

            Rectangle()
                .fill(Color("PistaSobreAcento"))
                .frame(height: 1)

            layout {
                Dato(titulo: "Debes", monto: deudas)
                Dato(titulo: "Patrimonio", monto: neto)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color("AcentoFuerte"), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private struct Dato: View {
        let titulo: String
        let monto: Int

        var body: some View {
            VStack(alignment: .leading, spacing: 2) {
                Text(titulo)
                    .font(.caption)
                    .foregroundStyle(Color("TextoSobreAcentoSuave"))
                Text(Montos.formato(monto))
                    .font(.system(.title3, design: .rounded, weight: .semibold))
                    .foregroundStyle(Color("TextoSobreAcento"))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// El título de una sección, con un dato a la derecha si lo hay ("US$ 1.100,00 ≈ $ 3.795.000").
private struct EncabezadoDeSeccion: View {
    let titulo: String
    var detalle: String?

    @Environment(\.dynamicTypeSize) private var tamañoDeTexto

    var body: some View {
        let layout = tamañoDeTexto.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))
        layout {
            Text(titulo)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(Color("Texto"))
            if let detalle {
                if !tamañoDeTexto.isAccessibilitySize { Spacer(minLength: 8) }
                Text(detalle)
                    .font(.footnote)
                    .foregroundStyle(Color("TextoSuave"))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
        .textCase(nil)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// Una fila con el nombre y una nota debajo, y el valor a la derecha (debajo, con letra muy grande).
private struct FilaDeDato: View {
    let titulo: String
    var nota: String?
    let valor: String

    @Environment(\.dynamicTypeSize) private var tamañoDeTexto

    var body: some View {
        let monto = Text(valor)
            .font(.system(.subheadline, design: .rounded, weight: .semibold))
            .foregroundStyle(Color("Texto"))
            .lineLimit(1)
            .minimumScaleFactor(0.7)

        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(titulo)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color("Texto"))
                if let nota {
                    Text(nota)
                        .font(.caption)
                        .foregroundStyle(Color("TextoSuave"))
                }
                // Con letra muy grande el valor no cabe al lado del nombre: va debajo.
                if tamañoDeTexto.isAccessibilitySize { monto }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if !tamañoDeTexto.isAccessibilitySize { monto }
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
