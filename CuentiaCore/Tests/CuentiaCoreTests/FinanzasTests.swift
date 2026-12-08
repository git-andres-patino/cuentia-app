import Testing
import Foundation
@testable import CuentiaCore

@Suite struct FinanzasTests {
    // Valores de la pantalla 10 y 11 del diseño aprobado.
    let financiado = 78_400_000.0
    let ea = 0.1837
    let meses = 60
    let prima = 7_500_000.0

    // MARK: tasa y cuota

    @Test func tasaMensualEsLaEquivalenteDeLaEfectivaAnual() {
        let i = Finanzas.tasaMensual(ea: ea)
        #expect(abs(pow(1 + i, 12) - (1 + ea)) < 1e-12)
        #expect(Finanzas.tasaMensual(ea: 0) == 0)
    }

    @Test func cuotaDeUnCreditoAEsaTasaYPlazo() {
        #expect(Finanzas.cuota(financiado: financiado, ea: ea, meses: meses).rounded() == 1_947_750)
    }

    @Test func cuotaEsCeroSinPlazoOSinMontoFinanciado() {
        #expect(Finanzas.cuota(financiado: financiado, ea: ea, meses: 0) == 0)
        #expect(Finanzas.cuota(financiado: financiado, ea: ea, meses: -12) == 0)
        #expect(Finanzas.cuota(financiado: 0, ea: ea, meses: meses) == 0)
        #expect(Finanzas.cuota(financiado: -1, ea: ea, meses: meses) == 0)
    }

    @Test func cuotaSinInteresReparteElMontoEnPartesIguales() {
        #expect(Finanzas.cuota(financiado: 12_000_000, ea: 0, meses: 12) == 1_000_000)
    }

    // MARK: costos del carro

    @Test func costoMensualDelCarroConLosValoresPorDefecto() {
        #expect(CostosCarro().totalMensual() == 1_062_651)
    }

    @Test func costoMensualSeRedondeaUnaSolaVezAlFinal() {
        // Solo gasolina: 1000 / 55 × 16.251 = 295.472,72…; el resto en cero.
        let soloGasolina = CostosCarro(
            seguroAnual: 0, soatAnual: 0, impuestoAnual: 0,
            mantenimientoAnual: 0, llantas: 0, otrosMes: 0
        )
        #expect(soloGasolina.totalMensual() == 295_473)
    }

    @Test func costoMensualSinKilometrosNiLlantasNoRompe() {
        let raro = CostosCarro(kmMes: 0, kmPorGalon: 0, llantas: 2_800_000, mesesLlantas: 0)
        // Sin gasolina ni llantas: seguro 280.000 + SOAT 66.066,67 + impuesto 93.333,33 + mantenimiento 100.000 + otros 150.000.
        #expect(raro.totalMensual() == 689_400)
    }

    @Test func costosDelCarroSeGuardanYSeLeenIguales() throws {
        let original = CostosCarro(precio: 90_000_000, kmMes: 800)
        let copia = try JSONDecoder().decode(CostosCarro.self, from: JSONEncoder().encode(original))
        #expect(copia == original)
        #expect(copia.precio == 90_000_000)
        #expect(copia.totalMensual() == original.totalMensual())
    }

