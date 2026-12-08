import Testing
import Foundation
@testable import CuentiaCore

@Suite struct DeduplicadorTests {
    static let base = Date(timeIntervalSince1970: 1_796_502_660)

    func huella(
        cuenta: String? = "9876",
        monto: Pesos = 54_300,
        segundos: TimeInterval = 0,
        campos: Int = 3,
        exacta: Bool = true
    ) -> HuellaMovimiento {
        HuellaMovimiento(
            cuenta: cuenta,
            monto: monto,
            fecha: Self.base.addingTimeInterval(segundos),
            camposConDato: campos,
            horaExacta: exacta
        )
    }

    // MARK: esElMismo

    @Test func mismoMomentoEsElMismo() {
        #expect(Deduplicador.esElMismo(huella(), huella()))
    }

    @Test func exactamenteDiezMinutosEsElMismo() {
        #expect(Deduplicador.esElMismo(huella(), huella(segundos: 600)))
        #expect(Deduplicador.esElMismo(huella(segundos: 600), huella()))
    }

    @Test func seisCientosSesentSegundosNoEsElMismo() {
        #expect(!Deduplicador.esElMismo(huella(), huella(segundos: 660)))
        #expect(!Deduplicador.esElMismo(huella(segundos: 660), huella()))
    }

    @Test func otroMontoNoEsElMismo() {
        #expect(!Deduplicador.esElMismo(huella(), huella(monto: 63_808)))
    }

    @Test func otraTarjetaNoEsElMismo() {
        #expect(!Deduplicador.esElMismo(huella(), huella(cuenta: "1234")))
    }

    @Test func sinCuentaNuncaEsElMismo() {
        #expect(!Deduplicador.esElMismo(huella(cuenta: nil), huella()))
        #expect(!Deduplicador.esElMismo(huella(), huella(cuenta: nil)))
        #expect(!Deduplicador.esElMismo(huella(cuenta: nil), huella(cuenta: nil)))
    }

    // MARK: la hora del texto

    @Test func elSMSTresHorasDespuesEsElMismo() {
        // El correo y el SMS de la misma compra traen la misma hora en el texto, llegue cuando llegue cada uno.
        let hoy = fechaBogota(2026, 12, 5, 14, 45)
        let delCorreo = HuellaMovimiento(cuenta: "9876", monto: 24_800, fecha: hoy, camposConDato: 4, horaExacta: true)
        let delSMS = HuellaMovimiento(cuenta: "9876", monto: 24_800, fecha: hoy, camposConDato: 3, horaExacta: true)
        #expect(Deduplicador.esElMismo(delCorreo, delSMS))
        #expect(Deduplicador.esElMismo(delSMS, delCorreo))
    }

    @Test func sinHoraDelTextoUsaVentanaAncha() {
        func huella(_ hora: Int, _ minuto: Int, exacta: Bool) -> HuellaMovimiento {
            HuellaMovimiento(
                cuenta: "9876", monto: 24_800, fecha: fechaBogota(2026, 12, 5, hora, minuto),
                camposConDato: 3, horaExacta: exacta
            )
        }
        let guardada = huella(15, 31, exacta: true)
        // Una hora de llegada, 2 h 39 min después, de un aviso sin hora en el texto: cabe en las 6 horas.
        #expect(Deduplicador.esElMismo(guardada, huella(18, 10, exacta: false)))
        #expect(Deduplicador.esElMismo(huella(18, 10, exacta: false), guardada))
        // A 6 h 29 min ya no.
        #expect(!Deduplicador.esElMismo(guardada, huella(22, 0, exacta: false)))
        #expect(!Deduplicador.esElMismo(huella(22, 0, exacta: false), guardada))
        // Las dos con hora exacta del texto: la ventana sigue siendo de 10 minutos.
        #expect(!Deduplicador.esElMismo(guardada, huella(15, 45, exacta: true)))
        #expect(Deduplicador.esElMismo(guardada, huella(15, 41, exacta: true)))
    }

    @Test func laVentanaAnchaEsDeSeisHorasInclusive() {
        #expect(Deduplicador.esElMismo(huella(), huella(segundos: 21_600, exacta: false)))
        #expect(!Deduplicador.esElMismo(huella(), huella(segundos: 21_601, exacta: false)))
        // También si la sin hora es la guardada y la nueva es exacta.
        #expect(Deduplicador.esElMismo(huella(exacta: false), huella(segundos: 21_600)))
    }

