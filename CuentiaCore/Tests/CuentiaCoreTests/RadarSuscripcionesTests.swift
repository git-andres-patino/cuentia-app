import Testing
import Foundation
@testable import CuentiaCore

@Suite struct RadarSuscripcionesTests {
    /// Instante en hora de Bogotá (UTC−5), sin depender de la zona del equipo.
    private func bogota(_ anio: Int, _ mes: Int, _ dia: Int, _ hora: Int = 12, _ minuto: Int = 0) -> Date {
        Bogota.calendario.date(from: DateComponents(year: anio, month: mes, day: dia, hour: hora, minute: minuto))!
    }

    private func cobro(_ comercio: String, _ monto: Pesos, _ fecha: Date) -> Cobro {
        Cobro(comercio: comercio, monto: monto, fecha: fecha)
    }

    // MARK: casos base

    @Test func appleEnTresMesesEsRecurrente() throws {
        let cobros = [
            cobro("APPLE.COM/BILL", 26_900, bogota(2026, 10, 5)),
            cobro("APPLE.COM/BILL", 26_900, bogota(2026, 11, 5)),
            cobro("APPLE.COM/BILL", 26_900, bogota(2026, 12, 5)),
        ]
        let recurrentes = RadarSuscripciones.detectar(cobros)
        try #require(recurrentes.count == 1)
        let apple = recurrentes[0]
        #expect(apple.comercio == "APPLE.COM/BILL")
        #expect(apple.montoTipico == 26_900)
        #expect(apple.meses == 3)
        #expect(apple.primero == bogota(2026, 10, 5))
        #expect(apple.ultimo == bogota(2026, 12, 5))
    }

    @Test func dosCobrosEnElMismoMesNoSonRecurrentes() {
        let cobros = [
            cobro("NETFLIX", 44_900, bogota(2026, 12, 3)),
            cobro("NETFLIX", 44_900, bogota(2026, 12, 20)),
        ]
        #expect(RadarSuscripciones.detectar(cobros).isEmpty)
    }

    @Test func unSoloCobroNoEsRecurrente() {
        #expect(RadarSuscripciones.detectar([cobro("SPOTIFY", 20_900, bogota(2026, 12, 3))]).isEmpty)
    }

    @Test func sinCobrosNoHayRecurrentes() {
        #expect(RadarSuscripciones.detectar([]).isEmpty)
    }

    @Test func montosMuyDistintosNoSonRecurrentes() {
        let cobros = [
            cobro("MAKRO", 50_000, bogota(2026, 11, 8)),
            cobro("MAKRO", 3_379_900, bogota(2026, 12, 8)),
        ]
        #expect(RadarSuscripciones.detectar(cobros).isEmpty)
    }

    // MARK: frecuencia: más o menos un cobro al mes

    @Test func dosCobrosAlMesEnTresMesesNoSonUnaSuscripcion() {
        // Una tienda donde se compra seguido (gasolina, panadería) al mismo precio no es una suscripción.
        let cobros = [
            cobro("TERPEL", 80_000, bogota(2026, 10, 3)),
            cobro("TERPEL", 80_000, bogota(2026, 10, 17)),
            cobro("TERPEL", 80_000, bogota(2026, 11, 3)),
            cobro("TERPEL", 80_000, bogota(2026, 11, 17)),
            cobro("TERPEL", 80_000, bogota(2026, 12, 3)),
            cobro("TERPEL", 80_000, bogota(2026, 12, 17)),
        ]
        #expect(RadarSuscripciones.detectar(cobros).isEmpty)
    }

    @Test func unCobroAlMesEnTresMesesSigueSiendoRecurrente() {
        let cobros = [
            cobro("APPLE.COM/BILL", 26_900, bogota(2026, 10, 5)),
            cobro("APPLE.COM/BILL", 26_900, bogota(2026, 11, 5)),
            cobro("APPLE.COM/BILL", 26_900, bogota(2026, 12, 5)),
        ]
        #expect(RadarSuscripciones.detectar(cobros).count == 1)
    }

