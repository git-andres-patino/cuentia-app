import Foundation

public enum LectorBancolombia {
    /// Lee una alerta de Bancolombia. Devuelve `nil` si no reconoce el formato.
    ///
    /// Los espacios (saltos de línea incluidos) se colapsan y las mayúsculas no importan;
    /// `comercio`, `destinatario` y `remitente` conservan su casing original.
    /// En los mensajes `.ignorar` solo importa el tipo: `monto` es 0 y `medio` un valor neutro.
    ///
    /// Los montos salen de `Montos` ("$1500000.00", "$148700" y "COP1.186.400,00"). La fecha es la del texto del
    /// aviso (con el año de 2 o 4 dígitos, con o sin "a las", con o sin segundos); si no está o no se puede leer,
    /// `fecha` queda en `nil` y quien llama decide (el importador usa la del correo).
    public static func leer(_ texto: String) -> MensajeLeido? {
        let t = texto.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return leerIgnorable(t) ?? leerEntrada(t) ?? leerTransferencia(t) ?? leerTransferenciaACuenta(t)
            ?? leerPagoQR(t) ?? leerPagoFactura(t) ?? leerCompraAsociada(t) ?? leerCompraConTarjeta(t)
    }

    // MARK: - Un formato por función, en el orden en que se prueban

    private static func leerIgnorable(_ t: String) -> MensajeLeido? {
        guard coincidencia(patronIgnorar, en: t) != nil || coincidencia(patronNoExitosa, en: t) != nil else { return nil }
        return MensajeLeido(tipo: .ignorar, monto: 0, medio: .efectivo)
    }

    /// "Recibiste un pago por $6500000.00 de EMPRESA SAS a tu cuenta AHORROS, el 09:26 a las 01/12/2026."
    /// El banco a veces escribe la hora antes que la fecha; también se lee en el orden de siempre.
    private static func leerEntrada(_ t: String) -> MensajeLeido? {
        guard let c = coincidencia(patronEntrada, en: t) ?? coincidencia(patronEntradaConLaHoraPrimero, en: t),
              let monto = c["monto"].flatMap(Montos.desdeDolarComa) else { return nil }
        return MensajeLeido(
            tipo: .entrada, monto: monto, medio: .transferencia, fecha: fecha(c),
            remitente: c["remitente"], cuentaDestino: c["destino"]
        )
    }

    /// "Transferiste $148700 desde tu cuenta *1234 a la cuenta *10000000001 el 01/12/2026 a las 16:12."
    /// El aviso no trae el nombre de quien recibe: el destinatario es la cuenta (con su asterisco).
    private static func leerTransferenciaACuenta(_ t: String) -> MensajeLeido? {
        guard let c = coincidencia(patronTransferenciaACuenta, en: t),
              let monto = c["monto"].flatMap(Montos.desdeDolarComa) else { return nil }
        return MensajeLeido(
            tipo: .transferenciaSaliente, monto: monto, medio: .transferencia, fecha: fecha(c),
            destinatario: c["destino"], cuentaOrigen: c["origen"]
        )
    }

    /// "... pagaste $15500.00 por codigo QR desde tu cuenta *1234 a la llave 9000000004 el 30/11/2026 a las 19:29."
    /// El aviso no trae el nombre del comercio, solo su llave: el comercio queda como "Pago QR".
    private static func leerPagoQR(_ t: String) -> MensajeLeido? {
        guard let c = coincidencia(patronPagoQR, en: t),
              let monto = c["monto"].flatMap(Montos.desdeDolarComa) else { return nil }
        return MensajeLeido(
            tipo: .pagoQR, monto: monto, comercio: "Pago QR", medio: .debito, fecha: fecha(c),
            llave: c["llave"], cuentaOrigen: c["origen"]
        )
    }

    /// "Pagaste $58900.00 a OPERADOR MOVIL EJEMPLO S desde tu producto 1234 el 30/11/2026 08:05:13."
    private static func leerPagoFactura(_ t: String) -> MensajeLeido? {
        guard let c = coincidencia(patronPagoFactura, en: t),
              let monto = c["monto"].flatMap(Montos.desdeDolarComa) else { return nil }
        return MensajeLeido(
            tipo: .pagoFactura, monto: monto, comercio: c["comercio"], medio: .debito, fecha: fecha(c),
            cuentaOrigen: c["origen"]
        )
    }

    private static func leerTransferencia(_ t: String) -> MensajeLeido? {
        guard let c = coincidencia(patronTransferencia, en: t),
              let monto = c["monto"].flatMap(Montos.desdeDolarComa) else { return nil }
        return MensajeLeido(
            tipo: .transferenciaSaliente, monto: monto, medio: .transferencia, fecha: fecha(c),
            destinatario: c["destinatario"], llave: c["llave"], cuentaOrigen: c["origen"]
        )
    }

