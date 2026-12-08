import Foundation

/// Una categoría de gasto. Es un valor abierto: además de las 13 que trae la app (`porDefecto`), la persona
/// puede crear las suyas con `Categoria(id:nombre:)`.
///
/// La identidad es el `id` (la llave con la que se guarda en la base y en el JSON de los topes); el `nombre` es
/// lo que se ve en pantalla y se puede cambiar sin perder la identidad. Por eso `==` y `hash` miran solo el `id`.
public struct Categoria: Hashable, Codable, CodingKeyRepresentable, Sendable {
    public let id: String
    public var nombre: String

    public init(id: String, nombre: String) {
        self.id = id
        self.nombre = nombre
    }

    public static func == (a: Categoria, b: Categoria) -> Bool { a.id == b.id }

    public func hash(into hasher: inout Hasher) { hasher.combine(id) }

    // MARK: Las categorías que trae la app

    public static let comida = Categoria(id: "comida", nombre: "Comida y restaurantes")
    public static let cafe = Categoria(id: "cafe", nombre: "Café")
    public static let mercado = Categoria(id: "mercado", nombre: "Mercado")
    public static let domicilios = Categoria(id: "domicilios", nombre: "Domicilios")
    public static let transporte = Categoria(id: "transporte", nombre: "Transporte")
    public static let ropa = Categoria(id: "ropa", nombre: "Ropa y cuidado")
    public static let viajes = Categoria(id: "viajes", nombre: "Viajes y paseos")
    public static let online = Categoria(id: "online", nombre: "Compras online")
    public static let suscripciones = Categoria(id: "suscripciones", nombre: "Suscripciones")
    public static let salud = Categoria(id: "salud", nombre: "Salud y seguros")
    public static let hogar = Categoria(id: "hogar", nombre: "Hogar")
    public static let servicios = Categoria(id: "servicios", nombre: "Servicios")
    public static let otros = Categoria(id: "otros", nombre: "Otros")

    /// Las 13 de la app, en el orden en que se muestran.
    public static let porDefecto: [Categoria] = [
        comida, cafe, mercado, domicilios, transporte, ropa, viajes, online, suscripciones, salud, hogar, servicios, otros
    ]

    // MARK: Guardado

    /// Se guarda solo el `id`. Al leer, un `id` de `porDefecto` vuelve con su nombre; uno que no se conoce vuelve
    /// con el `id` como nombre, y la app lo cambia por el nombre que tiene guardado en su lista.
    public init(from decoder: Decoder) throws {
        let id = try decoder.singleValueContainer().decode(String.self)
        self = Categoria.conocida(id: id)
    }

    public func encode(to encoder: Encoder) throws {
        var contenedor = encoder.singleValueContainer()
        try contenedor.encode(id)
    }

    /// Para que `[Categoria: Pesos]` se guarde como un objeto JSON con el `id` como llave.
    public var codingKey: any CodingKey { LlaveDeCategoria(id) }

    public init?<T: CodingKey>(codingKey: T) {
        self = Categoria.conocida(id: codingKey.stringValue)
    }

    private static func conocida(id: String) -> Categoria {
        porDefecto.first { $0.id == id } ?? Categoria(id: id, nombre: id)
    }

    private struct LlaveDeCategoria: CodingKey {
        let stringValue: String
        var intValue: Int? { nil }

        init(_ id: String) { stringValue = id }
        init?(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { nil }
    }
}

/// Una regla: si el texto del comercio cumple el patrón (expresión regular, sin distinguir mayúsculas), es de esa categoría.
public struct ReglaCategoria: Sendable {
    public let categoria: Categoria
    public let patron: String

    public init(categoria: Categoria, patron: String) {
        self.categoria = categoria
        self.patron = patron
    }

    /// La regla de Café: va antes que la de comida, así que un café con nombre de restaurante ("CAFE", "TOSTAO") queda
    /// en Café. Es pública para que la app pueda pasar a Café los movimientos viejos que la regla de antes mandó a comida.
    public static let reglaCafe = ReglaCategoria(
        categoria: .cafe, patron: #"CAFE|COFFEE|JUAN VALDEZ|TOSTAO|STARBUCKS|\bOMA\b"#
    )

    /// Reglas de `categorias.json`, en el mismo orden: gana la primera que coincide.
    /// "Transferencias" y "Efectivo" no están aquí: son medios de pago, no categorías.
    public static let porDefecto: [ReglaCategoria] = [
        ReglaCategoria(categoria: .mercado, patron: #"MAKRO|TIENDAS ARA|EXITO|JUMBO|OLIMPICA|\bD1\b|ALKOSTO|CARULLA|SUPERMERCADO|MINIMERCADO"#),
        ReglaCategoria(categoria: .domicilios, patron: "RAPPI|DIDI"),
        reglaCafe,
        ReglaCategoria(categoria: .comida, patron: "CREPES|BURG|PARRILLA|PIZZ|KFC|MCDONALD|KIOSKO|FRISBY|SUBWAY|RESTAURANTE|PANADERIA"),
        ReglaCategoria(categoria: .suscripciones, patron: "APPLE|NETFLIX|PRIME|DISNEY|YOUTUBE|GOOGLE|MICROSOFT|SPOTIFY|HBO|ANTHROPIC|OPENAI"),
        ReglaCategoria(categoria: .online, patron: "MERC.?PAGO|MERPAGO|MERCADO ?PAGO|AMAZON(?! PRIME)|BOLD|WOMPI|IKEA"),
        ReglaCategoria(categoria: .ropa, patron: "PUMA|LEVIS|MATTELSA|AMERICANINO|SPORT LINE|SPEEDO|BOTICARIO|VELEZ|STUDIO F|ZARA"),
        ReglaCategoria(categoria: .salud, patron: "SEGURO|SBS|DROGUER|FARMA|CLINICA"),
        ReglaCategoria(categoria: .hogar, patron: "HOMECENTER"),
        ReglaCategoria(categoria: .transporte, patron: "PARQUEADERO|ZONAS DE ESTA|TERPEL|PRIMAX|PEAJE|AUTOS|UBER")
    ]
}

/// Decide la categoría de un comercio. Primero mira los alias que el usuario ya corrigió; si no hay, usa las reglas.
public struct Categorizador: Sendable {
    private let reglas: [(categoria: Categoria, regex: NSRegularExpression)]
    private let alias: [String: Categoria]

    /// - Parameter alias: llave = el descriptor del comercio; aquí se normaliza con `Texto.normalizar`, así que
    ///   no importa cómo venga escrito. Si dos llaves quedan iguales ya normalizadas, queda una de las dos
    ///   (sin orden definido). Un alias gana sobre las reglas.
    /// Las expresiones regulares se compilan una sola vez, aquí; un patrón inválido se ignora.
    public init(reglas: [ReglaCategoria] = ReglaCategoria.porDefecto, alias: [String: Categoria] = [:]) {
        self.reglas = reglas.compactMap { regla in
            guard let regex = try? NSRegularExpression(pattern: regla.patron, options: [.caseInsensitive]) else { return nil }
            return (regla.categoria, regex)
        }
        self.alias = Dictionary(
            alias.map { (Texto.normalizar($0.key), $0.value) },
            uniquingKeysWith: { _, nuevo in nuevo }
        )
    }

    public func categoria(para comercio: String) -> Categoria {
        let texto = Texto.normalizar(comercio)
        if let categoria = alias[texto] { return categoria }
        let rango = NSRange(texto.startIndex..., in: texto)
        for regla in reglas where regla.regex.firstMatch(in: texto, options: [], range: rango) != nil {
            return regla.categoria
        }
        return .otros
    }
}
