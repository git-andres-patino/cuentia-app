import CuentiaCore
import SwiftUI

/// Una barra que muestra cuánto del tope se lleva. Se llena hasta el 100 % y no más; desde el 80 % se pone en `Alerta`.
/// Un tope de 0 (o menos) es "sin tope": la barra queda vacía y nunca avisa.
struct BarraProgreso: View {
    let valor: Int
    let tope: Int
    /// El color de lo ya gastado mientras no haya alerta.
    var color: Color = Color("Acento")
    /// El color del fondo de la barra.
    var pista: Color = Color("Borde")
    /// El color cuando se llega al 80 %.
    var colorDeAlerta: Color = Color("Alerta")
    var alto: CGFloat = 10

    /// Lo que se ha usado del tope, entre 0 y 1.
    nonisolated static func fraccion(valor: Int, tope: Int) -> Double {
        guard tope > 0, valor > 0 else { return 0 }
        return min(1, Double(valor) / Double(tope))
    }

    /// El nivel del tope desde el que la barra se pone en alerta.
    nonisolated static let nivelDeAlerta = 0.8

    /// `true` cuando se llega al 80 % del tope. La regla es la del núcleo (`Umbrales`), la misma con la que se avisa
    /// al cruzar el 80 %: así la barra y el aviso nunca se contradicen.
    nonisolated static func enAlerta(valor: Int, tope: Int) -> Bool {
        Umbrales.alcanza(valor: valor, tope: tope, nivel: nivelDeAlerta)
    }

    private var fraccion: Double { Self.fraccion(valor: valor, tope: tope) }

    var body: some View {
        GeometryReader { medida in
            ZStack(alignment: .leading) {
                Capsule().fill(pista)
                Capsule()
                    .fill(Self.enAlerta(valor: valor, tope: tope) ? colorDeAlerta : color)
                    .frame(width: medida.size.width * fraccion)
            }
        }
        .frame(height: alto)
        .animation(.easeOut(duration: 0.25), value: fraccion)
        .accessibilityElement()
        .accessibilityLabel("Progreso del tope")
        .accessibilityValue(tope > 0 ? "\(max(0, valor) * 100 / tope) por ciento" : "sin tope")
    }
}

#Preview {
    VStack(spacing: 16) {
        BarraProgreso(valor: 24, tope: 100)
        BarraProgreso(valor: 81, tope: 100)
        BarraProgreso(valor: 250, tope: 100)
    }
    .padding()
    .background(Color("Fondo"))
}
