import CuentiaCore
import Foundation

/// Lo que dice el atajo del SMS al terminar y lo que muestra la pantalla "Captura automática" al probar un aviso. Los
/// montos salen de `Montos.formato`.
enum TextosCaptura {
    /// Lo que dice la vista previa cuando no se pudo leer el aviso.
    static let noLoEntendi = "No lo entendí"

    /// Los pasos para armar la automatización en la app Atajos, en el orden y con los nombres de los botones del iPhone en
    /// español. Lo que va entre ** se ve en negrita (la pantalla los escribe como Markdown).
    static let pasos: [String] = [
        "Abre **Atajos** → pestaña **Automatización** → toca el **+** (arriba a la derecha) y, si aparece, **Crear automatización personal** → **Mensaje**.",
        "En **El mensaje contiene** escribe **Bancolombia**. Prende **Ejecutar inmediatamente**, apaga **Notificar al ejecutar** y toca **Siguiente**. Si no puedes apagar **Notificar al ejecutar**, Atajos mostrará su propio aviso: es normal.",
        "Toca **Agregar acción** y agrega **Obtener ubicación actual**.",
        "Agrega otra acción: **Registrar aviso del banco** (de Cuentia). En **Texto** elige la variable del mensaje que llegó (**Entrada del atajo** o **Mensaje**) y en **Ubicación**, **Ubicación actual**.",
        "Toca **Siguiente** y luego **Listo**. Desde ahora cada aviso de compra del banco se anota solo.",
    ]

    /// Lo que contesta el atajo después de capturar un aviso. Es una frase corta: la ve la persona en la notificación del
    /// atajo, o la lee Siri.
    static func dialogo(_ resultado: ResultadoCaptura) -> String {
        switch resultado {
        case let .nuevo(comercio, monto, categoria):
            "Anoté \(Montos.formato(monto)) en \(comercio) (\(categoria))."
        case let .completado(comercio):
            "Ya lo tenía: completé \(comercio)."
        case .ignorado:
            "Aviso sin compra: no anoté nada."
        case .noLeido:
            "No entendí el aviso; no anoté nada."
        }
    }

    /// Lo que se leería de `texto` si llegara como un aviso, sin guardar nada ("Probar un aviso"): qué es, el monto, el
    /// comercio y la categoría; o que no se entendió. No mira lo que ya hay guardado, así que no dice si ya estaba.
    ///
    /// - Parameters:
    ///   - categorizador: el del núcleo con los alias de la persona (`Clasificador.categorizador(alias:)`), para que la
    ///     categoría sea la misma que se guardaría. Sin alias, la de por defecto.
    ///   - nombreDeCategoria: cómo se escribe una categoría; la pantalla pasa los nombres de la lista de la persona. Por
    ///     defecto, el de las categorías que trae la app.
    static func vistaPrevia(
        _ texto: String,
        categorizador: Categorizador = Categorizador(),
        nombreDeCategoria: (Categoria) -> String = nombreDeLaApp
    ) -> String {
        let plan = Importador.planear([AvisoCorreo(fecha: .now, texto: texto)], categorizador: categorizador)
        if !plan.ignorados.isEmpty { return "Aviso sin compra: no se anotaría nada" }
        guard plan.noLeidos.isEmpty, let leido = plan.nuevos.first else { return noLoEntendi }

        let monto = "Monto: \(Montos.formato(leido.monto))"
        switch leido.clase {
        case .ingreso:
            return "Leí una entrada de plata.\n\(monto)\nDetalle: \(leido.comercio)"
        case .entreCuentas:
            return "Leí un movimiento entre tus cuentas: no es un gasto.\n\(monto)\nDetalle: \(leido.comercio)"
        default:
            return """
            Leí una compra.
            \(monto)
            Comercio: \(leido.comercio)
            Categoría: \(nombreDeCategoria(leido.categoria))
            """
        }
    }

    /// El nombre de una categoría cuando no se tiene la lista de la persona: el de las que trae la app.
    static func nombreDeLaApp(_ categoria: Categoria) -> String {
        Categoria.nombreGuardado(de: categoria.id, en: [])
    }
}
