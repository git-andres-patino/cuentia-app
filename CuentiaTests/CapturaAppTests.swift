import CuentiaCore
import Foundation
import SwiftData
import Testing
@testable import Cuentia

/// Lo que comparten las pruebas de la captura y de los avisos de topes.
enum SoporteDeCaptura {
    /// Unas preferencias propias de cada prueba: los avisos ya enviados no se mezclan con los de la app ni con los de otra
    /// prueba. Se borran al terminar.
    final class PreferenciasDePrueba {
        let defaults: UserDefaults
        private let nombre = "pruebas.cuentia.\(UUID().uuidString)"

        init() { defaults = UserDefaults(suiteName: nombre)! }
        deinit { defaults.removePersistentDomain(forName: nombre) }
    }

    @MainActor static func conSemilla() throws -> ModelContainer {
        let contenedor = try ModelContainer(
            for: Schema(Esquema.modelos),
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        try Semilla.cargarSiHaceFalta(contenedor.mainContext)
        return contenedor
    }

    static func fecha(_ año: Int, _ mes: Int, _ dia: Int, hora: Int = 12, minuto: Int = 0) -> Date {
        Bogota.calendario.date(from: DateComponents(year: año, month: mes, day: dia, hour: hora, minute: minuto))!
    }

    /// El aviso de ejemplo que contiene `trozo` (anonimizado, como `AvisosDeEjemplo`).
    static func aviso(_ trozo: String) -> String {
        AvisosDeEjemplo.lineas.first { $0.aviso.contains(trozo) }!.aviso
    }

    @MainActor static func movimientos(en contexto: ModelContext) throws -> [Movimiento] {
        try contexto.fetch(FetchDescriptor<Movimiento>(sortBy: [SortDescriptor(\.fecha)]))
    }

    /// Un gasto ya guardado, para dejar el mes en un punto (sin pasar por la captura ni los avisos).
    @MainActor @discardableResult
    static func gasto(
        _ monto: Int, medio: Medio = .credito, el fecha: Date, categoria: String = "otros", en contexto: ModelContext
    ) throws -> Movimiento {
        let m = Movimiento()
        m.fecha = fecha
        m.monto = monto
        m.comercioOriginal = "Previo"
        m.comercioMostrado = "Previo"
        m.categoriaID = categoria
        m.medio = medio
        m.fuenteRaw = "manual"
        m.clase = .gasto
        contexto.insert(m)
        try contexto.save()
        return m
    }
}

@Suite @MainActor struct CapturaAppTests {
    private func conSemilla() throws -> ModelContainer { try SoporteDeCaptura.conSemilla() }

    private func fecha(_ año: Int, _ mes: Int, _ dia: Int, hora: Int = 12, minuto: Int = 0) -> Date {
        SoporteDeCaptura.fecha(año, mes, dia, hora: hora, minuto: minuto)
    }

    /// "Hoy" en estas pruebas: el día después del último aviso de ejemplo.
    private var hoy: Date { fecha(2026, 12, 7) }

    private func movimientos(en contexto: ModelContext) throws -> [Movimiento] {
        try SoporteDeCaptura.movimientos(en: contexto)
    }

    private var restaurante: String { SoporteDeCaptura.aviso("RESTAURANTE EJEMPLO") }
    private var kiosko: String { SoporteDeCaptura.aviso("EL KIOSKO") }
    private var internet: String { SoporteDeCaptura.aviso("Internet hogar servicios") }

    /// Cerca de un café: la ubicación del SMS de RESTAURANTE EJEMPLO.
    private var cercaDelCafe: UbicacionCaptura {
        UbicacionCaptura(
            latitud: 4.6096, longitud: -74.0766, exacta: true,
            lugares: [LugarCercano(nombre: "Restaurante Ejemplo", tipo: .cafe, distanciaMetros: 10)]
        )
    }

    /// Captura con las preferencias de la prueba y sin mandar notificaciones.
    @discardableResult
    private func registrar(
        _ texto: String, llegada: Date? = nil, fuente: String = "sms", ubicacion: UbicacionCaptura? = nil,
        en contexto: ModelContext, preferencias: SoporteDeCaptura.PreferenciasDePrueba,
        enviar: (AvisoTope) -> Void = { _ in }
    ) throws -> ResultadoCaptura {
        try CapturaApp.registrar(
            texto: texto, llegada: llegada ?? hoy, fuente: fuente, ubicacion: ubicacion, en: contexto,
            hoy: hoy, defaults: preferencias.defaults, enviar: enviar
        )
    }

