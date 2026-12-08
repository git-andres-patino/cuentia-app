import Foundation
import Testing
@testable import CuentiaCore

/// Los formatos de aviso que llegan en los correos del banco (con nombres, llaves y cuentas
/// de terceros inventados): pagos con QR, pagos de facturas, transferencias a una cuenta, entradas y compras que no
/// fueron exitosas.
@Suite struct LectorFormatosDeAvisosTests {
    // MARK: Pago con código QR

    let qr = "Bancolombia: JUAN CARLOS PEREZ GOMEZ pagaste $15500.00 por codigo QR desde tu cuenta *1234 a la llave 9000000004 el 30/11/2026 a las 19:29."

    @Test func pagoPorCodigoQR() throws {
        let m = try #require(LectorBancolombia.leer(qr))
        #expect(m.tipo == .pagoQR)
        #expect(m.monto == 15500)
        #expect(m.comercio == "Pago QR")        // el aviso no trae el nombre del comercio
        #expect(m.medio == .debito)
        #expect(m.cuentaOrigen == "1234")
        #expect(m.cuenta == "1234")
        #expect(m.llave == "9000000004")
        #expect(m.fecha == fechaBogota(2026, 11, 30, 19, 29))
    }

    @Test func pagoPorCodigoQRSinNombreDelTitularNiMayusculas() throws {
        let m = try #require(LectorBancolombia.leer(
            "bancolombia: pagaste $4200.00 por codigo qr desde tu cuenta *1234 a la llave 9000000005 el 02/12/2026 a las 10:56."
        ))
        #expect(m.tipo == .pagoQR); #expect(m.monto == 4200); #expect(m.fecha == fechaBogota(2026, 12, 2, 10, 56))
    }

    // MARK: Pago de una factura desde la cuenta

    @Test func pagoDeFacturaConHoraConSegundos() throws {
        let m = try #require(LectorBancolombia.leer(
            "Bancolombia: Pagaste $58900.00 a OPERADOR MOVIL EJEMPLO S desde tu producto 1234 el 30/11/2026 08:05:13."
        ))
        #expect(m.tipo == .pagoFactura)
        #expect(m.monto == 58900)
        #expect(m.comercio == "OPERADOR MOVIL EJEMPLO S")
        #expect(m.medio == .debito)
        #expect(m.cuentaOrigen == "1234")
        #expect(m.fecha == fechaBogota(2026, 11, 30, 8, 5))
    }

    @Test func pagoDeFacturaConAsteriscoYHoraSinSegundos() throws {
        let m = try #require(LectorBancolombia.leer(
            "Bancolombia: Pagaste $138200.00 a Servicios publicos p desde tu producto *1234 el 01/12/2026 10:25."
        ))
        #expect(m.tipo == .pagoFactura)
        #expect(m.monto == 138200)
        #expect(m.comercio == "Servicios publicos p")
        #expect(m.cuentaOrigen == "1234")
        #expect(m.fecha == fechaBogota(2026, 12, 1, 10, 25))
    }

    @Test func pagoDeFacturaTambienAceptaALas() throws {
        let m = try #require(LectorBancolombia.leer(
            "Bancolombia: Pagaste $1500000.00 a Arrendamientos Ejemplo SAS desde tu producto 1234 el 01/12/2026 a las 16:10."
        ))
        #expect(m.comercio == "Arrendamientos Ejemplo SAS"); #expect(m.monto == 1_500_000)
        #expect(m.fecha == fechaBogota(2026, 12, 1, 16, 10))
    }

    // MARK: Transferencia a una cuenta (sin llave)

    @Test func transferenciaACuentaConAnioDeCuatroDigitos() throws {
        let m = try #require(LectorBancolombia.leer(
            "Bancolombia: Transferiste $148700 desde tu cuenta *1234 a la cuenta *10000000001 el 01/12/2026 a las 16:12."
        ))
        #expect(m.tipo == .transferenciaSaliente)
        #expect(m.monto == 148_700)
        #expect(m.medio == .transferencia)
        #expect(m.cuentaOrigen == "1234")
        #expect(m.destinatario == "*10000000001")   // el destino es la cuenta: el aviso no trae nombre
        #expect(m.llave == nil)
        #expect(m.fecha == fechaBogota(2026, 12, 1, 16, 12))
    }

    @Test func transferenciaACuentaConAnioDeDosDigitosYCentavos() throws {
        let m = try #require(LectorBancolombia.leer(
            "Bancolombia: Transferiste $35000.00 desde tu cuenta *1234 a la cuenta *1000000002 el 03/12/26 a las 16:12."
        ))
        #expect(m.monto == 35_000); #expect(m.destinatario == "*1000000002")
        #expect(m.fecha == fechaBogota(2026, 12, 3, 16, 12))
    }

    @Test func laTransferenciaConLlaveSigueLeyendoseComoAntes() throws {
        let m = try #require(LectorBancolombia.leer(
            "Bancolombia: JUAN, transferiste $65000.00 a la llave @3001112233 desde tu cuenta *1234 a laura gomez el 05/12/26 a las 13:19."
        ))
        #expect(m.tipo == .transferenciaSaliente); #expect(m.llave == "@3001112233")
        #expect(m.destinatario == "laura gomez"); #expect(m.monto == 65_000)
    }

    // MARK: Entradas

    @Test func pagoRecibidoConLaHoraYLaFechaInvertidas() throws {
        // El banco escribe "el 09:26 a las 01/12/2026": primero la hora y después la fecha.
        let m = try #require(LectorBancolombia.leer(
            "Bancolombia: Recibiste un pago por $6500000.00 de EMPRESA EJEMPLO SAS a tu cuenta AHORROS, el 09:26 a las 01/12/2026."
        ))
        #expect(m.tipo == .entrada)
        #expect(m.monto == 6_500_000)
        #expect(m.remitente == "EMPRESA EJEMPLO SAS")
        #expect(m.cuentaDestino == "AHORROS")
        #expect(m.cuenta == "AHORROS")
        #expect(m.fecha == fechaBogota(2026, 12, 1, 9, 26))
    }

    @Test func transferenciaRecibida() throws {
        let m = try #require(LectorBancolombia.leer(
            "Bancolombia: Recibiste una transferencia por $118000 de PEDRO RAMIREZ en tu cuenta **1234, el 03/12/2026 a las 10:39."
        ))
        #expect(m.tipo == .entrada)
        #expect(m.monto == 118_000)
        #expect(m.remitente == "PEDRO RAMIREZ")
        #expect(m.cuentaDestino == "1234")
        #expect(m.fecha == fechaBogota(2026, 12, 3, 10, 39))
    }

    @Test func laEntradaTambienSeLeeConLaFechaYLaHoraEnElOrdenDeSiempre() throws {
        let m = try #require(LectorBancolombia.leer(
            "Bancolombia: Recibiste un pago por $6500000.00 de EMPRESA EJEMPLO SAS a tu cuenta AHORROS, el 01/12/2026 a las 09:26."
        ))
        #expect(m.tipo == .entrada); #expect(m.fecha == fechaBogota(2026, 12, 1, 9, 26))
    }

    @Test func unaEntradaConFechaImposibleDejaLaFechaEnNil() throws {
        let m = try #require(LectorBancolombia.leer(
            "Bancolombia: Recibiste una transferencia por $118000 de PEDRO RAMIREZ en tu cuenta **1234, el 31/02/2026 a las 10:39."
        ))
        #expect(m.monto == 118_000); #expect(m.fecha == nil)
    }

    // MARK: Compras que no fueron exitosas

    @Test func laNotificacionDeCompraNoExitosaSeIgnora() throws {
        let m = try #require(LectorBancolombia.leer(
            "Notificación Transaccional Bancolombia: tu compra en RAPPI por COP47.300,00 no fue exitosa. Intenta de nuevo o comunícate con nosotros."
        ))
        #expect(m.tipo == .ignorar)
    }

    @Test func laNotificacionDeCompraNoExitosaSinTildeTambienSeIgnora() {
        #expect(LectorBancolombia.leer(
            "Notificacion Transaccional Bancolombia: tu compra en TIENDA EJEMPLO por COP9.900,00 no fue exitosa."
        )?.tipo == .ignorar)
    }

    // MARK: Lo que sigue sin leerse

    @Test func unTextoQueNoEsUnAvisoDevuelveNil() {
        #expect(LectorBancolombia.leer("Hola, tu extracto de diciembre ya está disponible.") == nil)
        #expect(LectorBancolombia.leer("") == nil)
    }

    @Test func unPagoConUnMontoQueNoSeEntiendeDevuelveNil() {
        #expect(LectorBancolombia.leer(
            "Bancolombia: Pagaste $abc a Servicios publicos p desde tu producto 1234 el 01/12/2026 10:25."
        ) == nil)
    }

    // MARK: Montos en los tres formatos

    @Test func losMontosSeLeenEnLosTresFormatosDelBanco() throws {
        let sinDecimales = try #require(LectorBancolombia.leer(
            "Bancolombia: Transferiste $148700 desde tu cuenta *1234 a la cuenta *10000000001 el 01/12/2026 a las 16:12."
        ))
        let conDecimales = try #require(LectorBancolombia.leer(
            "Bancolombia: JUAN, transferiste $1500000.00 a la llave 9000000009 desde tu cuenta *1234 a JUAN PEREZ el 04/12/26 a las 09:42."
        ))
        let colombiano = try #require(LectorBancolombia.leer(
            "Bancolombia: Compraste COP1.186.400,00 en PUMA STORE con tu T.Cred *9876, el 05/12/2026 a las 17:43."
        ))
        #expect(sinDecimales.monto == 148_700)
        #expect(conDecimales.monto == 1_500_000)
        #expect(colombiano.monto == 1_186_400)
    }
}
