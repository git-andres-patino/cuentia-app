import CuentiaCore
import MapKit
import SwiftData
import SwiftUI

/// Editar un movimiento: su monto, su fecha y el medio con que se pagó, el nombre de la tienda, su categoría y, si la
/// persona quiere, que la app lo recuerde para las próximas veces. También se puede decir que fue un préstamo o que no
/// es un gasto suyo. Todo se guarda con `GestorMovimientos`, que además suelta o vuelve a reconocer el gasto fijo
/// que el movimiento haya pagado.
struct EditarMovimientoView: View {
    let movimiento: Movimiento

    @Environment(\.modelContext) private var contexto
    @Environment(\.dismiss) private var cerrar
    @Query(sort: \CategoriaGuardada.orden) private var categorias: [CategoriaGuardada]
    @Query(sort: \GastoFijo.orden) private var fijos: [GastoFijo]

    @State private var montoTexto: String
    @State private var tienda: String
    @State private var medio: Medio
    @State private var fecha: Date
    @State private var categoriaID: String
    @State private var usarSiempre = true
    @State private var noSePudoGuardar = false

    init(movimiento: Movimiento) {
        self.movimiento = movimiento
        _montoTexto = State(initialValue: String(movimiento.monto))
        _tienda = State(initialValue: GestorMovimientos.nombreActual(movimiento))
        _medio = State(initialValue: movimiento.medio)
        _fecha = State(initialValue: movimiento.fecha)
        _categoriaID = State(initialValue: movimiento.categoriaID)
    }

    private var monto: Int? { Entrada.pesos(montoTexto) }

    private var esGastoQueNoCuenta: Bool { movimiento.clase == .prestamo || movimiento.clase == .noEsMio }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                TarjetaDeCobro(
                    montoTexto: $montoTexto, monto: monto, medio: $medio, fecha: $fecha,
                    fuente: TextosMovimientos.fuente(movimiento.fuenteRaw)
                )
                TarjetaDeTienda(movimiento: movimiento, tienda: $tienda)
                TarjetaDeCategoria(categorias: categorias, categoriaID: $categoriaID, usarSiempre: $usarSiempre)
                Botones(
                    yaNoCuenta: esGastoQueNoCuenta,
                    habilitados: monto != nil,
                    elegir: { guardar(clase: $0) }
                )
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color("Fondo").ignoresSafeArea())
        .navigationTitle("Movimiento")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Guardar") { guardar() }
                    .fontWeight(.bold)
                    .disabled(monto == nil)
            }
        }
        .alert("No se pudo guardar", isPresented: $noSePudoGuardar) {
            Button("Entendido", role: .cancel) {}
        } message: {
            Text("Revisa los datos e inténtalo de nuevo.")
        }
    }

    /// El único lugar donde se guardan los cambios de un movimiento.
    /// - Parameter clase: si viene, el movimiento pasa a esa clase (préstamo, no es mío, gasto). En ese caso no se
    ///   le enseña nada a la app sobre el comercio.
    private func guardar(clase: Clase? = nil) {
        guard let monto else { return }
        let edicion = EdicionDeMovimiento(
            tienda: tienda, categoriaID: categoriaID, monto: monto, fecha: fecha, medio: medio, recordar: usarSiempre
        )
        if GestorMovimientos.guardar(movimiento, edicion: edicion, clase: clase, fijos: fijos, en: contexto) {
            cerrar()
        } else {
            noSePudoGuardar = true
        }
    }
}

// MARK: - Piezas

/// El cobro: el monto en pesos, el medio, la fecha y la hora (en Bogotá) y de dónde salió. Todo se puede corregir
/// menos el origen.
private struct TarjetaDeCobro: View {
    @Binding var montoTexto: String
    let monto: Int?
    @Binding var medio: Medio
    @Binding var fecha: Date
    let fuente: String

    @Environment(\.dynamicTypeSize) private var tamañoDeTexto

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            filaDeMonto
            Text(monto.map { "Se guarda como \(Montos.formato($0))" } ?? "Escribe cuánto fue, en pesos.")
                .font(.caption)
                .foregroundStyle(Color("TextoSuave"))
                .padding(.bottom, 10)

            Divider().overlay(Color("Borde"))

            LabeledContent("Medio") {
                Picker("Medio", selection: $medio) {
                    ForEach(Medio.allCases, id: \.self) { medio in
                        Text(TextosMovimientos.nombre(medio)).tag(medio)
                    }
                }
                .labelsHidden()
                .tint(Color("Acento"))
            }
            .frame(minHeight: 44)

            Divider().overlay(Color("Borde"))

            DatePicker("Fecha", selection: $fecha, displayedComponents: [.date, .hourAndMinute])
                .environment(\.calendar, Bogota.calendario)
                .environment(\.timeZone, Bogota.zona)
                .environment(\.locale, Locale(identifier: "es_CO"))
                .tint(Color("Acento"))
                .frame(minHeight: 44)

            Divider().overlay(Color("Borde"))

            LabeledContent("Origen", value: fuente)
                .foregroundStyle(Color("TextoSuave"))
                .frame(minHeight: 44)
        }
        .font(.subheadline)
        .foregroundStyle(Color("Texto"))
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fondoDeTarjeta()
    }

    /// "Monto  638070": con letra muy grande el campo va debajo del nombre.
    private var filaDeMonto: some View {
        let layout = tamañoDeTexto.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            Text("Monto")
            if !tamañoDeTexto.isAccessibilitySize { Spacer(minLength: 8) }
            TextField("$ 0", text: $montoTexto)
                .font(.system(.title3, design: .rounded, weight: .bold))
                .keyboardType(.numberPad)
                .multilineTextAlignment(tamañoDeTexto.isAccessibilitySize ? .leading : .trailing)
                .accessibilityLabel("Monto en pesos")
        }
        .frame(minHeight: 52)
    }
}

