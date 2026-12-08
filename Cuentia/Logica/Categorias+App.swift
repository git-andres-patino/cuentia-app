import CuentiaCore
import Foundation
import os
import SwiftData

/// Lo que puede salir mal al cambiar las categorías.
enum ErrorDeCategoria: Error, Equatable, LocalizedError {
    case nombreVacio
    case esPorDefecto

    var errorDescription: String? {
        switch self {
        case .nombreVacio: "Ponle un nombre a la categoría."
        case .esPorDefecto: "Las categorías de la app no se pueden eliminar; solo renombrar."
        }
    }
}

/// Crea, renombra y elimina las categorías de la persona (las 13 de la app y las propias).
///
/// Todo se guarda en el `id`, que no cambia nunca: renombrar no toca los movimientos.
@MainActor
enum GestorCategorias {
    /// Crea una categoría propia al final de la lista y la guarda.
    ///
    /// El `id` es el nombre sin tildes, en minúsculas y con `-` en lugar de espacios ("Niños y más" es `ninos-y-mas`);
    /// si ya existe, se le pone `-2`, `-3`… La base no impide `id`s repetidos, por eso se busca antes de crear.
    static func crear(nombre: String, en contexto: ModelContext) throws -> CategoriaGuardada {
        let nombre = nombre.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !nombre.isEmpty else { throw ErrorDeCategoria.nombreVacio }

        let existentes = try contexto.fetch(FetchDescriptor<CategoriaGuardada>())
        let usados = Set(existentes.map(\.id))
        let base = Texto.normalizar(nombre).lowercased().replacingOccurrences(of: " ", with: "-")
        var id = base
        var sufijo = 2
        while usados.contains(id) {
            id = "\(base)-\(sufijo)"
            sufijo += 1
        }

        let categoria = CategoriaGuardada()
        categoria.id = id
        categoria.nombre = nombre
        categoria.orden = (existentes.map(\.orden).max() ?? -1) + 1
        categoria.esPorDefecto = false
        contexto.insert(categoria)
        do {
            try contexto.save()
        } catch {
            contexto.rollback()
            throw error
        }
        return categoria
    }

    /// Le cambia el nombre. Un nombre en blanco se ignora. No guarda: lo hace quien la llama.
    static func renombrar(_ categoria: CategoriaGuardada, a nombre: String) {
        let nombre = nombre.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !nombre.isEmpty else { return }
        categoria.nombre = nombre
    }

    /// Elimina una categoría propia: sus movimientos pasan a `"otros"`, los alias que la usaban quedan sin
    /// categoría (conservan el nombre real) y su tope sale de los topes. Todo en un solo guardado.
    /// Las 13 categorías de la app no se eliminan.
    static func eliminar(_ categoria: CategoriaGuardada, en contexto: ModelContext) throws {
        guard !categoria.esPorDefecto else { throw ErrorDeCategoria.esPorDefecto }
        let id = categoria.id
        do {
            let movimientos = try contexto.fetch(FetchDescriptor<Movimiento>(predicate: #Predicate { $0.categoriaID == id }))
            for movimiento in movimientos { movimiento.categoriaID = Categoria.otros.id }
            for alias in try contexto.fetch(FetchDescriptor<AliasComercio>()) where alias.categoriaID == id {
                alias.categoriaID = nil
            }
            try reemplazarTopes(en: contexto, sin: id)
            contexto.delete(categoria)
            try contexto.save()
        } catch {
            contexto.rollback()
            throw error
        }
    }

    /// Pone en `Preferencias.topes.porCategoria` el tope de cada categoría que tenga uno (`tope > 0`) y guarda.
    /// Lo demás de los topes (tarjeta, débito, corte…) no cambia. Sin `Preferencias` no hace nada.
    static func reconstruirTopes(en contexto: ModelContext) throws {
        try reemplazarTopes(en: contexto, sin: nil)
        try contexto.save()
    }

    /// Reemplaza `porCategoria` con los topes de las categorías (menos la de `idExcluido`) sin guardar.
    private static func reemplazarTopes(en contexto: ModelContext, sin idExcluido: String?) throws {
        guard let preferencias = try contexto.fetch(FetchDescriptor<Preferencias>()).first else { return }
        let categorias = try contexto.fetch(FetchDescriptor<CategoriaGuardada>())
        var topes = preferencias.topes
        // La base no impide dos categorías con el mismo `id`; se queda la primera en vez de fallar.
        topes.porCategoria = Dictionary(
            categorias.filter { $0.tope > 0 && $0.id != idExcluido }.map { ($0.categoria, $0.tope) },
            uniquingKeysWith: { primera, _ in primera }
        )
        preferencias.topes = topes
    }
}

/// Lo que la app aprende de los comercios: el nombre real y la categoría que la persona les puso.
@MainActor
enum Clasificador {
    private static let registro = Logger(subsystem: "com.ejemplo.cuentia", category: "clasificador")

    /// El categorizador del núcleo con los alias de la persona. Las llaves de los alias ya vienen normalizadas;
    /// un alias sin categoría solo guarda el nombre real y no cuenta. El nombre de cada categoría es su `id`:
    /// la pantalla busca el nombre en su lista.
    static func categorizador(alias: [AliasComercio]) -> Categorizador {
        var categoriaPorClave: [String: Categoria] = [:]
        for entrada in alias where !entrada.clave.isEmpty {
            guard let id = entrada.categoriaID else { continue }
            categoriaPorClave[entrada.clave] = Categoria(id: id, nombre: id)
        }
        return Categorizador(alias: categoriaPorClave)
    }

    /// Guarda (o actualiza) el alias del comercio tal como llegó del banco. No guarda en disco: lo hace quien la llama.
    /// Sin unicidad en la base, primero busca por `clave`; si la búsqueda falla, no escribe nada para no duplicar.
    static func recordar(comercioOriginal: String, nombreReal: String, categoriaID: String, en contexto: ModelContext) {
        let clave = Texto.normalizar(comercioOriginal)
        guard !clave.isEmpty else { return }
        let nombreReal = nombreReal.trimmingCharacters(in: .whitespacesAndNewlines)

        let existentes: [AliasComercio]
        do {
            existentes = try contexto.fetch(FetchDescriptor<AliasComercio>(predicate: #Predicate { $0.clave == clave }))
        } catch {
            registro.error("No se pudo buscar el alias: \(error)")
            return
        }

        guard !existentes.isEmpty else {
            let alias = AliasComercio()
            alias.clave = clave
            alias.nombreReal = nombreReal.isEmpty ? comercioOriginal : nombreReal
            alias.categoriaID = categoriaID
            contexto.insert(alias)
            return
        }
        for alias in existentes {
            if !nombreReal.isEmpty { alias.nombreReal = nombreReal }
            alias.categoriaID = categoriaID
        }
    }
}
