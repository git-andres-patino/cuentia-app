import CuentiaCore
import Foundation
import os
import SwiftData

/// Copia los datos con los que arranca la app (`DatosIniciales` y las 13 categorías) a la base de datos,
/// la primera vez que se abre. Todos los valores salen del núcleo; aquí no se escribe ninguna cifra.
enum Semilla {
    /// Carga los datos iniciales solo si todavía no hay una fila de `Preferencias`.
    ///
    /// El esquema no tiene unicidad (CloudKit no la admite), así que la base no evita duplicados:
    /// "ya se cargó" es "ya existe `Preferencias`", y `Preferencias` se guarda junto con todo lo demás en un
    /// solo `save()`, de modo que o están todas las filas o no hay ninguna. Llamarla de nuevo no hace nada.
    @MainActor
    static func cargarSiHaceFalta(_ contexto: ModelContext) throws {
        guard try contexto.fetchCount(FetchDescriptor<Preferencias>()) == 0 else { return }

        do {
            insertarPreferencias(en: contexto)
            insertarCategorias(en: contexto)
            insertarFijos(en: contexto)
            insertarCreditos(en: contexto)
            insertarAhorros(en: contexto)
            insertarPrestamos(en: contexto)
            insertarBienes(en: contexto)
            insertarPasos(en: contexto)
            try contexto.save()
        } catch {
            // Que no quede nada a medias en el contexto: un reintento empieza de cero.
            contexto.rollback()
            throw error
        }
    }

    // MARK: - Limpieza de lo que la semilla vieja sembró de más

    private static let registro = Logger(subsystem: "com.ejemplo.cuentia", category: "semilla")

    /// Pone al día los gastos fijos de una base ya instalada con la semilla vieja. Se puede repetir:
    ///
    /// - El fijo `vida` ("Seguro de vida Seguros Ejemplo", ≈ 200.000) no existe: Seguros Ejemplo es un solo pago mensual, el
    ///   plan de salud. Se borra con sus pagos (la relación es en cascada). Un movimiento que ese fijo había reconocido
    ///   vuelve a ser un gasto normal, para que su plata no desaparezca de Inicio.
    /// - Si `salud` conserva exactamente la regla vieja (tolerancia de 1 %), toma la de hoy (10 %), para que una subida
    ///   de la prima no la deje sin reconocer.
    /// - Internet subió de 110.000 a 130.000 y se reconoce solo por el texto: si el valor sigue en 110.000 pasa a 130.000, y
    ///   si la regla sigue siendo la vieja ("INTERNET HOGAR" con monto 110.000 ± 10 %) pasa a la de hoy (solo "INTERNET HOGAR").
    ///
    /// Lo que la persona ya cambió a mano (otra tolerancia, otro valor, otra regla) no se toca, ni los pagos del mes.
    /// No depende de `cargarSiHaceFalta` y se puede correr en cada arranque: sin nada viejo no hace nada (ni guarda).
    /// Todo va en un solo `save()`; si falla, `rollback()` y el error sube.
    @MainActor
    static func ponerAlDiaLosFijos(_ contexto: ModelContext) throws {
        do {
            var cambio = try quitarVida(en: contexto)
            for fijo in try contexto.fetch(FetchDescriptor<GastoFijo>()) {
                if actualizarSaludSiEsLaVieja(fijo) || actualizarInternetSiEsElViejo(fijo) { cambio = true }
            }
            if cambio { try contexto.save() }
        } catch {
            registro.error("No se pudo poner al día los gastos fijos: \(error)")
            contexto.rollback()
            throw error
        }
    }

