import CuentiaCore
import Foundation
import os
import SwiftData

// La lógica de las pantallas Fijos y Créditos. Las cuentas de dinero y el reconocimiento del cobro los hace el
// núcleo (`DetectorFijos`, `Montos`); aquí solo se juntan los datos de la base y se les da forma.

// MARK: - Marcar los gastos fijos

/// Marca un gasto fijo como pagado en el mes: a mano (con el chulito) o solo, cuando llega un movimiento que lo paga.
@MainActor
enum MarcadorFijos {
    private static let registro = Logger(subsystem: "com.ejemplo.cuentia", category: "fijos")

    /// Los pagos de `fijo` en el mes de `hoy` (en Bogotá). Es la única definición de "pagado este mes": `Tablero.estaPagado`
    /// y `pago(de:en:)` salen de aquí, así que no pueden contradecirse. Casi siempre es uno; la base no impide dos
    /// (por ejemplo, tras sincronizar dos teléfonos).
    nonisolated static func pagos(de fijo: GastoFijo, en hoy: Date) -> [PagoFijo] {
        let mes = mesClave(hoy)
        return (fijo.pagos ?? []).filter { $0.mes == mes }
    }

    /// El pago de `fijo` en el mes de `hoy`; si hubiera dos, el más antiguo.
    nonisolated static func pago(de fijo: GastoFijo, en hoy: Date) -> PagoFijo? {
        pagos(de: fijo, en: hoy).min { $0.fecha < $1.fecha }
    }

    /// El chulito. Si el fijo ya está pagado este mes, lo desmarca: borra los pagos del mes y, si un movimiento lo había
    /// reconocido (`detectar`), lo devuelve a `gasto` y le quita el `fijoID`, todo en un solo guardado. Sin eso la plata
    /// desaparecería de Inicio: un `gastoFijo` no cuenta como gasto y un fijo sin pagar tampoco suma. Si no está pagado,
    /// lo marca a mano con su valor. Los pagos y los movimientos de otros meses no se tocan.
    static func alternar(_ f: GastoFijo, hoy: Date, en contexto: ModelContext) {
        if Tablero.estaPagado(f, en: hoy) {
            let reconocidos: [Movimiento]
            do {
                reconocidos = try movimientos(reconocidosComo: f, en: hoy, contexto: contexto)
            } catch {
                // Sin saber qué movimientos devolver, desmarcar perdería su gasto: no se toca nada.
                registro.error("No se pudo desmarcar el gasto fijo: \(error)")
                return
            }
            for pago in pagos(de: f, en: hoy) {
                contexto.delete(pago)
            }
            for m in reconocidos {
                m.claseRaw = Clase.gasto.rawValue
                m.fijoID = nil
            }
        } else {
            let pago = PagoFijo()
            pago.mes = mesClave(hoy)
            pago.fecha = hoy
            pago.monto = f.valor
            pago.manual = true
            pago.fijo = f
            contexto.insert(pago)
        }
        guardar(contexto)
    }

