import Testing
@testable import CuentiaCore

@Test func copConPuntoDeMiles() { #expect(Montos.desdeCOP("COP54.300,00") == 54300); #expect(Montos.desdeCOP("COP1.186.400,00") == 1186400) }
@Test func copSinDecimales() { #expect(Montos.desdeCOP("COP54.300") == 54300) }
@Test func dolarConComaDeMiles() { #expect(Montos.desdeDolarComa("$1,500,000.00") == 1500000); #expect(Montos.desdeDolarComa("$1,500,000") == 1500000) }
@Test func basura() { #expect(Montos.desdeCOP("COP") == nil); #expect(Montos.desdeDolarComa("abc") == nil) }
@Test func usd() { #expect(Montos.usdACop(centavosUSD: 50000) == 1725000); #expect(Montos.usdACop(centavosUSD: 100, tasa: 4000) == 4000) }
@Test func normalizar() { #expect(Texto.normalizar("  Pérez   Gómez ") == "PEREZ GOMEZ") }
@Test func formato() { #expect(Montos.formato(54300) == "$ 54.300"); #expect(Montos.formato(4930000) == "$ 4.930.000"); #expect(Montos.formato(0) == "$ 0"); #expect(Montos.formato(-500) == "−$ 500") }
@Test func centavosRedondeanHaciaArribaDesdeCincuenta() {
    #expect(Montos.desdeCOP("COP54.300,50") == 54301); #expect(Montos.desdeCOP("COP54.300,49") == 54300)
    #expect(Montos.desdeDolarComa("$1,500,000.50") == 1500001); #expect(Montos.desdeDolarComa("$1,500,000.49") == 1500000)
    #expect(Montos.usdACop(centavosUSD: 1) == 35)
}
@Test func calendarioDeBogota() {
    #expect(Bogota.zona.identifier == "America/Bogota")
    #expect(Bogota.calendario.identifier == .gregorian)
    #expect(Bogota.calendario.timeZone == Bogota.zona)
    #expect(Bogota.calendario.firstWeekday == 2)
}

// MARK: grupos de miles bien formados

@Test func losGruposDeMilesTienenTresDigitosDespuesDelPrimero() {
    #expect(Montos.desdeCOP("COP63.80") == nil)
    #expect(Montos.desdeCOP("COP1.2.3") == nil)
    #expect(Montos.desdeCOP("COP1.2345") == nil)
    #expect(Montos.desdeCOP("COP1.234.56") == nil)
    #expect(Montos.desdeDolarComa("$1,50,000.00") == nil)
    #expect(Montos.desdeDolarComa("$1,5000,000") == nil)
}

@Test func elPrimerGrupoTieneUnoATresDigitos() {
    #expect(Montos.desdeCOP("COP1.234") == 1234)
    #expect(Montos.desdeCOP("COP12.345") == 12345)
    #expect(Montos.desdeCOP("COP123.456") == 123456)
    #expect(Montos.desdeCOP("COP1234.567") == nil)
    #expect(Montos.desdeDolarComa("$1234,567.00") == nil)
}

@Test func unSeparadorDeMilesSueltoOVacioNoEsValido() {
    #expect(Montos.desdeCOP("COP.807") == nil)
    #expect(Montos.desdeCOP("COP63.") == nil)
    #expect(Montos.desdeCOP("COP63..807") == nil)
    #expect(Montos.desdeDolarComa("$,500") == nil)
    #expect(Montos.desdeDolarComa("$1,500,") == nil)
}

@Test func losMontosBienFormadosSiguenLeyendose() {
    #expect(Montos.desdeCOP("COP54.300,00") == 54300)
    #expect(Montos.desdeCOP("COP1.186.400,00") == 1186400)
    #expect(Montos.desdeCOP("COP54.300") == 54300)
    #expect(Montos.desdeCOP("COP999") == 999)
    #expect(Montos.desdeCOP("COP0,50") == 1)
    #expect(Montos.desdeCOP("COP1.000.000.000") == 1_000_000_000)
    #expect(Montos.desdeDolarComa("$1,500,000.00") == 1500000)
    #expect(Montos.desdeDolarComa("$1,500,000") == 1500000)
    #expect(Montos.desdeDolarComa("$500.00") == 500)
    #expect(Montos.desdeDolarComa("$ 1,500,000.00") == 1500000)   // espacios sueltos
}

@Test func sinSeparadoresSeAceptaCualquierLargo() {
    #expect(Montos.desdeCOP("COP54300") == 54300)
    #expect(Montos.desdeCOP("COP1186400,00") == 1186400)
    #expect(Montos.desdeDolarComa("$1500000.00") == 1500000)
}
