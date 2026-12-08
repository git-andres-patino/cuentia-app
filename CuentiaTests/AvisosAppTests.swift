import CuentiaCore
import Foundation
import SwiftData
import Testing
@testable import Cuentia

@Suite @MainActor struct AvisosAppTests {
    private func fecha(_ año: Int, _ mes: Int, _ dia: Int, hora: Int = 12) -> Date {
        SoporteDeCaptura.fecha(año, mes, dia, hora: hora)
    }

    /// "Hoy" en estas pruebas: el 7 de diciembre de 2026 (quedan 25 días del mes, contando hoy).
    private var hoy: Date { fecha(2026, 12, 7) }

    /// Los avisos que `revisar` manda, tal cual salen.
    private final class Recibidos {
        var avisos: [AvisoTope] = []
        var claves: [String] { avisos.map(\.clave) }
    }

    private func resumen(_ contexto: ModelContext) throws -> ResumenMes {
        try AvisosApp.resumenDelMes(en: contexto, hoy: hoy)
    }

    private func revisar(
        antes: ResumenMes, en contexto: ModelContext, preferencias: SoporteDeCaptura.PreferenciasDePrueba,
        recibidos: Recibidos
    ) {
        AvisosApp.revisar(
            antes: antes, en: contexto, hoy: hoy, defaults: preferencias.defaults, enviar: { recibidos.avisos.append($0) }
        )
    }

    // MARK: Qué se avisa

    @Test func cruzarElOchentaPorCientoAvisaConSuClaveYLosDiasQueFaltan() throws {
        let contenedor = try SoporteDeCaptura.conSemilla()
        let contexto = contenedor.mainContext
        let preferencias = SoporteDeCaptura.PreferenciasDePrueba()
        let recibidos = Recibidos()
        try SoporteDeCaptura.gasto(1_500_000, el: fecha(2026, 12, 3), en: contexto)
        let antes = try resumen(contexto)

        try SoporteDeCaptura.gasto(100_000, el: fecha(2026, 12, 6), en: contexto)
        revisar(antes: antes, en: contexto, preferencias: preferencias, recibidos: recibidos)

        let aviso = try #require(recibidos.avisos.first)
        #expect(recibidos.avisos.count == 1)
        #expect(aviso.clave == "2026-12|tarjeta|80")
        #expect(aviso.titulo == "Tarjeta al 80 %")
        #expect(aviso.cuerpo == "Llevas $ 1.600.000 de $ 2.000.000 en la tarjeta este mes (80 %). Faltan 25 días.")
    }

    @Test func elMismoAvisoNoSeVuelveAEnviar() throws {
        let contenedor = try SoporteDeCaptura.conSemilla()
        let contexto = contenedor.mainContext
        let preferencias = SoporteDeCaptura.PreferenciasDePrueba()
        let recibidos = Recibidos()
        try SoporteDeCaptura.gasto(1_500_000, el: fecha(2026, 12, 3), en: contexto)
        let antes = try resumen(contexto)
        try SoporteDeCaptura.gasto(100_000, el: fecha(2026, 12, 6), en: contexto)

        revisar(antes: antes, en: contexto, preferencias: preferencias, recibidos: recibidos)
        // Otra revisión con el mismo cruce (por ejemplo, tras borrar y volver a guardar): ya se avisó.
        revisar(antes: antes, en: contexto, preferencias: preferencias, recibidos: recibidos)

        #expect(recibidos.claves == ["2026-12|tarjeta|80"])
        #expect(preferencias.defaults.stringArray(forKey: "avisosEnviados")?.contains("2026-12|tarjeta|80") == true)
    }

