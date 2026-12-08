import AppIntents
import CoreLocation
import CuentiaCore
import Foundation
import MapKit
import SwiftData
import Testing
@testable import Cuentia

/// Lo que dice el atajo del SMS y lo que muestra la pantalla "Captura automática".
@Suite struct CapturaTextosTests {
    // MARK: Lo que contesta el atajo

    @Test func unMovimientoNuevoDiceElMontoElComercioYElNombreDeLaCategoria() {
        let dialogo = TextosCaptura.dialogo(.nuevo(comercio: "RESTAURANTE EJEMPLO", monto: 24_800, categoria: "Café"))
        #expect(dialogo == "Anoté $ 24.800 en RESTAURANTE EJEMPLO (Café).")
    }

    @Test func unAvisoQueYaEstabaDiceQueSoloSeCompleto() {
        #expect(TextosCaptura.dialogo(.completado(comercio: "RESTAURANTE EJEMPLO")) == "Ya lo tenía: completé RESTAURANTE EJEMPLO.")
    }

    @Test func unAvisoSinCompraNoAnotaNada() {
        #expect(TextosCaptura.dialogo(.ignorado) == "Aviso sin compra: no anoté nada.")
    }

    @Test func unAvisoQueNoSeEntiendeNoAnotaNada() {
        #expect(TextosCaptura.dialogo(.noLeido) == "No entendí el aviso; no anoté nada.")
    }

    // MARK: Los pasos de la guía

    @Test func laGuiaSigueElFlujoDeAtajosEnEspanol() {
        let pasos = TextosCaptura.pasos
        #expect(pasos.count == 5)
        // 1. Pestaña Automatización, el +, "Crear automatización personal" si aparece, y Mensaje.
        #expect(pasos[0].contains("**Automatización**"))
        #expect(pasos[0].contains("**+**"))
        #expect(pasos[0].contains("**Crear automatización personal**"))
        #expect(pasos[0].contains("**Mensaje**"))
        // 2. Lo que contiene, ejecutar inmediatamente, sin notificar (con la salida si no se puede) y Siguiente.
        #expect(pasos[1].contains("**Bancolombia**"))
        #expect(pasos[1].contains("**Ejecutar inmediatamente**"))
        #expect(pasos[1].contains("**Notificar al ejecutar**"))
        #expect(pasos[1].contains("**Siguiente**"))
        #expect(pasos[1].contains("Atajos mostrará su propio aviso"))
        // 3 y 4. Las dos acciones.
        #expect(pasos[2].contains("**Agregar acción**"))
        #expect(pasos[2].contains("**Obtener ubicación actual**"))
        #expect(pasos[3].contains("**Entrada del atajo**"))
        #expect(pasos[3].contains("**Ubicación actual**"))
        // 5. Siguiente y Listo.
        #expect(pasos[4].contains("**Siguiente**"))
        #expect(pasos[4].contains("**Listo**"))
    }

    @Test func laGuiaNombraLaAccionComoSeLlamaEnAtajos() {
        let accion = String(localized: RegistrarMensajeIntent.title)
        #expect(TextosCaptura.pasos[3].contains("**\(accion)**"))
    }

    // MARK: La vista previa de "Probar un aviso"

    @Test func laVistaPreviaDeUnaCompraDiceElMontoElComercioYLaCategoria() {
        let texto = TextosCaptura.vistaPrevia(SoporteDeCaptura.aviso("RESTAURANTE EJEMPLO"))
        #expect(texto.contains("$ 24.800"))
        #expect(texto.contains("RESTAURANTE EJEMPLO"))
        #expect(texto == "Leí una compra.\nMonto: $ 24.800\nComercio: RESTAURANTE EJEMPLO\nCategoría: Comida y restaurantes")
    }

    @Test func laVistaPreviaUsaElNombreDeCategoriaQueSeLeDa() {
        let texto = TextosCaptura.vistaPrevia(SoporteDeCaptura.aviso("RESTAURANTE EJEMPLO")) { _ in "Mi comida" }
        #expect(texto.hasSuffix("Categoría: Mi comida"))
    }

    @Test func laVistaPreviaUsaLosAliasDeLaPersona() {
        let categorizador = Categorizador(alias: [Texto.normalizar("RESTAURANTE EJEMPLO"): .cafe])
        let texto = TextosCaptura.vistaPrevia(SoporteDeCaptura.aviso("RESTAURANTE EJEMPLO"), categorizador: categorizador)
        #expect(texto.hasSuffix("Categoría: Café"))
    }

    @Test func laVistaPreviaDeUnAvisoQueNoSeEntiendeLoDice() {
        #expect(TextosCaptura.vistaPrevia("Hola, tu pedido llegó") == "No lo entendí")
    }