    /// El mismo aviso, por el correo.
    @discardableResult
    private func importarPorCorreo(
        _ texto: String, llegada: Date, en contexto: ModelContext, preferencias: SoporteDeCaptura.PreferenciasDePrueba
    ) throws -> ResumenDeImportacion {
        try ImportadorApp.importar(
            [AvisoCorreo(fecha: llegada, texto: texto)], en: contexto,
            hoy: hoy, defaults: preferencias.defaults, enviar: { _ in }
        )
    }

    // MARK: Un SMS nuevo

    @Test func smsNuevoGuardaConUbicacion() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let preferencias = SoporteDeCaptura.PreferenciasDePrueba()

        let resultado = try registrar(
            restaurante, llegada: fecha(2026, 12, 1, hora: 10, minuto: 29), ubicacion: cercaDelCafe,
            en: contexto, preferencias: preferencias
        )

        #expect(resultado == .nuevo(comercio: "RESTAURANTE EJEMPLO", monto: 24_800, categoria: "Café"))
        let m = try #require(try movimientos(en: contexto).first)
        #expect(try movimientos(en: contexto).count == 1)
        #expect(m.fuenteRaw == "sms")
        #expect(m.latitud == 4.6096)
        #expect(m.longitud == -74.0766)
        #expect(m.ubicacionRaw == "exacta")
        #expect(m.lugarCercano == "Restaurante Ejemplo")
        #expect(m.categoriaID == "cafe")
        #expect(m.monto == 24_800)
        #expect(m.cuenta == "9876")
        #expect(m.confirmadoPor == nil)
        #expect(m.horaExacta)
        #expect(m.fecha == fecha(2026, 12, 1, hora: 10, minuto: 28))
    }

    @Test func unaUbicacionAproximadaQuedaComoAproximada() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let preferencias = SoporteDeCaptura.PreferenciasDePrueba()
        let lejos = UbicacionCaptura(latitud: 6.2, longitud: -75.5, exacta: false, lugares: [])

        try registrar(restaurante, ubicacion: lejos, en: contexto, preferencias: preferencias)