    @Test func unSaltoDeVariosNivelesAvisaElMasAltoYNoDejaVolverLosBajos() throws {
        let contenedor = try SoporteDeCaptura.conSemilla()
        let contexto = contenedor.mainContext
        let preferencias = SoporteDeCaptura.PreferenciasDePrueba()
        let recibidos = Recibidos()
        try SoporteDeCaptura.gasto(800_000, el: fecha(2026, 12, 3), en: contexto)
        let antes = try resumen(contexto)

        // De 40 % a 82 %: cruza el 50 y el 80 de una vez.
        let grande = try SoporteDeCaptura.gasto(850_000, el: fecha(2026, 12, 6), en: contexto)
        revisar(antes: antes, en: contexto, preferencias: preferencias, recibidos: recibidos)

        #expect(recibidos.claves == ["2026-12|tarjeta|80"])
        let guardadas = Set(preferencias.defaults.stringArray(forKey: "avisosEnviados") ?? [])
        #expect(guardadas == ["2026-12|tarjeta|50", "2026-12|tarjeta|80"])

        // Si el gasto baja y vuelve a subir, el 50 que se saltó ya no sale.
        contexto.delete(grande)
        try contexto.save()
        let abajo = try resumen(contexto)
        try SoporteDeCaptura.gasto(400_000, el: fecha(2026, 12, 6), en: contexto)
        revisar(antes: abajo, en: contexto, preferencias: preferencias, recibidos: recibidos)

        #expect(recibidos.claves == ["2026-12|tarjeta|80"])
    }

    @Test func cadaNivelNuevoSeAvisaEnSuMomento() throws {
        let contenedor = try SoporteDeCaptura.conSemilla()
        let contexto = contenedor.mainContext
        let preferencias = SoporteDeCaptura.PreferenciasDePrueba()
        let recibidos = Recibidos()

        var antes = try resumen(contexto)
        try SoporteDeCaptura.gasto(1_050_000, el: fecha(2026, 12, 3), en: contexto)
        revisar(antes: antes, en: contexto, preferencias: preferencias, recibidos: recibidos)
        antes = try resumen(contexto)
        try SoporteDeCaptura.gasto(650_000, el: fecha(2026, 12, 4), en: contexto)
        revisar(antes: antes, en: contexto, preferencias: preferencias, recibidos: recibidos)
        antes = try resumen(contexto)
        try SoporteDeCaptura.gasto(400_000, el: fecha(2026, 12, 5), en: contexto)
        revisar(antes: antes, en: contexto, preferencias: preferencias, recibidos: recibidos)

        #expect(recibidos.claves == ["2026-12|tarjeta|50", "2026-12|tarjeta|80", "2026-12|tarjeta|100"])
    }

    @Test func unTopeDeCategoriaAvisaAlOchentaPorCiento() throws {
        // Comida tiene un tope de 600.000: 480.000 es el 80 %.
        let contenedor = try SoporteDeCaptura.conSemilla()
        let contexto = contenedor.mainContext
        let preferencias = SoporteDeCaptura.PreferenciasDePrueba()
        let recibidos = Recibidos()
        let antes = try resumen(contexto)

        try SoporteDeCaptura.gasto(480_000, medio: .debito, el: fecha(2026, 12, 5), categoria: "comida", en: contexto)
        revisar(antes: antes, en: contexto, preferencias: preferencias, recibidos: recibidos)

        #expect(recibidos.claves == ["2026-12|comida|80"])
    }

    @Test func elAvisoDeUnaCategoriaPropiaDiceSuNombreYNoSuId() throws {
        let contenedor = try SoporteDeCaptura.conSemilla()
        let contexto = contenedor.mainContext
        let preferencias = SoporteDeCaptura.PreferenciasDePrueba()
        let recibidos = Recibidos()
        let propia = try GestorCategorias.crear(nombre: "Niños y más", en: contexto)
        propia.tope = 100_000
        try GestorCategorias.reconstruirTopes(en: contexto)
        let antes = try resumen(contexto)

        // 85.000 de 100.000 es el 80 % del tope de la categoría.
        try SoporteDeCaptura.gasto(85_000, medio: .debito, el: fecha(2026, 12, 5), categoria: propia.id, en: contexto)
        revisar(antes: antes, en: contexto, preferencias: preferencias, recibidos: recibidos)

        let aviso = try #require(recibidos.avisos.first)
        #expect(recibidos.avisos.count == 1)
        #expect(aviso.clave == "2026-12|ninos-y-mas|80")
        #expect(aviso.titulo == "Niños y más al 80 %")
        #expect(aviso.cuerpo == "Llevas $ 85.000 de $ 100.000 en Niños y más este mes (80 %). Faltan 25 días.")
        #expect(!aviso.titulo.contains("ninos-y-mas"))
        #expect(!aviso.cuerpo.contains("ninos-y-mas"))
    }

