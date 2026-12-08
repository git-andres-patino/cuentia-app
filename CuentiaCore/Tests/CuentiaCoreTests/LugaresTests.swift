import Testing
import Foundation
@testable import CuentiaCore

@Suite struct LugaresTests {
    private func lugar(_ nombre: String, _ tipo: TipoLugar, _ metros: Double) -> LugarCercano {
        LugarCercano(nombre: nombre, tipo: tipo, distanciaMetros: metros)
    }

    // MARK: categoría según el lugar

    @Test func cafeCercanoVuelveCafe() {
        let r = CategoriaPorLugar.ajustar(.otros, tieneAlias: false, lugares: [lugar("Café Central", .cafe, 25)])
        #expect(r.categoria == .cafe)
        #expect(r.lugar == "Café Central")
    }

    @Test func cafeCercanoVuelveCafeTambienDesdeComida() {
        let r = CategoriaPorLugar.ajustar(.comida, tieneAlias: false, lugares: [lugar("Café Central", .cafe, 25)])
        #expect(r.categoria == .cafe)
        #expect(r.lugar == "Café Central")
    }

    @Test func elLugarNoPisaUnAlias() {
        let r = CategoriaPorLugar.ajustar(.otros, tieneAlias: true, lugares: [lugar("Café Central", .cafe, 25)])
        #expect(r.categoria == .otros)
        #expect(r.lugar == "Café Central")
    }

    @Test func elLugarNoCambiaUnaDrogueria() {
        let r = CategoriaPorLugar.ajustar(.salud, tieneAlias: false, lugares: [lugar("Café Central", .cafe, 20)])
        #expect(r.categoria == .salud)
        #expect(r.lugar == "Café Central")
    }

    @Test func cafeLejosNoCuenta() {
        let r = CategoriaPorLugar.ajustar(.otros, tieneAlias: false, lugares: [lugar("Café Central", .cafe, 90)])
        #expect(r.categoria == .otros)
        #expect(r.lugar == "Café Central")
    }

    @Test func sinLugaresNoCambiaNada() {
        let r = CategoriaPorLugar.ajustar(.comida, tieneAlias: false, lugares: [])
        #expect(r.categoria == .comida)
        #expect(r.lugar == nil)
    }

    @Test func masDeCientoCincuentaMetrosNoDaLugar() {
        let r = CategoriaPorLugar.ajustar(.otros, tieneAlias: false, lugares: [lugar("Café Central", .cafe, 151)])
        #expect(r.categoria == .otros)
        #expect(r.lugar == nil)
    }

    @Test func losLimitesDeDistanciaSonInclusivos() {
        let en60 = CategoriaPorLugar.ajustar(.otros, tieneAlias: false, lugares: [lugar("Café Central", .cafe, 60)])
        #expect(en60.categoria == .cafe)
        let en61 = CategoriaPorLugar.ajustar(.otros, tieneAlias: false, lugares: [lugar("Café Central", .cafe, 61)])
        #expect(en61.categoria == .otros)
        let en150 = CategoriaPorLugar.ajustar(.otros, tieneAlias: false, lugares: [lugar("Café Central", .cafe, 150)])
        #expect(en150.lugar == "Café Central")
    }

    @Test func decideElLugarMasCercanoNoElCafe() {
        // El restaurante está más cerca que el café: el café no manda y el lugar sugerido es el restaurante.
        let lugares = [lugar("Café Central", .cafe, 50), lugar("Asadero Brasa", .restaurante, 20)]
        let r = CategoriaPorLugar.ajustar(.comida, tieneAlias: false, lugares: lugares)
        #expect(r.categoria == .comida)
        #expect(r.lugar == "Asadero Brasa")
    }

    @Test func elCafeMasCercanoGanaAunqueVengaDespues() {
        let lugares = [lugar("Asadero Brasa", .restaurante, 40), lugar("Café Central", .cafe, 15)]
        let r = CategoriaPorLugar.ajustar(.otros, tieneAlias: false, lugares: lugares)
        #expect(r.categoria == .cafe)
        #expect(r.lugar == "Café Central")
    }

    // MARK: distancia

