import Foundation

/// Un cobro del banco a revisar: el texto del comercio tal como llegó, el monto y la fecha.
public struct Cobro: Hashable, Sendable {
    public let comercio: String
    public let monto: Pesos
    public let fecha: Date

    public init(comercio: String, monto: Pesos, fecha: Date) {
        self.comercio = comercio
        self.monto = monto
        self.fecha = fecha
    }
}

/// Un comercio que cobra de forma repetida a un mismo precio (una suscripción probable). Un comercio con
/// varios precios recurrentes da un `Recurrente` por cada nivel de precio.
public struct Recurrente: Hashable, Sendable {
    /// Texto original del cobro más reciente del nivel de precio (no la clave normalizada).
    public let comercio: String
    /// El comercio normalizado (`Texto.normalizar`): la llave con la que se agruparon los cobros y con la que
    /// se pueden reconocer más adelante (por ejemplo, para descartar una suscripción).
    public let clave: String
    /// Mediana de los montos de este nivel de precio.
    public let montoTipico: Pesos
    /// Meses calendario (Bogotá) distintos en los que hubo cobros de este nivel de precio.
    public let meses: Int
    /// Fecha del cobro más antiguo.
    public let primero: Date
    /// Fecha del cobro más reciente.
    public let ultimo: Date

    public init(comercio: String, clave: String, montoTipico: Pesos, meses: Int, primero: Date, ultimo: Date) {
        self.comercio = comercio
        self.clave = clave
        self.montoTipico = montoTipico
        self.meses = meses
        self.primero = primero
        self.ultimo = ultimo
    }
}

public enum RadarSuscripciones {
    /// Fracción del monto más bajo de un nivel de precio que se acepta de diferencia por arriba (0,15 = 15 %).
    private static let tolerancia = 0.15

    /// Agrupa los cobros por `Texto.normalizar(comercio)`, separa cada grupo en niveles de precio y
    /// devuelve los niveles recurrentes: con cobros en al menos 2 meses calendario distintos (hora de Bogotá)
    /// y más o menos un cobro por mes (a lo sumo `meses + 1` cobros), para no confundir una tienda donde se
    /// compra seguido con una suscripción.
    ///
    /// - Niveles de precio: dentro del grupo se ordenan los cobros de menor a mayor monto y se agrupan de
    ///   forma voraz. Un cobro entra al nivel actual si está dentro de +15 % del monto más bajo del nivel;
    ///   si no, abre un nivel nuevo. Así un aumento de precio de más de 15 %, o un comercio que junta varias
    ///   suscripciones de precios distintos (APPLE.COM/BILL), no esconde ninguna. Un cobro suelto y atípico
    ///   queda en su propio nivel y no afecta a los demás.
    /// - Un comercio puede aparecer más de una vez en el resultado: una por nivel de precio recurrente.
    /// - `montoTipico` es la mediana del nivel; con conteo par, la más baja de las dos del medio, para que
    ///   siempre sea un monto que existió de verdad.
    /// - `meses`, `primero`, `ultimo` y `comercio` se calculan solo con los cobros del nivel. `comercio` es el
    ///   texto del cobro más reciente del nivel; si dos cobros tienen exactamente la misma fecha, gana el que
    ///   queda después dentro del nivel, que está ordenado de menor a mayor monto (a igual monto, el orden de `cobros`).
    /// - `clave` es el comercio normalizado, igual para todos los niveles del mismo comercio.
    /// - Los cobros con comercio en blanco (clave normalizada vacía) se ignoran.
    /// - Orden: `montoTipico` de mayor a menor; con montos iguales, `comercio` ascendente.
    public static func detectar(_ cobros: [Cobro]) -> [Recurrente] {
        let calendario = Bogota.calendario
        let grupos = Dictionary(grouping: cobros) { Texto.normalizar($0.comercio) }

        let recurrentes = grupos.filter { !$0.key.isEmpty }.flatMap { clave, grupo in
            nivelesDePrecio(de: grupo).compactMap { nivel -> Recurrente? in
                let meses = Set(nivel.map { mesCalendario($0.fecha, en: calendario) })
                guard meses.count >= 2, nivel.count <= meses.count + 1 else { return nil }

                let porFecha = nivel.enumerated().sorted { ($0.element.fecha, $0.offset) < ($1.element.fecha, $1.offset) }
                return Recurrente(
                    comercio: porFecha.last!.element.comercio,
                    clave: clave,
                    montoTipico: mediana(de: nivel.map(\.monto)),
                    meses: meses.count,
                    primero: porFecha.first!.element.fecha,
                    ultimo: porFecha.last!.element.fecha
                )
            }
        }

        return recurrentes.sorted {
            $0.montoTipico != $1.montoTipico ? $0.montoTipico > $1.montoTipico : $0.comercio < $1.comercio
        }
    }

    /// Parte los cobros de un comercio en niveles de precio: ordenados por monto, cada cobro entra al
    /// nivel actual si está dentro de +15 % de su monto más bajo; si no, abre un nivel nuevo.
    private static func nivelesDePrecio(de grupo: [Cobro]) -> [[Cobro]] {
        var niveles: [[Cobro]] = []
        for cobro in grupo.sorted(by: { $0.monto < $1.monto }) {
            if let piso = niveles.last?.first?.monto, dentroDeTolerancia(cobro.monto, de: piso) {
                niveles[niveles.count - 1].append(cobro)
            } else {
                niveles.append([cobro])
            }
        }
        return niveles
    }

    /// Año y mes en un solo entero, para contar meses distintos sin confundir diciembres de años distintos.
    private static func mesCalendario(_ fecha: Date, en calendario: Calendar) -> Int {
        let partes = calendario.dateComponents([.year, .month], from: fecha)
        return partes.year! * 12 + partes.month!
    }

    /// Con conteo par, el más bajo de los dos del medio. `montos` no puede estar vacío.
    private static func mediana(de montos: [Pesos]) -> Pesos {
        montos.sorted()[(montos.count - 1) / 2]
    }

    /// La diferencia se calcula en enteros; el único `Double` es el tope, con una holgura de 1e-9
    /// para que el borde exacto (100.000 con 15 % → 115.000) no se pierda por el redondeo binario.
    private static func dentroDeTolerancia(_ monto: Pesos, de base: Pesos) -> Bool {
        let (diferencia, desborde) = monto.subtractingReportingOverflow(base)
        guard !desborde else { return false }
        return Double(diferencia.magnitude) <= Double(base.magnitude) * tolerancia + 1e-9
    }
}