    @Test func cuatroCobrosEnTresMesesSiguenSiendoRecurrentes() throws {
        // Un cobro repetido por un reintento o una cuota extra cabe: cobros <= meses + 1.
        let cobros = [
            cobro("SPOTIFY", 20_900, bogota(2026, 10, 9)),
            cobro("SPOTIFY", 20_900, bogota(2026, 11, 9)),
            cobro("SPOTIFY", 20_900, bogota(2026, 11, 10)),
            cobro("SPOTIFY", 20_900, bogota(2026, 12, 9)),
        ]
        let recurrentes = RadarSuscripciones.detectar(cobros)
        try #require(recurrentes.count == 1)
        #expect(recurrentes[0].meses == 3)
    }

    @Test func cincoCobrosEnTresMesesYaNoSonRecurrentes() {
        let cobros = [
            cobro("SPOTIFY", 20_900, bogota(2026, 10, 9)),
            cobro("SPOTIFY", 20_900, bogota(2026, 11, 9)),
            cobro("SPOTIFY", 20_900, bogota(2026, 11, 10)),
            cobro("SPOTIFY", 20_900, bogota(2026, 12, 9)),
            cobro("SPOTIFY", 20_900, bogota(2026, 12, 10)),
        ]
        #expect(RadarSuscripciones.detectar(cobros).isEmpty)
    }

    @Test func laFrecuenciaSeMideNivelPorNivel() throws {
        // Un nivel de precio con muchos cobros no tapa el otro, que sí es mensual.
        let cobros = [
            cobro("AMAZON", 30_000, bogota(2026, 10, 4)),
            cobro("AMAZON", 30_000, bogota(2026, 11, 4)),
            cobro("AMAZON", 30_000, bogota(2026, 12, 4)),
            cobro("AMAZON", 90_000, bogota(2026, 10, 6)),
            cobro("AMAZON", 90_000, bogota(2026, 10, 8)),
            cobro("AMAZON", 90_000, bogota(2026, 11, 6)),
            cobro("AMAZON", 90_000, bogota(2026, 11, 8)),
            cobro("AMAZON", 90_000, bogota(2026, 12, 6)),
            cobro("AMAZON", 90_000, bogota(2026, 12, 8)),
        ]
        let recurrentes = RadarSuscripciones.detectar(cobros)
        try #require(recurrentes.count == 1)
        #expect(recurrentes[0].montoTipico == 30_000)
    }

    // MARK: agrupación por comercio

    @Test func agrupaPorComercioNormalizadoYConservaElTextoDelCobroMasReciente() throws {
        let cobros = [
            cobro("Spotify  AB", 20_900, bogota(2026, 10, 9)),
            cobro("SPOTIFY AB", 20_900, bogota(2026, 11, 9)),
            cobro("spotify ab", 20_900, bogota(2026, 12, 9)),
        ]
        let recurrentes = RadarSuscripciones.detectar(cobros)
        try #require(recurrentes.count == 1)
        #expect(recurrentes[0].comercio == "spotify ab")
        #expect(recurrentes[0].meses == 3)
    }

    @Test func laClaveEsElComercioNormalizadoYSeRepiteEnCadaNivel() throws {
        let cobros = [
            cobro("Spotify  Ab", 20_900, bogota(2026, 11, 9)),
            cobro("spotify ab", 20_900, bogota(2026, 12, 9)),
            cobro("Apple.com/bill", 26_900, bogota(2026, 11, 5)),
            cobro("APPLE.COM/BILL", 26_900, bogota(2026, 12, 5)),
            cobro("apple.com/bill", 3_900, bogota(2026, 11, 6)),
            cobro("Apple.com/Bill", 3_900, bogota(2026, 12, 6)),
            cobro("Cafetería Ñandú", 8_000, bogota(2026, 11, 7)),
            cobro("CAFETERIA NANDU", 8_000, bogota(2026, 12, 7)),
        ]
        let recurrentes = RadarSuscripciones.detectar(cobros)
        try #require(recurrentes.count == 4)
        #expect(recurrentes.map(\.clave) == ["APPLE.COM/BILL", "SPOTIFY AB", "CAFETERIA NANDU", "APPLE.COM/BILL"])
        #expect(recurrentes.allSatisfy { $0.clave == Texto.normalizar($0.comercio) })
    }

    @Test func unRecurrenteSeCreaConSuClave() {
        let fecha = bogota(2026, 12, 5)
        let r = Recurrente(comercio: "Spotify", clave: "SPOTIFY", montoTipico: 20_900, meses: 3, primero: fecha, ultimo: fecha)
        #expect(r.clave == "SPOTIFY")
        #expect(r == Recurrente(comercio: "Spotify", clave: "SPOTIFY", montoTipico: 20_900, meses: 3, primero: fecha, ultimo: fecha))
    }