    @Test func elAvisoDeUnaCategoriaDeLaAppRenombradaDiceElNombreNuevo() throws {
        // Comida tiene un tope de 600.000: 480.000 es el 80 %.
        let contenedor = try SoporteDeCaptura.conSemilla()
        let contexto = contenedor.mainContext
        let preferencias = SoporteDeCaptura.PreferenciasDePrueba()
        let recibidos = Recibidos()
        let comida = try #require(try contexto.fetch(FetchDescriptor<CategoriaGuardada>()).first { $0.id == "comida" })
        GestorCategorias.renombrar(comida, a: "Salir a comer")
        try contexto.save()
        let antes = try resumen(contexto)

        try SoporteDeCaptura.gasto(480_000, medio: .debito, el: fecha(2026, 12, 5), categoria: "comida", en: contexto)
        revisar(antes: antes, en: contexto, preferencias: preferencias, recibidos: recibidos)

        let aviso = try #require(recibidos.avisos.first)
        #expect(recibidos.avisos.count == 1)
        #expect(aviso.clave == "2026-12|comida|80")
        #expect(aviso.titulo == "Salir a comer al 80 %")
        #expect(aviso.cuerpo == "Llevas $ 480.000 de $ 600.000 en Salir a comer este mes (80 %). Faltan 25 días.")
    }

    @Test func conLosAvisosApagadosNoSeEnviaNiSeRecuerdaNada() throws {
        let contenedor = try SoporteDeCaptura.conSemilla()
        let contexto = contenedor.mainContext
        let preferencias = SoporteDeCaptura.PreferenciasDePrueba()
        let recibidos = Recibidos()
        preferencias.defaults.set(false, forKey: "avisosDeTopes")
        try SoporteDeCaptura.gasto(1_500_000, el: fecha(2026, 12, 3), en: contexto)
        let antes = try resumen(contexto)

        try SoporteDeCaptura.gasto(100_000, el: fecha(2026, 12, 6), en: contexto)
        revisar(antes: antes, en: contexto, preferencias: preferencias, recibidos: recibidos)

        #expect(recibidos.avisos.isEmpty)
        #expect(preferencias.defaults.stringArray(forKey: "avisosEnviados") == nil)
    }

    @Test func lasClavesDeUnMesNoSeMezclanConLasDeOtro() throws {
        let contenedor = try SoporteDeCaptura.conSemilla()
        let contexto = contenedor.mainContext
        let preferencias = SoporteDeCaptura.PreferenciasDePrueba()
        let recibidos = Recibidos()
        preferencias.defaults.set(["2026-11|tarjeta|80"], forKey: "avisosEnviados")
        try SoporteDeCaptura.gasto(1_500_000, el: fecha(2026, 12, 3), en: contexto)
        let antes = try resumen(contexto)

        try SoporteDeCaptura.gasto(100_000, el: fecha(2026, 12, 6), en: contexto)
        revisar(antes: antes, en: contexto, preferencias: preferencias, recibidos: recibidos)

        #expect(recibidos.claves == ["2026-12|tarjeta|80"])
        let guardadas = Set(preferencias.defaults.stringArray(forKey: "avisosEnviados") ?? [])
        #expect(guardadas == ["2026-11|tarjeta|80", "2026-12|tarjeta|80"])
    }

