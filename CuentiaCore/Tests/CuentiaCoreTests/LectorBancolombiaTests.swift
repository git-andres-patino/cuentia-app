import Foundation
import Testing
@testable import CuentiaCore

func fechaBogota(_ año: Int, _ mes: Int, _ dia: Int, _ hora: Int, _ minuto: Int) -> Date {
    Bogota.calendario.date(from: DateComponents(year: año, month: mes, day: dia, hour: hora, minute: minuto))!
}

@Suite struct LectorBancolombiaTests {
    let compra = "Bancolombia: Compraste COP54.300,00 en Restaurante Plaza con tu T.Cred *9876, el 05/12/2026 a las 14:45."
    let asociada = "Bancolombia: Compraste COP36.900,00 en PPRO*MICROSOFT, el 05/12/2026 a las 22:54. Esta compra esta asociada a T.Cred *9876."
    let transf = "Bancolombia: JUAN, transferiste $1,500,000.00 a la llave 32XXXXXXXX desde tu cuenta *1234 a JUAN PEREZ el 04/12/26 a las 09:42."
    let encendido = "Bancolombia: Encendiste tu tarjeta credito *9876 el 05/12/2026 09:54."
    let apagado = "Bancolombia: Apagaste tu tarjeta credito *9876 el 05/12/2026 09:55."

    @Test func compraCredito() throws {
        let m = try #require(LectorBancolombia.leer(compra))
        #expect(m.tipo == .compra); #expect(m.monto == 54300); #expect(m.comercio == "Restaurante Plaza")
        #expect(m.ultimos4 == "9876"); #expect(m.medio == .credito)
        #expect(m.fecha == fechaBogota(2026, 12, 5, 14, 45))
    }

    @Test func compraAsociada() throws {
        let m = try #require(LectorBancolombia.leer(asociada))
        #expect(m.tipo == .compra); #expect(m.comercio == "PPRO*MICROSOFT"); #expect(m.monto == 36900)
        #expect(m.ultimos4 == "9876"); #expect(m.medio == .credito)
        #expect(m.fecha == fechaBogota(2026, 12, 5, 22, 54))
    }

    @Test func transferencia() throws {
        let m = try #require(LectorBancolombia.leer(transf))
        #expect(m.tipo == .transferenciaSaliente); #expect(m.monto == 1500000); #expect(m.medio == .transferencia)
        #expect(m.llave == "32XXXXXXXX"); #expect(m.cuentaOrigen == "1234"); #expect(m.destinatario == "JUAN PEREZ")
        #expect(m.fecha == fechaBogota(2026, 12, 4, 9, 42))   // año de 2 dígitos
    }

    @Test func compraConTarjetaDebito() throws {
        let m = try #require(LectorBancolombia.leer("Bancolombia: Compraste COP12.500,00 en Tienda Don Pepe con tu T.Deb *1234, el 06/12/2026 a las 08:19."))
        #expect(m.tipo == .compra); #expect(m.monto == 12500); #expect(m.comercio == "Tienda Don Pepe")
        #expect(m.ultimos4 == "1234"); #expect(m.medio == .debito)
        #expect(m.fecha == fechaBogota(2026, 12, 6, 8, 19))
    }

    @Test func compraConCuentaEsDebito() throws {
        let m = try #require(LectorBancolombia.leer("Bancolombia: Compraste COP8.000,00 en Panaderia El Roble con tu cuenta *1234, el 06/12/2026 a las 06:29."))
        #expect(m.tipo == .compra); #expect(m.comercio == "Panaderia El Roble")
        #expect(m.ultimos4 == "1234"); #expect(m.medio == .debito)
    }

    @Test func encendidoYApagadoSeIgnoran() {
        #expect(LectorBancolombia.leer(encendido)?.tipo == .ignorar)
        #expect(LectorBancolombia.leer(apagado)?.tipo == .ignorar)
    }

    @Test func toleraSaltosYMayusculas() {
        let m = LectorBancolombia.leer("bancolombia:\ncompraste  COP54.300 en Restaurante Plaza con tu T.Cred *9876, el 05/12/2026 a las 14:45")
        #expect(m?.monto == 54300)
    }

    @Test func conservaElCasingDelComercioConTodoEnMinusculas() throws {
        let m = try #require(LectorBancolombia.leer("bancolombia: compraste cop54.300,00 en Restaurante Plaza con tu t.cred *9876, el 05/12/2026 a las 14:45."))
        #expect(m.monto == 54300); #expect(m.comercio == "Restaurante Plaza"); #expect(m.medio == .credito)
    }

