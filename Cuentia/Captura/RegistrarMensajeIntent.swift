import AppIntents
import CoreLocation
import CuentiaCore
import Foundation
import os
import SwiftData

// El atajo que recibe el SMS del banco. La persona arma en Atajos una automatización "Cuando llegue un mensaje que
// contiene Bancolombia" con dos acciones: "Obtener ubicación actual" y esta, "Registrar aviso del banco". La app no pide
// el permiso de ubicación: lo pide Atajos, y aquí solo llega el punto. Todo lo demás (leer el aviso, no duplicar lo que
// ya llegó por el correo, la categoría, los topes) lo hace `CapturaApp.registrar`.

struct RegistrarMensajeIntent: AppIntent {
    private static let registro = Logger(subsystem: "com.ejemplo.cuentia", category: "atajo")

    static let title: LocalizedStringResource = "Registrar aviso del banco"
    static let description = IntentDescription(
        "Lee el aviso de compra del banco y lo anota como un gasto, con el lugar donde estabas."
    )
    /// Corre sin abrir la app: la automatización tiene que ser silenciosa.
    static let openAppWhenRun = false

    @Parameter(title: "Texto")
    var texto: String

    @Parameter(title: "Ubicación")
    var ubicacion: CLPlacemark?

    /// Que Atajos muestre los dos campos en la misma línea de la acción, sin esconder la ubicación tras "Mostrar más".
    static var parameterSummary: some ParameterSummary {
        Summary("Registrar aviso \(\.$texto) en \(\.$ubicacion)")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let dialogo = try await Self.responder(
            texto: texto, ubicacion: ubicacion?.location, en: Almacen.contenedor.mainContext
        )
        return .result(dialog: IntentDialog(LocalizedStringResource(stringLiteral: dialogo)))
    }

    /// Todo lo que hace el atajo menos recibir los parámetros: busca los lugares cercanos (si hay ubicación), captura el
    /// aviso y devuelve lo que se le dice a la persona (`TextosCaptura.dialogo`).
    ///
    /// - Parameters:
    ///   - llegada: cuándo llegó el aviso; solo cuenta si el texto no trae una hora legible.
    ///   - lugaresCercanos: cómo se buscan los lugares; las pruebas ponen los suyos para no llamar a Mapas.
    ///   - hoy, defaults, enviar: los de `CapturaApp.registrar`, para las pruebas.
    /// - Throws: `ErrorDeCaptura.noSeGuardo` si no se pudo guardar en la base; el atajo lo muestra y no queda nada a medias.
    @MainActor
    static func responder(
        texto: String, ubicacion: CLLocation?, llegada: Date = .now, en contexto: ModelContext,
        lugaresCercanos: (CLLocation) async -> [LugarCercano] = BuscadorDeLugares.cercanos,
        hoy: Date = .now, defaults: UserDefaults = .standard, enviar: (AvisoTope) -> Void = AvisosApp.programar
    ) async throws -> String {
        var donde: UbicacionCaptura?
        if let ubicacion {
            donde = UbicacionCaptura(
                latitud: ubicacion.coordinate.latitude, longitud: ubicacion.coordinate.longitude, exacta: true,
                lugares: await lugaresCercanos(ubicacion)
            )
        }
        do {
            let resultado = try CapturaApp.registrar(
                texto: texto, llegada: llegada, fuente: FuenteDeAviso.sms, ubicacion: donde, en: contexto,
                hoy: hoy, defaults: defaults, enviar: enviar
            )
            return TextosCaptura.dialogo(resultado)
        } catch {
            registro.error("No se pudo registrar el aviso del banco: \(error)")
            throw ErrorDeCaptura.noSeGuardo
        }
    }
}

/// Lo que ve la persona en Atajos cuando la base no deja guardar el aviso.
enum ErrorDeCaptura: Error, CustomLocalizedStringResourceConvertible {
    case noSeGuardo

    var localizedStringResource: LocalizedStringResource {
        "No se pudo guardar el aviso. Abre Cuentia y agrégalo a mano."
    }
}

/// El atajo también aparece en la lista de atajos de la app (y se puede pedir por voz). La automatización se arma en Atajos
/// con la acción "Registrar aviso del banco", que sale de `RegistrarMensajeIntent` aunque no estuviera aquí.
struct CuentiaAtajos: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: RegistrarMensajeIntent(),
            phrases: ["Registrar aviso en \(.applicationName)"],
            shortTitle: "Registrar aviso",
            systemImageName: "banknote"
        )
    }
}