    @Test func elTextoDelComercioSaleDelCobroMasRecienteAunqueVengaDesordenado() throws {
        let cobros = [
            cobro("Netflix.com", 44_900, bogota(2026, 12, 3)),
            cobro("NETFLIX.COM", 44_900, bogota(2026, 10, 3)),
            cobro("netflix.com ", 44_900, bogota(2026, 11, 3)),
        ]
        let recurrente = try #require(RadarSuscripciones.detectar(cobros).first)
        #expect(recurrente.comercio == "Netflix.com")
        #expect(recurrente.primero == bogota(2026, 10, 3))
        #expect(recurrente.ultimo == bogota(2026, 12, 3))
    }

    @Test func conLaMismaFechaGanaElQueQuedaDespuesEnElNivelOrdenadoPorMonto() throws {
        // Mismo instante y mismo comercio normalizado: el nivel va de menor a mayor monto,
        // así que gana el texto del cobro de 44.000, aunque venga primero en `cobros`.
        let cobros = [
            cobro("Netflix Alto", 44_000, bogota(2026, 12, 3)),
            cobro("NETFLIX  ALTO", 40_000, bogota(2026, 12, 3)),
            cobro("netflix alto", 40_000, bogota(2026, 11, 3)),
        ]
        let recurrente = try #require(RadarSuscripciones.detectar(cobros).first)
        #expect(recurrente.comercio == "Netflix Alto")
        #expect(recurrente.clave == "NETFLIX ALTO")
    }

    @Test func comerciosDistintosSeEvaluanPorSeparado() {
        let cobros = [
            cobro("NETFLIX", 44_900, bogota(2026, 11, 3)),
            cobro("SPOTIFY", 20_900, bogota(2026, 12, 3)),
        ]
        #expect(RadarSuscripciones.detectar(cobros).isEmpty)
    }

    // MARK: meses calendario en Bogotá

    @Test func variosCobrosEnUnMesCuentanUnaSolaVez() throws {
        let cobros = [
            cobro("GYM", 90_000, bogota(2026, 11, 2)),
            cobro("GYM", 90_000, bogota(2026, 11, 20)),
            cobro("GYM", 90_000, bogota(2026, 12, 2)),
        ]
        let recurrentes = RadarSuscripciones.detectar(cobros)
        try #require(recurrentes.count == 1)
        #expect(recurrentes[0].meses == 2)
    }

    @Test func elMesSeCuentaEnHoraDeBogotaNoEnUTC() {
        // 31-dic 23:30 en Bogotá ya es 1-ene en UTC, pero sigue siendo diciembre.
        let cobros = [
            cobro("NETFLIX", 44_900, bogota(2026, 12, 15)),
            cobro("NETFLIX", 44_900, bogota(2026, 12, 31, 23, 30)),
        ]
        #expect(RadarSuscripciones.detectar(cobros).isEmpty)
    }

    @Test func mesesDeAniosDistintosSonDistintos() throws {
        let cobros = [
            cobro("SEGURO", 60_000, bogota(2025, 12, 10)),
            cobro("SEGURO", 60_000, bogota(2026, 12, 10)),
        ]
        #expect(try #require(RadarSuscripciones.detectar(cobros).first).meses == 2)
    }

    // MARK: mediana y tolerancia de ±15 %

    @Test func laMedianaDeUnConteoParEsElMasBajoDeLosDosDelMedio() throws {
        let cobros = [
            cobro("CLARO", 10_000, bogota(2026, 11, 1)),
            cobro("CLARO", 11_000, bogota(2026, 12, 1)),
        ]
        #expect(try #require(RadarSuscripciones.detectar(cobros).first).montoTipico == 10_000)
    }

    @Test func laMedianaDeUnConteoImparEsElDelMedio() throws {
        let cobros = [
            cobro("CLARO", 30_000, bogota(2026, 10, 1)),
            cobro("CLARO", 28_000, bogota(2026, 11, 1)),
            cobro("CLARO", 29_000, bogota(2026, 12, 1)),
        ]
        #expect(try #require(RadarSuscripciones.detectar(cobros).first).montoTipico == 29_000)
    }