        let m = try #require(try movimientos(en: contexto).first)
        #expect(m.ubicacionRaw == "aproximada")
        #expect(m.lugarCercano == nil)
    }

    @Test func sinUbicacionElSMSSeGuardaIgualYSinLugar() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let preferencias = SoporteDeCaptura.PreferenciasDePrueba()

        let resultado = try registrar(restaurante, en: contexto, preferencias: preferencias)

        guard case .nuevo = resultado else {
            Issue.record("Debía ser nuevo y fue \(resultado)")
            return
        }
        let m = try #require(try movimientos(en: contexto).first)
        #expect(m.fuenteRaw == "sms")
        #expect(m.latitud == nil)
        #expect(m.ubicacionRaw == nil)
        #expect(m.lugarCercano == nil)
    }

    @Test func unAliasConCategoriaNoLoPisaElLugar() throws {
        // La persona ya dijo que RESTAURANTE EJEMPLO es comida: estar a 10 m de un café no lo cambia, pero el lugar sí se guarda.
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let preferencias = SoporteDeCaptura.PreferenciasDePrueba()
        let alias = AliasComercio()
        alias.clave = Texto.normalizar("RESTAURANTE EJEMPLO")
        alias.nombreReal = "Colo"
        alias.categoriaID = "comida"
        contexto.insert(alias)
        try contexto.save()

        let resultado = try registrar(restaurante, ubicacion: cercaDelCafe, en: contexto, preferencias: preferencias)

        #expect(resultado == .nuevo(comercio: "Colo", monto: 24_800, categoria: "Comida y restaurantes"))
        let m = try #require(try movimientos(en: contexto).first)
        #expect(m.categoriaID == "comida")
        #expect(m.lugarCercano == "Restaurante Ejemplo")
    }

    @Test func smsNuevoDiceElNombreQueLaPersonaLeDioALaCategoria() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let preferencias = SoporteDeCaptura.PreferenciasDePrueba()
        let cafe = try #require(try contexto.fetch(FetchDescriptor<CategoriaGuardada>()).first { $0.id == "cafe" })
        GestorCategorias.renombrar(cafe, a: "Cafecito")
        try contexto.save()

        let resultado = try registrar(
            restaurante, llegada: fecha(2026, 12, 1, hora: 10, minuto: 29), ubicacion: cercaDelCafe,
            en: contexto, preferencias: preferencias
        )

        #expect(resultado == .nuevo(comercio: "RESTAURANTE EJEMPLO", monto: 24_800, categoria: "Cafecito"))
    }

    // MARK: El mismo cobro por SMS y por correo

    @Test func smsDespuesDelCorreoCompletaYNoDuplica() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let preferencias = SoporteDeCaptura.PreferenciasDePrueba()
        // El correo llega a las 14:45 y el SMS, a las 17:54: los dos dicen que la compra fue a las 10:28.
        try importarPorCorreo(restaurante, llegada: fecha(2026, 12, 1, hora: 14, minuto: 45), en: contexto, preferencias: preferencias)
        #expect(try movimientos(en: contexto).count == 1)

        let resultado = try registrar(
            restaurante, llegada: fecha(2026, 12, 1, hora: 17, minuto: 54), ubicacion: cercaDelCafe,
            en: contexto, preferencias: preferencias
        )

        #expect(resultado == .completado(comercio: "RESTAURANTE EJEMPLO"))
        let todos = try movimientos(en: contexto)
        #expect(todos.count == 1)
        let m = try #require(todos.first)
        #expect(m.confirmadoPor == "sms")
        #expect(m.fuenteRaw == "correo")
        #expect(m.latitud == 4.6096)
        #expect(m.ubicacionRaw == "exacta")
        #expect(m.lugarCercano == "Restaurante Ejemplo")
    }

    @Test func correoDespuesDelSMSCompleta() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let preferencias = SoporteDeCaptura.PreferenciasDePrueba()
        try registrar(
            restaurante, llegada: fecha(2026, 12, 1, hora: 10, minuto: 29), ubicacion: cercaDelCafe,
            en: contexto, preferencias: preferencias
        )

        let resumen = try importarPorCorreo(
            restaurante, llegada: fecha(2026, 12, 1, hora: 14, minuto: 45), en: contexto, preferencias: preferencias
        )

        // El correo se cuenta como repetido (como siempre) y completa el movimiento del SMS.
        #expect(resumen.guardados == 0)
        #expect(resumen.repetidos == 1)
        let todos = try movimientos(en: contexto)
        #expect(todos.count == 1)
        let m = try #require(todos.first)
        #expect(m.fuenteRaw == "sms")
        #expect(m.confirmadoPor == "correo")
        #expect(m.latitud == 4.6096)
        #expect(m.ubicacionRaw == "exacta")
        #expect(m.lugarCercano == "Restaurante Ejemplo")
        #expect(m.categoriaID == "cafe")
    }

    @Test func importarElMismoArchivoDosVecesNoTocaLoQueYaEstaba() throws {
        // Un movimiento del correo que el correo vuelve a completar no cambia nada: no es una segunda fuente.
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let preferencias = SoporteDeCaptura.PreferenciasDePrueba()
        let llegada = fecha(2026, 12, 1, hora: 14, minuto: 45)
        try importarPorCorreo(restaurante, llegada: llegada, en: contexto, preferencias: preferencias)

        let resumen = try importarPorCorreo(restaurante, llegada: llegada, en: contexto, preferencias: preferencias)

        #expect(resumen.repetidos == 1)
        let m = try #require(try movimientos(en: contexto).first)
        #expect(try movimientos(en: contexto).count == 1)
        #expect(m.fuenteRaw == "correo")
        #expect(m.confirmadoPor == nil)
    }

    @Test func dosComprasIgualesConHorasDistintasSonDos() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let preferencias = SoporteDeCaptura.PreferenciasDePrueba()
        let aLas1359 = kiosko.replacingOccurrences(of: "13:43", with: "13:59")

        let primero = try registrar(kiosko, en: contexto, preferencias: preferencias)
        let segundo = try registrar(aLas1359, en: contexto, preferencias: preferencias)

        #expect(primero == .nuevo(comercio: "EL KIOSKO", monto: 17_500, categoria: "Comida y restaurantes"))
        #expect(segundo == .nuevo(comercio: "EL KIOSKO", monto: 17_500, categoria: "Comida y restaurantes"))
        #expect(try movimientos(en: contexto).count == 2)
    }

    @Test func elMismoSMSDosVecesEsUno() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let preferencias = SoporteDeCaptura.PreferenciasDePrueba()

        let primero = try registrar(kiosko, en: contexto, preferencias: preferencias)
        let segundo = try registrar(kiosko, en: contexto, preferencias: preferencias)

        guard case .nuevo = primero else {
            Issue.record("El primero debía ser nuevo y fue \(primero)")
            return
        }
        #expect(segundo == .completado(comercio: "EL KIOSKO"))
        let m = try #require(try movimientos(en: contexto).first)
        #expect(try movimientos(en: contexto).count == 1)
        // Es el mismo SMS otra vez, no una segunda fuente.
        #expect(m.confirmadoPor == nil)
    }

    // MARK: Completar solo llena lo que falta

    @Test func completarNoCambiaLaCategoriaNiPisaElNombreDeLaPersona() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let preferencias = SoporteDeCaptura.PreferenciasDePrueba()
        try importarPorCorreo(restaurante, llegada: fecha(2026, 12, 1, hora: 14, minuto: 45), en: contexto, preferencias: preferencias)
        // La persona lo corrigió: otro nombre y otra categoría.
        let guardado = try #require(try movimientos(en: contexto).first)
        guardado.comercioMostrado = "Mi café de siempre"
        guardado.categoriaID = "comida"
        try contexto.save()

        let resultado = try registrar(restaurante, ubicacion: cercaDelCafe, en: contexto, preferencias: preferencias)

        #expect(resultado == .completado(comercio: "Mi café de siempre"))
        let m = try #require(try movimientos(en: contexto).first)
        #expect(m.comercioMostrado == "Mi café de siempre")
        #expect(m.comercioOriginal == "RESTAURANTE EJEMPLO")
        #expect(m.categoriaID == "comida")
        #expect(m.lugarCercano == "Restaurante Ejemplo")
    }

    @Test func completarLlenaElNombreSoloSiFalta() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let preferencias = SoporteDeCaptura.PreferenciasDePrueba()
        // Un SMS que no trajo el nombre del comercio.
        let sinNombre = try SoporteDeCaptura.gasto(24_800, el: fecha(2026, 12, 1, hora: 10, minuto: 28), en: contexto)
        sinNombre.comercioOriginal = "Sin nombre"
        sinNombre.comercioMostrado = "Sin nombre"
        sinNombre.cuenta = "9876"
        sinNombre.fuenteRaw = "sms"
        try contexto.save()

        let resumen = try importarPorCorreo(
            restaurante, llegada: fecha(2026, 12, 1, hora: 14, minuto: 45), en: contexto, preferencias: preferencias
        )

        #expect(resumen.repetidos == 1)
        let m = try #require(try movimientos(en: contexto).first)
        #expect(try movimientos(en: contexto).count == 1)
        #expect(m.comercioOriginal == "RESTAURANTE EJEMPLO")
        #expect(m.comercioMostrado == "RESTAURANTE EJEMPLO")
        #expect(m.confirmadoPor == "correo")
    }

    @Test func completarNoPisaLaUbicacionQueYaTiene() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let preferencias = SoporteDeCaptura.PreferenciasDePrueba()
        try registrar(restaurante, ubicacion: cercaDelCafe, en: contexto, preferencias: preferencias)
        let otra = UbicacionCaptura(
            latitud: 4.7, longitud: -74.0, exacta: false, lugares: [LugarCercano(nombre: "Otro", tipo: .otro, distanciaMetros: 5)]
        )

        let resultado = try registrar(restaurante, fuente: "correo", ubicacion: otra, en: contexto, preferencias: preferencias)

        #expect(resultado == .completado(comercio: "RESTAURANTE EJEMPLO"))
        let m = try #require(try movimientos(en: contexto).first)
        #expect(m.latitud == 4.6096)
        #expect(m.ubicacionRaw == "exacta")
        #expect(m.lugarCercano == "Restaurante Ejemplo")
    }

    // MARK: La hora del texto

    @Test func avisoConHoraCorrigeLaFechaDeUnoSinHora() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let preferencias = SoporteDeCaptura.PreferenciasDePrueba()
        // Un SMS cuyo texto no trae una hora legible: se guarda con la de llegada (14:00), sin hora exacta.
        let sinHora = restaurante.replacingOccurrences(of: "01/12/2026", with: "31/02/2026")
        try registrar(sinHora, llegada: fecha(2026, 12, 1, hora: 14), en: contexto, preferencias: preferencias)
        let antes = try #require(try movimientos(en: contexto).first)
        #expect(!antes.horaExacta)
        #expect(antes.fecha == fecha(2026, 12, 1, hora: 14))

        // El correo sí trae la hora del texto (10:28): es la misma compra y corrige la hora.
        let resumen = try importarPorCorreo(
            restaurante, llegada: fecha(2026, 12, 1, hora: 14, minuto: 45), en: contexto, preferencias: preferencias
        )

        #expect(resumen.repetidos == 1)
        let todos = try movimientos(en: contexto)
        #expect(todos.count == 1)
        let m = try #require(todos.first)
        #expect(m.horaExacta)
        #expect(m.fecha == fecha(2026, 12, 1, hora: 10, minuto: 28))
        #expect(m.fuenteRaw == "sms")
        #expect(m.confirmadoPor == "correo")
    }

    @Test func unAvisoSinHoraNoCambiaLaFechaDeUnoQueLaTiene() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let preferencias = SoporteDeCaptura.PreferenciasDePrueba()
        try importarPorCorreo(restaurante, llegada: fecha(2026, 12, 1, hora: 14, minuto: 45), en: contexto, preferencias: preferencias)
        let sinHora = restaurante.replacingOccurrences(of: "01/12/2026", with: "31/02/2026")

        let resultado = try registrar(
            sinHora, llegada: fecha(2026, 12, 1, hora: 14), en: contexto, preferencias: preferencias
        )

        #expect(resultado == .completado(comercio: "RESTAURANTE EJEMPLO"))
        let m = try #require(try movimientos(en: contexto).first)
        #expect(try movimientos(en: contexto).count == 1)
        #expect(m.horaExacta)
        #expect(m.fecha == fecha(2026, 12, 1, hora: 10, minuto: 28))
    }

    // MARK: Lo que no es un movimiento

    @Test func smsNoLeidoNoGuardaNada() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let preferencias = SoporteDeCaptura.PreferenciasDePrueba()

        let desconocido = try registrar("Hola, tu pedido llegó", en: contexto, preferencias: preferencias)
        #expect(desconocido == .noLeido)
        #expect(try movimientos(en: contexto).isEmpty)

        let encendida = try registrar(
            "Bancolombia: Encendiste tu tarjeta T.Cred *9876 el 01/12/2026 a las 10:14.",
            en: contexto, preferencias: preferencias
        )
        #expect(encendida == .ignorado)
        #expect(try movimientos(en: contexto).isEmpty)
    }

    // MARK: Gastos fijos

    @Test func smsDeInternetMarcaElFijo() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let preferencias = SoporteDeCaptura.PreferenciasDePrueba()

        let resultado = try registrar(internet, en: contexto, preferencias: preferencias)

        guard case .nuevo(let comercio, let monto, _) = resultado else {
            Issue.record("Debía ser nuevo y fue \(resultado)")
            return
        }
        #expect(comercio == "Internet hogar servicios")
        #expect(monto == 130_000)
        let fijos = try contexto.fetch(FetchDescriptor<GastoFijo>())
        let fijo = try #require(fijos.first { $0.id == "internet" })
        #expect(Tablero.estaPagado(fijo, en: hoy))
        #expect(try #require(MarcadorFijos.pago(de: fijo, en: hoy)).monto == 130_000)
        let m = try #require(try movimientos(en: contexto).first)
        #expect(m.clase == .gastoFijo)
        #expect(m.fijoID == "internet")
    }

    @Test func elCorreoDeInternetDespuesDelSMSCompletaYElFijoSigueUnaSolaVezPagado() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let preferencias = SoporteDeCaptura.PreferenciasDePrueba()
        try registrar(internet, en: contexto, preferencias: preferencias)

        try importarPorCorreo(internet, llegada: fecha(2026, 12, 1, hora: 10, minuto: 27), en: contexto, preferencias: preferencias)

        #expect(try movimientos(en: contexto).count == 1)
        let fijo = try #require(try contexto.fetch(FetchDescriptor<GastoFijo>()).first { $0.id == "internet" })
        #expect(MarcadorFijos.pagos(de: fijo, en: hoy).count == 1)
        #expect(try #require(try movimientos(en: contexto).first).confirmadoPor == "correo")
    }

    // MARK: Avisos de topes desde la captura

    @Test func avisoAl80UnaSolaVez() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let preferencias = SoporteDeCaptura.PreferenciasDePrueba()
        // La tarjeta lleva 1.500.000 de 2.000.000 (75 %).
        try SoporteDeCaptura.gasto(1_500_000, el: fecha(2026, 12, 3), en: contexto)
        var enviados: [String] = []

        // 100.000 más lo llevan a 1.600.000: el 80 %.
        let cien = "Bancolombia: Compraste COP100.000,00 en TIENDA UNO con tu T.Cred *9876, el 06/12/2026 a las 09:14."
        try registrar(cien, en: contexto, preferencias: preferencias) { enviados.append($0.clave) }
        #expect(enviados == ["2026-12|tarjeta|80"])

        // Otra compra no vuelve a avisar el mismo nivel.
        let diez = "Bancolombia: Compraste COP10.000,00 en TIENDA DOS con tu T.Cred *9876, el 06/12/2026 a las 10:14."
        try registrar(diez, en: contexto, preferencias: preferencias) { enviados.append($0.clave) }
        #expect(enviados == ["2026-12|tarjeta|80"])
        #expect(try movimientos(en: contexto).count == 3)
    }

    @Test func conLosAvisosApagadosLaCapturaNoAvisa() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let preferencias = SoporteDeCaptura.PreferenciasDePrueba()
        preferencias.defaults.set(false, forKey: "avisosDeTopes")
        try SoporteDeCaptura.gasto(1_500_000, el: fecha(2026, 12, 3), en: contexto)
        var enviados: [String] = []

        let cien = "Bancolombia: Compraste COP100.000,00 en TIENDA UNO con tu T.Cred *9876, el 06/12/2026 a las 09:14."
        let resultado = try registrar(cien, en: contexto, preferencias: preferencias) { enviados.append($0.clave) }

        guard case .nuevo = resultado else {
            Issue.record("Debía ser nuevo y fue \(resultado)")
            return
        }
        #expect(enviados.isEmpty)
    }

    @Test func completarUnMovimientoNoAvisaDeNuevoLoQueYaCruzo() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let preferencias = SoporteDeCaptura.PreferenciasDePrueba()
        try SoporteDeCaptura.gasto(1_500_000, el: fecha(2026, 12, 3), en: contexto)
        var enviados: [String] = []
        let cien = "Bancolombia: Compraste COP100.000,00 en TIENDA UNO con tu T.Cred *9876, el 06/12/2026 a las 09:14."
        try registrar(cien, en: contexto, preferencias: preferencias) { enviados.append($0.clave) }

        // El mismo cobro llega por el correo: se completa, el gasto no cambia y no hay otro aviso.
        try ImportadorApp.importar(
            [AvisoCorreo(fecha: fecha(2026, 12, 6, hora: 14), texto: cien)], en: contexto,
            hoy: hoy, defaults: preferencias.defaults, enviar: { enviados.append($0.clave) }
        )

        #expect(enviados == ["2026-12|tarjeta|80"])
        #expect(try movimientos(en: contexto).count == 2)
    }

    // MARK: Los valores que ya están guardados

    @Test func lasConstantesDeFuenteYDePrecisionConservanLosValoresGuardados() {
        // Estos textos ya están en la base del teléfono: si cambian, los movimientos de antes dejan de entenderse.
        #expect(FuenteDeAviso.sms == "sms")
        #expect(FuenteDeAviso.correo == "correo")
        #expect(PrecisionDeUbicacion.exacta == "exacta")
        #expect(PrecisionDeUbicacion.aproximada == "aproximada")
    }
}