    private static func leerCompraAsociada(_ t: String) -> MensajeLeido? {
        compra(coincidencia(patronCompraAsociada, en: t))
    }

    private static func leerCompraConTarjeta(_ t: String) -> MensajeLeido? {
        compra(coincidencia(patronCompraConTarjeta, en: t))
    }

    /// Las dos variantes de compra comparten los mismos grupos con nombre.
    private static func compra(_ c: Coincidencia?) -> MensajeLeido? {
        guard let c, let monto = c["monto"].flatMap({ Montos.desdeCOP($0.uppercased()) }),
              let instrumento = c["instrumento"] else { return nil }
        return MensajeLeido(
            tipo: .compra, monto: monto, comercio: c["comercio"], ultimos4: c["ultimos4"],
            medio: medio(de: instrumento), fecha: fecha(c)
        )
    }

    // MARK: - Patrones (sin distinguir mayúsculas; el texto ya viene con los espacios colapsados)

    /// Sin `^`: un saludo o los metadatos de un atajo antes de "Bancolombia:" no impiden leer el aviso.
    private static let inicio = #"Bancolombia:\s*"#
    /// Fecha y hora del aviso: "05/12/2026 a las 14:45", "01/12/2026 11:11" o "30/11/2026 08:51:13". El "a las" y los
    /// segundos son opcionales (los segundos se descartan). La hora puede traer "a. m." / "p. m." (también "am", "pm",
    /// "a.m.", "P. M."); `meridiano` es la `a` o la `p`.
    private static let fechaHora = #"(?<dia>\d{1,2})/(?<mes>\d{1,2})/(?<anio>\d{4}|\d{2})\s+(?:a las\s+)?"#
        + #"(?<hora>\d{1,2}):(?<minuto>\d{2})(?::\d{2})?"#
        + #"(?:\s*(?<meridiano>[ap])\.?\s*m\b\.?)?"#
    /// Lo mismo con la hora antes que la fecha: "10:12 a las 01/12/2026" (así lo escribe el banco en las entradas).
    private static let horaFecha = #"(?<hora>\d{1,2}):(?<minuto>\d{2})\s+a las\s+"#
        + #"(?<dia>\d{1,2})/(?<mes>\d{1,2})/(?<anio>\d{4}|\d{2})"#
    /// El nombre de quien paga o transfiere puede ir antes del verbo ("JUAN CARLOS PEREZ GOMEZ pagaste").
    private static let nombreOpcional = #"(?:[^$]{0,80}?\s)?"#
    private static let tarjeta = #"T\.\s*(?:Cred|Deb)\w*"#

