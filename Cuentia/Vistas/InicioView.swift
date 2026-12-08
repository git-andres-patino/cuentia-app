import CuentiaCore
import SwiftData
import SwiftUI

/// Los textos de Inicio que se arman con una regla (no son solo un número del tablero).
/// Las cifras vienen de `Tablero.resumen`; aquí solo se les da forma.
enum TextosInicio {
    /// Cuántos movimientos recientes se muestran.
    static let cuantosUltimos = 5

    /// "Diciembre 2026": el mes de `fecha` en Bogotá, en español y con mayúscula.
    static func mesYAño(_ fecha: Date) -> String {
        var calendario = Bogota.calendario
        calendario.locale = Locale(identifier: "es_CO")
        let nombre = calendario.standaloneMonthSymbols[calendario.component(.month, from: fecha) - 1]
        return nombre.prefix(1).uppercased() + nombre.dropFirst() + " \(calendario.component(.year, from: fecha))"
    }

    /// "faltan 26 días", o "falta 1 día" el último día del mes.
    static func faltan(_ dias: Int) -> String {
        dias == 1 ? "falta 1 día" : "faltan \(dias) días"
    }

    /// Lo que queda del tope del mes: el texto y si ya se pasó. Un solo cálculo para el texto y para el estilo.
    struct Restante: Equatable {
        /// "Te quedan $ 3.240.000", "Te pasaste por $ 70.000" o "Sin tope definido".
        let texto: String
        /// `true` solo si hay tope y el gasto ya lo superó.
        let excedido: Bool
    }

    /// Sin tope (0 o menos) no hay cuánto quedar ni cuánto pasarse: ni "Te pasaste" ni alerta, como en `BarraProgreso`.
    static func restante(gastado: Int, topeTotal: Int) -> Restante {
        guard topeTotal > 0 else { return Restante(texto: "Sin tope definido", excedido: false) }
        return gastado > topeTotal
            ? Restante(texto: "Te pasaste por \(Montos.formato(gastado - topeTotal))", excedido: true)
            : Restante(texto: "Te quedan \(Montos.formato(topeTotal - gastado))", excedido: false)
    }

    /// Los movimientos de este mes (el de `hoy`, en Bogotá) más recientes primero, hasta `limite`. Los de otros meses
    /// no salen: bajo "Últimos movimientos" Inicio dice "este mes".
    static func ultimos(_ movimientos: [Movimiento], hoy: Date, limite: Int = cuantosUltimos) -> [Movimiento] {
        let mes = mesClave(hoy)
        return Array(movimientos.filter { mesClave($0.fecha) == mes }.sorted { $0.fecha > $1.fecha }.prefix(limite))
    }

    /// El nombre que se le muestra a la persona; si no hay, el que llegó del banco.
    static func comercio(_ movimiento: Movimiento) -> String {
        let mostrado = movimiento.comercioMostrado.trimmingCharacters(in: .whitespacesAndNewlines)
        if !mostrado.isEmpty { return mostrado }
        let original = movimiento.comercioOriginal.trimmingCharacters(in: .whitespacesAndNewlines)
        return original.isEmpty ? "Sin comercio" : original
    }

    /// El nombre de la categoría; si ya no existe, su `id`.
    static func categoria(_ id: String, en categorias: [CategoriaGuardada]) -> String {
        categorias.first { $0.id == id }?.nombre ?? id
    }

    /// El monto con signo menos cuando es plata que sale; los ingresos y lo que se mueve entre cuentas propias van sin signo.
    static func importe(_ movimiento: Movimiento) -> String {
        switch movimiento.clase {
        case .ingreso, .entreCuentas: Montos.formato(movimiento.monto)
        case .gasto, .gastoFijo, .prestamo, .noEsMio: Montos.formato(-movimiento.monto)
        }
    }

    /// Las dos letras de la insignia de cada movimiento: TC es tarjeta de crédito, TD es débito.
    static func siglas(_ medio: Medio) -> String {
        switch medio {
        case .credito: "TC"
        case .debito: "TD"
        case .efectivo: "EF"
        case .nequi: "NQ"
        case .transferencia: "TR"
        }
    }
}

/// La pantalla de Inicio: cuánto se lleva gastado en el mes frente al tope, las dos tarjetas, los fijos y lo último que pasó.
struct InicioView: View {
    @Query(sort: \Movimiento.fecha, order: .reverse) private var movimientos: [Movimiento]
    @Query private var fijos: [GastoFijo]
    @Query(sort: \CategoriaGuardada.orden) private var categorias: [CategoriaGuardada]
    @Query private var preferencias: [Preferencias]

    /// El "ahora" con el que se arma la pantalla. Se renueva al volver a la app y al cambiar el día (`hoyVigente`),
    /// para que el mes y los días que faltan no se queden viejos si la app sigue abierta en segundo plano.
    @State private var hoy = Date.now

    var body: some View {
        let resumen = Tablero.resumen(
            movimientos: movimientos,
            fijos: fijos,
            categorias: categorias,
            topes: preferencias.first?.topes ?? Topes(),
            hoy: hoy
        )

        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    Encabezado(fecha: hoy)
                    TarjetaGastado(resumen: resumen)
                    TarjetasDeMedios(resumen: resumen)
                    TarjetaFijos(pagados: resumen.fijosPagados, total: resumen.fijosTotal)
                    UltimosMovimientos(
                        movimientos: TextosInicio.ultimos(movimientos, hoy: hoy),
                        categorias: categorias
                    )
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .background(Color("Fondo").ignoresSafeArea())
            // Inicio lleva su propio título; la barra solo aparece en la pantalla de edición que se abre desde aquí.
            .toolbar(.hidden, for: .navigationBar)
        }
        .hoyVigente($hoy)
    }
}

