import Testing
@testable import Cuentia

@Suite struct EntradaTests {
    // MARK: Montos que sí se entienden

    @Test func puntosDeMilesSeIgnoran() {
        #expect(Entrada.pesos("1.500.000") == 1_500_000)
        #expect(Entrada.pesos("54.300") == 54_300)
    }

    @Test func elSimboloYLosEspaciosSeIgnoran() {
        #expect(Entrada.pesos("$ 54.300") == 54_300)
        #expect(Entrada.pesos("  2,500 ") == 2_500)
        #expect(Entrada.pesos("$54.300") == 54_300)
    }

    @Test func soloDigitosSeLeenTalCual() {
        #expect(Entrada.pesos("54300") == 54_300)
        #expect(Entrada.pesos("7") == 7)
    }

    @Test func comaOPuntoConDosDigitosAlFinalSonDecimales() {
        #expect(Entrada.pesos("54.300,00") == 54_300)
        #expect(Entrada.pesos("54,300.00") == 54_300)
        #expect(Entrada.pesos("1.500.000,00") == 1_500_000)
        #expect(Entrada.pesos("$ 12.50") == 12)
    }

    @Test func unSeparadorConTresDigitosEsDeMiles() {
        // La coma de "2,500" y el punto de "1.500" no son decimales: tienen 3 dígitos.
        #expect(Entrada.pesos("2,500") == 2_500)
        #expect(Entrada.pesos("1.500") == 1_500)
        #expect(Entrada.pesos("1,500,000") == 1_500_000)
    }

    @Test func letrasYSimbolosSueltosSeBotan() {
        #expect(Entrada.pesos("COP 54.300 pesos") == 54_300)
        #expect(Entrada.pesos("5a4b3c0d0") == 54_300)
    }

    // MARK: Lo que no es un monto

    @Test func vacioCeroOSinDigitosEsNil() {
        #expect(Entrada.pesos("") == nil)
        #expect(Entrada.pesos("   ") == nil)
        #expect(Entrada.pesos("0") == nil)
        #expect(Entrada.pesos("000") == nil)
        #expect(Entrada.pesos("abc") == nil)
        #expect(Entrada.pesos("$") == nil)
    }

    @Test func soloLaParteDecimalEsNil() {
        #expect(Entrada.pesos(",00") == nil)
        #expect(Entrada.pesos("0,00") == nil)
        #expect(Entrada.pesos("0.50") == nil)
    }

    @Test func unNumeroQueNoCabeEnUnEnteroEsNil() {
        #expect(Entrada.pesos("99999999999999999999999") == nil)
    }

    @Test func negativosSeLeenSinSigno() {
        // La app guarda los montos positivos; el signo "−" lo pone la pantalla según la clase.
        #expect(Entrada.pesos("-5.000") == 5_000)
        #expect(Entrada.pesos("−5.000") == 5_000)
    }

    // MARK: Tope

    @Test func unMontoDeMasDeUnBillonNoSeAcepta() {
        // Con más que esto las sumas de la app (gastos, patrimonio) podrían desbordar un entero.
        #expect(Entrada.pesos("999.999.999.999") == 999_999_999_999)
        #expect(Entrada.pesos("1.000.000.000.000") == nil)
        #expect(Entrada.pesos("999999999999999999") == nil)
    }

    // MARK: Saldos (el cero sí vale)

    @Test func unSaldoPuedeSerCero() {
        #expect(Entrada.saldo("0") == 0)
        #expect(Entrada.saldo("000") == 0)
        #expect(Entrada.saldo("$ 0") == 0)
        #expect(Entrada.saldo("0,00") == 0)
    }

    @Test func unSaldoSeLeeComoLosPesos() {
        #expect(Entrada.saldo("1.500.000") == 1_500_000)
        #expect(Entrada.saldo("$ 54.300,00") == 54_300)
        #expect(Entrada.saldo("2,500") == 2_500)
    }

    @Test func unSaldoSinDigitosOMuyGrandeEsNil() {
        #expect(Entrada.saldo("") == nil)
        #expect(Entrada.saldo("abc") == nil)
        #expect(Entrada.saldo("$") == nil)
        #expect(Entrada.saldo("1.000.000.000.000") == nil)
    }

    // MARK: Dólares

    @Test func losDolaresSeLeenEnCentavosConComaOPunto() {
        #expect(Entrada.centavosUSD("800,99") == 80_099)
        #expect(Entrada.centavosUSD("800.99") == 80_099)
        #expect(Entrada.centavosUSD("US$ 800,99") == 80_099)
        #expect(Entrada.centavosUSD("$ 1.234,05") == 123_405)
        #expect(Entrada.centavosUSD("1,234.05") == 123_405)
    }

    @Test func unSoloDecimalSonDecenasDeCentavo() {
        #expect(Entrada.centavosUSD("800,5") == 80_050)
        #expect(Entrada.centavosUSD("0,5") == 50)
        #expect(Entrada.centavosUSD(",05") == 5)
    }

    @Test func losDolaresEnterosNoLlevanCentavos() {
        #expect(Entrada.centavosUSD("200") == 20_000)
        #expect(Entrada.centavosUSD("200,") == 20_000)
        #expect(Entrada.centavosUSD("200,00") == 20_000)
    }

    @Test func conTresDigitosDespuesDelSeparadorEsDeMiles() {
        #expect(Entrada.centavosUSD("1.500") == 150_000)
        #expect(Entrada.centavosUSD("1,500") == 150_000)
        #expect(Entrada.centavosUSD("1.500.000") == 150_000_000)
    }

    @Test func losDolaresPuedenSerCero() {
        #expect(Entrada.centavosUSD("0") == 0)
        #expect(Entrada.centavosUSD("0,00") == 0)
    }

    @Test func losDolaresSinDigitosOMuyGrandesSonNil() {
        #expect(Entrada.centavosUSD("") == nil)
        #expect(Entrada.centavosUSD("US$") == nil)
        #expect(Entrada.centavosUSD(",") == nil)
        #expect(Entrada.centavosUSD("1.000.000.000") == nil)
        #expect(Entrada.centavosUSD("999.999.999,99") == 99_999_999_999)
    }

    // MARK: tope

    @Test func unTopeVacioEsSinTope() {
        #expect(Entrada.tope("") == 0)
        #expect(Entrada.tope("   ") == 0)
    }

    @Test func unTopeEscritoEsEseMonto() {
        #expect(Entrada.tope("600.000") == 600_000)
        #expect(Entrada.tope("$ 370000") == 370_000)
    }

    @Test func unTopeQueNoEsUnMontoNoVale() {
        // Solo un campo vacío quita el tope: escribir algo que no se entiende no lo borra en silencio.
        #expect(Entrada.tope("abc") == nil)
        #expect(Entrada.tope("$") == nil)
        #expect(Entrada.tope("0") == nil)
        #expect(Entrada.tope("1.000.000.000.000") == nil)
    }
}
