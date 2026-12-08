import CuentiaCore
import Foundation
import Testing
@testable import Cuentia

/// El mapa de dónde se compra y el lugar dentro del movimiento ("¿Fue aquí?").
@Suite @MainActor struct MapaAppTests {
    /// Una fecha a partir de sus componentes en Bogotá.
    private func fecha(_ año: Int, _ mes: Int, _ dia: Int, _ hora: Int = 12, _ minuto: Int = 0) -> Date {
        Bogota.calendario.date(from: DateComponents(year: año, month: mes, day: dia, hour: hora, minute: minuto))!
    }

    /// "Hoy" en estas pruebas: 6 de diciembre de 2026, en Bogotá.
    private var diciembre: Date { fecha(2026, 12, 6) }

    /// Un movimiento con ubicación (cerca del centro de la ciudad) salvo que se diga otra cosa.
    private func movimiento(
        _ comercio: String = "CAFE CENTRAL SAS",
        lugar: String? = nil,
        monto: Int = 12_000,
        clase: Clase = .gasto,
        latitud: Double? = 4.6097,
        longitud: Double? = -74.0817,
        el dia: Date? = nil
    ) -> Movimiento {
        let m = Movimiento()
        m.comercioOriginal = comercio
        m.comercioMostrado = comercio
        m.lugarCercano = lugar
        m.monto = monto
        m.clase = clase
        m.latitud = latitud
        m.longitud = longitud
        m.ubicacionRaw = latitud == nil ? nil : "exacta"
        m.fecha = dia ?? fecha(2026, 12, 3)
        return m
    }

    // MARK: Los puntos del mes

    @Test func puntosSoloGastosDelMesConUbicacion() {
        let valido = movimiento("Éxito Centro", monto: 87_000, el: fecha(2026, 12, 4))
        let sinUbicacion = movimiento("Rappi", latitud: nil, longitud: nil, el: fecha(2026, 12, 4))
        let entreCuentas = movimiento("Traslado a mi ahorro", clase: .entreCuentas, el: fecha(2026, 12, 4))
        let delMesPasado = movimiento("Éxito Centro", el: fecha(2026, 11, 28))

        let puntos = MapaApp.puntos([valido, sinUbicacion, entreCuentas, delMesPasado], mes: diciembre)

        #expect(puntos.count == 1)
        #expect(puntos.first?.nombre == "Éxito Centro")
        #expect(puntos.first?.monto == 87_000)
        #expect(puntos.first?.latitud == 4.6097)
        #expect(puntos.first?.longitud == -74.0817)
    }

    @Test func soloLosGastosCuentan() {
        let clases: [Clase] = [.gasto, .ingreso, .entreCuentas, .prestamo, .noEsMio]
        let todos = clases.map { movimiento("Sitio \($0.rawValue)", clase: $0) }

        let puntos = MapaApp.puntos(todos, mes: diciembre)

        #expect(puntos.map(\.nombre) == ["Sitio gasto"])
    }

    @Test func unaCoordenadaSolaNoAlcanza() {
        let soloLatitud = movimiento("A medias", latitud: 4.6, longitud: nil)
        let soloLongitud = movimiento("A medias también", latitud: nil, longitud: -74.0)

        #expect(MapaApp.puntos([soloLatitud, soloLongitud], mes: diciembre).isEmpty)
    }

    @Test func elMesEsElDeBogotaNoElDeUTC() {
        // 30 de noviembre, 11:30 p. m. en Bogotá: ya es 1 de diciembre en UTC, pero el gasto es de noviembre.
        let finDeNoviembre = movimiento("Noche de noviembre", el: fecha(2026, 11, 30, 23, 30))
        // 1 de diciembre, 12:30 a. m. en Bogotá: es de diciembre.
        let inicioDeDiciembre = movimiento("Madrugada de diciembre", el: fecha(2026, 12, 1, 0, 30))
        let todos = [finDeNoviembre, inicioDeDiciembre]

        #expect(MapaApp.puntos(todos, mes: diciembre).map(\.nombre) == ["Madrugada de diciembre"])
        #expect(MapaApp.puntos(todos, mes: fecha(2026, 11, 15)).map(\.nombre) == ["Noche de noviembre"])
    }

    @Test func elMesVaDesdeElPrimeroHastaElUltimoDia() {
        let primero = movimiento("Primero", el: fecha(2026, 12, 1, 0, 0))
        let ultimo = movimiento("Último", el: fecha(2026, 12, 31, 23, 59))
        let enero = movimiento("Enero", el: fecha(2027, 1, 1, 0, 0))

        #expect(MapaApp.puntos([primero, ultimo, enero], mes: diciembre).map(\.nombre) == ["Primero", "Último"])
    }

