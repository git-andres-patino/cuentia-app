import Foundation

/// Un aviso de Bancolombia tal como llegó al correo: cuándo llegó y el texto del aviso.
///
/// Es la entrada del importador, venga de un archivo de texto (paso A) o de Gmail (plan 4).
public struct AvisoCorreo: Hashable, Sendable {
    /// La fecha del correo; si no se sabe, `nil`. Solo se usa cuando el texto del aviso no trae una fecha legible.
    public let fecha: Date?
    public let texto: String

    public init(fecha: Date?, texto: String) {
        self.fecha = fecha
        self.texto = texto
    }
}

/// Un aviso ya leído y convertido en lo que se guarda: un movimiento con su clase y su categoría.
public struct MovimientoImportable: Hashable, Sendable, Identifiable {
    public var fecha: Date
    public var monto: Pesos
    /// El nombre con el que se guarda y se muestra: el comercio, "Pago QR", "Transferencia a …" o "Recibido de …".
    public var comercio: String
    public var medio: Medio
    /// Los últimos 4 de la tarjeta o de la cuenta ("9876", "1234"), o el tipo de cuenta de una entrada ("AHORROS").
    public var cuenta: String?
    /// `.gasto`, `.entreCuentas` (una transferencia a una cuenta propia) o `.ingreso`.
    public var clase: Clase
    public var categoria: Categoria
    /// El texto del aviso tal como llegó.
    public var textoOriginal: String
    /// Cuántos datos útiles trajo el aviso (para `HuellaMovimiento`).
    public var camposConDato: Int
    /// La llave del aviso, si la trae (el destino de una transferencia o de un pago con QR).
    public var llave: String?
    /// `true` si la plata entró a la cuenta. Un ingreso lo es siempre; una entrada de una cuenta propia (`.entreCuentas`)
    /// también, y se distingue de la salida hacia ella.
    public var esEntrada: Bool
    /// `true` si la `fecha` es la hora que dice el texto del aviso; `false` si el texto no traía una hora legible y se usó
    /// la de llegada del correo o del SMS (`AvisoCorreo.fecha`).
    public var horaExacta: Bool

    public init(
        fecha: Date, monto: Pesos, comercio: String, medio: Medio, cuenta: String?, clase: Clase,
        categoria: Categoria, textoOriginal: String, camposConDato: Int, llave: String? = nil, esEntrada: Bool? = nil,
        horaExacta: Bool = true
    ) {
        self.fecha = fecha
        self.monto = monto
        self.comercio = comercio
        self.medio = medio
        self.cuenta = cuenta
        self.clase = clase
        self.categoria = categoria
        self.textoOriginal = textoOriginal
        self.camposConDato = camposConDato
        self.llave = llave
        self.esEntrada = esEntrada ?? (clase == .ingreso)
        self.horaExacta = horaExacta
    }

    public var id: String { "\(fecha.timeIntervalSince1970)|\(monto)|\(cuenta ?? "-")|\(comercio)" }

    /// La huella para saber si ya está guardado: su cuenta, monto, fecha y si la hora es la del texto.
    public var huella: HuellaMovimiento {
        HuellaMovimiento(cuenta: cuenta, monto: monto, fecha: fecha, camposConDato: camposConDato, horaExacta: horaExacta)
    }

    /// Qué dice el aviso, sin tolerancia: dos avisos de una misma lista son el mismo solo si coinciden en la dirección,
    /// la cuenta, el monto, el minuto, el nombre y la llave.
    var clave: String {
        [esEntrada ? "entra" : "sale", cuenta ?? "-", String(monto), String(Int(fecha.timeIntervalSince1970)),
         Texto.normalizar(comercio), llave ?? "-"].joined(separator: "|")
    }
}

/// La huella de un movimiento que ya está guardado, con su dirección: una entrada y una salida del mismo monto en
/// la misma cuenta no son el mismo movimiento aunque pasen con minutos de diferencia.
public struct HuellaGuardada: Hashable, Sendable {
    public let huella: HuellaMovimiento
    public let esIngreso: Bool

    public init(huella: HuellaMovimiento, esIngreso: Bool) {
        self.huella = huella
        self.esIngreso = esIngreso
    }
}