    @Test func laDistanciaEntreDosPuntosEsLaDelGranCirculo() {
        // 0,01° de latitud son 1.111,95 m con radio terrestre de 6.371.000 m.
        let d = Distancia.metros(latitud1: 4.65, longitud1: -74.05, latitud2: 4.66, longitud2: -74.05)
        #expect(abs(d - 1_111.95) < 0.5)
        #expect(Distancia.metros(latitud1: 4.65, longitud1: -74.05, latitud2: 4.65, longitud2: -74.05) == 0)
    }

    // MARK: zonas de gasto

    private func punto(_ latitud: Double, _ longitud: Double, _ monto: Pesos, _ nombre: String) -> PuntoDeGasto {
        PuntoDeGasto(latitud: latitud, longitud: longitud, monto: monto, nombre: nombre)
    }

    @Test func zonasAgrupanYOrdenan() {
        // Tres puntos a menos de 30 m entre sí (0,0001° ≈ 11 m) y uno a unos 2 km (0,018° ≈ 2.001 m).
        let puntos = [
            punto(4.6500, -74.0500, 10_000, "Café A"),
            punto(4.6501, -74.0500, 10_000, "Café A"),
            punto(4.6502, -74.0500, 10_000, "Café B"),
            punto(4.6680, -74.0500, 50_000, "Tienda C")
        ]
        let zonas = ZonasDeGasto.agrupar(puntos)
        #expect(zonas.count == 2)
        #expect(zonas[0].total == 50_000)
        #expect(zonas[0].cantidad == 1)
        #expect(zonas[0].nombre == "Tienda C")
        #expect(zonas[1].total == 30_000)
        #expect(zonas[1].cantidad == 3)
        #expect(zonas[1].nombre == "Café A")
    }

    @Test func sinPuntosNoHayZonas() {
        #expect(ZonasDeGasto.agrupar([]).isEmpty)
    }

    @Test func laZonaQuedaEnElPrimerPunto() {
        let zonas = ZonasDeGasto.agrupar([
            punto(4.6500, -74.0500, 10_000, "Café A"),
            punto(4.6501, -74.0501, 20_000, "Café A")
        ])
        #expect(zonas.count == 1)
        #expect(zonas[0].latitud == 4.6500)
        #expect(zonas[0].longitud == -74.0500)
    }

    @Test func enUnEmpateDeNombresGanaElPrimero() {
        let zonas = ZonasDeGasto.agrupar([
            punto(4.6500, -74.0500, 10_000, "Café B"),
            punto(4.6501, -74.0500, 10_000, "Café A"),
            punto(4.6502, -74.0500, 10_000, "Café A"),
            punto(4.6503, -74.0500, 10_000, "Café B")
        ])
        #expect(zonas.count == 1)
        #expect(zonas[0].nombre == "Café B")
    }

    @Test func elCentroEsElPrimerPuntoNoElUltimoQueEntro() {
        // B está a ~89 m de A (entra), C está a ~89 m de B pero a ~178 m de A: es otra zona.
        let zonas = ZonasDeGasto.agrupar([
            punto(4.6500, -74.0500, 10_000, "A"),
            punto(4.6508, -74.0500, 10_000, "B"),
            punto(4.6516, -74.0500, 10_000, "C")
        ])
        #expect(zonas.count == 2)
        #expect(zonas.contains { $0.cantidad == 2 && $0.nombre == "A" })
        #expect(zonas.contains { $0.cantidad == 1 && $0.nombre == "C" })
    }

    @Test func elRadioSePuedeCambiar() {
        let puntos = [
            punto(4.6500, -74.0500, 10_000, "A"),
            punto(4.6508, -74.0500, 10_000, "B")
        ]
        #expect(ZonasDeGasto.agrupar(puntos, radioMetros: 50).count == 2)
        #expect(ZonasDeGasto.agrupar(puntos, radioMetros: 100).count == 1)
    }

    @Test func zonasConElMismoTotalConservanElOrdenDeLlegada() {
        let zonas = ZonasDeGasto.agrupar([
            punto(4.6500, -74.0500, 10_000, "Primera"),
            punto(4.6680, -74.0500, 10_000, "Segunda")
        ])
        #expect(zonas.map(\.nombre) == ["Primera", "Segunda"])
    }
}