    /// Borra el fijo `vida` (y sus pagos) y suelta los movimientos que había reconocido. No guarda.
    private static func quitarVida(en contexto: ModelContext) throws -> Bool {
        var cambio = false
        for fijo in try contexto.fetch(FetchDescriptor<GastoFijo>(predicate: #Predicate { $0.id == "vida" })) {
            contexto.delete(fijo)
            cambio = true
        }
        let fijoID: String? = "vida"
        for movimiento in try contexto.fetch(FetchDescriptor<Movimiento>(predicate: #Predicate { $0.fijoID == fijoID })) {
            movimiento.fijoID = nil
            if movimiento.clase == .gastoFijo { movimiento.clase = .gasto }
            cambio = true
        }
        return cambio
    }

    /// `salud` con la regla de la semilla vieja (tolerancia de 1 %) pasa a la de hoy.
    private static func actualizarSaludSiEsLaVieja(_ fijo: GastoFijo) -> Bool {
        guard fijo.id == "salud", let nueva = fijoInicial("salud")?.regla,
              fijo.reglaTexto == nueva.texto, fijo.reglaMonto == nueva.monto,
              fijo.tolerancia == 0.01, nueva.tolerancia != 0.01 else { return false }
        fijo.tolerancia = nueva.tolerancia
        return true
    }

    /// `internet` con el valor o la regla de la semilla vieja (110.000) pasa a los de hoy.
    private static func actualizarInternetSiEsElViejo(_ fijo: GastoFijo) -> Bool {
        guard fijo.id == "internet", let nuevo = fijoInicial("internet") else { return false }
        var cambio = false
        if fijo.valor == 110_000, nuevo.valor != 110_000 {
            fijo.valor = nuevo.valor
            cambio = true
        }
        if fijo.reglaTexto == "INTERNET HOGAR", fijo.reglaMonto == 110_000, fijo.tolerancia == 0.10, nuevo.regla.monto == nil {
            fijo.reglaMonto = nil
            cambio = true
        }
        return cambio
    }

    private static func fijoInicial(_ id: String) -> FijoInicial? {
        DatosIniciales.fijos.first { $0.id == id }
    }

    // MARK: - Café en una base que ya estaba instalada

    /// Agrega la categoría Café a una base instalada antes de que existiera, y pasa a ella los cafés que la regla de antes
    /// mandó a comida. Se puede repetir:
    ///
    /// - Si no hay una categoría con `id` `"cafe"`, la crea (`esPorDefecto`, con el orden de comida + 1) y sube un puesto
    ///   el orden de todas las que venían después, incluidas las que la persona creó. Si ya existe (una instalación
    ///   nueva, que la trae en `Categoria.porDefecto`, o una que la persona creó con ese mismo nombre), no hace nada.
    /// - **Solo en la corrida en que la crea**, pasa a Café los movimientos de comida cuyo comercio cumple `reglaCafe`, salvo
    ///   los que la persona ya enseñó con un alias que trae categoría. Así, un movimiento que después devuelva a comida a
    ///   mano no vuelve a moverse en el siguiente arranque.
    /// - Sin la categoría comida no hay lista de categorías todavía (la semilla no ha corrido): no crea nada, porque
    ///   `cargarSiHaceFalta` la trae completa y quedaría repetida.
    ///
    /// Todo va en un solo `save()`; si falla, `rollback()` y el error sube. Sin nada que hacer, no guarda.
    @MainActor
    static func ponerAlDiaCafe(_ contexto: ModelContext) throws {
        do {
            let categorias = try contexto.fetch(FetchDescriptor<CategoriaGuardada>())
            guard !categorias.contains(where: { $0.id == Categoria.cafe.id }),
                  let comida = categorias.first(where: { $0.id == Categoria.comida.id }) else { return }

            for categoria in categorias where categoria.orden > comida.orden { categoria.orden += 1 }
            let cafe = CategoriaGuardada()
            cafe.id = Categoria.cafe.id
            cafe.nombre = Categoria.cafe.nombre
            cafe.orden = comida.orden + 1
            cafe.esPorDefecto = true
            cafe.tope = DatosIniciales.topes.porCategoria[.cafe] ?? 0
            contexto.insert(cafe)

            try pasarCafesDeComidaACafe(en: contexto)
            try contexto.save()
        } catch {
            registro.error("No se pudo poner al día la categoría Café: \(error)")
            contexto.rollback()
            throw error
        }
    }

    /// Mueve a Café los movimientos de comida que cumplen `reglaCafe`, menos los de un comercio con alias que trae categoría.
    /// Mira el nombre igual que el `Categorizador`: `Texto.normalizar(comercioOriginal)`. No guarda.
    private static func pasarCafesDeComidaACafe(en contexto: ModelContext) throws {
        let regla = try NSRegularExpression(pattern: ReglaCategoria.reglaCafe.patron, options: [.caseInsensitive])
        let conCategoriaPropia = Set(
            try contexto.fetch(FetchDescriptor<AliasComercio>()).filter { $0.categoriaID != nil }.map(\.clave)
        )
        let comida = Categoria.comida.id
        for movimiento in try contexto.fetch(FetchDescriptor<Movimiento>(predicate: #Predicate { $0.categoriaID == comida })) {
            let clave = Texto.normalizar(movimiento.comercioOriginal)
            guard !conCategoriaPropia.contains(clave),
                  regla.firstMatch(in: clave, options: [], range: NSRange(clave.startIndex..., in: clave)) != nil
            else { continue }
            movimiento.categoriaID = Categoria.cafe.id
        }
    }

    private static func insertarPreferencias(en contexto: ModelContext) {
        let preferencias = Preferencias()
        preferencias.salario = DatosIniciales.salario
        preferencias.topes = DatosIniciales.topes
        contexto.insert(preferencias)
    }

    private static func insertarCategorias(en contexto: ModelContext) {
        for (orden, categoria) in Categoria.porDefecto.enumerated() {
            let guardada = CategoriaGuardada()
            guardada.id = categoria.id
            guardada.nombre = categoria.nombre
            guardada.orden = orden
            guardada.esPorDefecto = true
            guardada.tope = DatosIniciales.topes.porCategoria[categoria] ?? 0
            contexto.insert(guardada)
        }
    }

    private static func insertarFijos(en contexto: ModelContext) {
        for (orden, inicial) in DatosIniciales.fijos.enumerated() {
            let fijo = GastoFijo()
            fijo.id = inicial.id
            fijo.nombre = inicial.nombre
            fijo.valor = inicial.valor
            fijo.dia = inicial.dia
            fijo.reglaTexto = inicial.regla.texto
            fijo.reglaMonto = inicial.regla.monto
            fijo.tolerancia = inicial.regla.tolerancia
            fijo.entraEnTopeTotal = inicial.entraEnTopeTotal
            fijo.orden = orden
            contexto.insert(fijo)
        }
    }

    private static func insertarCreditos(en contexto: ModelContext) {
        for (orden, inicial) in DatosIniciales.creditos.enumerated() {
            let credito = Credito()
            credito.nombre = inicial.nombre
            credito.entidad = inicial.entidad
            credito.tipo = inicial.tipo
            credito.saldo = inicial.saldo
            credito.saldoUSDCentavos = inicial.saldoUSDCentavos
            credito.cuota = inicial.cuota
            credito.tasaEA = inicial.tasaEA
            credito.cuotasTotales = inicial.cuotasTotales
            credito.cuotasPagadas = inicial.cuotasPagadas
            credito.diaPago = inicial.diaPago
            credito.cupo = inicial.cupo
            credito.orden = orden
            contexto.insert(credito)
        }
    }

    private static func insertarAhorros(en contexto: ModelContext) {
        for (orden, inicial) in DatosIniciales.ahorros.enumerated() {
            let cuenta = CuentaAhorro()
            cuenta.nombre = inicial.nombre
            cuenta.moneda = inicial.moneda
            // Pesos si la moneda es COP, centavos de dólar si es USD: tal como viene del núcleo.
            cuenta.saldo = inicial.saldo
            cuenta.manual = inicial.manual
            cuenta.orden = orden
            contexto.insert(cuenta)
        }
    }

    private static func insertarPrestamos(en contexto: ModelContext) {
        for inicial in DatosIniciales.prestamos {
            let prestamo = PrestamoHecho()
            prestamo.aQuien = inicial.aQuien
            prestamo.concepto = inicial.concepto
            prestamo.prestado = inicial.prestado
            contexto.insert(prestamo)
            for dato in inicial.abonos {
                let abono = Abono()
                abono.fecha = dato.fecha
                abono.valor = dato.valor
                abono.como = dato.como
                abono.prestamo = prestamo
                contexto.insert(abono)
            }
        }
    }

    private static func insertarBienes(en contexto: ModelContext) {
        for inicial in DatosIniciales.bienes {
            let bien = Bien()
            bien.nombre = inicial.nombre
            bien.tipo = inicial.tipo
            bien.valor = inicial.valor
            contexto.insert(bien)
        }
    }

    private static func insertarPasos(en contexto: ModelContext) {
        for (orden, inicial) in DatosIniciales.pasos.enumerated() {
            let paso = PasoPlan()
            paso.titulo = inicial.titulo
            paso.detalle = inicial.detalle
            paso.impactoMensual = inicial.impactoMensual
            paso.orden = orden
            contexto.insert(paso)
        }
    }
}