// MARK: - Piezas

private struct Encabezado: View {
    let fecha: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(TextosInicio.mesYAño(fecha))
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Color("TextoSuave"))
            Text("Cuentia")
                .font(.largeTitle.bold())
                .foregroundStyle(Color("Texto"))
                .accessibilityAddTraits(.isHeader)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// La tarjeta grande: lo gastado en el mes, el tope y lo que queda. Va sobre `AcentoFuerte` (teal oscuro en claro y en oscuro),
/// así que su texto usa los colores `...SobreAcento`, que no cambian con el modo.
private struct TarjetaGastado: View {
    let resumen: ResumenInicio

    var body: some View {
        let restante = TextosInicio.restante(gastado: resumen.gastado, topeTotal: resumen.topeTotal)

        VStack(alignment: .leading, spacing: 12) {
            Text("Gastado este mes")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Color("TextoSobreAcentoSuave"))

            VStack(alignment: .leading, spacing: 2) {
                Text(Montos.formato(resumen.gastado))
                    .font(.system(.largeTitle, design: .rounded, weight: .bold))
                    .foregroundStyle(Color("TextoSobreAcento"))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                if resumen.topeTotal > 0 {
                    Text("de \(Montos.formato(resumen.topeTotal))")
                        .font(.subheadline)
                        .foregroundStyle(Color("TextoSobreAcentoSuave"))
                }
            }

            BarraProgreso(
                valor: resumen.gastado,
                tope: resumen.topeTotal,
                color: Color("TextoSobreAcento"),
                pista: Color("PistaSobreAcento"),
                colorDeAlerta: Color("AlertaSobreAcento")
            )

            // "Te quedan $ X · faltan N días"; si ya se pasó, la primera parte va en negrita y en alerta.
            Text("\(Text(restante.texto).fontWeight(restante.excedido ? .bold : .semibold).foregroundStyle(restante.excedido ? Color("AlertaSobreAcento") : Color("TextoSobreAcento"))) · \(TextosInicio.faltan(resumen.diasRestantes))")
                .font(.subheadline)
                .foregroundStyle(Color("TextoSobreAcentoSuave"))
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color("AcentoFuerte"), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

private struct TarjetasDeMedios: View {
    let resumen: ResumenInicio

    @Environment(\.dynamicTypeSize) private var tamañoDeTexto

    var body: some View {
        let layout = tamañoDeTexto.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 12))
            : AnyLayout(HStackLayout(spacing: 12))
        layout {
            TarjetaDeMedio(
                titulo: "Crédito", icono: "creditcard.fill",
                gastado: resumen.tarjeta, tope: resumen.topeTarjeta
            )
            TarjetaDeMedio(
                titulo: "Débito", icono: "building.columns.fill",
                gastado: resumen.debito, tope: resumen.topeDebito
            )
        }
    }
}

private struct TarjetaDeMedio: View {
    let titulo: String
    let icono: String
    let gastado: Int
    let tope: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(titulo, systemImage: icono)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color("Acento"))
            Text(Montos.formato(gastado))
                .font(.system(.title2, design: .rounded, weight: .bold))
                .foregroundStyle(Color("Texto"))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text("de \(Montos.formato(tope))")
                .font(.caption)
                .foregroundStyle(Color("TextoSuave"))
            BarraProgreso(valor: gastado, tope: tope, alto: 6)
                .padding(.top, 2)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fondoDeTarjeta()
        .accessibilityElement(children: .combine)
    }
}

private struct TarjetaFijos: View {
    let pagados: Int
    let total: Int

    var body: some View {
        HStack {
            Text("Gastos fijos")
                .font(.headline)
                .foregroundStyle(Color("Texto"))
            Spacer(minLength: 12)
            Text("\(pagados) de \(total) pagados")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color("Acento"))
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fondoDeTarjeta()
        .accessibilityElement(children: .combine)
    }
}

private struct UltimosMovimientos: View {
    let movimientos: [Movimiento]
    let categorias: [CategoriaGuardada]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Últimos movimientos")
                .font(.headline)
                .foregroundStyle(Color("Texto"))
                .accessibilityAddTraits(.isHeader)
                .padding(.top, 4)

            if movimientos.isEmpty {
                Text("Aún no hay movimientos este mes")
                    .font(.subheadline)
                    .foregroundStyle(Color("TextoSuave"))
                    .frame(maxWidth: .infinity)
                    .padding(24)
                    .fondoDeTarjeta()
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(movimientos.enumerated()), id: \.element.id) { posicion, movimiento in
                        if posicion > 0 { Divider().overlay(Color("Borde")) }
                        NavigationLink {
                            EditarMovimientoView(movimiento: movimiento)
                        } label: {
                            FilaDeMovimiento(
                                movimiento: movimiento,
                                categoria: TextosInicio.categoria(movimiento.categoriaID, en: categorias)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .fondoDeTarjeta()
            }
        }
    }
}
