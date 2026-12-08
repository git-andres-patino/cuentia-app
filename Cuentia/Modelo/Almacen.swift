import os
import SwiftData

/// La base de datos de la app, abierta una sola vez. La usan `CuentiaApp` y, más adelante, el atajo que guarda el SMS
/// (`App Intent`): los dos corren en el mismo proceso y tienen que escribir en el mismo contenedor, así que no hay un
/// segundo que abrir ni un grupo de apps que compartir.
enum Almacen {
    private static let registro = Logger(subsystem: "com.ejemplo.cuentia", category: "arranque")

    /// Se abre la primera vez que alguien lo pide y ahí mismo se hacen los pasos de arranque, una sola vez por proceso:
    ///
    /// 1. Cargar los datos iniciales si la base está vacía (`cargarSiHaceFalta`).
    /// 2. Poner al día lo que dejó la semilla vieja en una base ya instalada (`ponerAlDiaLosFijos`).
    /// 3. Agregar la categoría Café a esa base ya instalada (`ponerAlDiaCafe`).
    ///
    /// Cada paso va por separado: si uno falla, la app abre igual y el error queda en el registro. Una base de una versión
    /// anterior se abre sin perder nada, porque todo lo que se agregó a los modelos es opcional o trae un valor por defecto.
    @MainActor
    static let contenedor: ModelContainer = {
        let contenedor: ModelContainer
        do {
            contenedor = try ModelContainer(for: Schema(Esquema.modelos))
        } catch {
            // Sin base de datos la app no puede hacer nada útil.
            fatalError("No se pudo abrir la base de datos: \(error)")
        }

        // Los datos iniciales se cargan una sola vez, antes de que se dibuje la primera pantalla.
        // Si falla, la app abre igual (con la base vacía) y el error queda en el registro.
        do {
            try Semilla.cargarSiHaceFalta(contenedor.mainContext)
        } catch {
            registro.error("No se pudieron cargar los datos iniciales: \(error)")
        }

        // La app ya estaba instalada con la semilla vieja (un fijo "vida" de más y Internet en 110.000): se pone al día en
        // cada arranque, y si no hay nada viejo no hace nada.
        do {
            try Semilla.ponerAlDiaLosFijos(contenedor.mainContext)
        } catch {
            registro.error("No se pudo poner al día la semilla vieja: \(error)")
        }

        // La app ya estaba instalada sin la categoría Café: se agrega una vez, y en un arranque siguiente no hace nada.
        do {
            try Semilla.ponerAlDiaCafe(contenedor.mainContext)
        } catch {
            registro.error("No se pudo agregar la categoría Café: \(error)")
        }

        return contenedor
    }()
}
