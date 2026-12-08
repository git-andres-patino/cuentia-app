import CuentiaCore
import Foundation
import SwiftData
import Testing
@testable import Cuentia

@Suite @MainActor struct GastoPorCategoriaTests {
    private func contenedor() throws -> ModelContainer {
        try ModelContainer(
            for: Schema(Esquema.modelos),
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
    }

    private func fecha(_ año: Int, _ mes: Int, _ dia: Int) -> Date {
        Bogota.calendario.date(from: DateComponents(year: año, month: mes, day: dia, hour: 12))!
    }

    private func gasto(
        _ monto: Int, _ categoria: String, _ medio: Medio = .credito, clase: Clase = .gasto, el dia: Date
    ) -> Movimiento {
        let m = Movimiento()
        m.monto = monto
        m.categoriaID = categoria
        m.medio = medio
        m.clase = clase
        m.fecha = dia
        return m
    }

    /// Un contenedor con las 13 categorías y los topes del núcleo (comida 600.000, suscripciones 370.000…),
    /// y las categorías por orden. El contenedor tiene que seguir vivo mientras se usan las categorías:
    /// cada prueba lo guarda en una constante hasta el final.
    private func conSemilla(conMascotas: Bool = false) throws -> (contenedor: ModelContainer, categorias: [CategoriaGuardada]) {
        let contenedor = try contenedor()
        let contexto = contenedor.mainContext
        try Semilla.cargarSiHaceFalta(contexto)
        if conMascotas { _ = try GestorCategorias.crear(nombre: "Mascotas", en: contexto) }
        let categorias = try contexto.fetch(FetchDescriptor<CategoriaGuardada>(sortBy: [SortDescriptor(\.orden)]))
        return (contenedor, categorias)
    }

    @Test func sumaElMesPorCategoriaYOrdenaDeMayorAMenor() throws {
        let (contenedor, categorias) = try conSemilla(conMascotas: true)
        let topes = try #require(try contenedor.mainContext.fetch(FetchDescriptor<Preferencias>()).first).topes
        let movimientos = [
            gasto(500_000, "comida", el: fecha(2026, 12, 2)),
            gasto(421_094, "comida", .debito, el: fecha(2026, 12, 5)),
            gasto(767_710, "mercado", el: fecha(2026, 12, 3)),
            gasto(268_999, "suscripciones", el: fecha(2026, 12, 1))
        ]

        let r = GastoPorCategoria.calcular(
            movimientos: movimientos, categorias: categorias, topes: topes, hoy: fecha(2026, 12, 6)
        )

        #expect(r.total == 921_094 + 767_710 + 268_999)
        #expect(r.conGasto.map(\.id) == ["comida", "mercado", "suscripciones"])
        #expect(r.conGasto.map(\.gastado) == [921_094, 767_710, 268_999])
        #expect(r.conGasto.map(\.nombre) == ["Comida y restaurantes", "Mercado", "Suscripciones"])
        withExtendedLifetime(contenedor) {}
    }

    @Test func soloCuentaElMesDeHoyYLosGastos() throws {
        let (contenedor, categorias) = try conSemilla()
        let movimientos = [
            gasto(100_000, "comida", el: fecha(2026, 12, 2)),
            gasto(999_000, "comida", el: fecha(2026, 11, 30)),
            gasto(1_500_000, "otros", .debito, clase: .entreCuentas, el: fecha(2026, 12, 4)),
            gasto(500_000, "mercado", clase: .prestamo, el: fecha(2026, 12, 4)),
            gasto(60_000, "transporte", clase: .noEsMio, el: fecha(2026, 12, 4)),
            gasto(3_000_000, "otros", .debito, clase: .ingreso, el: fecha(2026, 12, 4))
        ]

        let r = GastoPorCategoria.calcular(
            movimientos: movimientos, categorias: categorias, topes: Topes(), hoy: fecha(2026, 12, 6)
        )

        #expect(r.total == 100_000)
        #expect(r.conGasto.map(\.id) == ["comida"])
        withExtendedLifetime(contenedor) {}
    }

    @Test func lasCategoriasSinGastoQuedanAparteIncluidasLasPropias() throws {
        let (contenedor, categorias) = try conSemilla(conMascotas: true)

        let r = GastoPorCategoria.calcular(
            movimientos: [gasto(10_000, "mercado", el: fecha(2026, 12, 2))],
            categorias: categorias, topes: Topes(), hoy: fecha(2026, 12, 6)
        )

        #expect(r.conGasto.map(\.id) == ["mercado"])
        #expect(r.sinGasto.count == 13)
        // Van en el orden de la lista, y la propia al final.
        #expect(r.sinGasto.first?.id == "comida")
        #expect(r.sinGasto.last?.id == "mascotas")
        #expect(r.sinGasto.last?.esPorDefecto == false)
        #expect(r.sinGasto.allSatisfy { $0.gastado == 0 })
        withExtendedLifetime(contenedor) {}
    }

    @Test func elTopeSaleDeLaCategoriaYMarcaLasQueSePasan() throws {
        let (contenedor, categorias) = try conSemilla()
        let movimientos = [
            gasto(921_094, "comida", el: fecha(2026, 12, 2)),
            gasto(268_999, "suscripciones", el: fecha(2026, 12, 1)),
            gasto(767_710, "mercado", el: fecha(2026, 12, 3)),
            gasto(300_000, "ropa", el: fecha(2026, 12, 3))
        ]

        let r = GastoPorCategoria.calcular(
            movimientos: movimientos, categorias: categorias, topes: Topes(), hoy: fecha(2026, 12, 6)
        )

        let porID = Dictionary(uniqueKeysWithValues: r.conGasto.map { ($0.id, $0) })
        #expect(porID["comida"]?.tope == 600_000)
        #expect(porID["comida"]?.excedido == true)
        #expect(porID["comida"]?.exceso == 321_094)
        #expect(porID["suscripciones"]?.excedido == false)
        // Sin tope nunca se pasa.
        #expect(porID["mercado"]?.tope == 0)
        #expect(porID["mercado"]?.excedido == false)
        // Gastar justo el tope no es pasarse.
        #expect(porID["ropa"]?.tope == 300_000)
        #expect(porID["ropa"]?.excedido == false)
        #expect(r.excedidas == 1)
        withExtendedLifetime(contenedor) {}
    }

    @Test func laNotaDiceSiVaBienSePasaOQueNoHayTope() {
        func fila(_ gastado: Int, tope: Int) -> FilaCategoria {
            FilaCategoria(id: "x", nombre: "X", gastado: gastado, tope: tope, esPorDefecto: true)
        }

        #expect(GastoPorCategoria.nota(fila(921_094, tope: 600_000)) == "Tope $ 600.000 · te pasas por $ 321.094")
        #expect(GastoPorCategoria.nota(fila(268_999, tope: 370_000)) == "Tope $ 370.000 · vas bien")
        #expect(GastoPorCategoria.nota(fila(300_000, tope: 300_000)) == "Tope $ 300.000 · vas bien")
        #expect(GastoPorCategoria.nota(fila(0, tope: 150_000)) == "Tope $ 150.000 · vas bien")
        #expect(GastoPorCategoria.nota(fila(767_710, tope: 0)) == "Sin tope")
    }

    @Test func unaCategoriaDeLosMovimientosQueYaNoEstaSigueSumandoAlTotal() throws {
        let (contenedor, categorias) = try conSemilla()

        let r = GastoPorCategoria.calcular(
            movimientos: [gasto(30_000, "borrada", el: fecha(2026, 12, 2))],
            categorias: categorias, topes: Topes(), hoy: fecha(2026, 12, 6)
        )

        #expect(r.total == 30_000)
        #expect(r.conGasto.isEmpty)
        withExtendedLifetime(contenedor) {}
    }
}