    // MARK: El nombre

    @Test func nombreUsaElLugar() {
        let m = movimiento("CAFE CENTRAL SAS", lugar: "Café Central")

        #expect(MapaApp.nombre(m) == "Café Central")
        #expect(MapaApp.puntos([m], mes: diciembre).first?.nombre == "Café Central")
    }

    @Test func sinLugarElNombreEsElDelComercio() {
        #expect(MapaApp.nombre(movimiento("CAFE CENTRAL SAS", lugar: nil)) == "CAFE CENTRAL SAS")
        // Un lugar vacío es como no tenerlo.
        #expect(MapaApp.nombre(movimiento("CAFE CENTRAL SAS", lugar: "  ")) == "CAFE CENTRAL SAS")
    }

    @Test func sinNombreMostradoSeUsaElDelBanco() {
        let m = movimiento("CAFE CENTRAL SAS")
        m.comercioMostrado = ""

        #expect(MapaApp.nombre(m) == "CAFE CENTRAL SAS")
    }

    // MARK: Las zonas

    @Test func lasZonasSonLasCincoDondeMasSeGasta() {
        // Siete sitios a más de 1 km uno del otro: 10.000, 20.000 ... 70.000.
        let siete = (1...7).map { i in
            movimiento(
                "Sitio \(i)", monto: i * 10_000,
                latitud: 4.60 + Double(i) * 0.02, longitud: -74.08
            )
        }

        let zonas = MapaApp.zonas(siete, mes: diciembre)

        #expect(zonas.count == 5)
        #expect(zonas.map(\.nombre) == ["Sitio 7", "Sitio 6", "Sitio 5", "Sitio 4", "Sitio 3"])
        #expect(zonas.map(\.total) == [70_000, 60_000, 50_000, 40_000, 30_000])
    }

    @Test func lasComprasCercanasSeJuntanEnUnaZona() {
        // Dos compras en el mismo café (unos 20 m una de otra) y otra lejos.
        let cafe1 = movimiento("CAFE CENTRAL SAS", lugar: "Café Central", monto: 14_000, latitud: 4.6097, longitud: -74.0817)
        let cafe2 = movimiento("CAFE CENTRAL SAS", lugar: "Café Central", monto: 9_000, latitud: 4.6098, longitud: -74.0818)
        let lejos = movimiento("Éxito Centro", monto: 20_000, latitud: 4.6460, longitud: -74.1007)

        let zonas = MapaApp.zonas([cafe1, lejos, cafe2], mes: diciembre)

        // Juntas pesan más ($ 23.000) que la compra suelta de $ 20.000.
        #expect(zonas.count == 2)
        #expect(zonas[0].nombre == "Café Central")
        #expect(zonas[0].total == 23_000)
        #expect(zonas[0].cantidad == 2)
        #expect(zonas[1].nombre == "Éxito Centro")
        #expect(zonas[1].total == 20_000)
        #expect(zonas[1].cantidad == 1)
    }

    @Test func lasComprasSalenDeLaMasViejaALaMasNueva() {
        let tercera = movimiento("Tercera", el: fecha(2026, 12, 20))
        let primera = movimiento("Primera", el: fecha(2026, 12, 2))
        let segunda = movimiento("Segunda", el: fecha(2026, 12, 10))

        #expect(MapaApp.delMes([tercera, primera, segunda], mes: diciembre).map(MapaApp.nombre) == ["Primera", "Segunda", "Tercera"])
    }

    @Test func lasZonasSoloMiranElMesElegido() {
        let deDiciembre = movimiento("Diciembre", el: fecha(2026, 12, 2))
        let deNoviembre = movimiento("Noviembre", el: fecha(2026, 11, 2))

        #expect(MapaApp.zonas([deDiciembre, deNoviembre], mes: diciembre).map(\.nombre) == ["Diciembre"])
        #expect(MapaApp.zonas([deNoviembre], mes: diciembre).isEmpty)
    }

    // MARK: Textos y reglas de la pantalla