    @Test func laVistaPreviaDeUnAvisoSinCompraDiceQueNoSeAnotaria() {
        let encendida = "Bancolombia: Encendiste tu tarjeta T.Cred *9876 el 01/12/2026 a las 10:14."
        #expect(TextosCaptura.vistaPrevia(encendida) == "Aviso sin compra: no se anotaría nada")
    }

    @Test func laVistaPreviaDeUnaTransferenciaAUnaCuentaPropiaDiceQueNoEsGasto() {
        let texto = TextosCaptura.vistaPrevia(SoporteDeCaptura.aviso("a JUAN PEREZ"))
        #expect(texto.hasPrefix("Leí un movimiento entre tus cuentas: no es un gasto."))
        #expect(texto.contains("Monto: $ 1.500.000"))
        #expect(!texto.contains("Categoría"))
    }

    @Test func laVistaPreviaDeUnPagoQueEntraDiceQueEsUnaEntrada() {
        let texto = TextosCaptura.vistaPrevia(SoporteDeCaptura.aviso("Recibiste un pago por"))
        #expect(texto == "Leí una entrada de plata.\nMonto: $ 6.500.000\nDetalle: Recibido de EMPRESA EJEMPLO SAS")
    }
}

/// El buscador de lugares cercanos: lo que se puede probar sin pedirle nada a Mapas.
@Suite struct BuscadorDeLugaresTests {
    @Test func laCategoriaDeMapasSeConvierteEnElTipoDeLugar() {
        #expect(BuscadorDeLugares.tipo(de: .cafe) == .cafe)
        #expect(BuscadorDeLugares.tipo(de: .bakery) == .cafe)
        #expect(BuscadorDeLugares.tipo(de: .restaurant) == .restaurante)
        #expect(BuscadorDeLugares.tipo(de: .foodMarket) == .supermercado)
        #expect(BuscadorDeLugares.tipo(de: .pharmacy) == .otro)
        #expect(BuscadorDeLugares.tipo(de: nil) == .otro)
    }

    @Test func conLimiteDevuelveLoQueTerminaAntesDeTiempo() async {
        let resultado = await BuscadorDeLugares.conLimite(.seconds(5)) { 7 }
        #expect(resultado == 7)
    }

    @Test func conLimiteDejaDeEsperarCuandoSeAcabaElTiempo() async {
        let reloj = ContinuousClock()
        let inicio = reloj.now
        let resultado: Int? = await BuscadorDeLugares.conLimite(.milliseconds(100)) {
            try? await Task.sleep(for: .seconds(30))
            return 7
        }
        #expect(resultado == nil)
        #expect(reloj.now - inicio < .seconds(5))
    }

    @Test func losLugaresSalenOrdenadosPorLaDistanciaYSinNombresVacios() {
        let lugares = BuscadorDeLugares.ordenar([
            (nombre: "Lejos", categoria: .restaurant, distancia: 120),
            (nombre: nil, categoria: .cafe, distancia: 1),
            (nombre: "Cerca", categoria: .cafe, distancia: 12),
            (nombre: "Medio", categoria: nil, distancia: 40),
        ])
        #expect(lugares == [
            LugarCercano(nombre: "Cerca", tipo: .cafe, distanciaMetros: 12),
            LugarCercano(nombre: "Medio", tipo: .otro, distanciaMetros: 40),
            LugarCercano(nombre: "Lejos", tipo: .restaurante, distanciaMetros: 120),
        ])
    }
}

/// Todo lo que hace el atajo menos recibir los parámetros: leer el aviso, ponerle la ubicación y los lugares, guardarlo y
/// contestar. Con una base en memoria y sin pedirle nada a Mapas.
@Suite @MainActor struct RegistrarMensajeIntentTests {
    private let restaurante = SoporteDeCaptura.aviso("RESTAURANTE EJEMPLO")
    private let ubicacion = CLLocation(latitude: 4.6096, longitude: -74.0766)

    private func responder(
        _ texto: String, ubicacion: CLLocation?, en contexto: ModelContext,
        preferencias: SoporteDeCaptura.PreferenciasDePrueba,
        lugares: [LugarCercano] = [LugarCercano(nombre: "Restaurante Ejemplo", tipo: .cafe, distanciaMetros: 10)]
    ) async throws -> String {
        try await RegistrarMensajeIntent.responder(
            texto: texto, ubicacion: ubicacion, llegada: SoporteDeCaptura.fecha(2026, 12, 1, hora: 10, minuto: 29),
            en: contexto, lugaresCercanos: { _ in lugares },
            hoy: SoporteDeCaptura.fecha(2026, 12, 7), defaults: preferencias.defaults, enviar: { _ in }
        )
    }

