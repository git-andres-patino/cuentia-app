import CuentiaCore
import Foundation
import SwiftData
import Testing
@testable import Cuentia

@Suite @MainActor struct CategoriasAppTests {
    /// Cada prueba crea su propio contenedor en memoria y lo mantiene en una constante local hasta el final
    /// de la prueba: nada se comparte entre pruebas.
    private func contenedor() throws -> ModelContainer {
        try ModelContainer(
            for: Schema(Esquema.modelos),
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
    }

    /// Un contenedor ya con las 13 categorías y los topes del núcleo.
    private func conSemilla() throws -> ModelContainer {
        let contenedor = try contenedor()
        try Semilla.cargarSiHaceFalta(contenedor.mainContext)
        return contenedor
    }

    private func categoria(_ id: String, en contexto: ModelContext) throws -> CategoriaGuardada {
        try #require(try contexto.fetch(FetchDescriptor<CategoriaGuardada>()).first { $0.id == id })
    }

    private func movimiento(_ categoriaID: String, en contexto: ModelContext) -> Movimiento {
        let m = Movimiento()
        m.categoriaID = categoriaID
        m.monto = 10_000
        contexto.insert(m)
        return m
    }

    private func cuantas(en contexto: ModelContext) throws -> Int {
        try contexto.fetchCount(FetchDescriptor<CategoriaGuardada>())
    }

    // MARK: nombre guardado

    @Test func elNombreGuardadoEsElDeLaListaYSiNoEstaElDeLaAppOElId() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        _ = try GestorCategorias.crear(nombre: "Niños y más", en: contexto)
        GestorCategorias.renombrar(try categoria("comida", en: contexto), a: "Salir a comer")
        let lista = try contexto.fetch(FetchDescriptor<CategoriaGuardada>())

        #expect(Categoria.nombreGuardado(de: "ninos-y-mas", en: lista) == "Niños y más")
        #expect(Categoria.nombreGuardado(de: "comida", en: lista) == "Salir a comer")
        #expect(Categoria.nombreGuardado(de: "cafe", en: lista) == "Café")
        #expect(Categoria.nombreGuardado(de: "cafe", en: []) == "Café")
        #expect(Categoria.nombreGuardado(de: "borrada", en: lista) == "borrada")
    }

    // MARK: crear

    @Test func crearUsaElNombreSinTildesEnMinusculasComoId() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext

        let mascotas = try GestorCategorias.crear(nombre: "Mascotas", en: contexto)

