import Testing
import Foundation
@testable import CuentiaCore

@Suite struct CategoriasTests {
    let c = Categorizador()

    @Test func reglas() {
        #expect(c.categoria(para: "Restaurante Plaza") == .comida)
        #expect(c.categoria(para: "Rappi") == .domicilios)
        #expect(c.categoria(para: "AMAZON PRIME") == .suscripciones)
        #expect(c.categoria(para: "AMAZON MKTPLACE") == .online)
        #expect(c.categoria(para: "PPRO*MICROSOFT") == .suscripciones)
        #expect(c.categoria(para: "PUMA STORE") == .ropa)
        #expect(c.categoria(para: "MAKRO CENTRO") == .mercado)
        #expect(c.categoria(para: "TERPEL AUTOPISTA") == .transporte)
        #expect(c.categoria(para: "TIENDA RARA") == .otros)
    }

    @Test func aliasGana() {
        let c2 = Categorizador(alias: ["RESTAURANTE PLAZA": .viajes])
        #expect(c2.categoria(para: "Restaurante Plaza") == .viajes)
    }

    @Test func laLlaveDelAliasSeNormalizaAlCrearElCategorizador() {
        // La llave llega sin normalizar (casing y espacios del usuario); igual gana sobre las reglas.
        let c2 = Categorizador(alias: ["Restaurante Plaza": .viajes])
        #expect(c2.categoria(para: "RESTAURANTE PLAZA") == .viajes)
        #expect(c2.categoria(para: "restaurante  plaza") == .viajes)

        let c3 = Categorizador(alias: ["  café   del parque ": .hogar])
        #expect(c3.categoria(para: "CAFE DEL PARQUE") == .hogar)
    }

