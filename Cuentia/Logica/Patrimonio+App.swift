import CuentiaCore
import Foundation
import os
import SwiftData

// La lógica de las pantallas Ahorros y Préstamos. Las cuentas del patrimonio y de los dólares las hace el núcleo
// (`DatosIniciales.patrimonio`, `Montos`); aquí solo se pasan los modelos a los tipos del núcleo, se guardan los
// cambios y se les da forma a los textos.

private let registro = Logger(subsystem: "com.ejemplo.cuentia", category: "patrimonio")

/// Guarda; si falla lo deja en el registro y deshace los cambios sin guardar.
@MainActor
private func guardar(_ contexto: ModelContext, _ cambio: String) -> Bool {
    do {
        try contexto.save()
        return true
    } catch {
        registro.error("No se pudo guardar \(cambio, privacy: .public): \(error)")
        contexto.rollback()
        return false
    }
}

// MARK: - Patrimonio

/// Lo que tiene la persona contra lo que debe.
enum PatrimonioApp {
    /// Pesos por dólar con el que la app cuenta todos los dólares (ahorros y deudas) mientras no use la tasa del día.
    /// Es la única definición: las pantallas y los resúmenes la toman de aquí.
    static let tasaUSD = 3450

    /// Lo que se tiene, lo que se debe y la diferencia. Solo pasa los modelos a los tipos del núcleo y le pide
    /// las cuentas a `DatosIniciales.patrimonio`: ahorros, lo que te deben y los bienes son activos; los créditos,
    /// deudas. Los dólares se convierten uno por uno con `Montos.usdACop`.
    static func calcular(
        cuentas: [CuentaAhorro],
        creditos: [Credito],
        prestamos: [PrestamoHecho],
        bienes: [Bien],
        tasaUSD: Int = PatrimonioApp.tasaUSD
    ) -> (activos: Int, deudas: Int, neto: Int) {
        DatosIniciales.patrimonio(
            ahorros: cuentas.map(\.inicial),
            creditos: creditos.map(\.inicial),
            prestamos: prestamos.map(\.inicial),
            bienes: bienes.map(\.inicial),
            tasaUSD: tasaUSD
        )
    }
}

/// Los dólares que se tienen en las cuentas: cuántos y a cuántos pesos equivalen.
struct DolaresEnCuentas: Equatable {
    /// Centavos de dólar.
    let centavos: Int
    let enPesos: Int

    /// Cada cuenta en dólares se convierte por separado (como en el patrimonio), así que la suma de lo que se ve en
    /// cada fila es exactamente la que se ve arriba.
    static func calcular(_ cuentas: [CuentaAhorro], tasaUSD: Int = PatrimonioApp.tasaUSD) -> DolaresEnCuentas {
        let enDolares = cuentas.filter { $0.moneda == "USD" }
        return DolaresEnCuentas(
            centavos: enDolares.reduce(0) { $0 + $1.saldo },
            enPesos: enDolares.reduce(0) { $0 + Montos.usdACop(centavosUSD: $1.saldo, tasa: tasaUSD) }
        )
    }
}

// MARK: - Cuentas de ahorro

@MainActor
enum GestorAhorros {
    /// Le pone `saldo` a la cuenta y guarda: pesos, o centavos de dólar si la cuenta es en dólares. Un saldo
    /// negativo no se acepta (devuelve `false` y no toca nada); el 0 sí. También devuelve `false` si no se pudo guardar.
    @discardableResult
    static func fijarSaldo(_ cuenta: CuentaAhorro, a saldo: Int, en contexto: ModelContext) -> Bool {
        guard saldo >= 0 else { return false }
        cuenta.saldo = saldo
        return guardar(contexto, "el saldo de la cuenta")
    }
}

// MARK: - Bienes