    @Test func conLaUbicacionAnotaElCafeYLaGuardaConElLugar() async throws {
        let contenedor = try SoporteDeCaptura.conSemilla()
        let contexto = contenedor.mainContext
        let preferencias = SoporteDeCaptura.PreferenciasDePrueba()

        let dialogo = try await responder(restaurante, ubicacion: ubicacion, en: contexto, preferencias: preferencias)

        #expect(dialogo == "Anoté $ 24.800 en RESTAURANTE EJEMPLO (Café).")
        let guardados = try SoporteDeCaptura.movimientos(en: contexto)
        let m = try #require(guardados.first)
        #expect(guardados.count == 1)
        #expect(m.fuenteRaw == "sms")
        #expect(m.categoriaID == "cafe")
        #expect(m.latitud == 4.6096)
        #expect(m.longitud == -74.0766)
        #expect(m.ubicacionRaw == "exacta")
        #expect(m.lugarCercano == "Restaurante Ejemplo")
    }

    @Test func sinUbicacionNoPideLugaresYAnotaIgual() async throws {
        let contenedor = try SoporteDeCaptura.conSemilla()
        let contexto = contenedor.mainContext
        let preferencias = SoporteDeCaptura.PreferenciasDePrueba()
        var pedidos = 0

        let dialogo = try await RegistrarMensajeIntent.responder(
            texto: restaurante, ubicacion: nil, llegada: SoporteDeCaptura.fecha(2026, 12, 1, hora: 10, minuto: 29),
            en: contexto, lugaresCercanos: { _ in pedidos += 1; return [] },
            hoy: SoporteDeCaptura.fecha(2026, 12, 7), defaults: preferencias.defaults, enviar: { _ in }
        )

        #expect(dialogo == "Anoté $ 24.800 en RESTAURANTE EJEMPLO (Comida y restaurantes).")
        #expect(pedidos == 0)
        let m = try #require(try SoporteDeCaptura.movimientos(en: contexto).first)
        #expect(m.latitud == nil)
        #expect(m.ubicacionRaw == nil)
    }

    @Test func elMismoAvisoDosVecesDiceQueYaLoTenia() async throws {
        let contenedor = try SoporteDeCaptura.conSemilla()
        let contexto = contenedor.mainContext
        let preferencias = SoporteDeCaptura.PreferenciasDePrueba()

        _ = try await responder(restaurante, ubicacion: ubicacion, en: contexto, preferencias: preferencias)
        let segundo = try await responder(restaurante, ubicacion: ubicacion, en: contexto, preferencias: preferencias)

        #expect(segundo == "Ya lo tenía: completé RESTAURANTE EJEMPLO.")
        #expect(try SoporteDeCaptura.movimientos(en: contexto).count == 1)
    }

    @Test func unAvisoQueNoSeEntiendeNoGuardaNadaYContesta() async throws {
        let contenedor = try SoporteDeCaptura.conSemilla()
        let contexto = contenedor.mainContext
        let preferencias = SoporteDeCaptura.PreferenciasDePrueba()

        let dialogo = try await responder("Hola, tu pedido llegó", ubicacion: ubicacion, en: contexto, preferencias: preferencias)

        #expect(dialogo == "No entendí el aviso; no anoté nada.")
        #expect(try SoporteDeCaptura.movimientos(en: contexto).isEmpty)
    }

    @Test func unAvisoSinCompraNoGuardaNadaYContesta() async throws {
        let contenedor = try SoporteDeCaptura.conSemilla()
        let contexto = contenedor.mainContext
        let preferencias = SoporteDeCaptura.PreferenciasDePrueba()
        let encendida = "Bancolombia: Encendiste tu tarjeta T.Cred *9876 el 01/12/2026 a las 10:14."

        let dialogo = try await responder(encendida, ubicacion: ubicacion, en: contexto, preferencias: preferencias)

        #expect(dialogo == "Aviso sin compra: no anoté nada.")
        #expect(try SoporteDeCaptura.movimientos(en: contexto).isEmpty)
    }

    @Test func elErrorDelAtajoDiceQueSeAbraCuentiaYSeAgregueAMano() {
        let texto = String(localized: ErrorDeCaptura.noSeGuardo.localizedStringResource)
        #expect(texto == "No se pudo guardar el aviso. Abre Cuentia y agrégalo a mano.")
    }

    @Test func elAtajoSeLlamaComoDiceLaGuiaYEstaEnLosAtajosDeLaApp() {
        #expect(String(localized: RegistrarMensajeIntent.title) == "Registrar aviso del banco")
        #expect(CuentiaAtajos.appShortcuts.count == 1)
    }
}