        #expect(mascotas.id == "mascotas")
        #expect(mascotas.nombre == "Mascotas")
        #expect(!mascotas.esPorDefecto)
        #expect(mascotas.tope == 0)
        #expect(try cuantas(en: contexto) == 14)
    }

    @Test func crearSeVaAlFinalDeLaLista() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext

        let primera = try GestorCategorias.crear(nombre: "Mascotas", en: contexto)
        let segunda = try GestorCategorias.crear(nombre: "Regalos", en: contexto)

        // Las 13 de la app van de 0 a 12.
        #expect(primera.orden == 13)
        #expect(segunda.orden == 14)
    }

    @Test func crearConElMismoNombreAgregaUnSufijo() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext

        let primera = try GestorCategorias.crear(nombre: "Mascotas", en: contexto)
        let segunda = try GestorCategorias.crear(nombre: "Mascotas", en: contexto)
        let tercera = try GestorCategorias.crear(nombre: "mascotas", en: contexto)

        #expect(primera.id == "mascotas")
        #expect(segunda.id == "mascotas-2")
        #expect(tercera.id == "mascotas-3")
        #expect(segunda.nombre == "Mascotas")
    }

    @Test func crearNoPisaElIdDeUnaCategoriaDeLaApp() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext

        let otra = try GestorCategorias.crear(nombre: "Otros", en: contexto)

        #expect(otra.id == "otros-2")
        // La de la app sigue intacta.
        #expect(try categoria("otros", en: contexto).nombre == "Otros")
        #expect(try categoria("otros", en: contexto).esPorDefecto)
    }

    @Test func crearQuitaTildesYEspaciosDelId() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext

        let c = try GestorCategorias.crear(nombre: "  Niños y más  ", en: contexto)
        let d = try GestorCategorias.crear(nombre: "Cosas   raras", en: contexto)

        #expect(c.id == "ninos-y-mas")
        #expect(c.nombre == "Niños y más")
        #expect(d.id == "cosas-raras")
    }

    @Test func crearConNombreEnBlancoFalla() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext

        #expect(throws: ErrorDeCategoria.nombreVacio) {
            try GestorCategorias.crear(nombre: "", en: contexto)
        }
        #expect(throws: ErrorDeCategoria.nombreVacio) {
            try GestorCategorias.crear(nombre: "  \n ", en: contexto)
        }
        #expect(try cuantas(en: contexto) == 13)
    }

    // MARK: renombrar

    @Test func renombrarCambiaElNombreYNoElId() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let comida = try categoria("comida", en: contexto)
        let m1 = movimiento("comida", en: contexto)
        let m2 = movimiento("comida", en: contexto)

        GestorCategorias.renombrar(comida, a: "Comidas")

        #expect(comida.nombre == "Comidas")
        #expect(comida.id == "comida")
        #expect(m1.categoriaID == "comida")
        #expect(m2.categoriaID == "comida")
    }

    @Test func renombrarConNombreEnBlancoNoHaceNada() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let comida = try categoria("comida", en: contexto)

        GestorCategorias.renombrar(comida, a: "")
        GestorCategorias.renombrar(comida, a: "   ")

        #expect(comida.nombre == "Comida y restaurantes")
    }

    @Test func renombrarQuitaLosEspaciosDeLosExtremos() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let comida = try categoria("comida", en: contexto)

        GestorCategorias.renombrar(comida, a: "  Comidas \n")

        #expect(comida.nombre == "Comidas")
    }

    // MARK: eliminar

    @Test func eliminarUnaPropiaMueveSusMovimientosAOtros() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let mascotas = try GestorCategorias.crear(nombre: "Mascotas", en: contexto)
        let a = movimiento("mascotas", en: contexto)
        let b = movimiento("mascotas", en: contexto)
        let ajeno = movimiento("comida", en: contexto)

        try GestorCategorias.eliminar(mascotas, en: contexto)

        #expect(a.categoriaID == "otros")
        #expect(b.categoriaID == "otros")
        #expect(ajeno.categoriaID == "comida")
        #expect(try cuantas(en: contexto) == 13)
        #expect(try contexto.fetch(FetchDescriptor<CategoriaGuardada>()).allSatisfy { $0.id != "mascotas" })
    }

    @Test func eliminarUnaDeLaAppFalla() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let comida = try categoria("comida", en: contexto)
        let m = movimiento("comida", en: contexto)

        #expect(throws: ErrorDeCategoria.esPorDefecto) {
            try GestorCategorias.eliminar(comida, en: contexto)
        }

        #expect(m.categoriaID == "comida")
        #expect(try cuantas(en: contexto) == 13)
    }

    @Test func eliminarQuitaSuTopeDeLosTopes() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let mascotas = try GestorCategorias.crear(nombre: "Mascotas", en: contexto)
        mascotas.tope = 80_000
        try GestorCategorias.reconstruirTopes(en: contexto)
        let preferencias = try #require(try contexto.fetch(FetchDescriptor<Preferencias>()).first)
        #expect(preferencias.topes.porCategoria[Categoria(id: "mascotas", nombre: "Mascotas")] == 80_000)

        try GestorCategorias.eliminar(mascotas, en: contexto)

        #expect(preferencias.topes.porCategoria[Categoria(id: "mascotas", nombre: "Mascotas")] == nil)
    }

    @Test func eliminarDejaSinCategoriaLosAliasQueApuntabanAEllaPeroConservaElNombre() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let mascotas = try GestorCategorias.crear(nombre: "Mascotas", en: contexto)
        Clasificador.recordar(
            comercioOriginal: "Pet Zone 123", nombreReal: "Pet Zone", categoriaID: "mascotas", en: contexto
        )
        Clasificador.recordar(
            comercioOriginal: "Restaurante", nombreReal: "Restaurante", categoriaID: "comida", en: contexto
        )

        try GestorCategorias.eliminar(mascotas, en: contexto)

        let alias = try contexto.fetch(FetchDescriptor<AliasComercio>())
        let petZone = try #require(alias.first { $0.clave == "PET ZONE 123" })
        #expect(petZone.categoriaID == nil)
        #expect(petZone.nombreReal == "Pet Zone")
        #expect(try #require(alias.first { $0.clave == "RESTAURANTE" }).categoriaID == "comida")
    }

    // MARK: reconstruirTopes

    @Test func losTopesPorCategoriaSalenDeLasCategoriasConTope() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let preferencias = try #require(try contexto.fetch(FetchDescriptor<Preferencias>()).first)
        let mascotas = try GestorCategorias.crear(nombre: "Mascotas", en: contexto)
        mascotas.tope = 80_000
        try categoria("comida", en: contexto).tope = 700_000
        try categoria("domicilios", en: contexto).tope = 0
        let antes = preferencias.topes

        try GestorCategorias.reconstruirTopes(en: contexto)

        let porCategoria = preferencias.topes.porCategoria
        #expect(porCategoria[.comida] == 700_000)
        #expect(porCategoria[Categoria(id: "mascotas", nombre: "Mascotas")] == 80_000)
        #expect(porCategoria[.domicilios] == nil)
        #expect(porCategoria[.suscripciones] == 370_000)
        // Solo 'porCategoria' cambia: lo demás de los topes queda igual.
        #expect(preferencias.topes.tarjeta == antes.tarjeta)
        #expect(preferencias.topes.debito == antes.debito)
        #expect(preferencias.topes.diaCorteTarjeta == antes.diaCorteTarjeta)
        #expect(porCategoria.values.allSatisfy { $0 > 0 })
    }

    @Test func sinPreferenciasReconstruirTopesNoFalla() throws {
        let contenedor = try contenedor()
        let contexto = contenedor.mainContext

        try GestorCategorias.reconstruirTopes(en: contexto)

        #expect(try contexto.fetchCount(FetchDescriptor<Preferencias>()) == 0)
    }

    // MARK: Clasificador

    @Test func recordarHaceQueElCategorizadorUseLaCategoriaElegida() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        // Sin alias, "BURG" cae en comida.
        #expect(Clasificador.categorizador(alias: []).categoria(para: "RESTAURANTE PLAZA").id == "comida")

        Clasificador.recordar(
            comercioOriginal: "Restaurante Plaza",
            nombreReal: "Restaurante · Plaza",
            categoriaID: "viajes",
            en: contexto
        )

        let alias = try contexto.fetch(FetchDescriptor<AliasComercio>())
        #expect(alias.count == 1)
        #expect(alias[0].clave == "RESTAURANTE PLAZA")
        #expect(alias[0].nombreReal == "Restaurante · Plaza")
        #expect(Clasificador.categorizador(alias: alias).categoria(para: "RESTAURANTE PLAZA").id == "viajes")
        // El descriptor se normaliza: no importa cómo llegue escrito.
        #expect(Clasificador.categorizador(alias: alias).categoria(para: "restaurante  plaza").id == "viajes")
    }

    @Test func recordarDosVecesDejaUnSoloAlias() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext

        Clasificador.recordar(
            comercioOriginal: "Restaurante Plaza", nombreReal: "Restaurante", categoriaID: "viajes", en: contexto
        )
        Clasificador.recordar(
            comercioOriginal: "RESTAURANTE  PLAZA", nombreReal: "Restaurante · Plaza", categoriaID: "comida",
            en: contexto
        )

        let alias = try contexto.fetch(FetchDescriptor<AliasComercio>())
        #expect(alias.count == 1)
        // La segunda vez actualiza el alias que ya había.
        #expect(alias[0].nombreReal == "Restaurante · Plaza")
        #expect(alias[0].categoriaID == "comida")
    }

    @Test func recordarDosVecesDejaUnSoloAliasTambienTrasGuardar() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext

        Clasificador.recordar(comercioOriginal: "Rappi", nombreReal: "Rappi", categoriaID: "domicilios", en: contexto)
        try contexto.save()
        Clasificador.recordar(comercioOriginal: "RAPPI", nombreReal: "Rappi", categoriaID: "comida", en: contexto)
        try contexto.save()

        let alias = try contexto.fetch(FetchDescriptor<AliasComercio>())
        #expect(alias.count == 1)
        #expect(alias[0].categoriaID == "comida")
    }

    @Test func recordarConUnComercioEnBlancoNoCreaNada() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext

        Clasificador.recordar(comercioOriginal: "   ", nombreReal: "Algo", categoriaID: "otros", en: contexto)

        #expect(try contexto.fetchCount(FetchDescriptor<AliasComercio>()) == 0)
    }

    @Test func elCategorizadorSaltaLosAliasSinCategoria() {
        let sinCategoria = AliasComercio()
        sinCategoria.clave = "RESTAURANTE PLAZA"
        sinCategoria.nombreReal = "Restaurante"
        sinCategoria.categoriaID = nil

        let categorizador = Clasificador.categorizador(alias: [sinCategoria])

        // Sin la categoría del alias, mandan las reglas de siempre.
        #expect(categorizador.categoria(para: "RESTAURANTE PLAZA").id == "comida")
    }

    @Test func elCategorizadorEntiendeLasCategoriasPropias() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        _ = try GestorCategorias.crear(nombre: "Mascotas", en: contexto)
        Clasificador.recordar(
            comercioOriginal: "Pet Zone", nombreReal: "Pet Zone", categoriaID: "mascotas", en: contexto
        )

        let alias = try contexto.fetch(FetchDescriptor<AliasComercio>())

        #expect(Clasificador.categorizador(alias: alias).categoria(para: "PET ZONE").id == "mascotas")
    }
}