    @Test func elBordeDelQuinceSobreElMontoMasBajoCuentaComoDentro() throws {
        let dentro = [
            cobro("HBO", 100_000, bogota(2026, 10, 1)),
            cobro("HBO", 100_000, bogota(2026, 11, 1)),
            cobro("HBO", 115_000, bogota(2026, 12, 1)),
        ]
        let unNivel = RadarSuscripciones.detectar(dentro)
        try #require(unNivel.count == 1)
        #expect(unNivel[0].meses == 3)
        #expect(unNivel[0].montoTipico == 100_000)

        // 115.001 abre otro nivel, que con un solo cobro no es recurrente; el nivel de 100.000 sigue.
        let fuera = [
            cobro("HBO", 100_000, bogota(2026, 10, 1)),
            cobro("HBO", 100_000, bogota(2026, 11, 1)),
            cobro("HBO", 115_001, bogota(2026, 12, 1)),
        ]
        let soloElBajo = RadarSuscripciones.detectar(fuera)
        try #require(soloElBajo.count == 1)
        #expect(soloElBajo[0].meses == 2)
        #expect(soloElBajo[0].montoTipico == 100_000)
        #expect(soloElBajo[0].ultimo == bogota(2026, 11, 1))
    }

    @Test func elTopeSeMideDesdeElMontoMasBajoDelNivel() throws {
        // 15 % de 85.000 = 12.750: 97.750 es el borde exacto.
        let dentro = [
            cobro("HBO", 85_000, bogota(2026, 11, 1)),
            cobro("HBO", 97_750, bogota(2026, 12, 1)),
        ]
        let unNivel = RadarSuscripciones.detectar(dentro)
        try #require(unNivel.count == 1)
        #expect(unNivel[0].montoTipico == 85_000)

        let fuera = [
            cobro("HBO", 85_000, bogota(2026, 11, 1)),
            cobro("HBO", 97_751, bogota(2026, 12, 1)),
        ]
        #expect(RadarSuscripciones.detectar(fuera).isEmpty)
    }

    @Test func montosCeroSonRecurrentesSoloSiTodosSonCero() {
        let ceros = [
            cobro("PRUEBA", 0, bogota(2026, 11, 1)),
            cobro("PRUEBA", 0, bogota(2026, 12, 1)),
        ]
        #expect(RadarSuscripciones.detectar(ceros).count == 1)

        let mezcla = [
            cobro("PRUEBA", 0, bogota(2026, 11, 1)),
            cobro("PRUEBA", 1, bogota(2026, 12, 1)),
        ]
        // 1 queda fuera de +15 % de 0: son dos niveles de un cobro cada uno.
        #expect(RadarSuscripciones.detectar(mezcla).isEmpty)
    }

    // MARK: niveles de precio

    @Test func unComercioConVariosPreciosDaUnRecurrentePorNivel() throws {
        let cobros = [
            cobro("APPLE.COM/BILL", 26_900, bogota(2026, 10, 5)),
            cobro("APPLE.COM/BILL", 3_900, bogota(2026, 10, 6)),
            cobro("APPLE.COM/BILL", 26_900, bogota(2026, 11, 5)),
            cobro("APPLE.COM/BILL", 3_900, bogota(2026, 11, 6)),
            cobro("APPLE.COM/BILL", 26_900, bogota(2026, 12, 5)),
            cobro("APPLE.COM/BILL", 3_900, bogota(2026, 12, 6)),
        ]
        let recurrentes = RadarSuscripciones.detectar(cobros)
        try #require(recurrentes.count == 2)
        #expect(recurrentes.map(\.montoTipico) == [26_900, 3_900])
        #expect(recurrentes.map(\.meses) == [3, 3])
        #expect(recurrentes.map(\.comercio) == ["APPLE.COM/BILL", "APPLE.COM/BILL"])
        #expect(recurrentes[0].ultimo == bogota(2026, 12, 5))
        #expect(recurrentes[1].ultimo == bogota(2026, 12, 6))
    }