    private static let patronIgnorar = regex(inicio + #"(?:Encendiste|Apagaste)\b"#)

    // "Notificación Transaccional Bancolombia: tu compra en X por COP47.300,00 no fue exitosa. ..."
    private static let patronNoExitosa = regex(#"Bancolombia:.{0,200}?\bno fue exitosa\b"#)

    // "Recibiste un pago por $6500000.00 de EMPRESA EJEMPLO SAS a tu cuenta AHORROS, el 09:26 a las 01/12/2026."
    // "Recibiste una transferencia por $118000 de NOMBRE en tu cuenta **1234, el 03/12/2026 a las 10:39."
    private static let entradaHastaLaFecha = inicio + #"Recibiste\s+(?:un pago|una transferencia)\s+por\s+(?<monto>\$[\d.,]+)\s+"#
        + #"de\s+(?<remitente>.+?)\s+(?:a|en)\s+tu cuenta\s+\*{0,2}(?<destino>[A-Za-z0-9]+)\s*,\s*el\s+"#
    private static let patronEntrada = regex(entradaHastaLaFecha + fechaHora)
    private static let patronEntradaConLaHoraPrimero = regex(entradaHastaLaFecha + horaFecha)

    // "Transferiste $148700 desde tu cuenta *1234 a la cuenta *10000000001 el 01/12/2026 a las 16:12."
    private static let patronTransferenciaACuenta = regex(
        inicio + #"(?:[^,]+,\s*)?transferiste\s+(?<monto>\$[\d.,]+)\s+desde tu cuenta\s*\*{0,2}(?<origen>\d{4})\s+"#
            + #"a la cuenta\s*(?<destino>\*?\d+)\s+el\s+"# + fechaHora
    )

    // "JUAN CARLOS PEREZ GOMEZ pagaste $15500.00 por codigo QR desde tu cuenta *1234 a la llave 9000000004 el 30/11/2026 a las 19:29."
    private static let patronPagoQR = regex(
        inicio + nombreOpcional + #"pagaste\s+(?<monto>\$[\d.,]+)\s+por c[oó]digo QR\s+desde tu cuenta\s*\*{0,2}(?<origen>\d{4})\s+"#
            + #"a la llave\s+(?<llave>\S+)\s+el\s+"# + fechaHora
    )

    // "Pagaste $58900.00 a OPERADOR MOVIL EJEMPLO S desde tu producto 1234 el 30/11/2026 08:05:13."
    private static let patronPagoFactura = regex(
        inicio + nombreOpcional + #"pagaste\s+(?<monto>\$[\d.,]+)\s+a\s+(?<comercio>.+?)\s+desde tu producto\s*\*{0,2}(?<origen>\d{4})\s+el\s+"#
            + fechaHora
    )

    // "JUAN, transferiste $1,500,000.00 a la llave 32XXXXXXXX desde tu cuenta *1234 a JUAN PEREZ el 04/12/26 a las 09:42."
    private static let patronTransferencia = regex(
        inicio + #"(?:[^,]+,\s*)?transferiste\s+(?<monto>\$[\d.,]+)\s+a la llave\s+(?<llave>\S+)\s+"#
            + #"desde tu cuenta\s*\*(?<origen>\d{4})\s+a\s+(?<destinatario>.+?)\s+el\s+"# + fechaHora
    )

    // "Compraste COP36.900,00 en PPRO*MICROSOFT, el 05/12/2026 a las 22:54. Esta compra esta asociada a T.Cred *9876."
    private static let patronCompraAsociada = regex(
        inicio + #"Compraste\s+(?<monto>COP[\d.,]+)\s+en\s+(?<comercio>.+?),\s*el\s+"# + fechaHora
            + #"\.?\s*Esta compra est[aá] asociada a\s+(?<instrumento>"# + tarjeta + #")\s*\*(?<ultimos4>\d{4})"#
    )

    // "Compraste COP54.300,00 en Restaurante Plaza con tu T.Cred *9876, el 05/12/2026 a las 14:45."
    private static let patronCompraConTarjeta = regex(
        inicio + #"Compraste\s+(?<monto>COP[\d.,]+)\s+en\s+(?<comercio>.+?)\s+con tu\s+"#
            + #"(?<instrumento>"# + tarjeta + #"|cuenta)\s*\*(?<ultimos4>\d{4}),\s*el\s+"# + fechaHora
    )

    // MARK: - Utilidades

    private static func regex(_ patron: String) -> NSRegularExpression {
        try! NSRegularExpression(pattern: patron, options: [.caseInsensitive])
    }

    private struct Coincidencia {
        let texto: String
        let resultado: NSTextCheckingResult

        /// El texto del grupo con nombre, sin espacios en los extremos; `nil` si el grupo no participó.
        subscript(_ nombre: String) -> String? {
            let rango = resultado.range(withName: nombre)
            guard rango.location != NSNotFound, let r = Range(rango, in: texto) else { return nil }
            return texto[r].trimmingCharacters(in: .whitespaces)
        }
    }

    private static func coincidencia(_ regex: NSRegularExpression, en texto: String) -> Coincidencia? {
        regex.firstMatch(in: texto, range: NSRange(texto.startIndex..., in: texto))
            .map { Coincidencia(texto: texto, resultado: $0) }
    }

    /// "T.Cred" es crédito; "T.Deb" y "cuenta" son débito.
    private static func medio(de instrumento: String) -> Medio {
        instrumento.lowercased().filter { !$0.isWhitespace }.hasPrefix("t.cred") ? .credito : .debito
    }

    /// La hora es de Bogotá y el año de dos dígitos es 20xx. Con "a. m."/"p. m." la hora pasa a 24 h
    /// (12 a. m. → 0, 12 p. m. → 12, 3 p. m. → 15); una hora que ya es de 24 h no cambia.
    /// Una fecha imposible (31/02) da `nil`.
    private static func fecha(_ c: Coincidencia) -> Date? {
        guard let dia = c["dia"].flatMap({ Int($0) }), let mes = c["mes"].flatMap({ Int($0) }),
              let anio = c["anio"].flatMap({ Int($0) }),
              let horaLeida = c["hora"].flatMap({ Int($0) }), let minuto = c["minuto"].flatMap({ Int($0) }) else { return nil }
        let hora = en24Horas(horaLeida, meridiano: c["meridiano"]?.lowercased())
        let año = anio < 100 ? 2000 + anio : anio
        let calendario = Bogota.calendario
        guard let fecha = calendario.date(from: DateComponents(year: año, month: mes, day: dia, hour: hora, minute: minuto))
        else { return nil }
        let leido = calendario.dateComponents([.year, .month, .day, .hour, .minute], from: fecha)
        guard (leido.year, leido.month, leido.day, leido.hour, leido.minute) == (año, mes, dia, hora, minuto) else { return nil }
        return fecha
    }

    private static func en24Horas(_ hora: Int, meridiano: String?) -> Int {
        switch meridiano {
        case "a" where hora == 12: return 0
        case "p" where (1..<12).contains(hora): return hora + 12
        default: return hora
        }
    }
}