@MainActor
enum GestorBienes {
    /// Agrega un bien y lo guarda. Sin nombre (o solo espacios) o con un valor de 0 o menos no hace nada y devuelve `nil`.
    @discardableResult
    static func agregar(nombre: String, tipo: TipoBien, valor: Int, en contexto: ModelContext) -> Bien? {
        let nombre = nombre.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !nombre.isEmpty, valor > 0 else { return nil }

        let bien = Bien()
        bien.nombre = nombre
        bien.tipo = tipo
        bien.valor = valor
        contexto.insert(bien)
        return guardar(contexto, "el bien") ? bien : nil
    }

    /// Cambia los datos de un bien y guarda. Con datos que `agregar` no aceptaría, no toca nada y devuelve `false`.
    @discardableResult
    static func actualizar(_ bien: Bien, nombre: String, tipo: TipoBien, valor: Int, en contexto: ModelContext) -> Bool {
        let nombre = nombre.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !nombre.isEmpty, valor > 0 else { return false }

        bien.nombre = nombre
        bien.tipo = tipo
        bien.valor = valor
        return guardar(contexto, "el bien")
    }

    @discardableResult
    static func eliminar(_ bien: Bien, en contexto: ModelContext) -> Bool {
        contexto.delete(bien)
        return guardar(contexto, "el borrado del bien")
    }
}

// MARK: - Préstamos que hizo la persona

extension PrestamoHecho {
    /// Lo que ya pagaron: nunca más de lo prestado.
    var pagado: Int { prestado - saldo }

    /// Los abonos del más viejo al más nuevo: la base no garantiza el orden de una relación.
    var abonosPorFecha: [Abono] {
        (abonos ?? []).sorted { $0.fecha < $1.fecha }
    }
}

@MainActor
enum GestorPrestamos {
    /// Anota un abono (a mano) y guarda. Un `valor` de 0 o menos se ignora. Si abona más de lo que se debe, el saldo
    /// queda en 0 (nunca baja de eso). Devuelve `true` si el abono quedó guardado.
    @discardableResult
    static func abonar(_ p: PrestamoHecho, valor: Int, fecha: Date = .now, en contexto: ModelContext) -> Bool {
        guard valor > 0 else { return false }

        let abono = Abono()
        abono.fecha = fecha
        abono.valor = valor
        abono.como = "a mano"
        abono.prestamo = p
        contexto.insert(abono)
        return guardar(contexto, "el abono")
    }

    /// Quita un abono (por ejemplo, uno mal escrito) y guarda: el saldo del préstamo vuelve a subir. `false` si no se
    /// pudo guardar.
    @discardableResult
    static func eliminarAbono(_ abono: Abono, en contexto: ModelContext) -> Bool {
        contexto.delete(abono)
        return guardar(contexto, "el borrado del abono")
    }

    /// Elimina un préstamo con todos sus abonos y guarda. `false` si no se pudo guardar.
    @discardableResult
    static func eliminar(_ prestamo: PrestamoHecho, en contexto: ModelContext) -> Bool {
        contexto.delete(prestamo)
        return guardar(contexto, "el borrado del préstamo")
    }

    /// Crea un préstamo y lo guarda. Sin nombre (o solo espacios) o con `prestado` de 0 o menos devuelve `nil` y
    /// no crea nada. El concepto puede ir vacío. La base no impide dos préstamos a la misma persona, y es válido.
    @discardableResult
    static func nuevo(aQuien: String, concepto: String, prestado: Int, en contexto: ModelContext) -> PrestamoHecho? {
        let nombre = aQuien.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !nombre.isEmpty, prestado > 0 else { return nil }

        let prestamo = PrestamoHecho()
        prestamo.aQuien = nombre
        prestamo.concepto = concepto.trimmingCharacters(in: .whitespacesAndNewlines)
        prestamo.prestado = prestado
        contexto.insert(prestamo)
        return guardar(contexto, "el préstamo") ? prestamo : nil
    }
}

/// Los números de arriba en Préstamos.
struct ResumenPrestamos: Equatable {
    /// Lo que todavía te deben.
    let teDeben: Int
    /// Lo que ya te pagaron, sin pasar de lo prestado en cada préstamo.
    let yaPagaron: Int

