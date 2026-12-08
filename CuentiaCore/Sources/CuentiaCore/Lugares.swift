import Foundation

/// Qué clase de sitio es un lugar cercano al momento de la compra.
public enum TipoLugar: String, Sendable {
    case cafe, restaurante, supermercado, otro
}

/// Un sitio que la app encontró cerca de donde se hizo la compra.
public struct LugarCercano: Hashable, Sendable {
    public var nombre: String
    public var tipo: TipoLugar
    /// Distancia desde el punto de la compra, en metros.
    public var distanciaMetros: Double

    public init(nombre: String, tipo: TipoLugar, distanciaMetros: Double) {
        self.nombre = nombre
        self.tipo = tipo
        self.distanciaMetros = distanciaMetros
    }
}

/// Usa el lugar donde se hizo la compra para afinar la categoría. El lugar solo decide entre comida/otros y
/// Café: nunca pisa un alias de la persona ni otra categoría (una droguería junto a un café sigue siendo salud).
public enum CategoriaPorLugar {
    /// Hasta qué distancia un lugar vale como pista para "¿Fue aquí?".
    static let maxMetrosPista: Double = 150
    /// Hasta qué distancia un café cercano cambia la categoría a Café.
    static let maxMetrosCafe: Double = 60

    /// - Returns: `lugar` es el nombre del lugar más cercano a 150 m o menos (la pista para "¿Fue aquí?"), o `nil`
    ///   si no hay ninguno. La categoría pasa a `.cafe` solo si no hay alias, la categoría es `.comida` u `.otros`
    ///   y el lugar más cercano a 60 m o menos es un café.
    public static func ajustar(
        _ categoria: Categoria,
        tieneAlias: Bool,
        lugares: [LugarCercano]
    ) -> (categoria: Categoria, lugar: String?) {
        let alAlcance = lugares.filter { $0.distanciaMetros <= maxMetrosPista }
        guard let masCercano = alAlcance.min(by: { $0.distanciaMetros < $1.distanciaMetros }) else {
            return (categoria, nil)
        }

        let puedeCambiar = !tieneAlias && (categoria == .comida || categoria == .otros)
        if puedeCambiar, masCercano.tipo == .cafe, masCercano.distanciaMetros <= maxMetrosCafe {
            return (.cafe, masCercano.nombre)
        }
        return (categoria, masCercano.nombre)
    }
}

/// Una compra con su ubicación, para agruparla en zonas de gasto.
public struct PuntoDeGasto: Sendable {
    public var latitud: Double
    public var longitud: Double
    public var monto: Pesos
    public var nombre: String

    public init(latitud: Double, longitud: Double, monto: Pesos, nombre: String) {
        self.latitud = latitud
        self.longitud = longitud
        self.monto = monto
        self.nombre = nombre
    }
}

/// Un sitio donde se gasta seguido: varias compras cerca unas de otras.
public struct ZonaDeGasto: Equatable, Sendable {
    public var nombre: String
    public var total: Pesos
    public var cantidad: Int
    /// El centro de la zona: la ubicación de la primera compra que la formó.
    public var latitud: Double
    public var longitud: Double

    public init(nombre: String, total: Pesos, cantidad: Int, latitud: Double, longitud: Double) {
        self.nombre = nombre
        self.total = total
        self.cantidad = cantidad
        self.latitud = latitud
        self.longitud = longitud
    }
}

public enum ZonasDeGasto {
    /// Agrupa las compras en zonas. Es voraz: cada compra entra a la primera zona cuyo centro (su primera compra)
    /// está a `radioMetros` o menos; si no hay ninguna, abre una zona nueva. El nombre de la zona es el que más se
    /// repite entre sus compras (en un empate, el que apareció primero). Salen de mayor a menor total; con el mismo
    /// total, en el orden en que se formaron.
    public static func agrupar(_ puntos: [PuntoDeGasto], radioMetros: Double = 100) -> [ZonaDeGasto] {
        var grupos: [[PuntoDeGasto]] = []
        for punto in puntos {
            let zona = grupos.firstIndex { grupo in
                let centro = grupo[0]
                return Distancia.metros(
                    latitud1: centro.latitud, longitud1: centro.longitud,
                    latitud2: punto.latitud, longitud2: punto.longitud
                ) <= radioMetros
            }
            if let zona {
                grupos[zona].append(punto)
            } else {
                grupos.append([punto])
            }
        }

        let zonas = grupos.map { grupo in
            ZonaDeGasto(
                nombre: nombreMasFrecuente(grupo),
                total: grupo.reduce(0) { $0 + $1.monto },
                cantidad: grupo.count,
                latitud: grupo[0].latitud,
                longitud: grupo[0].longitud
            )
        }
        return zonas.enumerated()
            .sorted { $0.element.total != $1.element.total ? $0.element.total > $1.element.total : $0.offset < $1.offset }
            .map(\.element)
    }

    /// El nombre que más veces aparece; en un empate, el primero en aparecer.
    private static func nombreMasFrecuente(_ puntos: [PuntoDeGasto]) -> String {
        var veces: [String: Int] = [:]
        var enOrden: [String] = []
        for punto in puntos {
            if veces[punto.nombre] == nil { enOrden.append(punto.nombre) }
            veces[punto.nombre, default: 0] += 1
        }
        var ganador = enOrden[0]
        for nombre in enOrden where veces[nombre]! > veces[ganador]! { ganador = nombre }
        return ganador
    }
}

enum Distancia {
    /// Radio medio de la Tierra, en metros.
    private static let radioTierra: Double = 6_371_000

    /// Distancia en metros sobre la superficie entre dos puntos (fórmula del haversine).
    static func metros(latitud1: Double, longitud1: Double, latitud2: Double, longitud2: Double) -> Double {
        let aRadianes = Double.pi / 180
        let f1 = latitud1 * aRadianes
        let f2 = latitud2 * aRadianes
        let df = (latitud2 - latitud1) * aRadianes
        let dl = (longitud2 - longitud1) * aRadianes
        let a = sin(df / 2) * sin(df / 2) + cos(f1) * cos(f2) * sin(dl / 2) * sin(dl / 2)
        return 2 * radioTierra * asin(min(1, a.squareRoot()))
    }
}