    // MARK: Desde dónde se revisa

    @Test func unGastoEscritoAManoQueCruzaUnTopeAvisa() throws {
        let contenedor = try SoporteDeCaptura.conSemilla()
        let contexto = contenedor.mainContext
        let preferencias = SoporteDeCaptura.PreferenciasDePrueba()
        let recibidos = Recibidos()
        try SoporteDeCaptura.gasto(1_500_000, el: fecha(2026, 12, 3), en: contexto)

        let guardado = GestorMovimientos.agregarManual(
            monto: 100_000, tienda: "Almacén", medio: .credito, fecha: fecha(2026, 12, 6), categoriaID: "otros",
            categorias: try contexto.fetch(FetchDescriptor<CategoriaGuardada>()),
            fijos: try contexto.fetch(FetchDescriptor<GastoFijo>()), hoy: hoy, en: contexto,
            defaults: preferencias.defaults, enviar: { recibidos.avisos.append($0) }
        )

        #expect(guardado != nil)
        #expect(recibidos.claves == ["2026-12|tarjeta|80"])
    }

    @Test func editarUnMovimientoQueCruzaUnTopeAvisa() throws {
        let contenedor = try SoporteDeCaptura.conSemilla()
        let contexto = contenedor.mainContext
        let preferencias = SoporteDeCaptura.PreferenciasDePrueba()
        let recibidos = Recibidos()
        try SoporteDeCaptura.gasto(1_500_000, el: fecha(2026, 12, 3), en: contexto)
        let chico = try SoporteDeCaptura.gasto(10_000, el: fecha(2026, 12, 6), en: contexto)
        let edicion = EdicionDeMovimiento(
            tienda: "Almacén", categoriaID: "otros", monto: 100_000, fecha: chico.fecha, medio: .credito, recordar: false
        )

        let ok = GestorMovimientos.guardar(
            chico, edicion: edicion, fijos: try contexto.fetch(FetchDescriptor<GastoFijo>()), hoy: hoy, en: contexto,
            defaults: preferencias.defaults, enviar: { recibidos.avisos.append($0) }
        )

        #expect(ok)
        #expect(recibidos.claves == ["2026-12|tarjeta|80"])
    }

    @Test func importarRevisaLosTopesUnaSolaVezAlFinal() throws {
        let contenedor = try SoporteDeCaptura.conSemilla()
        let contexto = contenedor.mainContext
        let preferencias = SoporteDeCaptura.PreferenciasDePrueba()
        let recibidos = Recibidos()
        // 850.000 (43 %). El primer aviso lo lleva al 53 % y el segundo, al 83 %: se avisa solo el 80, una vez.
        try SoporteDeCaptura.gasto(850_000, el: fecha(2026, 12, 1), en: contexto)
        let avisos = [
            AvisoCorreo(
                fecha: nil,
                texto: "Bancolombia: Compraste COP200.000,00 en TIENDA UNO con tu T.Cred *9876, el 02/12/2026 a las 09:14."
            ),
            AvisoCorreo(
                fecha: nil,
                texto: "Bancolombia: Compraste COP600.000,00 en TIENDA DOS con tu T.Cred *9876, el 03/12/2026 a las 09:14."
            )
        ]

        let resumen = try ImportadorApp.importar(
            avisos, en: contexto, hoy: hoy, defaults: preferencias.defaults, enviar: { recibidos.avisos.append($0) }
        )

        #expect(resumen.guardados == 2)
        #expect(recibidos.claves == ["2026-12|tarjeta|80"])
    }

    @Test func lasLlavesDeLasPreferenciasSonLasDelContrato() {
        // Las usa también el interruptor de Más (más adelante): no deben cambiar de nombre.
        #expect(AvisosApp.claveActivados == "avisosDeTopes")
        #expect(AvisosApp.claveEnviados == "avisosEnviados")
    }
}