    @Test func fechaImposibleDejaLaFechaEnNil() throws {
        let m = try #require(LectorBancolombia.leer("Bancolombia: Compraste COP54.300,00 en Restaurante Plaza con tu T.Cred *9876, el 31/02/2026 a las 14:45."))
        #expect(m.monto == 54300); #expect(m.fecha == nil)
    }

    // MARK: prefijo antes de "Bancolombia:"

    @Test func unPrefijoAntesDelBancoNoImpideLeer() throws {
        let m = try #require(LectorBancolombia.leer(
            "Hola\nBancolombia: Compraste COP54.300,00 en Restaurante Plaza con tu T.Cred *9876, el 05/12/2026 a las 14:45."
        ))
        #expect(m.tipo == .compra); #expect(m.monto == 54300); #expect(m.comercio == "Restaurante Plaza")
        #expect(m.fecha == fechaBogota(2026, 12, 5, 14, 45))
    }

    @Test func unPrefijoTampocoImpideLasTransferenciasNiLosIgnorables() throws {
        let t = try #require(LectorBancolombia.leer("Mensaje reenviado: " + transf))
        #expect(t.tipo == .transferenciaSaliente); #expect(t.monto == 1500000)
        #expect(LectorBancolombia.leer("Atajo 12345 " + encendido)?.tipo == .ignorar)
    }

    // MARK: a. m. / p. m.

    private func compraALas(_ hora: String) -> String {
        "Bancolombia: Compraste COP54.300,00 en Restaurante Plaza con tu T.Cred *9876, el 05/12/2026 a las \(hora)."
    }

    @Test func tresYMediaDeLaTardeSon1531() throws {
        let m = try #require(LectorBancolombia.leer(compraALas("3:31 p. m.")))
        #expect(m.fecha == fechaBogota(2026, 12, 5, 15, 31))
        #expect(m.comercio == "Restaurante Plaza")
    }

    @Test func las1205DeLaMadrugadaSonLas0005() throws {
        let m = try #require(LectorBancolombia.leer(compraALas("12:05 a. m.")))
        #expect(m.fecha == fechaBogota(2026, 12, 5, 0, 5))
    }

    @Test func el12DelMediodiaSigueSiendo12() throws {
        let m = try #require(LectorBancolombia.leer(compraALas("12:30 p. m.")))
        #expect(m.fecha == fechaBogota(2026, 12, 5, 12, 30))
    }

    @Test func tambienSeEntiendenLasOtrasFormasDeEscribirAmPm() throws {
        let casos: [(String, Int, Int)] = [
            ("3:31 pm", 15, 31), ("3:31 PM", 15, 31), ("3:31pm", 15, 31), ("3:31 p.m.", 15, 31),
            ("3:31 P. M.", 15, 31), ("9:05 am", 9, 5), ("9:05 a.m.", 9, 5), ("9:05 a. m.", 9, 5),
            ("12:00 AM", 0, 0), ("12:00 PM", 12, 0)
        ]
        for (texto, hora, minuto) in casos {
            let m = try #require(LectorBancolombia.leer(compraALas(texto)), "\(texto)")
            #expect(m.fecha == fechaBogota(2026, 12, 5, hora, minuto), "\(texto)")
        }
    }

    @Test func unaHoraDe24HorasNoCambia() throws {
        let m = try #require(LectorBancolombia.leer(compraALas("15:31")))
        #expect(m.fecha == fechaBogota(2026, 12, 5, 15, 31))
        // Una hora ya de 24 h con "p. m." no se vuelve a sumar.
        let doble = try #require(LectorBancolombia.leer(compraALas("15:31 p. m.")))
        #expect(doble.fecha == fechaBogota(2026, 12, 5, 15, 31))
    }

    @Test func amPmTambienSeLeeEnLaCompraAsociadaYEnLaTransferencia() throws {
        let asociada = try #require(LectorBancolombia.leer(
            "Bancolombia: Compraste COP36.900,00 en PPRO*MICROSOFT, el 05/12/2026 a las 10:54 p. m. Esta compra esta asociada a T.Cred *9876."
        ))
        #expect(asociada.comercio == "PPRO*MICROSOFT")
        #expect(asociada.fecha == fechaBogota(2026, 12, 5, 22, 54))

        let transferencia = try #require(LectorBancolombia.leer(
            "Bancolombia: JUAN, transferiste $1,500,000.00 a la llave 32XXXXXXXX desde tu cuenta *1234 a JUAN PEREZ el 04/12/26 a las 09:42 a. m."
        ))
        #expect(transferencia.destinatario == "JUAN PEREZ")
        #expect(transferencia.fecha == fechaBogota(2026, 12, 4, 9, 42))
    }

    @Test func desconocido() {
        #expect(LectorBancolombia.leer("Nequi: Recibiste 20.000") == nil)
        #expect(LectorBancolombia.leer("") == nil)
    }
}