private struct TarjetaDeTienda: View {
    let movimiento: Movimiento
    @Binding var tienda: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Tienda")
                .font(.footnote)
                .foregroundStyle(Color("TextoSuave"))
            TextField("Nombre de la tienda", text: $tienda)
                .font(.body.weight(.semibold))
                .foregroundStyle(Color("Texto"))
                .textInputAutocapitalization(.words)
                .padding(.horizontal, 12)
                .frame(minHeight: 44)
                .background(Color("Fondo"), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color("Borde"))
                }
            if let origen {
                Text(origen)
                    .font(.caption)
                    .foregroundStyle(Color("TextoSuave"))
            }
            if let lugar = MapaApp.sugerencia(para: movimiento, escrito: tienda) {
                BotonFueAqui(lugar: lugar) { tienda = lugar }
            }
            if let latitud = movimiento.latitud, let longitud = movimiento.longitud {
                UbicacionDeLaCompra(
                    coordenada: CLLocationCoordinate2D(latitude: latitud, longitude: longitud),
                    nombre: MapaApp.nombre(movimiento),
                    ubicacionRaw: movimiento.ubicacionRaw
                )
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fondoDeTarjeta()
    }

    /// Cómo se llamaba el comercio cuando llegó. Vacío si no se sabe.
    private var origen: String? {
        let original = movimiento.comercioOriginal.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !original.isEmpty else { return nil }
        return movimiento.fuenteRaw == "manual"
            ? "Lo escribiste como “\(original)”."
            : "El banco la llamó “\(original)”."
    }
}

/// "¿Fue aquí? Usar «Café Central»": pone el nombre del lugar cercano en el campo de la tienda. No guarda nada: guardar,
/// y recordar el nombre para esa tienda ("Usar siempre para esta tienda"), sigue siendo lo de siempre.
private struct BotonFueAqui: View {
    let lugar: String
    let usar: () -> Void

    var body: some View {
        Button(action: usar) {
            Text(MapaApp.textoDelBotonFueAqui(lugar))
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color("Texto"))
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: 44)
                .padding(.horizontal, 8)
                .background(Color("Acento").opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color("Acento").opacity(0.5))
                }
        }
        .buttonStyle(.plain)
    }
}

/// Dónde se hizo la compra: un mapa pequeño, quieto, con el punto, y debajo si la ubicación es exacta (la del SMS, al
/// instante) o aproximada (la del correo, que llega tarde). Con una aproximada el mapa se abre más.
private struct UbicacionDeLaCompra: View {
    let coordenada: CLLocationCoordinate2D
    let nombre: String
    let ubicacionRaw: String?

    var body: some View {
        let exacta = ubicacionRaw == PrecisionDeUbicacion.exacta
        let grados = exacta ? 0.004 : 0.012
        VStack(alignment: .leading, spacing: 6) {
            Map(
                initialPosition: .region(
                    MKCoordinateRegion(
                        center: coordenada, span: MKCoordinateSpan(latitudeDelta: grados, longitudeDelta: grados)
                    )
                ),
                interactionModes: []
            ) {
                Marker(nombre, coordinate: coordenada)
                    .tint(Color("Acento"))
            }
            .frame(height: 160)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color("Borde"))
            }
            .accessibilityHidden(true)

            Label(MapaApp.etiquetaUbicacion(ubicacionRaw), systemImage: exacta ? "location.fill" : "location")
                .font(.caption)
                .foregroundStyle(Color("TextoSuave"))
        }
    }
}

private struct TarjetaDeCategoria: View {
    let categorias: [CategoriaGuardada]
    @Binding var categoriaID: String
    @Binding var usarSiempre: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Categoría")
                .font(.footnote)
                .foregroundStyle(Color("TextoSuave"))
            CuadriculaCategorias(categorias: categorias, seleccionada: $categoriaID)
            Divider().overlay(Color("Borde"))
            Toggle("Usar siempre para esta tienda", isOn: $usarSiempre)
                .font(.subheadline)
                .foregroundStyle(Color("Texto"))
                .tint(Color("Exito"))
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fondoDeTarjeta()
    }
}

/// "Fue un préstamo" y "No es gasto mío"; si el movimiento ya salió de la cuenta del gasto, además
/// "Volver a contarlo como gasto".
private struct Botones: View {
    /// `true` si el movimiento ya salió de la cuenta del gasto (préstamo o no es mío).
    let yaNoCuenta: Bool
    /// `false` mientras el monto escrito no sea válido: no se puede guardar nada con él.
    let habilitados: Bool
    let elegir: (Clase) -> Void

    @Environment(\.dynamicTypeSize) private var tamañoDeTexto

    var body: some View {
        let layout = tamañoDeTexto.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 8))
            : AnyLayout(HStackLayout(spacing: 8))

        VStack(spacing: 8) {
            layout {
                boton("Fue un préstamo", clase: .prestamo, color: Color("Borde"), fondo: Color("Tarjeta"))
                boton(
                    "No es gasto mío", clase: .noEsMio,
                    color: Color("Alerta").opacity(0.5), fondo: Color("Alerta").opacity(0.12)
                )
            }
            if yaNoCuenta {
                boton("Volver a contarlo como gasto", clase: .gasto, color: Color("Borde"), fondo: Color("Tarjeta"))
            }
        }
    }

    private func boton(_ titulo: String, clase: Clase, color: Color, fondo: Color) -> some View {
        Button {
            elegir(clase)
        } label: {
            Text(titulo)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color("Texto"))
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(fondo, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(color)
                }
        }
        .buttonStyle(.plain)
        .disabled(!habilitados)
        .opacity(habilitados ? 1 : 0.4)
    }
}