    @Test func laHuellaDeUnMensajeTraeLaHoraExacta() throws {
        let mensaje = try #require(LectorBancolombia.leer(textoCompra))
        #expect(try #require(HuellaMovimiento(mensaje, camposConDato: 4)).horaExacta)
        #expect(huella().horaExacta)
        #expect(HuellaMovimiento(cuenta: "9876", monto: 1, fecha: Self.base, camposConDato: 1).horaExacta)
    }

    // MARK: conservar

    @Test func conservaElQueTieneMasCampos() {
        let pobre = huella(segundos: 0, campos: 2)
        let rica = huella(segundos: 120, campos: 5)
        #expect(Deduplicador.conservar(pobre, rica).camposConDato == 5)
        #expect(Deduplicador.conservar(rica, pobre).camposConDato == 5)
        #expect(Deduplicador.conservar(pobre, rica).fecha == rica.fecha)
    }

    @Test func conEmpateConservaElMasAntiguo() {
        let antigua = huella(segundos: 0, campos: 4)
        let reciente = huella(segundos: 300, campos: 4)
        #expect(Deduplicador.conservar(antigua, reciente).fecha == antigua.fecha)
        #expect(Deduplicador.conservar(reciente, antigua).fecha == antigua.fecha)
    }

    // MARK: desde un MensajeLeido

    private let textoTransferencia = "Bancolombia: JUAN, transferiste $1,500,000.00 a la llave 32XXXXXXXX desde tu cuenta *1234 a JUAN PEREZ el 04/12/26 a las 09:42."
    private let textoCompra = "Bancolombia: Compraste COP54.300,00 en Restaurante Plaza con tu T.Cred *9876, el 05/12/2026 a las 14:45."

    @Test func laCuentaDeUnMensajeEsElUltimos4OLaCuentaOrigen() throws {
        let compra = try #require(LectorBancolombia.leer(textoCompra))
        let transferencia = try #require(LectorBancolombia.leer(textoTransferencia))
        #expect(compra.cuenta == "9876")
        #expect(transferencia.cuenta == "1234")
        #expect(MensajeLeido(tipo: .compra, monto: 1, ultimos4: "1111", medio: .credito, cuentaOrigen: "2222").cuenta == "1111")
        #expect(MensajeLeido(tipo: .compra, monto: 1, medio: .credito).cuenta == nil)
    }

    @Test func laMismaTransferenciaLeidaDosVecesEsElMismoMovimiento() throws {
        let a = try #require(LectorBancolombia.leer(textoTransferencia).flatMap { HuellaMovimiento($0, camposConDato: 3) })
        let b = try #require(LectorBancolombia.leer(textoTransferencia).flatMap { HuellaMovimiento($0, camposConDato: 5) })
        #expect(a.cuenta == "1234")
        #expect(a.monto == 1_500_000)
        #expect(a.fecha == fechaBogota(2026, 12, 4, 9, 42))
        #expect(a.camposConDato == 3)
        #expect(Deduplicador.esElMismo(a, b))
    }

    @Test func laHuellaDeUnaCompraTraeLaTarjetaElMontoYLaFecha() throws {
        let mensaje = try #require(LectorBancolombia.leer(textoCompra))
        let huella = try #require(HuellaMovimiento(mensaje, camposConDato: 4))
        #expect(huella.cuenta == "9876")
        #expect(huella.monto == 54_300)
        #expect(huella.fecha == fechaBogota(2026, 12, 5, 14, 45))
        #expect(huella.camposConDato == 4)
    }

    @Test func sinFechaOIgnorableNoHayHuella() throws {
        let sinFecha = try #require(LectorBancolombia.leer(
            "Bancolombia: Compraste COP54.300,00 en Restaurante Plaza con tu T.Cred *9876, el 31/02/2026 a las 14:45."
        ))
        #expect(sinFecha.fecha == nil)
        #expect(HuellaMovimiento(sinFecha, camposConDato: 3) == nil)

        let ignorable = MensajeLeido(tipo: .ignorar, monto: 0, ultimos4: "9876", medio: .efectivo, fecha: Date(timeIntervalSince1970: 0))
        #expect(HuellaMovimiento(ignorable, camposConDato: 3) == nil)
    }
}