    static func calcular(_ prestamos: [PrestamoHecho]) -> ResumenPrestamos {
        ResumenPrestamos(
            teDeben: prestamos.reduce(0) { $0 + $1.saldo },
            yaPagaron: prestamos.reduce(0) { $0 + $1.pagado }
        )
    }

    /// Los que todavía deben algo primero, por nombre; los pagados completos, al final. Un orden fijo: la base no
    /// guarda cuál se creó primero.
    static func ordenar(_ prestamos: [PrestamoHecho]) -> [PrestamoHecho] {
        prestamos.sorted { a, b in
            let aPagado = a.saldo == 0
            let bPagado = b.saldo == 0
            if aPagado != bPagado { return bPagado }
            return a.aQuien.localizedCaseInsensitiveCompare(b.aQuien) == .orderedAscending
        }
    }
}

// MARK: - Textos

enum TextosAhorros {
    /// "US$ 800,50": los dólares siempre con sus dos centavos.
    static func dolares(_ centavos: Int) -> String {
        TextosCreditos.dolares(centavos, conCentavos: true)
    }

    /// "≈ $ 2.761.725": lo que valen esos dólares en pesos, con `Montos.usdACop`.
    static func equivalencia(centavos: Int, tasaUSD: Int = PatrimonioApp.tasaUSD) -> String {
        "≈ " + Montos.formato(Montos.usdACop(centavosUSD: centavos, tasa: tasaUSD))
    }

    /// "800,50": los dólares como se escriben para cambiarlos (sin símbolo ni puntos de miles), tal como los lee
    /// `Entrada.centavosUSD`.
    static func dolaresParaEditar(_ centavos: Int) -> String {
        let (unidades, resto) = centavos.quotientAndRemainder(dividingBy: 100)
        return "\(unidades),\(String(format: "%02ld", resto))"
    }

    static func tipo(_ tipo: TipoBien) -> String {
        switch tipo {
        case .vehiculo: "Vehículo"
        case .inmueble: "Inmueble"
        case .otro: "Otro"
        }
    }
}

enum TextosPrestamos {
    /// "Ha pagado $ 1.500.000 de $ 4.000.000", "Todavía no te ha pagado nada de $ 50.000" o, si ya no deben nada,
    /// "Pagado completo de $ 4.000.000".
    static func progreso(_ prestamo: PrestamoHecho) -> String {
        let prestado = Montos.formato(prestamo.prestado)
        if prestamo.saldo == 0 { return "Pagado completo de \(prestado)" }
        if prestamo.pagado == 0 { return "Todavía no te ha pagado nada de \(prestado)" }
        return "Ha pagado \(Montos.formato(prestamo.pagado)) de \(prestado)"
    }

    /// Lo que se le dice a la persona antes de eliminar un préstamo: sus abonos también se borran y ya no cuenta en el
    /// patrimonio.
    static func avisoAlEliminar(_ prestamo: PrestamoHecho) -> String {
        let abonos = (prestamo.abonos ?? []).count
        let conAbonos = switch abonos {
        case 0: ""
        case 1: " y su abono"
        default: " y sus \(abonos) abonos"
        }
        return "Se borra el préstamo\(conAbonos), y deja de contar en lo que te deben y en tu patrimonio. No se puede deshacer."
    }

    /// Para qué fue el préstamo, o "Sin detalle" si no se dijo.
    static func concepto(_ prestamo: PrestamoHecho) -> String {
        let concepto = prestamo.concepto.trimmingCharacters(in: .whitespacesAndNewlines)
        return concepto.isEmpty ? "Sin detalle" : concepto
    }

    /// La línea bajo "Plata prestada" en Ahorros: a quién todavía le toca pagar ("Papá", "Ana, Papá").
    static func resumenEnAhorros(_ prestamos: [PrestamoHecho]) -> String {
        guard !prestamos.isEmpty else { return "Aún no has prestado" }
        let pendientes = ResumenPrestamos.ordenar(prestamos).filter { $0.saldo > 0 }
        return pendientes.isEmpty ? "Todo está pagado" : pendientes.map(\.aQuien).joined(separator: ", ")
    }
}