    @Test func elTextoDeCuandoNoHayUbicacionesEsElDelDiseno() {
        #expect(
            MapaApp.textoSinUbicaciones
                == "Todavía no hay compras con ubicación. Llegan con el atajo del SMS."
        )
    }

    @Test func comprasEnSingularYPlural() {
        #expect(MapaApp.compras(1) == "1 compra")
        #expect(MapaApp.compras(2) == "2 compras")
        #expect(MapaApp.compras(12) == "12 compras")
    }

    @Test func elMarcadorEsDeAlertaPasadosDoscientosMil() {
        #expect(!MapaApp.esMontoAlto(199_999))
        #expect(!MapaApp.esMontoAlto(200_000))
        #expect(MapaApp.esMontoAlto(200_001))
    }

    @Test func laEtiquetaDiceSiLaUbicacionEsExacta() {
        #expect(MapaApp.etiquetaUbicacion("exacta") == "Ubicación exacta")
        #expect(MapaApp.etiquetaUbicacion("aproximada") == "Ubicación aproximada")
        // Si no se sabe, no se promete precisión.
        #expect(MapaApp.etiquetaUbicacion(nil) == "Ubicación aproximada")
        #expect(MapaApp.etiquetaUbicacion("otra cosa") == "Ubicación aproximada")
    }

    // MARK: El selector de mes

    @Test func elSelectorSeMueveDeMesEnMes() {
        #expect(mesClave(MapaApp.desplazar(diciembre, meses: -1)) == "2026-11")
        #expect(mesClave(MapaApp.desplazar(diciembre, meses: 1)) == "2027-01")
        #expect(mesClave(MapaApp.desplazar(diciembre, meses: 0)) == "2026-12")
    }

    @Test func elSelectorNoSePasaDeMesConUnDia31() {
        let finDeEnero = fecha(2026, 1, 31)

        #expect(mesClave(MapaApp.desplazar(finDeEnero, meses: 1)) == "2026-02")
        #expect(mesClave(MapaApp.desplazar(finDeEnero, meses: -1)) == "2025-12")
        #expect(mesClave(MapaApp.desplazar(fecha(2026, 3, 31), meses: -1)) == "2026-02")
    }

    @Test func noSePuedeAvanzarMasAllaDelMesDeHoy() {
        #expect(!MapaApp.sePuedeAvanzar(desde: diciembre, hoy: diciembre))
        #expect(!MapaApp.sePuedeAvanzar(desde: fecha(2027, 1, 10), hoy: diciembre))
        #expect(MapaApp.sePuedeAvanzar(desde: fecha(2026, 11, 10), hoy: diciembre))
        #expect(MapaApp.sePuedeAvanzar(desde: fecha(2025, 12, 10), hoy: diciembre))
    }

    // MARK: "¿Fue aquí?"

    @Test func sugiereElLugarSiEsDistintoDelComercio() {
        let m = movimiento("CAFE CENTRAL SAS", lugar: "Café Central")

        #expect(MapaApp.sugerencia(para: m, escrito: "CAFE CENTRAL SAS") == "Café Central")
        #expect(MapaApp.textoDelBotonFueAqui("Café Central") == "¿Fue aquí? Usar «Café Central»")
    }

    @Test func noSugiereSiElLugarYaEsElComercio() {
        let igual = movimiento("Café Central", lugar: "Café Central")
        let conEspacios = movimiento("Café Central", lugar: " Café Central ")

        #expect(MapaApp.sugerencia(para: igual, escrito: "Café Central") == nil)
        #expect(MapaApp.sugerencia(para: conEspacios, escrito: "Café Central") == nil)
    }

    @Test func noSugiereSinLugar() {
        #expect(MapaApp.sugerencia(para: movimiento("CAFE CENTRAL SAS", lugar: nil), escrito: "CAFE CENTRAL SAS") == nil)
        #expect(MapaApp.sugerencia(para: movimiento("CAFE CENTRAL SAS", lugar: ""), escrito: "CAFE CENTRAL SAS") == nil)
        #expect(MapaApp.sugerencia(para: movimiento("CAFE CENTRAL SAS", lugar: "   "), escrito: "CAFE CENTRAL SAS") == nil)
    }

    @Test func dejaDeSugerirCuandoElNombreEscritoYaEsElLugar() {
        let m = movimiento("CAFE CENTRAL SAS", lugar: "Café Central")

        // La persona tocó el botón (o lo escribió ella): ya no hace falta.
        #expect(MapaApp.sugerencia(para: m, escrito: "Café Central") == nil)
        #expect(MapaApp.sugerencia(para: m, escrito: "  Café Central ") == nil)
        // Si escribió otra cosa, se puede cambiar de idea.
        #expect(MapaApp.sugerencia(para: m, escrito: "Mi café") == "Café Central")
    }

    @Test func sugiereAunqueSoloCambieLaMayuscula() {
        // El banco escribe todo en mayúsculas; el nombre de Mapas viene bien escrito y vale la pena adoptarlo.
        let m = movimiento("RESTAURANTE EJEMPLO", lugar: "Restaurante Ejemplo")

        #expect(MapaApp.sugerencia(para: m, escrito: "RESTAURANTE EJEMPLO") == "Restaurante Ejemplo")
    }
}
