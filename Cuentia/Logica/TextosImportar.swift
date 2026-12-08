import CuentiaCore
import Foundation

/// Lo que se escribe en la pantalla "Importar movimientos". Las fechas y las horas son de Bogotá y los montos salen de
/// `Montos.formato`.
enum TextosImportar {
    /// El botón de la vista previa: "Importar 45 movimientos", "Importar 1 movimiento".
    static func botonImportar(_ cuantos: Int) -> String {
        cuantos == 1 ? "Importar 1 movimiento" : "Importar \(cuantos) movimientos"
    }

    /// "Movimientos nuevos (45)".
    static func tituloDeLosNuevos(_ cuantos: Int) -> String { "Movimientos nuevos (\(cuantos))" }

    /// "Ya estaban (3)".
    static func tituloDeLosRepetidos(_ cuantos: Int) -> String { "Ya estaban (\(cuantos))" }

    /// "5 dic · 15:31".
    static func fechaYHora(_ fecha: Date) -> String {
        "\(TextosFijos.diaYMes(fecha)) · \(TextosMovimientos.hora(fecha))"
    }

    /// La línea de abajo del nombre en la lista de nuevos: "5 dic · 15:31 · Mercado · Crédito". Un ingreso y lo que
    /// pasa entre cuentas propias lo dicen en lugar de la categoría.
    static func detalle(_ movimiento: MovimientoImportable, categoria: String) -> String {
        let queEs = switch movimiento.clase {
        case .ingreso: "Ingreso"
        case .entreCuentas: "Entre tus cuentas · no es gasto"
        default: categoria
        }
        return "\(fechaYHora(movimiento.fecha)) · \(queEs) · \(TextosMovimientos.nombre(movimiento.medio))"
    }

    /// El monto con su signo, igual que en Movimientos: "−$ 54.300" si es plata que sale, "→ $ 1.500.000" si solo pasa
    /// entre cuentas propias y sin signo si es un ingreso.
    static func importe(_ movimiento: MovimientoImportable) -> String {
        switch movimiento.clase {
        case .ingreso: Montos.formato(movimiento.monto)
        case .entreCuentas: "→ \(Montos.formato(movimiento.monto))"
        default: Montos.formato(-movimiento.monto)
        }
    }

    /// El título del resumen que se ve después de importar.
    static func tituloDelResumen(_ resumen: ResumenDeImportacion) -> String {
        switch resumen.guardados {
        case 0: "No se agregó nada"
        case 1: "Se importó 1 movimiento"
        default: "Se importaron \(resumen.guardados) movimientos"
        }
    }

    /// La frase de apoyo del resumen: por qué no se agregó nada o cuánto hay de lo demás.
    static func subtituloDelResumen(_ resumen: ResumenDeImportacion) -> String {
        if resumen.guardados == 0 && resumen.repetidos > 0 && resumen.noLeidos.isEmpty {
            return "Todo lo del archivo ya estaba guardado."
        }
        if resumen.guardados == 0 { return "Ningún aviso del archivo era un movimiento nuevo." }
        return "Ya puedes verlos en Movimientos y en Inicio."
    }

    /// "Arriendo y Servicios públicos": los nombres separados por coma y el último por "y".
    static func lista(_ nombres: [String]) -> String {
        switch nombres.count {
        case 0: ""
        case 1: nombres[0]
        default: nombres.dropLast().joined(separator: ", ") + " y " + nombres[nombres.count - 1]
        }
    }
}
