import CuentiaCore
import Foundation

/// Las 45 líneas de avisos de ejemplo (28 de nov. – 6 de dic. de 2026), con nombres, llaves y cuentas de terceros inventados.
/// *1234 (la cuenta del usuario), *9876 (su tarjeta), el monto del salario y "JUAN PEREZ" (su propia cuenta de ahorros,
/// en `CuentasPropias.titular`) son los de los datos de ejemplo.
///
/// Una línea por aviso, como el archivo que la app importa: `<fecha ISO 8601 del correo><TAB><texto del aviso>`.
enum AvisosDeEjemplo {
    static let lineas: [(correo: String, aviso: String)] = [
        ("2026-11-28T23:14:38Z", "Bancolombia: JUAN CARLOS PEREZ GOMEZ pagaste $68000.00 por codigo QR desde tu cuenta *1234 a la llave 9000000001 el 28/11/2026 a las 18:14."),
        ("2026-11-29T22:17:18Z", "Bancolombia: JUAN CARLOS PEREZ GOMEZ pagaste $12000.00 por codigo QR desde tu cuenta *1234 a la llave 9000000002 el 29/11/2026 a las 17:17."),
        ("2026-11-29T23:55:56Z", "Bancolombia: Compraste COP31.850,00 en SUPERMERCADO CENTRAL con tu T.Cred *9876, el 29/11/2026 a las 18:54."),
        ("2026-11-29T23:58:05Z", "Bancolombia: JUAN CARLOS PEREZ GOMEZ pagaste $38000.00 por codigo QR desde tu cuenta *1234 a la llave 9000000003 el 29/11/2026 a las 18:58."),
        ("2026-11-30T10:11:54Z", "Bancolombia: Compraste COP39.900,00 en Netflix.com, el 30/11/2026 a las 05:11. Esta compra esta asociada a T.Cred *9876."),
        ("2026-11-30T13:05:16Z", "Bancolombia: Pagaste $58900.00 a OPERADOR MOVIL EJEMPLO S desde tu producto 1234 el 30/11/2026 08:05:13."),
        ("2026-11-30T18:44:23Z", "Bancolombia: Compraste COP17.500,00 en EL KIOSKO con tu T.Cred *9876, el 30/11/2026 a las 13:43."),
        ("2026-11-30T23:51:28Z", "Bancolombia: Compraste COP18.900,00 en APPLE.COM/BILL, el 30/11/2026 a las 18:50. Esta compra esta asociada a T.Cred *9876."),
        ("2026-12-01T00:29:16Z", "Bancolombia: JUAN CARLOS PEREZ GOMEZ pagaste $15500.00 por codigo QR desde tu cuenta *1234 a la llave 9000000004 el 30/11/2026 a las 19:29."),
        ("2026-12-01T14:58:45Z", "Bancolombia: Recibiste un pago por $6500000.00 de EMPRESA EJEMPLO SAS a tu cuenta AHORROS, el 09:26 a las 01/12/2026."),
        ("2026-12-01T15:25:24Z", "Bancolombia: Pagaste $138200.00 a Servicios publicos p desde tu producto *1234 el 01/12/2026 10:25."),
        ("2026-12-01T15:26:05Z", "Bancolombia: Pagaste $130000.00 a Internet hogar servicios desde tu producto *1234 el 01/12/2026 10:26."),
        ("2026-12-01T15:28:57Z", "Bancolombia: Compraste COP24.800,00 en RESTAURANTE EJEMPLO con tu T.Cred *9876, el 01/12/2026 a las 10:28."),
        ("2026-12-01T18:37:25Z", "Bancolombia: Compraste COP187.250,00 en CARULLA CENTRO con tu T.Cred *9876, el 01/12/2026 a las 13:37."),
        ("2026-12-01T20:16:34Z", "Bancolombia: Pagaste $289450.00 a Cueros Velez SAS desde tu producto 1234 el 01/12/2026 15:16:31."),
        ("2026-12-01T21:10:19Z", "Bancolombia: Pagaste $1500000.00 a Arrendamientos Ejemplo SAS desde tu producto 1234 el 01/12/2026 16:10:16."),
        ("2026-12-01T21:12:18Z", "Bancolombia: Transferiste $148700 desde tu cuenta *1234 a la cuenta *10000000001 el 01/12/2026 a las 16:12."),
        ("2026-12-01T21:29:48Z", "Bancolombia: Compraste COP12.900,00 en MERCADO PAGO*TIENDA, el 01/12/2026 a las 16:29. Esta compra esta asociada a T.Cred *9876."),
        ("2026-12-02T00:58:49Z", "Bancolombia: Compraste COP279.400,00 en MERCADO PAGO*VENDEDOR con tu T.Cred *9876, el 01/12/2026 a las 19:57."),
        ("2026-12-02T15:54:34Z", "Bancolombia: Compraste COP13.450,00 en MINIMERCADO LA ESQUINA con tu T.Cred *9876, el 02/12/2026 a las 10:53."),
        ("2026-12-02T15:56:07Z", "Bancolombia: JUAN CARLOS PEREZ GOMEZ pagaste $4200.00 por codigo QR desde tu cuenta *1234 a la llave 9000000005 el 02/12/2026 a las 10:56."),
        ("2026-12-02T17:09:07Z", "Bancolombia: JUAN, transferiste $25000.00 a la llave 9000000006 desde tu cuenta *1234 a MARTA LOPEZ DIAZ el 02/12/26 a las 12:09."),
        ("2026-12-02T17:43:57Z", "Bancolombia: Compraste COP84.320,00 en TIENDAS ARA con tu T.Cred *9876, el 02/12/2026 a las 12:42."),
        ("2026-12-02T18:24:13Z", "Bancolombia: JUAN CARLOS PEREZ GOMEZ pagaste $47500.00 por codigo QR desde tu cuenta *1234 a la llave 9000000007 el 02/12/2026 a las 13:24."),
        ("2026-12-03T15:39:51Z", "Bancolombia: Recibiste una transferencia por $118000 de PEDRO RAMIREZ en tu cuenta **1234, el 03/12/2026 a las 10:39."),
        ("2026-12-03T18:37:58Z", "Bancolombia: JUAN CARLOS PEREZ GOMEZ pagaste $21900.00 por codigo QR desde tu cuenta *1234 a la llave 9000000008 el 03/12/2026 a las 13:37."),
        ("2026-12-03T18:52:55Z", "Bancolombia: Compraste COP97.640,00 en EXITO CENTRO con tu T.Cred *9876, el 03/12/2026 a las 13:52."),
        ("2026-12-03T21:12:08Z", "Bancolombia: Transferiste $35000.00 desde tu cuenta *1234 a la cuenta *1000000002 el 03/12/26 a las 16:12."),
        ("2026-12-04T14:42:40Z", "Bancolombia: JUAN, transferiste $1500000.00 a la llave 9000000009 desde tu cuenta *1234 a JUAN PEREZ el 04/12/26 a las 09:42."),
        ("2026-12-05T17:11:43Z", "Bancolombia: Transferiste $12500.00 desde tu cuenta *1234 a la cuenta *1000000003 el 05/12/26 a las 12:11."),
        ("2026-12-05T18:19:59Z", "Bancolombia: JUAN, transferiste $65000.00 a la llave @3001112233 desde tu cuenta *1234 a laura gomez el 05/12/26 a las 13:19."),
        ("2026-12-05T18:38:34Z", "Bancolombia: Transferiste $16500.00 desde tu cuenta *1234 a la cuenta *1000000004 el 05/12/26 a las 13:38."),
        ("2026-12-05T19:46:03Z", "Bancolombia: Compraste COP54.300,00 en Restaurante Plaza con tu T.Cred *9876, el 05/12/2026 a las 14:45."),
        ("2026-12-05T20:22:21Z", "Bancolombia: Compraste COP12.870,00 en PANADERIA PLAZA con tu T.Cred *9876, el 05/12/2026 a las 15:21."),
        ("2026-12-05T22:44:08Z", "Bancolombia: Compraste COP1.186.400,00 en PUMA STORE con tu T.Cred *9876, el 05/12/2026 a las 17:43."),
        ("2026-12-06T00:00:29Z", "Bancolombia: JUAN, transferiste $58200.00 a la llave @camilo123 desde tu cuenta *1234 a camilo rojas el 05/12/26 a las 19:00."),
        ("2026-12-06T01:57:33Z", "Bancolombia: Compraste COP21.900,00 en AMAZON PRIME con tu T.Cred *9876, el 05/12/2026 a las 20:56."),
        ("2026-12-06T03:06:39Z", "Bancolombia: Transferiste $19500 desde tu cuenta *1234 a la cuenta *10000000005 el 05/12/2026 a las 22:06."),
        ("2026-12-06T03:54:43Z", "Bancolombia: Compraste COP36.900,00 en PPRO*MICROSOFT, el 05/12/2026 a las 22:54. Esta compra esta asociada a T.Cred *9876."),
        ("2026-12-06T11:27:31Z", "Bancolombia: Transferiste $17200.00 desde tu cuenta *1234 a la cuenta *1000000006 el 06/12/26 a las 06:27."),
        ("2026-12-06T11:30:46Z", "Bancolombia: Compraste COP47.300,00 en Rappi con tu T.Cred *9876, el 06/12/2026 a las 06:30."),
        ("2026-12-06T14:30:46Z", "Bancolombia: Compraste COP38.700,00 en CAFE DEL PARQUE con tu T.Cred *9876, el 06/12/2026 a las 09:30."),
        ("2026-12-06T14:51:33Z", "Bancolombia: Transferiste $10900.00 desde tu cuenta *1234 a la cuenta *1000000007 el 06/12/26 a las 09:51."),
        ("2026-12-06T22:06:40Z", "Bancolombia: JUAN, transferiste $19800.00 a la llave 9000000010 desde tu cuenta *1234 a SANDRA TORRES el 06/12/26 a las 17:06."),
        ("2026-12-06T22:40:46Z", "Bancolombia: Compraste COP33.600,00 en Rappi con tu T.Cred *9876, el 06/12/2026 a las 17:39.")
    ]

    /// El contenido del archivo de texto.
    static var archivo: String {
        lineas.map { "\($0.correo)\t\($0.aviso)" }.joined(separator: "\n") + "\n"
    }

    /// Lo mismo ya separado en avisos.
    static var avisos: [AvisoCorreo] { Importador.avisos(desdeArchivo: archivo) }
}
