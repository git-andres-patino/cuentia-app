import CuentiaCore
import Foundation

/// Lo gastado este mes en una categoría, frente a su tope.
struct FilaCategoria: Identifiable, Equatable {
    let id: String
    let nombre: String
    let gastado: Int
    /// 0 es que no tiene tope.
    let tope: Int
    let esPorDefecto: Bool

    /// Solo se pasa quien tiene tope y gastó más que él; gastar justo el tope no es pasarse.
    var excedido: Bool { tope > 0 && gastado > tope }
    var exceso: Int { excedido ? gastado - tope : 0 }
}

/// El mes por categoría.
struct GastoDelMes: Equatable {
    /// Todo lo gastado en el mes (los gastos, no los préstamos ni lo que no es mío ni lo que va entre cuentas).
    let total: Int
    /// Las categorías con gasto este mes, de la que más gastó a la que menos.
    let conGasto: [FilaCategoria]
    /// Las demás categorías, en el orden de la lista: sirven para ponerles tope, renombrarlas o eliminarlas.
    let sinGasto: [FilaCategoria]

    var excedidas: Int { conGasto.filter(\.excedido).count }
}

enum GastoPorCategoria {
    /// Las cuentas las hace el núcleo (`ResumenMes`): mes calendario de Bogotá y solo la clase `.gasto`.
    /// El tope de cada fila es el de `CategoriaGuardada.tope`.
    static func calcular(
        movimientos: [Movimiento],
        categorias: [CategoriaGuardada],
        topes: Topes,
        hoy: Date
    ) -> GastoDelMes {
        // La base no impide dos categorías con el mismo `id`; se queda la primera en vez de fallar.
        let ordenadas = categorias.sorted { $0.orden < $1.orden }
        let porID = Dictionary(ordenadas.map { ($0.id, $0.categoria) }, uniquingKeysWith: { primera, _ in primera })
        let resumen = ResumenMes.calcular(movimientos.map { $0.base(categorias: porID) }, en: hoy, topes: topes)

        var vistos = Set<String>()
        var conGasto: [(posicion: Int, fila: FilaCategoria)] = []
        var sinGasto: [FilaCategoria] = []
        for (posicion, categoria) in ordenadas.enumerated() where vistos.insert(categoria.id).inserted {
            let gastado = resumen.porCategoria[categoria.categoria] ?? 0
            let fila = FilaCategoria(
                id: categoria.id,
                nombre: categoria.nombre,
                gastado: max(0, gastado),
                tope: max(0, categoria.tope),
                esPorDefecto: categoria.esPorDefecto
            )
            if gastado > 0 { conGasto.append((posicion, fila)) } else { sinGasto.append(fila) }
        }

        return GastoDelMes(
            total: resumen.porCategoria.values.reduce(0, +),
            conGasto: conGasto
                .sorted { a, b in
                    a.fila.gastado != b.fila.gastado ? a.fila.gastado > b.fila.gastado : a.posicion < b.posicion
                }
                .map(\.fila),
            sinGasto: sinGasto
        )
    }

    /// "Tope $ 600.000 · te pasas por $ 90.000", "Tope $ 370.000 · vas bien" o "Sin tope".
    static func nota(_ fila: FilaCategoria) -> String {
        guard fila.tope > 0 else { return "Sin tope" }
        return fila.excedido
            ? "Tope \(Montos.formato(fila.tope)) · te pasas por \(Montos.formato(fila.exceso))"
            : "Tope \(Montos.formato(fila.tope)) · vas bien"
    }
}