    @Test func unAumentoDePrecioDaUnRecurrentePorCadaPrecio() throws {
        let cobros = [
            cobro("NETFLIX", 38_900, bogota(2026, 10, 3)),
            cobro("NETFLIX", 38_900, bogota(2026, 11, 3)),
            cobro("NETFLIX", 44_900, bogota(2026, 12, 3)),
            cobro("NETFLIX", 44_900, bogota(2027, 1, 3)),
        ]
        let recurrentes = RadarSuscripciones.detectar(cobros)
        try #require(recurrentes.count == 2)
        #expect(recurrentes.map(\.montoTipico) == [44_900, 38_900])
        #expect(recurrentes.map(\.meses) == [2, 2])
        #expect(recurrentes[0].primero == bogota(2026, 12, 3))
        #expect(recurrentes[0].ultimo == bogota(2027, 1, 3))
        #expect(recurrentes[1].primero == bogota(2026, 10, 3))
        #expect(recurrentes[1].ultimo == bogota(2026, 11, 3))
    }

    @Test func unCobroAtipicoNoEscondeLaSuscripcionDelMismoComercio() throws {
        let cobros = [
            cobro("AMAZON", 30_000, bogota(2026, 9, 4)),
            cobro("AMAZON", 30_000, bogota(2026, 10, 4)),
            cobro("AMAZON", 30_000, bogota(2026, 11, 4)),
            cobro("AMAZON", 250_000, bogota(2026, 12, 4)),
        ]
        let recurrentes = RadarSuscripciones.detectar(cobros)
        try #require(recurrentes.count == 1)
        #expect(recurrentes[0].montoTipico == 30_000)
        #expect(recurrentes[0].meses == 3)
        #expect(recurrentes[0].ultimo == bogota(2026, 11, 4))
    }

    @Test func cadaNivelCalculaSuComercioMesesYFechasConSusPropiosCobros() throws {
        let cobros = [
            cobro("Apple.com/bill", 3_900, bogota(2026, 12, 20)),
            cobro("APPLE.COM/BILL", 26_900, bogota(2026, 10, 5)),
            cobro("APPLE.COM/BILL", 3_900, bogota(2026, 11, 20)),
            cobro("Apple.com/Bill", 26_900, bogota(2026, 12, 5)),
        ]
        let recurrentes = RadarSuscripciones.detectar(cobros)
        try #require(recurrentes.count == 2)
        #expect(recurrentes[0].montoTipico == 26_900)
        #expect(recurrentes[0].comercio == "Apple.com/Bill")
        #expect(recurrentes[0].primero == bogota(2026, 10, 5))
        #expect(recurrentes[1].montoTipico == 3_900)
        #expect(recurrentes[1].comercio == "Apple.com/bill")
        #expect(recurrentes[1].primero == bogota(2026, 11, 20))
        #expect(recurrentes[1].ultimo == bogota(2026, 12, 20))
    }

    @Test func comercioEnBlancoSeIgnora() {
        let cobros = [
            cobro("", 20_000, bogota(2026, 11, 3)),
            cobro("   ", 20_000, bogota(2026, 12, 3)),
        ]
        #expect(RadarSuscripciones.detectar(cobros).isEmpty)
    }

    // MARK: orden

    @Test func ordenaPorMontoTipicoDeMayorAMenor() {
        let cobros = [
            cobro("SPOTIFY", 20_900, bogota(2026, 11, 3)),
            cobro("SPOTIFY", 20_900, bogota(2026, 12, 3)),
            cobro("NETFLIX", 44_900, bogota(2026, 11, 4)),
            cobro("NETFLIX", 44_900, bogota(2026, 12, 4)),
            cobro("APPLE", 26_900, bogota(2026, 11, 5)),
            cobro("APPLE", 26_900, bogota(2026, 12, 5)),
        ]
        #expect(RadarSuscripciones.detectar(cobros).map(\.comercio) == ["NETFLIX", "APPLE", "SPOTIFY"])
    }

    @Test func conMontoTipicoIgualDesempataPorComercioAscendente() {
        let cobros = [
            cobro("ZETA", 10_000, bogota(2026, 11, 3)),
            cobro("ZETA", 10_000, bogota(2026, 12, 3)),
            cobro("ALFA", 10_000, bogota(2026, 11, 4)),
            cobro("ALFA", 10_000, bogota(2026, 12, 4)),
            cobro("MEDIO", 10_000, bogota(2026, 11, 5)),
            cobro("MEDIO", 10_000, bogota(2026, 12, 5)),
        ]
        #expect(RadarSuscripciones.detectar(cobros).map(\.comercio) == ["ALFA", "MEDIO", "ZETA"])
    }
}