    @Test func lasTreceCategoriasPorDefectoEnOrdenConSusNombres() {
        #expect(Categoria.porDefecto.count == 13)
        #expect(Categoria.porDefecto.map(\.nombre) == [
            "Comida y restaurantes", "Café", "Mercado", "Domicilios", "Transporte", "Ropa y cuidado",
            "Viajes y paseos", "Compras online", "Suscripciones", "Salud y seguros", "Hogar",
            "Servicios", "Otros"
        ])
    }

    @Test func porDefectoTiene13ConCafeDespuesDeComida() {
        #expect(Categoria.porDefecto.count == 13)
        #expect(Array(Categoria.porDefecto.map(\.id).prefix(2)) == ["comida", "cafe"])
    }

    @Test func laLlaveDeGuardadoEsElId() {
        #expect(Categoria.porDefecto.map(\.id) == [
            "comida", "cafe", "mercado", "domicilios", "transporte", "ropa", "viajes",
            "online", "suscripciones", "salud", "hogar", "servicios", "otros"
        ])
        #expect(Categoria.porDefecto == [
            .comida, .cafe, .mercado, .domicilios, .transporte, .ropa, .viajes,
            .online, .suscripciones, .salud, .hogar, .servicios, .otros
        ])
    }

    // MARK: Café

    @Test func cafeVaACafe() {
        #expect(c.categoria(para: "JUAN VALDEZ CAFE CENTRO") == .cafe)
        #expect(c.categoria(para: "TOSTAO CAFE") == .cafe)
        #expect(c.categoria(para: "STARBUCKS CENTRO") == .cafe)
        #expect(c.categoria(para: "OMA CAFE") == .cafe)
        #expect(c.categoria(para: "CREPES Y WAFFLES") == .comida)
        #expect(c.categoria(para: "EL KIOSKO") == .comida)
    }

    @Test func omaSoloComoPalabra() {
        #expect(c.categoria(para: "OMA") == .cafe)
        #expect(c.categoria(para: "TIENDA OMA SAS") == .cafe)
        #expect(c.categoria(para: "ROMA PIZZA") == .comida)
        #expect(c.categoria(para: "TOMATE") == .otros)
    }

    @Test func laReglaDeCafeEsLaPublicaYVaAntesQueLaDeComida() throws {
        let reglas = ReglaCategoria.porDefecto
        let posicionCafe = try #require(reglas.firstIndex { $0.categoria == .cafe })
        let posicionComida = try #require(reglas.firstIndex { $0.categoria == .comida })
        #expect(posicionCafe < posicionComida)
        #expect(reglas[posicionCafe].patron == ReglaCategoria.reglaCafe.patron)
        #expect(ReglaCategoria.reglaCafe.categoria == .cafe)
        // CREPES se queda en comida: ni CAFE ni TOSTAO están ya en su regla.
        #expect(!reglas[posicionComida].patron.contains("CAFE"))
        #expect(!reglas[posicionComida].patron.contains("TOSTAO"))
        #expect(reglas[posicionComida].patron.contains("CREPES"))
    }

    // MARK: categorías que crea el usuario

    @Test func dosCategoriasConElMismoIdSonIgualesAunqueCambieElNombre() {
        let a = Categoria(id: "mascotas", nombre: "Mascotas")
        let b = Categoria(id: "mascotas", nombre: "Perros y gatos")
        #expect(a == b)
        #expect(a.hashValue == b.hashValue)
        #expect(Set([a, b]).count == 1)
        #expect(a != Categoria(id: "hogar", nombre: "Mascotas"))
        #expect([a: 1][b] == 1)
    }

    @Test func unaCategoriaPropiaSeGuardaComoSuIdYVuelveConElId() throws {
        let mascotas = Categoria(id: "mascotas", nombre: "Mascotas")
        let datos = try JSONEncoder().encode([mascotas])
        #expect(String(decoding: datos, as: UTF8.self) == #"["mascotas"]"#)

        let leida = try JSONDecoder().decode([Categoria].self, from: datos)
        #expect(leida == [mascotas])
        // El nombre no se guarda: una categoría desconocida vuelve con el id como nombre; la app lo resuelve.
        #expect(leida[0].nombre == "mascotas")
    }

    @Test func unaCategoriaPorDefectoVuelveConSuNombre() throws {
        let leida = try JSONDecoder().decode(Categoria.self, from: Data(#""comida""#.utf8))
        #expect(leida == .comida)
        #expect(leida.nombre == "Comida y restaurantes")
    }

    @Test func losMontosPorCategoriaPropiaSeGuardanComoObjetoPorId() throws {
        let mascotas = Categoria(id: "mascotas", nombre: "Mascotas")
        let montos: [Categoria: Pesos] = [mascotas: 80_000, .comida: 600_000]
        let datos = try JSONEncoder().encode(montos)
        let json = try #require(try JSONSerialization.jsonObject(with: datos) as? [String: Int])
        #expect(json == ["mascotas": 80_000, "comida": 600_000])

        let leidos = try JSONDecoder().decode([Categoria: Pesos].self, from: datos)
        #expect(leidos == montos)
        #expect(leidos[Categoria(id: "mascotas", nombre: "otro nombre")] == 80_000)
    }

    @Test func unaCategoriaPropiaSirveEnUnAlias() {
        let mascotas = Categoria(id: "mascotas", nombre: "Mascotas")
        let c2 = Categorizador(alias: ["MI TIENDA": mascotas])
        #expect(c2.categoria(para: "Mi Tienda") == mascotas)
        #expect(c2.categoria(para: "Mi Tienda").nombre == "Mascotas")
        #expect(c2.categoria(para: "MAKRO") == .mercado)
    }

    @Test func unaCategoriaPropiaSirveEnLosTopesYEnElResumen() throws {
        let mascotas = Categoria(id: "mascotas", nombre: "Mascotas")
        var topes = Topes()
        topes.porCategoria[mascotas] = 120_000
        let leidos = try JSONDecoder().decode(Topes.self, from: JSONEncoder().encode(topes))
        #expect(leidos.porCategoria[mascotas] == 120_000)
        #expect(leidos.porCategoria[.comida] == 600_000)
    }

    @Test func todosLosPatronesPorDefectoCompilan() throws {
        #expect(ReglaCategoria.porDefecto.count == 10)
        for regla in ReglaCategoria.porDefecto {
            _ = try NSRegularExpression(pattern: regla.patron, options: [.caseInsensitive])
        }
    }

    @Test func ignoraTildesYMayusculas() {
        #expect(c.categoria(para: "café del parque") == .cafe)
        #expect(c.categoria(para: "  zonas   de   esta  ") == .transporte)
        #expect(c.categoria(para: "droguería la rebaja") == .salud)
    }

    @Test func dUnoSoloComoPalabra() {
        #expect(c.categoria(para: "TIENDAS D1 CENTRO") == .mercado)
        #expect(c.categoria(para: "ABCD123") == .otros)
    }

    @Test func mercadoPagoEsOnlineYPrimeEsSuscripcion() {
        #expect(c.categoria(para: "MERCADO PAGO") == .online)
        #expect(c.categoria(para: "MERCADOPAGO") == .online)
        #expect(c.categoria(para: "AMAZON  PRIME VIDEO") == .suscripciones)
    }

    @Test func gananLasReglasPrimero() {
        // "PUMA STORE" cumple las dos reglas: se queda con la primera de la lista.
        let c2 = Categorizador(reglas: [
            ReglaCategoria(categoria: .hogar, patron: "STORE"),
            ReglaCategoria(categoria: .ropa, patron: "PUMA")
        ])
        #expect(c2.categoria(para: "PUMA STORE") == .hogar)
    }

    @Test func sinReglasNiAliasEsOtros() {
        #expect(Categorizador(reglas: []).categoria(para: "RAPPI") == .otros)
    }

    @Test func textoVacioEsOtros() {
        #expect(c.categoria(para: "") == .otros)
    }
}
