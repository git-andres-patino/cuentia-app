import Foundation
import SwiftData
import Testing
@testable import Cuentia

/// El `Movimiento` tal como era antes del plan 3 (el de `main` en 335df2b), con solo sus propiedades de entonces. Sirve para
/// escribir una base como la que ya tiene instalada el iPhone y comprobar que la versión nueva la abre sin perder nada.
enum EsquemaViejo {
    @Model
    final class Movimiento {
        var id: UUID = UUID()
        var fecha: Date = Date.now
        var monto: Int = 0
        var montoUSDCentavos: Int? = nil
        var comercioOriginal: String = ""
        var comercioMostrado: String = ""
        var categoriaID: String = "otros"
        var medioRaw: String = "debito"
        var cuenta: String? = nil
        var fuenteRaw: String = "manual"
        var claseRaw: String = "gasto"
        var porRevisar: Bool = false
        var fijoID: String? = nil

        init() {}
    }
}

@Suite @MainActor struct MigracionTests {
    /// Un archivo nuevo en la carpeta temporal; al terminar se borra junto con los que SQLite le agrega.
    private func conArchivoTemporal(_ cuerpo: (URL) throws -> Void) throws {
        let carpeta = FileManager.default.temporaryDirectory.appending(path: "migracion-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: carpeta, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: carpeta) }
        try cuerpo(carpeta.appending(path: "Cuentia.store"))
    }

    // MARK: Abrir la base que ya tiene el iPhone

    @Test func abrirUnaBaseViejaConservaLosMovimientos() throws {
        try conArchivoTemporal { url in
            let idRestaurante = UUID()
            let fechaRestaurante = Date(timeIntervalSince1970: 1_796_000_000)

            // La base como la dejó la versión instalada.
            do {
                let viejo = try ModelContainer(
                    for: Schema([EsquemaViejo.Movimiento.self]), configurations: ModelConfiguration(url: url)
                )
                let contexto = viejo.mainContext
                let restaurante = EsquemaViejo.Movimiento()
                restaurante.id = idRestaurante
                restaurante.fecha = fechaRestaurante
                restaurante.monto = 24_800
                restaurante.comercioOriginal = "RESTAURANTE EJEMPLO"
                restaurante.comercioMostrado = "Restaurante Ejemplo"
                restaurante.categoriaID = "comida"
                restaurante.medioRaw = "credito"
                restaurante.cuenta = "*9876"
                restaurante.fuenteRaw = "correo"
                restaurante.claseRaw = "gasto"
                contexto.insert(restaurante)

                let pagoQR = EsquemaViejo.Movimiento()
                pagoQR.monto = 68_000
                pagoQR.comercioOriginal = "Pago QR"
                pagoQR.comercioMostrado = "Pago QR"
                pagoQR.porRevisar = true
                pagoQR.fijoID = "internet"
                contexto.insert(pagoQR)
                try contexto.save()
            }

            // La versión nueva abre el mismo archivo.
            let nuevo = try ModelContainer(for: Schema(Esquema.modelos), configurations: ModelConfiguration(url: url))
            let movimientos = try nuevo.mainContext.fetch(FetchDescriptor<Movimiento>(sortBy: [SortDescriptor(\.monto)]))

            #expect(movimientos.map(\.monto) == [24_800, 68_000])
            #expect(movimientos.map(\.comercioOriginal) == ["RESTAURANTE EJEMPLO", "Pago QR"])
            // Lo que ya tenían sigue igual.
            let restaurante = try #require(movimientos.first)
            #expect(restaurante.id == idRestaurante)
            #expect(restaurante.fecha == fechaRestaurante)
            #expect(restaurante.comercioMostrado == "Restaurante Ejemplo")
            #expect(restaurante.categoriaID == "comida")
            #expect(restaurante.medioRaw == "credito")
            #expect(restaurante.cuenta == "*9876")
            #expect(restaurante.fuenteRaw == "correo")
            let pagoQR = try #require(movimientos.last)
            #expect(pagoQR.porRevisar)
            #expect(pagoQR.fijoID == "internet")
            // Y lo nuevo llega vacío, con la hora como exacta.
            for movimiento in movimientos {
                #expect(movimiento.latitud == nil)
                #expect(movimiento.longitud == nil)
                #expect(movimiento.ubicacionRaw == nil)
                #expect(movimiento.lugarCercano == nil)
                #expect(movimiento.confirmadoPor == nil)
                #expect(movimiento.horaExacta == true)
            }
        }
    }

    @Test func loNuevoSeGuardaDespuesDeAbrirLaBaseVieja() throws {
        try conArchivoTemporal { url in
            do {
                let viejo = try ModelContainer(
                    for: Schema([EsquemaViejo.Movimiento.self]), configurations: ModelConfiguration(url: url)
                )
                let m = EsquemaViejo.Movimiento()
                m.monto = 24_800
                viejo.mainContext.insert(m)
                try viejo.mainContext.save()
            }

            do {
                let nuevo = try ModelContainer(for: Schema(Esquema.modelos), configurations: ModelConfiguration(url: url))
                let contexto = nuevo.mainContext
                let m = try #require(try contexto.fetch(FetchDescriptor<Movimiento>()).first)
                m.latitud = 4.6097
                m.longitud = -74.0817
                m.ubicacionRaw = "exacta"
                m.lugarCercano = "Café del barrio"
                m.horaExacta = false
                m.confirmadoPor = "sms"
                try contexto.save()
            }

            // Otra apertura (otro arranque de la app) lee lo que se guardó.
            let otra = try ModelContainer(for: Schema(Esquema.modelos), configurations: ModelConfiguration(url: url))
            let m = try #require(try otra.mainContext.fetch(FetchDescriptor<Movimiento>()).first)
            #expect(m.monto == 24_800)
            #expect(m.latitud == 4.6097)
            #expect(m.longitud == -74.0817)
            #expect(m.ubicacionRaw == "exacta")
            #expect(m.lugarCercano == "Café del barrio")
            #expect(m.horaExacta == false)
            #expect(m.confirmadoPor == "sms")
        }
    }
}
