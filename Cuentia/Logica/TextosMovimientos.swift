import CuentiaCore
import Foundation

/// Lo que se decide y se escribe en la lista de Movimientos y en la edición de un movimiento.
/// Las fechas y las horas siempre son de Bogotá; los meses y los días van escritos aquí a mano, en español,
/// para que no cambien con el idioma o la región del teléfono.
enum TextosMovimientos {
    // MARK: Filtro y búsqueda

    /// El filtro de la lista. Crédito es la tarjeta; Débito es todo lo demás (débito, efectivo, Nequi, transferencia),
    /// igual que cuenta el núcleo.
    enum Filtro: String, CaseIterable, Identifiable {
        case todos, credito, debito

        var id: String { rawValue }

        var nombre: String {
            switch self {
            case .todos: "Todos"
            case .credito: "Crédito"
            case .debito: "Débito"
            }
        }

        func admite(_ medio: Medio) -> Bool {
            switch self {
            case .todos: true
            case .credito: medio == .credito
            case .debito: medio != .credito
            }
        }
    }

    /// Los movimientos del filtro cuyo `comercioMostrado` contiene la búsqueda (sin importar mayúsculas ni tildes).
    static func filtrar(_ movimientos: [Movimiento], filtro: Filtro, busqueda: String) -> [Movimiento] {
        let texto = busqueda.trimmingCharacters(in: .whitespacesAndNewlines)
        return movimientos.filter {
            filtro.admite($0.medio) && (texto.isEmpty || $0.comercioMostrado.localizedStandardContains(texto))
        }
    }

    // MARK: Agrupar por día

    struct GrupoDia: Identifiable {
        /// Las 00:00 del día en Bogotá.
        let inicio: Date
        /// "Hoy · 6 dic", "Ayer · 5 dic" o "Jueves · 3 dic".
        let etiqueta: String
        /// Del más nuevo al más viejo.
        let movimientos: [Movimiento]

        var id: Date { inicio }
        var cuantos: String { TextosMovimientos.cuantos(movimientos.count) }
    }

    /// Los movimientos por día de Bogotá, del día más nuevo al más viejo y, dentro del día, del más nuevo al más viejo.
    static func agrupar(_ movimientos: [Movimiento], hoy: Date) -> [GrupoDia] {
        let calendario = Bogota.calendario
        let porDia = Dictionary(grouping: movimientos) { calendario.startOfDay(for: $0.fecha) }
        return porDia.keys.sorted(by: >).map { dia in
            GrupoDia(
                inicio: dia,
                etiqueta: etiquetaDia(dia, hoy: hoy),
                movimientos: porDia[dia, default: []].sorted { $0.fecha > $1.fecha }
            )
        }
    }

    /// "Hoy · 6 dic", "Ayer · 5 dic"; los demás con el día de la semana ("Jueves · 3 dic") y, si no es de este año,
    /// con el año ("Viernes · 5 dic 2025").
    static func etiquetaDia(_ fecha: Date, hoy: Date) -> String {
        let calendario = Bogota.calendario
        let dia = calendario.startOfDay(for: fecha)
        let inicioDeHoy = calendario.startOfDay(for: hoy)
        let partes = calendario.dateComponents([.year, .month, .day, .weekday], from: dia)
        let corto = "\(partes.day ?? 0) \(mesCorto(partes.month ?? 1))"

        if dia == inicioDeHoy { return "Hoy · \(corto)" }
        if dia == calendario.date(byAdding: .day, value: -1, to: inicioDeHoy) { return "Ayer · \(corto)" }
        let año = partes.year == calendario.component(.year, from: inicioDeHoy) ? "" : " \(partes.year ?? 0)"
        return "\(nombreDelDia(partes.weekday ?? 1)) · \(corto)\(año)"
    }

    /// "1 movimiento" o "12 movimientos".
    static func cuantos(_ n: Int) -> String {
        n == 1 ? "1 movimiento" : "\(n) movimientos"
    }

    // MARK: Fechas