/// Lo que saldría de importar una lista de avisos, antes de guardar nada.
public struct PlanDeImportacion: Equatable, Sendable {
    /// Lo que se guardaría, en el orden de los avisos.
    public var nuevos: [MovimientoImportable]
    /// Lo que ya estaba guardado (o ya apareció antes en la misma lista): no se vuelve a guardar.
    public var repetidos: [MovimientoImportable]
    /// Avisos que no son un movimiento: la tarjeta se encendió o se apagó, una compra no fue exitosa.
    public var ignorados: [AvisoCorreo]
    /// Avisos que no se entendieron (formato desconocido o sin ninguna fecha), con su texto para que la persona los vea.
    public var noLeidos: [AvisoCorreo]

    public init(
        nuevos: [MovimientoImportable] = [], repetidos: [MovimientoImportable] = [],
        ignorados: [AvisoCorreo] = [], noLeidos: [AvisoCorreo] = []
    ) {
        self.nuevos = nuevos
        self.repetidos = repetidos
        self.ignorados = ignorados
        self.noLeidos = noLeidos
    }
}

/// Convierte avisos de Bancolombia en movimientos. Es lógica pura: no guarda nada, solo dice qué se guardaría.
public enum Importador {
    /// Un archivo de texto con un aviso por línea: `<fecha ISO 8601 del correo><TAB><texto del aviso>`.
    ///
    /// Las líneas en blanco se saltan. Una línea cuyo comienzo no es una fecha ISO 8601 seguida de un tab se toma
    /// completa como el texto de un aviso sin fecha de correo (el aviso se lee igual y la fecha sale de su texto).
    public static func avisos(desdeArchivo archivo: String) -> [AvisoCorreo] {
        var contenido = Substring(archivo)
        if contenido.first == "\u{FEFF}" { contenido = contenido.dropFirst() }
        return contenido.split(whereSeparator: \.isNewline).compactMap { linea in
            let texto = linea.trimmingCharacters(in: .whitespaces)
            guard !texto.isEmpty else { return nil }
            if let tab = texto.firstIndex(of: "\t"), let fecha = fechaISO(String(texto[..<tab])) {
                let aviso = texto[texto.index(after: tab)...].trimmingCharacters(in: .whitespaces)
                return aviso.isEmpty ? nil : AvisoCorreo(fecha: fecha, texto: aviso)
            }
            return AvisoCorreo(fecha: nil, texto: texto)
        }
    }

    /// Lee cada aviso y decide qué es: nuevo, repetido, ignorado o no leído. Cada aviso cae en una sola.
    ///
    /// - Parameters:
    ///   - existentes: las huellas de lo que ya está guardado. Un aviso es repetido si `coincidencia` lo da por igual a
    ///     alguna (misma cuenta y monto, en la misma dirección y a no más de 10 minutos, o de 6 horas si alguno no trae
    ///     la hora del texto): ese criterio tolerante sirve para juntar un aviso con lo que llegó antes por otro lado.
    ///   - cuentasPropias: una transferencia a una de ellas, o una entrada que viene de ellas, es `.entreCuentas`,
    ///     no gasto ni ingreso.
    ///   - categorizador: ya trae los alias de la persona. Se usa para las compras y las facturas; una factura que
    ///     ninguna regla reconoce es de `servicios`. Las transferencias, los pagos con QR y las entradas van a `otros`:
    ///     el nombre de una persona no dice en qué se gastó.
    ///
    /// Dentro de la misma lista no se usa esa tolerancia: todos los avisos vienen del correo y dos compras iguales de
    /// monto a pocos minutos son dos compras. Allí solo son el mismo aviso si dicen lo mismo (misma dirección, cuenta,
    /// monto, minuto, nombre y llave).
    public static func planear(
        _ avisos: [AvisoCorreo],
        existentes: [HuellaGuardada] = [],
        cuentasPropias: CuentasPropias = .titular,
        categorizador: Categorizador = Categorizador()
    ) -> PlanDeImportacion {
        var plan = PlanDeImportacion()
        var vistos = Set<String>()

        for aviso in avisos {
            guard let leido = LectorBancolombia.leer(aviso.texto) else {
                plan.noLeidos.append(aviso)
                continue
            }
            if leido.tipo == .ignorar {
                plan.ignorados.append(aviso)
                continue
            }
            guard let fecha = leido.fecha ?? aviso.fecha else {
                plan.noLeidos.append(aviso)
                continue
            }

            let movimiento = convertir(
                leido, fecha: fecha, horaExacta: leido.fecha != nil, texto: aviso.texto,
                cuentasPropias: cuentasPropias, categorizador: categorizador
            )
            if coincidencia(movimiento, en: existentes) != nil || !vistos.insert(movimiento.clave).inserted {
                plan.repetidos.append(movimiento)
            } else {
                plan.nuevos.append(movimiento)
            }
        }
        return plan
    }

