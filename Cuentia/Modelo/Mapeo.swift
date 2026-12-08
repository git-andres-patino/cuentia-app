import CuentiaCore
import Foundation

// Convierte los modelos de la base a los tipos del núcleo, que es quien hace las cuentas.

extension Movimiento {
    /// - Parameter categorias: las categorías de la persona por `id`. Una `categoriaID` que no está
    ///   (por ejemplo, una categoría que se borró) se cuenta como `Categoria(id:nombre:)` con el `id` de nombre.
    func base(categorias: [String: Categoria]) -> MovimientoBase {
        MovimientoBase(
            fecha: fecha,
            monto: monto,
            medio: medio,
            categoria: categorias[categoriaID] ?? Categoria(id: categoriaID, nombre: categoriaID),
            clase: clase
        )
    }
}

extension CategoriaGuardada {
    var categoria: Categoria { Categoria(id: id, nombre: nombre) }
}

extension Categoria {
    /// El nombre con el que la persona ve la categoría `id`: el que tiene guardado en su lista (el de una categoría propia
    /// o el de una de la app que renombró). Si no está en la lista, el de las categorías que trae la app y, si tampoco, el
    /// `id`. Es el único lugar donde se resuelve un nombre desde un `id`.
    static func nombreGuardado(de id: String, en categorias: [CategoriaGuardada]) -> String {
        categorias.first { $0.id == id }?.nombre ?? porDefecto.first { $0.id == id }?.nombre ?? id
    }
}

extension CuentaAhorro {
    var inicial: AhorroInicial {
        AhorroInicial(nombre: nombre, moneda: moneda, saldo: saldo, manual: manual)
    }
}

extension Credito {
    var inicial: CreditoInicial {
        CreditoInicial(
            nombre: nombre,
            entidad: entidad,
            tipo: tipo,
            saldo: saldo,
            saldoUSDCentavos: saldoUSDCentavos,
            cuota: cuota,
            tasaEA: tasaEA,
            cuotasTotales: cuotasTotales,
            cuotasPagadas: cuotasPagadas,
            diaPago: diaPago,
            cupo: cupo
        )
    }
}

extension PrestamoHecho {
    /// Los abonos van por fecha: la base no garantiza el orden de una relación.
    var inicial: PrestamoInicial {
        PrestamoInicial(
            aQuien: aQuien,
            concepto: concepto,
            prestado: prestado,
            abonos: (abonos ?? [])
                .sorted { $0.fecha < $1.fecha }
                .map { (fecha: $0.fecha, valor: $0.valor, como: $0.como) }
        )
    }
}

extension Bien {
    var inicial: BienInicial {
        BienInicial(nombre: nombre, tipo: tipo, valor: valor)
    }
}

/// El mes de `fecha` en Bogotá como `"yyyy-MM"` (por ejemplo `"2026-12"`).
func mesClave(_ fecha: Date) -> String {
    let calendario = Bogota.calendario
    return String(
        format: "%04ld-%02ld",
        calendario.component(.year, from: fecha),
        calendario.component(.month, from: fecha)
    )
}