    /// "10:42" (24 horas, en Bogotá).
    static func hora(_ fecha: Date) -> String {
        let partes = Bogota.calendario.dateComponents([.hour, .minute], from: fecha)
        return String(format: "%02ld:%02ld", partes.hour ?? 0, partes.minute ?? 0)
    }

    /// "5 dic 2026 · 15:31".
    static func fechaYHora(_ fecha: Date) -> String {
        let partes = Bogota.calendario.dateComponents([.year, .month, .day], from: fecha)
        return "\(partes.day ?? 0) \(mesCorto(partes.month ?? 1)) \(partes.year ?? 0) · \(hora(fecha))"
    }

    private static let meses = ["ene", "feb", "mar", "abr", "may", "jun", "jul", "ago", "sep", "oct", "nov", "dic"]
    private static let dias = ["Domingo", "Lunes", "Martes", "Miércoles", "Jueves", "Viernes", "Sábado"]

    /// `mes` de 1 a 12.
    static func mesCorto(_ mes: Int) -> String { meses[min(max(mes, 1), 12) - 1] }

    /// `diaDeLaSemana` de 1 (domingo) a 7 (sábado), como en el calendario gregoriano.
    private static func nombreDelDia(_ diaDeLaSemana: Int) -> String { dias[min(max(diaDeLaSemana, 1), 7) - 1] }

    // MARK: Textos de un movimiento

    static func nombre(_ medio: Medio) -> String {
        switch medio {
        case .credito: "Crédito"
        case .debito: "Débito"
        case .efectivo: "Efectivo"
        case .nequi: "Nequi"
        case .transferencia: "Transferencia"
        }
    }

    /// De dónde salió el movimiento. Una fuente que esta versión no conoce se muestra tal cual.
    static func fuente(_ raw: String) -> String {
        switch raw {
        case FuenteDeAviso.sms: "SMS"
        case FuenteDeAviso.correo: "Correo"
        case "wallet": "Wallet"
        case "manual": "A mano"
        case "pantallazo": "Pantallazo"
        default: raw
        }
    }

    /// El monto con su signo: "−$ 54.300" si es plata que sale y "→ $ 1.500.000" si solo pasa entre cuentas propias.
    static func importe(_ movimiento: Movimiento) -> String {
        movimiento.clase == .entreCuentas
            ? "→ \(Montos.formato(movimiento.monto))"
            : TextosInicio.importe(movimiento)
    }

    /// Lo que se le dice a la persona antes de borrar un movimiento: cuál es y, si pagaba un gasto fijo, que el fijo
    /// queda sin pagar.
    static func avisoAlEliminar(_ movimiento: Movimiento) -> String {
        let cual = "\(TextosInicio.comercio(movimiento)) · \(importe(movimiento))."
        let fijo = movimiento.clase == .gastoFijo ? " El gasto fijo que pagaba quedará sin pagar." : ""
        return "\(cual)\(fijo) No se puede deshacer."
    }

    /// La línea de abajo del nombre en la lista: "Mercado · 10:42 · SMS". Lo que no es un gasto lo dice antes
    /// ("Préstamo · Mercado · 09:05 · Correo"), y lo que se mueve entre cuentas propias dice que no es gasto.
    static func detalle(_ movimiento: Movimiento, categoria: String) -> String {
        let hora = hora(movimiento.fecha)
        let fuente = fuente(movimiento.fuenteRaw)
        switch movimiento.clase {
        case .entreCuentas: return "Entre tus cuentas · no es gasto"
        case .gasto: return "\(categoria) · \(hora) · \(fuente)"
        case .gastoFijo: return "Gasto fijo · \(categoria) · \(hora) · \(fuente)"
        case .prestamo: return "Préstamo · \(categoria) · \(hora) · \(fuente)"
        case .noEsMio: return "No es gasto mío · \(categoria) · \(hora) · \(fuente)"
        case .ingreso: return "Ingreso · \(categoria) · \(hora) · \(fuente)"
        }
    }
}
