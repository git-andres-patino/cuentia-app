import Foundation

/// Una notificación de tope: `clave` identifica (mes + tope + nivel) para no avisar dos veces lo mismo.
public struct AvisoTope: Equatable, Sendable {
    public var clave: String
    public var titulo: String
    public var cuerpo: String

    public init(clave: String, titulo: String, cuerpo: String) {
        self.clave = clave
        self.titulo = titulo
        self.cuerpo = cuerpo
    }
}

/// Decide qué avisos de tope se mandan cuando el gasto del mes pasa de `antes` a `despues`.
///
/// La tarjeta y el débito avisan al 50, 80 y 100 %; cada categoría con tope, solo al 80 %.
public enum AvisosDeTope {
    /// Un tope que se vigila: la tarjeta, el débito o una categoría.
    private struct Vigilado {
        /// Va en la clave: `tarjeta`, `debito` o el `id` de la categoría.
        let id: String
        /// Cómo se nombra en el título ("Tarjeta") y en el cuerpo ("la tarjeta").
        let enTitulo: String
        let enCuerpo: String
        let tope: Pesos
        let antes: Pesos
        let despues: Pesos
        let niveles: [Double]

        var cruzados: [Double] {
            Umbrales.cruzados(antes: antes, despues: despues, tope: tope, niveles: niveles)
        }
    }

    /// Los avisos que faltan por mandar. Si un solo movimiento cruza varios niveles de un mismo tope, sale uno solo,
    /// el más alto (menos notificaciones). Una `clave` que ya está en `yaEnviados` no vuelve. Para que los niveles
    /// más bajos que se saltaron tampoco salgan después, la app agrega a `yaEnviados` todas las de `clavesCruzadas`.
    ///
    /// - Parameters:
    ///   - mes: el mes del aviso en el formato de la clave, por ejemplo `"2026-12"`.
    ///   - diasRestantes: los días que faltan para que termine el periodo; con 0 o menos no se dice cuántos faltan.
    public static func nuevos(
        antes: ResumenMes,
        despues: ResumenMes,
        topes: Topes,
        mes: String,
        diasRestantes: Int,
        yaEnviados: Set<String>
    ) -> [AvisoTope] {
        vigilados(antes: antes, despues: despues, topes: topes).compactMap { vigilado in
            guard let nivel = vigilado.cruzados.max() else { return nil }
            let clave = claveDe(mes: mes, id: vigilado.id, nivel: nivel)
            guard !yaEnviados.contains(clave) else { return nil }

            let porcentaje = porcentajeDe(nivel)
            return AvisoTope(
                clave: clave,
                titulo: "\(vigilado.enTitulo) al \(porcentaje) %",
                cuerpo: cuerpo(vigilado, porcentaje: porcentaje, diasRestantes: diasRestantes)
            )
        }
    }

    /// Las claves de todos los niveles que este movimiento cruzó, también los bajos que `nuevos` no avisa porque
    /// se cruzó uno más alto a la vez. La app las agrega a `yaEnviados` después de mandar los avisos.
    public static func clavesCruzadas(
        antes: ResumenMes,
        despues: ResumenMes,
        topes: Topes,
        mes: String
    ) -> [String] {
        vigilados(antes: antes, despues: despues, topes: topes).flatMap { vigilado in
            vigilado.cruzados.map { claveDe(mes: mes, id: vigilado.id, nivel: $0) }
        }
    }

    /// Primero la tarjeta, luego el débito y al final las categorías con tope, ordenadas por `id` para que el
    /// resultado no cambie de una vez a otra.
    private static func vigilados(antes: ResumenMes, despues: ResumenMes, topes: Topes) -> [Vigilado] {
        var lista = [
            Vigilado(
                id: "tarjeta", enTitulo: "Tarjeta", enCuerpo: "la tarjeta",
                tope: topes.tarjeta, antes: antes.tarjeta, despues: despues.tarjeta, niveles: [0.5, 0.8, 1.0]
            ),
            Vigilado(
                id: "debito", enTitulo: "Débito", enCuerpo: "el débito",
                tope: topes.debito, antes: antes.debito, despues: despues.debito, niveles: [0.5, 0.8, 1.0]
            )
        ]
        for (categoria, tope) in topes.porCategoria.sorted(by: { $0.key.id < $1.key.id }) where tope > 0 {
            lista.append(Vigilado(
                id: categoria.id, enTitulo: categoria.nombre, enCuerpo: categoria.nombre,
                tope: tope, antes: antes.porCategoria[categoria] ?? 0, despues: despues.porCategoria[categoria] ?? 0,
                niveles: [0.8]
            ))
        }
        return lista
    }

    private static func claveDe(mes: String, id: String, nivel: Double) -> String {
        "\(mes)|\(id)|\(porcentajeDe(nivel))"
    }

    /// 0.8 → 80.
    private static func porcentajeDe(_ nivel: Double) -> Int {
        Int((nivel * 100).rounded())
    }

    private static func cuerpo(_ v: Vigilado, porcentaje: Int, diasRestantes: Int) -> String {
        var texto = "Llevas \(Montos.formato(v.despues)) de \(Montos.formato(v.tope)) en \(v.enCuerpo) este mes (\(porcentaje) %)."
        if diasRestantes == 1 {
            texto += " Falta 1 día."
        } else if diasRestantes > 1 {
            texto += " Faltan \(diasRestantes) días."
        }
        return texto
    }
}