    /// Lo que se escribe antes del nombre en una entrada ("Recibido de PEDRO RAMIREZ").
    public static let prefijoDeEntradas = "Recibido de "

    /// Si un movimiento ya guardado fue plata que entró. La base no guarda la dirección: un ingreso lo es siempre y una
    /// entrada de una cuenta propia (`.entreCuentas`) se reconoce por su nombre ("Recibido de …").
    public static func esEntradaGuardada(clase: Clase, comercio: String) -> Bool {
        switch clase {
        case .ingreso: true
        case .entreCuentas: comercio.hasPrefix(prefijoDeEntradas)
        default: false
        }
    }

    // MARK: - Un aviso, un movimiento

    private static func convertir(
        _ m: MensajeLeido, fecha: Date, horaExacta: Bool, texto: String, cuentasPropias: CuentasPropias,
        categorizador: Categorizador
    ) -> MovimientoImportable {
        let comercio = nombre(de: m)
        var clase = Clase.gasto
        var categoria = Categoria.otros

        switch m.tipo {
        case .compra:
            categoria = categorizador.categoria(para: comercio)
        case .pagoFactura:
            // Una factura es un servicio, salvo que una regla o un alias de la persona diga otra cosa.
            let porReglas = categorizador.categoria(para: comercio)
            categoria = porReglas == .otros ? .servicios : porReglas
        case .transferenciaSaliente:
            if cuentasPropias.esPropia(destinatario: m.destinatario, llave: m.llave) { clase = .entreCuentas }
        case .entrada:
            clase = cuentasPropias.esPropia(destinatario: m.remitente, llave: nil) ? .entreCuentas : .ingreso
        case .pagoQR, .ignorar:
            break
        }

        return MovimientoImportable(
            fecha: fecha, monto: m.monto, comercio: comercio, medio: m.medio, cuenta: m.cuenta,
            clase: clase, categoria: categoria, textoOriginal: texto,
            camposConDato: [m.comercio, m.destinatario, m.remitente, m.llave, m.cuenta].compactMap { $0 }.count,
            llave: m.llave, esEntrada: m.tipo == .entrada, horaExacta: horaExacta
        )
    }

    /// El nombre del movimiento. De una cuenta de otro solo se muestran los últimos 4 dígitos.
    private static func nombre(de m: MensajeLeido) -> String {
        switch m.tipo {
        case .transferenciaSaliente:
            guard let destinatario = m.destinatario, !destinatario.isEmpty else { return "Transferencia" }
            if destinatario.hasPrefix("*") {
                return "Transferencia a la cuenta *\(destinatario.filter(\.isNumber).suffix(4))"
            }
            return "Transferencia a \(destinatario)"
        case .entrada:
            guard let remitente = m.remitente, !remitente.isEmpty else { return "Dinero recibido" }
            return "\(prefijoDeEntradas)\(remitente)"
        case .pagoQR:
            return m.comercio ?? "Pago QR"
        case .compra, .pagoFactura, .ignorar:
            return m.comercio ?? "Sin nombre"
        }
    }

    // MARK: - Repetidos

    /// El lugar, en `existentes`, del primer movimiento guardado que es el mismo que `m`: misma dirección (una entrada y
    /// una salida del mismo monto no se confunden) y `Deduplicador.esElMismo`. `nil` si ninguno lo es.
    public static func coincidencia(_ m: MovimientoImportable, en existentes: [HuellaGuardada]) -> Int? {
        let nuevo = HuellaGuardada(huella: m.huella, esIngreso: m.esEntrada)
        return existentes.firstIndex { esElMismo($0, nuevo) }
    }

    private static func esElMismo(_ a: HuellaGuardada, _ b: HuellaGuardada) -> Bool {
        a.esIngreso == b.esIngreso && Deduplicador.esElMismo(a.huella, b.huella)
    }

    // MARK: - Fechas del archivo

    /// "2026-12-03T19:38:55Z" (con o sin fracciones de segundo).
    private static func fechaISO(_ texto: String) -> Date? {
        let limpio = texto.trimmingCharacters(in: .whitespaces)
        let sinFracciones = ISO8601DateFormatter()
        sinFracciones.formatOptions = [.withInternetDateTime]
        if let fecha = sinFracciones.date(from: limpio) { return fecha }
        let conFracciones = ISO8601DateFormatter()
        conFracciones.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return conFracciones.date(from: limpio)
    }
}
