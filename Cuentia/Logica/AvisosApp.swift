import CuentiaCore
import Foundation
import os
import SwiftData
import UserNotifications

// Los avisos de topes: una notificación cuando el gasto del mes cruza el 50, el 80 o el 100 % de la tarjeta o el débito,
// o el 80 % de una categoría con tope. Qué niveles se cruzaron y cuál se avisa lo decide el núcleo (`AvisosDeTope`);
// aquí se calcula el gasto antes y después de un cambio, se recuerda qué ya se avisó (para no repetir) y se manda la
// notificación local. Es la única notificación de la app: la captura por SMS no muestra ninguna propia.

@MainActor
enum AvisosApp {
    private nonisolated static let registro = Logger(subsystem: "com.ejemplo.cuentia", category: "avisos")

    /// Las claves ya avisadas (`[String]`), por dispositivo: cada una (mes + tope + nivel) se avisa una sola vez.
    static let claveEnviados = "avisosEnviados"
    /// El interruptor de la persona (`Bool`). Sin valor es que está prendido.
    static let claveActivados = "avisosDeTopes"

    /// Lo gastado en el mes de `hoy`, con lo que hay en la base y los topes de `Preferencias`: la misma cuenta de Inicio.
    /// Se calcula antes de guardar un cambio (`antes`) y `revisar` calcula el de después.
    static func resumenDelMes(en contexto: ModelContext, hoy: Date) throws -> ResumenMes {
        Tablero.resumenMes(
            movimientos: try contexto.fetch(FetchDescriptor<Movimiento>()),
            categorias: try contexto.fetch(FetchDescriptor<CategoriaGuardada>()),
            topes: try topes(en: contexto),
            hoy: hoy
        )
    }

    /// Manda los avisos de los topes que el cambio ya guardado acaba de cruzar. `antes` es el resumen del mes de **antes**
    /// del cambio; el de después sale de la base.
    ///
    /// De cada tope se avisa solo el nivel más alto que se cruzó. Las claves de todos los niveles cruzados (también los
    /// bajos que se saltaron) quedan en `defaults`, así que ni ese aviso ni los saltados vuelven. Con el interruptor
    /// apagado no se manda ni se recuerda nada.
    ///
    /// - Parameters:
    ///   - hoy: define el mes (y, para la tarjeta, el ciclo) y los días que faltan para que termine.
    ///   - defaults: dónde se recuerdan las claves y se lee el interruptor; las pruebas usan uno propio.
    ///   - enviar: cómo se manda cada aviso; las pruebas lo capturan para no tocar el centro de notificaciones.
    static func revisar(
        antes: ResumenMes,
        en contexto: ModelContext,
        hoy: Date = .now,
        defaults: UserDefaults = .standard,
        enviar: (AvisoTope) -> Void = AvisosApp.programar
    ) {
        guard defaults.object(forKey: claveActivados) as? Bool ?? true else { return }

        let despues: ResumenMes
        let topes: Topes
        do {
            despues = try resumenDelMes(en: contexto, hoy: hoy)
            topes = try Self.topes(en: contexto)
        } catch {
            registro.error("No se pudieron calcular los avisos de topes: \(error)")
            return
        }

        let mes = mesClave(hoy)
        let yaEnviados = Set(defaults.stringArray(forKey: claveEnviados) ?? [])
        let nuevos = AvisosDeTope.nuevos(
            antes: antes, despues: despues, topes: topes, mes: mes,
            diasRestantes: Tablero.diasRestantes(en: hoy), yaEnviados: yaEnviados
        )
        nuevos.forEach(enviar)

        let cruzadas = AvisosDeTope.clavesCruzadas(antes: antes, despues: despues, topes: topes, mes: mes)
        let todas = yaEnviados.union(cruzadas).union(nuevos.map(\.clave))
        if todas != yaEnviados {
            defaults.set(todas.sorted(), forKey: claveEnviados)
        }
    }

    /// Los topes de la persona; si todavía no hay `Preferencias`, los de por defecto. Cada categoría con tope lleva el nombre
    /// que la persona le tiene en su lista (no su `id`): es el que sale en el título y el texto del aviso.
    private static func topes(en contexto: ModelContext) throws -> Topes {
        var topes = try contexto.fetch(FetchDescriptor<Preferencias>()).first?.topes ?? Topes()
        let categorias = try contexto.fetch(FetchDescriptor<CategoriaGuardada>())
        topes.porCategoria = Dictionary(
            topes.porCategoria.map { categoria, tope in
                (Categoria(id: categoria.id, nombre: Categoria.nombreGuardado(de: categoria.id, en: categorias)), tope)
            },
            uniquingKeysWith: { primera, _ in primera }
        )
        return topes
    }

    // MARK: - Notificaciones

    /// Pide permiso para las notificaciones (la primera vez que se abre la app; después el sistema no vuelve a preguntar)
    /// y deja que un aviso se vea también con la app abierta, por ejemplo al guardar un gasto a mano.
    static func pedirPermiso() async {
        let centro = UNUserNotificationCenter.current()
        centro.delegate = presentador
        do {
            _ = try await centro.requestAuthorization(options: [.alert, .sound])
        } catch {
            registro.error("No se pudo pedir el permiso de notificaciones: \(error)")
        }
    }

    /// Manda ahora mismo una notificación local con el aviso. La `clave` es su identificador: el mismo aviso no se apila.
    /// No toca la base ni nada de la pantalla, así que no pide el actor principal.
    nonisolated static func programar(_ aviso: AvisoTope) {
        let contenido = UNMutableNotificationContent()
        contenido.title = aviso.titulo
        contenido.body = aviso.cuerpo
        contenido.sound = .default
        let pedido = UNNotificationRequest(identifier: aviso.clave, content: contenido, trigger: nil)
        UNUserNotificationCenter.current().add(pedido) { error in
            if let error { registro.error("No se pudo mandar el aviso de tope: \(error)") }
        }
    }

    /// El centro de notificaciones lo guarda sin dueño: hay que mantenerlo vivo.
    private static let presentador = PresentadorDeAvisos()
}

/// Sin esto, el sistema no muestra una notificación mientras la app está abierta.
private final class PresentadorDeAvisos: NSObject, UNUserNotificationCenterDelegate {
    func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}
