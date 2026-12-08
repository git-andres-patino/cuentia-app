import SwiftUI

/// Una fila de movimiento: la insignia del medio, el comercio, el detalle ("Comida · 10:42 · SMS") y el monto.
/// La usan Movimientos e Inicio, así un movimiento se ve igual en los dos.
struct FilaDeMovimiento: View {
    let movimiento: Movimiento
    let categoria: String

    @Environment(\.dynamicTypeSize) private var tamañoDeTexto

    var body: some View {
        let comercio = TextosInicio.comercio(movimiento)
        let detalle = TextosMovimientos.detalle(movimiento, categoria: categoria)
        let importe = TextosMovimientos.importe(movimiento)
        // Con letra muy grande no cabe todo en una fila: se apila, sin la insignia (el medio va escrito en el detalle).
        let grande = tamañoDeTexto.isAccessibilitySize
        let layout = grande
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(spacing: 12))

        layout {
            if !grande {
                Text(TextosInicio.siglas(movimiento.medio))
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Color("TextoSuave"))
                    .frame(width: 38, height: 38)
                    .background(Color("Fondo"), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(comercio)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color("Texto"))
                    .lineLimit(grande ? nil : 2)
                Text(grande ? "\(TextosMovimientos.nombre(movimiento.medio)) · \(detalle)" : detalle)
                    .font(.caption)
                    .foregroundStyle(Color("TextoSuave"))
                    .lineLimit(grande ? nil : 2)
            }

            if !grande { Spacer(minLength: 8) }

            Text(importe)
                .font(.system(.subheadline, design: .rounded, weight: .semibold))
                .foregroundStyle(movimiento.clase == .ingreso ? Color("Exito") : Color("Texto"))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(comercio), \(TextosMovimientos.nombre(movimiento.medio)), \(detalle), \(importe)")
    }
}
