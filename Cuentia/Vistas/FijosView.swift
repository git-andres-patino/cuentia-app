import CuentiaCore
import SwiftData
import SwiftUI

/// Gastos fijos del mes: un anillo con lo pagado y lo que falta, y un chulito por cada fijo.
/// Los fijos se marcan solos cuando llega el movimiento que los paga (`MarcadorFijos.detectar`); tocar uno los
/// marca o los desmarca a mano.
struct FijosView: View {
    @Environment(\.modelContext) private var contexto
    @Query(sort: \GastoFijo.orden) private var fijos: [GastoFijo]

    /// El "ahora" con el que se arma la pantalla (`hoyVigente` lo mantiene al día).
    @State private var hoy = Date.now

    var body: some View {
        let resumen = ResumenFijos.calcular(fijos, hoy: hoy)

        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    Text(TextosInicio.mesYAño(hoy))
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Color("TextoSuave"))
                        .frame(maxWidth: .infinity, alignment: .leading)

                    TarjetaDeAvance(resumen: resumen)

                    Text("Se marcan solos cuando llega el pago. También puedes tocarlos para marcarlos a mano.")
                        .font(.footnote)
                        .foregroundStyle(Color("TextoSuave"))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 4)

                    if fijos.isEmpty {
                        ContentUnavailableView {
                            Label("Aún no hay gastos fijos", systemImage: "checkmark.circle")
                        }
                        .foregroundStyle(Color("TextoSuave"))
                        .padding(.top, 40)
                    } else {
                        VStack(spacing: 0) {
                            ForEach(Array(fijos.enumerated()), id: \.element.persistentModelID) { posicion, fijo in
                                if posicion > 0 { Divider().overlay(Color("Borde")) }
                                FilaDeFijo(fijo: fijo, hoy: hoy) {
                                    MarcadorFijos.alternar(fijo, hoy: hoy, en: contexto)
                                }
                            }
                        }
                        .fondoDeTarjeta()
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
            }
            .background(Color("Fondo").ignoresSafeArea())
            .navigationTitle("Gastos fijos")
        }
        .hoyVigente($hoy)
    }
}

// MARK: - Piezas

/// El anillo con "2/7" y, al lado, cuántos se pagaron, cuánto se pagó y cuánto falta.
private struct TarjetaDeAvance: View {
    let resumen: ResumenFijos

    @Environment(\.dynamicTypeSize) private var tamañoDeTexto

    var body: some View {
        // Con letra muy grande el anillo y los textos no caben uno al lado del otro: se apilan.
        let layout = tamañoDeTexto.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 14))
            : AnyLayout(HStackLayout(spacing: 16))
        layout {
            Anillo(fraccion: resumen.fraccion, etiqueta: "\(resumen.pagados)/\(resumen.total)")

            VStack(alignment: .leading, spacing: 4) {
                Text("\(resumen.pagados) de \(resumen.total) pagados")
                    .font(.footnote)
                    .foregroundStyle(Color("TextoSuave"))
                Text("Pagado \(Montos.formato(resumen.montoPagado))")
                    .font(.system(.title3, design: .rounded, weight: .bold))
                    .foregroundStyle(Color("Texto"))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text("Falta \(Montos.formato(resumen.montoPendiente))")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color("TextoSuave"))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fondoDeTarjeta()
        .accessibilityElement(children: .combine)
    }
}

/// Un anillo que se llena en `Exito` sobre una pista `Borde`.
private struct Anillo: View {
    let fraccion: Double
    let etiqueta: String

    private let grosor: CGFloat = 9

    var body: some View {
        ZStack {
            Circle().stroke(Color("Borde"), lineWidth: grosor)
            if fraccion > 0 {
                Circle()
                    .trim(from: 0, to: fraccion)
                    .stroke(Color("Exito"), style: StrokeStyle(lineWidth: grosor, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            Text(etiqueta)
                .font(.system(.callout, design: .rounded, weight: .bold))
                .foregroundStyle(Color("Texto"))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(grosor + 4)
        }
        .frame(width: 76, height: 76)
        .animation(.easeOut(duration: 0.25), value: fraccion)
        .accessibilityHidden(true)
    }
}

/// Un gasto fijo con su chulito. Toda la fila se puede tocar, no solo el círculo.
private struct FilaDeFijo: View {
    let fijo: GastoFijo
    let hoy: Date
    let alAlternar: () -> Void

    @Environment(\.dynamicTypeSize) private var tamañoDeTexto

    var body: some View {
        let pago = MarcadorFijos.pago(de: fijo, en: hoy)
        let pagado = pago != nil
        // Si ya se pagó, lo que se cobró de verdad; si no, lo que se espera.
        let monto = Text(Montos.formato(pago?.monto ?? fijo.valor))
            .font(.system(.subheadline, design: .rounded, weight: .semibold))
            .foregroundStyle(Color("Texto"))
            .lineLimit(1)
            .minimumScaleFactor(0.7)

        Button(action: alAlternar) {
            HStack(spacing: 14) {
                Image(systemName: pagado ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(pagado ? Color("Exito") : Color("TextoSuave"))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text(fijo.nombre)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(pagado ? Color("TextoSuave") : Color("Texto"))
                    Text(TextosFijos.detalle(fijo, hoy: hoy))
                        .font(.caption)
                        .foregroundStyle(Color("TextoSuave"))
                    // Con letra muy grande el monto no cabe al lado del nombre: va debajo.
                    if tamañoDeTexto.isAccessibilitySize { monto }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if !tamañoDeTexto.isAccessibilitySize { monto }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(minHeight: 64)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.selection, trigger: pagado)
        .accessibilityElement(children: .combine)
        .accessibilityHint(pagado ? "Toca para marcarlo como pendiente" : "Toca para marcarlo como pagado")
    }
}
