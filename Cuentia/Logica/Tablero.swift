import CuentiaCore
import Foundation

/// Los números de la pantalla de Inicio.
struct ResumenInicio: Equatable {
    /// Lo gastado en el mes frente a `topeTotal`: tarjeta + débito + los fijos del tope ya pagados.
    var gastado: Int
    var topeTotal: Int
    var tarjeta: Int
    var topeTarjeta: Int
    var debito: Int
    var topeDebito: Int
    /// Cuántos gastos fijos ya se pagaron este mes (cuentan todos, estén o no en el tope).
    var fijosPagados: Int
    var fijosTotal: Int
    /// Desde hoy (incluido) hasta el último día del mes, en Bogotá.
    var diasRestantes: Int
}

/// Arma los números de Inicio. Las cuentas las hace el núcleo (`ResumenMes`, `topeTotal`, `gastoTotal`);
/// aquí solo se juntan los datos de la base y se decide qué fijos están pagados este mes.
enum Tablero {
    static func resumen(
        movimientos: [Movimiento],
        fijos: [GastoFijo],
        categorias: [CategoriaGuardada],
        topes: Topes,
        hoy: Date
    ) -> ResumenInicio {
        let delMes = resumenMes(movimientos: movimientos, categorias: categorias, topes: topes, hoy: hoy)

        let delTope = fijos.filter(\.entraEnTopeTotal)
        let fijosDelTope = delTope.reduce(0) { $0 + $1.valor }
        // Lo que de verdad se pagó (el monto de cada pago), no el valor de la lista: la factura de servicios públicos cambia cada mes y
        // Inicio debe decir lo mismo que la pantalla Fijos. Un fijo con dos pagos en el mes cuenta uno (`pago(de:en:)`).
        let fijosDelTopePagados = delTope.compactMap { MarcadorFijos.pago(de: $0, en: hoy)?.monto }.reduce(0, +)

        return ResumenInicio(
            gastado: gastoTotal(resumen: delMes, fijosPagados: fijosDelTopePagados),
            topeTotal: topeTotal(topes: topes, fijosDelTope: fijosDelTope),
            tarjeta: delMes.tarjeta,
            topeTarjeta: topes.tarjeta,
            debito: delMes.debito,
            topeDebito: topes.debito,
            fijosPagados: fijos.filter { estaPagado($0, en: hoy) }.count,
            fijosTotal: fijos.count,
            diasRestantes: diasRestantes(en: hoy)
        )
    }

    /// Lo gastado en el mes de `hoy` (la tarjeta en su ciclo, lo demás en el mes calendario). Es la cuenta de Inicio y,
    /// con el mismo cálculo, la que usan los avisos de topes (`AvisosApp`): así no pueden contradecirse.
    static func resumenMes(
        movimientos: [Movimiento], categorias: [CategoriaGuardada], topes: Topes, hoy: Date
    ) -> ResumenMes {
        // La base no impide dos categorías con el mismo `id`; se queda la primera en vez de fallar.
        let categoriasPorID = Dictionary(
            categorias.map { ($0.id, $0.categoria) },
            uniquingKeysWith: { primera, _ in primera }
        )
        // `ResumenMes` aplica el ciclo de la tarjeta y el mes calendario, y solo cuenta `.gasto`: no se filtra aquí.
        return ResumenMes.calcular(
            movimientos.map { $0.base(categorias: categoriasPorID) },
            en: hoy,
            topes: topes
        )
    }

    /// `true` si el fijo tiene un pago de este mes (el mes de `hoy` en Bogotá). Sale de `MarcadorFijos.pagos`,
    /// la única definición de "pagado este mes", para que el tablero y la pantalla Fijos no puedan contradecirse.
    static func estaPagado(_ fijo: GastoFijo, en hoy: Date) -> Bool {
        !MarcadorFijos.pagos(de: fijo, en: hoy).isEmpty
    }

    /// Los días que quedan del mes de `hoy`, contando el de hoy: el 6 de diciembre son 26 y el 31, 1.
    static func diasRestantes(en hoy: Date) -> Int {
        let calendario = Bogota.calendario
        let finDelMes = Ciclos.mes(contiene: hoy).end
        return calendario.dateComponents([.day], from: calendario.startOfDay(for: hoy), to: finDelMes).day ?? 0
    }
}