    /// Suelta el gasto fijo que `m` pagó: borra el pago que `detectar` creó (el que no es manual) en el mes del movimiento,
    /// le quita el `fijoID` y, si era `gastoFijo`, lo devuelve a `gasto`. Así el fijo queda sin pagar y el movimiento deja
    /// de ser "el pago del fijo". Los pagos a mano y los de otros meses no se tocan. No guarda: lo hace quien la llama,
    /// junto con el cambio que la motivó (reclasificar, cambiar el monto o la fecha, borrar el movimiento).
    ///
    /// Se llama **antes** de cambiar la fecha del movimiento, porque el pago es del mes que tenía.
    /// - Throws: si no se pudo buscar el fijo; en ese caso no se tocó nada.
    static func soltar(_ m: Movimiento, en contexto: ModelContext) throws {
        if let id = m.fijoID {
            let fijos = try contexto.fetch(FetchDescriptor<GastoFijo>(predicate: #Predicate { $0.id == id }))
            for fijo in fijos {
                for pago in pagos(de: fijo, en: m.fecha) where !pago.manual {
                    contexto.delete(pago)
                }
            }
        }
        m.fijoID = nil
        if m.clase == .gastoFijo { m.clase = .gasto }
    }

    /// Los movimientos de este mes (en Bogotá) que `detectar` marcó como el pago de `fijo`.
    private static func movimientos(
        reconocidosComo fijo: GastoFijo, en hoy: Date, contexto: ModelContext
    ) throws -> [Movimiento] {
        let id: String? = fijo.id
        let clase = Clase.gastoFijo.rawValue
        let marcados = try contexto.fetch(
            FetchDescriptor<Movimiento>(predicate: #Predicate { $0.claseRaw == clase && $0.fijoID == id })
        )
        let mes = mesClave(hoy)
        return marcados.filter { mesClave($0.fecha) == mes }
    }

    /// Reconoce si `m` paga alguno de los `fijos` de este mes. Si es así, lo marca pagado (un pago que no es manual),
    /// pasa el movimiento a `gastoFijo` (para que no se cuente dos veces: el fijo ya cuenta en el tope) y lo devuelve.
    ///
    /// Solo un gasto de este mes puede pagar un fijo de este mes. Un fijo ya pagado no se vuelve a marcar, así que un
    /// segundo cobro igual queda como un gasto normal. El pago guarda lo que de verdad se cobró, que puede ser distinto
    /// del valor del fijo (la factura de servicios públicos cambia cada mes).
    ///
    /// - Parameter adoptandoPagosAMano: con `true`, un fijo que la persona marcó a mano este mes (todos sus pagos del mes
    ///   son manuales) no cuenta como pagado: si el cobro lo reconoce, el movimiento adopta ese pago en lugar de crear
    ///   otro. El pago pasa a no manual y toma el monto y la fecha del movimiento; así la plata se cuenta una sola vez
    ///   (el movimiento es `gastoFijo` y el fijo cuenta lo que de verdad se cobró). Lo usa el importador, que trae el
    ///   pago real de algo que la persona ya había marcado. Con `false` (lo de siempre) un pago a mano deja el fijo como
    ///   pagado y el cobro queda como gasto normal.
    @discardableResult
    static func detectar(
        _ m: Movimiento, fijos: [GastoFijo], hoy: Date, adoptandoPagosAMano: Bool = false, en contexto: ModelContext
    ) -> GastoFijo? {
        guard m.clase == .gasto, mesClave(m.fecha) == mesClave(hoy) else { return nil }

        let yaPagados = Set(
            fijos.filter { fijo in
                adoptandoPagosAMano ? pagos(de: fijo, en: hoy).contains { !$0.manual } : Tablero.estaPagado(fijo, en: hoy)
            }.map(\.id)
        )
        guard
            let id = DetectorFijos.fijoPagado(
                por: comercio(de: m),
                monto: m.monto,
                reglas: fijos.map { (id: $0.id, regla: $0.regla) },
                yaPagados: yaPagados
            ),
            let fijo = fijos.first(where: { $0.id == id })
        else { return nil }

        if adoptandoPagosAMano, let aMano = pago(de: fijo, en: hoy) {
            aMano.manual = false
            aMano.monto = m.monto
            aMano.fecha = m.fecha
        } else {
            let pago = PagoFijo()
            pago.mes = mesClave(hoy)
            pago.fecha = m.fecha
            pago.monto = m.monto
            pago.manual = false
            pago.fijo = fijo
            contexto.insert(pago)
        }
        m.claseRaw = Clase.gastoFijo.rawValue
        m.fijoID = fijo.id

        // Si no se pudo guardar, todo vuelve a como estaba: el movimiento sigue siendo un gasto y el fijo, sin pagar
        // (o con el pago a mano de antes).
        return guardar(contexto) ? fijo : nil
    }

    /// El nombre con el que las reglas buscan: el que llegó del banco; si no hay, el que se muestra.
    private static func comercio(de m: Movimiento) -> String {
        let original = m.comercioOriginal.trimmingCharacters(in: .whitespacesAndNewlines)
        return original.isEmpty ? m.comercioMostrado : m.comercioOriginal
    }

    /// Guarda; si falla lo deja en el registro y deshace los cambios sin guardar.
    @discardableResult
    private static func guardar(_ contexto: ModelContext) -> Bool {
        do {
            try contexto.save()
            return true
        } catch {
            registro.error("No se pudo guardar el pago del gasto fijo: \(error)")
            contexto.rollback()
            return false
        }
    }
}

// MARK: - Pantalla Fijos

/// Los números del anillo de la pantalla Fijos.
struct ResumenFijos: Equatable {
    /// Cuántos fijos están pagados este mes.
    let pagados: Int
    let total: Int
    /// Lo que de verdad se pagó este mes (el monto de cada pago).
    let montoPagado: Int
    /// Lo que falta: el valor de los fijos que todavía no se pagan.
    let montoPendiente: Int

    /// Cuánto del anillo se llena, entre 0 y 1.
    var fraccion: Double {
        total > 0 ? Double(pagados) / Double(total) : 0
    }

    static func calcular(_ fijos: [GastoFijo], hoy: Date) -> ResumenFijos {
        var pagados = 0
        var montoPagado = 0
        var montoPendiente = 0
        for fijo in fijos {
            if let pago = MarcadorFijos.pago(de: fijo, en: hoy) {
                pagados += 1
                montoPagado += pago.monto
            } else {
                montoPendiente += fijo.valor
            }
        }
        return ResumenFijos(
            pagados: pagados, total: fijos.count, montoPagado: montoPagado, montoPendiente: montoPendiente
        )
    }
}

enum TextosFijos {
    /// La segunda línea de cada fijo: "Pagado 6 dic · a mano", "Pagado 4 dic · automático",
    /// "Pendiente · día 5" o, si no se sabe el día, "Pendiente".
    static func detalle(_ fijo: GastoFijo, hoy: Date) -> String {
        if let pago = MarcadorFijos.pago(de: fijo, en: hoy) {
            return "Pagado \(diaYMes(pago.fecha)) · \(pago.manual ? "a mano" : "automático")"
        }
        return fijo.dia.map { "Pendiente · día \($0)" } ?? "Pendiente"
    }

    /// "6 dic": el día y el mes en Bogotá.
    static func diaYMes(_ fecha: Date) -> String {
        let partes = Bogota.calendario.dateComponents([.month, .day], from: fecha)
        return "\(partes.day ?? 0) \(TextosMovimientos.mesCorto(partes.month ?? 1))"
    }
}

// MARK: - Pantalla Créditos

/// La deuda y las cuotas que se ven arriba en Créditos. Es solo información: las cuotas ya están dentro de los gastos
/// fijos (Cooperativa Ejemplo, Billetera Digital) y nunca se suman otra vez a lo gastado ni a los topes (spec §8).
struct ResumenCreditos: Equatable {
    let deudaTotal: Int
    let cuotasDelMes: Int

    /// Lo que se debe de un crédito, todo en pesos: el saldo en pesos más los dólares convertidos.
    static func deuda(de credito: Credito, tasaUSD: Int = PatrimonioApp.tasaUSD) -> Int {
        credito.saldo + Montos.usdACop(centavosUSD: credito.saldoUSDCentavos, tasa: tasaUSD)
    }

    static func calcular(_ creditos: [Credito], tasaUSD: Int = PatrimonioApp.tasaUSD) -> ResumenCreditos {
        ResumenCreditos(
            deudaTotal: creditos.reduce(0) { $0 + deuda(de: $1, tasaUSD: tasaUSD) },
            cuotasDelMes: creditos.reduce(0) { $0 + $1.cuota }
        )
    }
}

enum TextosCreditos {
    /// Una tarjeta sin nada que pagar (ni pesos ni dólares) se muestra como "Sin deuda".
    static func sinDeuda(_ credito: Credito) -> Bool {
        credito.tipo == .tarjeta && credito.saldo == 0 && credito.saldoUSDCentavos == 0
    }

    /// "Cooperativa Ejemplo · Préstamo": la entidad y el tipo de crédito (sin la entidad, si no se sabe).
    static func subtitulo(_ credito: Credito) -> String {
        [credito.entidad, tipo(credito.tipo)].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// "$ 3.800.000 + US$ 500": el saldo en pesos y, si hay, lo que se debe en dólares.
    static func saldo(_ credito: Credito) -> String {
        guard credito.saldoUSDCentavos != 0 else { return Montos.formato(credito.saldo) }
        guard credito.saldo != 0 else { return dolares(credito.saldoUSDCentavos) }
        return "\(Montos.formato(credito.saldo)) + \(dolares(credito.saldoUSDCentavos))"
    }

    /// "US$ 500" o, con centavos, "US$ 500,50". Los miles van con punto, como los pesos. Con `conCentavos` siempre
    /// lleva los dos decimales ("US$ 500,00").
    static func dolares(_ centavos: Int, conCentavos: Bool = false) -> String {
        let (unidades, resto) = centavos.quotientAndRemainder(dividingBy: 100)
        let signo = centavos < 0 ? "−" : ""
        let decimales = resto == 0 && !conCentavos ? "" : "," + String(format: "%02ld", abs(resto))
        return signo + "US" + Montos.formato(abs(unidades)) + decimales
    }

    /// "22,73 % EA": la tasa efectiva anual (`0.2273`) en porcentaje, con 2 decimales y coma.
    static func tasa(_ ea: Double) -> String {
        let centesimas = Int((ea * 10_000).rounded())
        return String(format: "%ld,%02ld %% EA", centesimas / 100, centesimas % 100)
    }

    /// "Cuota $ 446.000 · día 3 · 24,00 % EA", con lo que se sepa del crédito; `nil` si no se sabe nada de eso
    /// (una tarjeta sin cuota, sin día y sin tasa).
    static func cuota(_ credito: Credito) -> String? {
        var partes: [String] = []
        if credito.cuota > 0 { partes.append("Cuota \(Montos.formato(credito.cuota))") }
        if let dia = credito.diaPago { partes.append(credito.cuota > 0 ? "día \(dia)" : "pago el día \(dia)") }
        if let ea = credito.tasaEA { partes.append(tasa(ea)) }
        return partes.isEmpty ? nil : partes.joined(separator: " · ")
    }

    /// Cuánto va del plazo de un crédito.
    struct Avance: Equatable {
        /// "5 de 36 cuotas" o, si todavía no se ha pagado ninguna, "36 cuotas pendientes".
        let texto: String
        let pagadas: Int
        let totales: Int
    }

    /// El avance de un crédito con plazo conocido; `nil` si no se sabe el plazo (una tarjeta, por ejemplo).
    /// Las cuotas pagadas nunca pasan del total.
    static func avance(_ credito: Credito) -> Avance? {
        guard let totales = credito.cuotasTotales, totales > 0 else { return nil }
        let pagadas = min(max(credito.cuotasPagadas ?? 0, 0), totales)
        let texto = if pagadas > 0 {
            "\(pagadas) de \(totales) cuotas"
        } else {
            totales == 1 ? "1 cuota pendiente" : "\(totales) cuotas pendientes"
        }
        return Avance(texto: texto, pagadas: pagadas, totales: totales)
    }

    static func tipo(_ tipo: TipoCredito) -> String {
        switch tipo {
        case .prestamo: "Préstamo"
        case .tarjeta: "Tarjeta de crédito"
        case .compraACuotas: "Compra a cuotas"
        }
    }
}