    @Test func costosDelCarroSinCamposSeLeenConLosValoresPorDefecto() throws {
        let leidos = try JSONDecoder().decode(CostosCarro.self, from: Data(#"{}"#.utf8))
        #expect(leidos == CostosCarro())
        #expect(leidos.totalMensual() == 1_062_651)
    }

    @Test func costosDelCarroParcialesConservanLoQueTraenYCompletanLoDemas() throws {
        let leidos = try JSONDecoder().decode(CostosCarro.self, from: Data(#"{"precio":90000000,"kmMes":800}"#.utf8))
        #expect(leidos.precio == 90_000_000)
        #expect(leidos.kmMes == 800)
        #expect(leidos.precioGalon == 16_251)
        #expect(leidos.mesesLlantas == 36)
        #expect(leidos.otrosMes == 150_000)
    }

    @Test func faltanMensualmenteSinPrimasParaPagarCuotaYCarro() {
        let cuota = Finanzas.cuota(financiado: financiado, ea: ea, meses: meses)
        let gap = 1_300_000 - (cuota + Double(CostosCarro().totalMensual()))
        #expect(abs(gap - (-1_710_401)) <= 1)
    }

    // MARK: simulador de primas

    @Test func primasAbonadasAlCreditoBajanLaCuotaCadaAno() {
        let r = Finanzas.simularConPrimas(financiado: financiado, ea: ea, meses: meses, prima: prima)
        #expect(r.cuotaPorAno == [1_947_750, 1_537_320, 1_041_497, 382_645])
        #expect(abs(r.interesesAhorrados - 15_252_865) <= 1)
        #expect(r.terminaAntes)
    }

    @Test func sinPrimasLaCuotaNoCambiaYNoSeAhorraNada() {
        let r = Finanzas.simularConPrimas(financiado: financiado, ea: ea, meses: meses, prima: 0)
        #expect(r.cuotaPorAno.count == 5)
        #expect(r.cuotaPorAno.allSatisfy { abs($0 - 1_947_750) <= 1 })
        #expect(abs(r.interesesAhorrados) <= 1)
        #expect(!r.terminaAntes)
    }

    @Test func unaPrimaMayorQueLaDeudaLaSaldaEnSuPrimerMesDePrima() {
        let r = Finanzas.simularConPrimas(financiado: 10_000_000, ea: ea, meses: meses, prima: 50_000_000)
        #expect(r.cuotaPorAno.count == 1)
        #expect(r.terminaAntes)
        #expect(r.interesesAhorrados > 0)
    }

    @Test func enEneroYEnJulioLasPrimasCaenEnLosMismosMeses() {
        let julio = Finanzas.simularConPrimas(financiado: financiado, ea: ea, meses: meses, prima: prima, mesCompra: 7)
        let enero = Finanzas.simularConPrimas(financiado: financiado, ea: ea, meses: meses, prima: prima, mesCompra: 1)
        #expect(enero.cuotaPorAno == julio.cuotaPorAno)
        #expect(enero.interesesAhorrados == julio.interesesAhorrados)
    }

    @Test func cualquierNumeroDeMesSeLeeComoUnMesDelAno() {
        func simular(_ mesCompra: Int) -> ResultadoAbonos {
            Finanzas.simularConPrimas(financiado: financiado, ea: ea, meses: meses, prima: prima, mesCompra: mesCompra)
        }
        let julio = simular(7)
        for equivalente in [19, -5, 31, -17] {
            let r = simular(equivalente)
            #expect(r.cuotaPorAno == julio.cuotaPorAno, "mes \(equivalente) como julio")
            #expect(r.interesesAhorrados == julio.interesesAhorrados, "mes \(equivalente) como julio")
        }
        let enero = simular(1)
        #expect(simular(13).interesesAhorrados == enero.interesesAhorrados)   // 13 = enero
        let diciembre = simular(12)
        #expect(simular(0).interesesAhorrados == diciembre.interesesAhorrados)   // 0 = diciembre
        #expect(simular(0).cuotaPorAno == diciembre.cuotaPorAno)
    }

    @Test func unaPrimaNegativaSeTrataComoCero() {
        let sinPrima = Finanzas.simularConPrimas(financiado: financiado, ea: ea, meses: meses, prima: 0)
        let negativa = Finanzas.simularConPrimas(financiado: financiado, ea: ea, meses: meses, prima: -1)
        #expect(negativa.cuotaPorAno == sinPrima.cuotaPorAno)
        #expect(negativa.interesesAhorrados == sinPrima.interesesAhorrados)
        #expect(negativa.terminaAntes == sinPrima.terminaAntes)
        let muyNegativa = Finanzas.simularConPrimas(financiado: financiado, ea: ea, meses: meses, prima: -5_000_000)
        #expect(muyNegativa.cuotaPorAno == sinPrima.cuotaPorAno)
        #expect(!muyNegativa.terminaAntes)
    }

    @Test func conUnPlazoQueNoEsMultiploDeDoceElUltimoAnoCuentaEnElPlazo() {
        // 50 meses son 5 años de plazo (el quinto, de solo 2 meses).
        let conPrima = Finanzas.simularConPrimas(financiado: financiado, ea: ea, meses: 50, prima: prima)
        #expect(conPrima.cuotaPorAno.count == 4)
        #expect(conPrima.terminaAntes)

        let sinPrima = Finanzas.simularConPrimas(financiado: financiado, ea: ea, meses: 50, prima: 0)
        #expect(sinPrima.cuotaPorAno.count == 5)
        #expect(!sinPrima.terminaAntes)
    }

    @Test func comprarAntesDeLaPrimaAhorraMasIntereses() {
        let julio = Finanzas.simularConPrimas(financiado: financiado, ea: ea, meses: meses, prima: prima)
        let abril = Finanzas.simularConPrimas(financiado: financiado, ea: ea, meses: meses, prima: prima, mesCompra: 4)
        #expect(abril.interesesAhorrados > julio.interesesAhorrados)
    }

    @Test func sinPlazoOSinMontoNoHaySimulacion() {
        for r in [
            Finanzas.simularConPrimas(financiado: financiado, ea: ea, meses: 0, prima: prima),
            Finanzas.simularConPrimas(financiado: 0, ea: ea, meses: meses, prima: prima),
        ] {
            #expect(r.cuotaPorAno.isEmpty)
            #expect(r.interesesAhorrados == 0)
            #expect(!r.terminaAntes)
        }
    }

    // MARK: meta del carro

    @Test func conPrimasLaCuotaInicialSeCompletaEnNoviembre2027() {
        // Mes 0 = diciembre de 2026.
        #expect(MetaCarro(cuotaInicial: 33_600_000, usarPrimas: true).mesesParaCompletar() == 11)
    }

    @Test func sinPrimasLaCuotaInicialSeCompletaEnMarzo2028() {
        #expect(MetaCarro(cuotaInicial: 33_600_000, usarPrimas: false).mesesParaCompletar() == 15)
    }

    @Test func siYaAlcanzaNoHaceFaltaEsperar() {
        #expect(MetaCarro(cuotaInicial: 12_000_000, usarPrimas: false).mesesParaCompletar() == 0)
        // Con primas, la de diciembre ya cuenta en el mes 0: 12.000.000 + 3.250.000.
        #expect(MetaCarro(cuotaInicial: 15_000_000, usarPrimas: true).mesesParaCompletar() == 0)
        let sinPrimas = MetaCarro(cuotaInicial: 15_000_000, usarPrimas: false).mesesParaCompletar()
        #expect(sinPrimas != nil && sinPrimas != 0)
    }

    @Test func unaMetaInalcanzableDaNilTrasVeinteAnos() {
        #expect(MetaCarro(cuotaInicial: 1_000_000_000_000, usarPrimas: false).mesesParaCompletar() == nil)
    }

    // MARK: la meta parte del mes de hoy

    /// Sin rendimiento ni aporte: lo único que mueve el ahorro es la prima de junio o de diciembre.
    private func metaDePrimas(mesActual: Int, pendiente: Bool = true, usarPrimas: Bool = true) -> MetaCarro {
        MetaCarro(
            cuotaInicial: 15_000_000, ahorroActual: 10_000_000, aporteMensual: 0, rendimientoEA: 0,
            prima: 5_000_000, usarPrimas: usarPrimas, mesActual: mesActual, primaDelMesPendiente: pendiente
        )
    }

    @Test func enDiciembreConLaPrimaPendienteYaSeTieneLaCuotaInicial() {
        #expect(metaDePrimas(mesActual: 12, pendiente: true).mesesParaCompletar() == 0)
    }

    @Test func enDiciembreConLaPrimaYaRecibidaSeEsperaALaDeJunio() {
        #expect(metaDePrimas(mesActual: 12, pendiente: false).mesesParaCompletar() == 6)
    }

    @Test func enEneroLaPrimaDeJunioLlegaEnElMes5() {
        #expect(metaDePrimas(mesActual: 1).mesesParaCompletar() == 5)
    }

    @Test func enJulioLaPrimaDeDiciembreLlegaEnElMes5() {
        #expect(metaDePrimas(mesActual: 7).mesesParaCompletar() == 5)
    }

    @Test func enJunioConLaPrimaPendienteTambienCuentaDeEntrada() {
        #expect(metaDePrimas(mesActual: 6, pendiente: true).mesesParaCompletar() == 0)
        #expect(metaDePrimas(mesActual: 6, pendiente: false).mesesParaCompletar() == 6)
    }

    @Test func laPrimaPendienteSoloCuentaEnJunioYDiciembre() {
        // En otro mes el indicador no hace nada: la prima llega cuando toca.
        #expect(metaDePrimas(mesActual: 3, pendiente: true).mesesParaCompletar() == metaDePrimas(mesActual: 3, pendiente: false).mesesParaCompletar())
    }

    @Test func sinPrimasYSinAporteNuncaSeCompleta() {
        #expect(metaDePrimas(mesActual: 12, usarPrimas: false).mesesParaCompletar() == nil)
    }

    @Test func laMetaPorDefectoArrancaEnDiciembreConLaPrimaPendiente() {
        let meta = MetaCarro(cuotaInicial: 33_600_000, usarPrimas: true)
        #expect(meta.mesActual == 12)
        #expect(meta.primaDelMesPendiente)
    }

    // MARK: la meta se guarda y se lee

    @Test func laMetaSeGuardaYSeLeeIgual() throws {
        let original = MetaCarro(
            cuotaInicial: 40_000_000, ahorroActual: 5_000_000, aporteMensual: 1_000_000, rendimientoEA: 0.08,
            prima: 6_000_000, usarPrimas: true, mesActual: 3, primaDelMesPendiente: false
        )
        let copia = try JSONDecoder().decode(MetaCarro.self, from: JSONEncoder().encode(original))
        #expect(copia == original)
        #expect(copia.mesActual == 3)
        #expect(!copia.primaDelMesPendiente)
        #expect(copia.mesesParaCompletar() == original.mesesParaCompletar())
    }

    @Test func unaMetaGuardadaAntesDeLosCamposNuevosSeLeeConSusValoresPorDefecto() throws {
        let viejo = Data(#"{"cuotaInicial":33600000,"usarPrimas":true}"#.utf8)
        let meta = try JSONDecoder().decode(MetaCarro.self, from: viejo)
        #expect(meta.cuotaInicial == 33_600_000)
        #expect(meta.usarPrimas)
        #expect(meta.ahorroActual == 12_000_000)
        #expect(meta.aporteMensual == 1_300_000)
        #expect(meta.rendimientoEA == 0.0935)
        #expect(meta.prima == 3_250_000)
        #expect(meta.mesActual == 12)
        #expect(meta.primaDelMesPendiente)
        #expect(meta.mesesParaCompletar() == 11)
    }

    @Test func laMetaPideLaCuotaInicialYSiUsaPrimas() {
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(MetaCarro.self, from: Data(#"{}"#.utf8))
        }
    }
}
