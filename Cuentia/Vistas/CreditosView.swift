import CuentiaCore
import SwiftData
import SwiftUI

/// Créditos: lo que se debe en total, las cuotas del mes y una tarjeta por cada deuda con su avance.
/// Es solo información: las cuotas nunca se suman a lo gastado ni a los topes (los pagos ya van como gastos fijos).
struct CreditosView: View {
    @Query(sort: \Credito.orden) private var creditos: [Credito]

    var body: some View {
        let resumen = ResumenCreditos.calcular(creditos)

        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    TarjetaDeDeuda(resumen: resumen)

                    if creditos.isEmpty {
                        ContentUnavailableView {
                            Label("Aún no hay créditos", systemImage: "creditcard")
                        }
                        .foregroundStyle(Color("TextoSuave"))
                        .padding(.top, 40)
                    } else {
                        ForEach(creditos) { credito in
                            TarjetaDeCredito(credito: credito)
                        }
                    }

                    Text("Las cuotas son solo información: no se suman a lo que llevas gastado.")
                        .font(.footnote)
                        .foregroundStyle(Color("TextoSuave"))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 4)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
            }
            .background(Color("Fondo").ignoresSafeArea())
            .navigationTitle("Créditos")
        }
    }
}

// MARK: - Piezas

/// La deuda total y las cuotas del mes. Va sobre `AcentoFuerte`, así que su texto usa los colores `...SobreAcento`,
/// que no cambian con el modo.
private struct TarjetaDeDeuda: View {
    let resumen: ResumenCreditos

    @Environment(\.dynamicTypeSize) private var tamañoDeTexto

    var body: some View {
        let layout = tamañoDeTexto.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 14))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
        layout {
            Dato(titulo: "Deuda total", monto: resumen.deudaTotal)
            Dato(titulo: "Cuotas del mes", monto: resumen.cuotasDelMes)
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

/// Un crédito: nombre y entidad, lo que se debe, la cuota con su tasa, el avance de las cuotas y, en las tarjetas, el cupo.
private struct TarjetaDeCredito: View {
    let credito: Credito

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(credito.nombre)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color("Texto"))
                Text(TextosCreditos.subtitulo(credito))
                    .font(.caption)
                    .foregroundStyle(Color("TextoSuave"))
            }

            if TextosCreditos.sinDeuda(credito) {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Color("Exito"))
                        .accessibilityHidden(true)
                    Text("Sin deuda")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color("Texto"))
                }
            } else {
                Text(TextosCreditos.saldo(credito))
                    .font(.system(.title3, design: .rounded, weight: .bold))
                    .foregroundStyle(Color("Texto"))
            }

            if let cuota = TextosCreditos.cuota(credito) {
                Text(cuota)
                    .font(.footnote)
                    .foregroundStyle(Color("TextoSuave"))
            }

            if let avance = TextosCreditos.avance(credito) {
                VStack(alignment: .leading, spacing: 6) {
                    // Que el crédito vaya casi pagado es bueno: la barra no pasa a color de alerta.
                    BarraProgreso(
                        valor: avance.pagadas, tope: avance.totales,
                        colorDeAlerta: Color("Acento"), alto: 8
                    )
                    .accessibilityHidden(true)
                    Text(avance.texto)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color("TextoSuave"))
                }
            }

            if let cupo = credito.cupo, cupo > 0 {
                VStack(alignment: .leading, spacing: 6) {
                    // Cuánto del cupo se está usando; pasado el 80 % pasa a color de alerta.
                    BarraProgreso(valor: ResumenCreditos.deuda(de: credito), tope: cupo, alto: 8)
                        .accessibilityHidden(true)
                    Text("Cupo \(Montos.formato(cupo))")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color("TextoSuave"))
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fondoDeTarjeta()
        .accessibilityElement(children: .combine)
    }
}
