import Testing
import Foundation
@testable import CuentiaCore

@Suite struct ConteoTests {
    /// Instante en hora de Bogotá (UTC−5), sin depender de la zona del equipo.
    private func bogota(_ anio: Int, _ mes: Int, _ dia: Int, _ hora: Int = 0, _ minuto: Int = 0) -> Date {
        Bogota.calendario.date(from: DateComponents(year: anio, month: mes, day: dia, hour: hora, minute: minuto))!
    }

    private func utc(_ iso: String) -> Date {
        ISO8601DateFormatter().date(from: iso)!
    }

    private func mov(
        _ fecha: Date,
        _ monto: Pesos,
        _ medio: Medio = .credito,
        _ categoria: Categoria = .otros,
        _ clase: Clase = .gasto
    ) -> MovimientoBase {
        MovimientoBase(fecha: fecha, monto: monto, medio: medio, categoria: categoria, clase: clase)
    }

    // MARK: intervalos semiabiertos

    @Test func elIntervaloIncluyeElInicioYExcluyeElFinal() {
        let intervalo = DateInterval(start: bogota(2026, 12, 1), end: bogota(2026, 12, 31))
        #expect(Ciclos.contiene(intervalo, bogota(2026, 12, 1)))
        #expect(Ciclos.contiene(intervalo, bogota(2026, 12, 15, 12)))
        #expect(Ciclos.contiene(intervalo, bogota(2026, 12, 30, 23, 59)))
        #expect(!Ciclos.contiene(intervalo, bogota(2026, 12, 31)))
        #expect(!Ciclos.contiene(intervalo, bogota(2026, 11, 30, 23, 59)))
        #expect(!Ciclos.contiene(intervalo, bogota(2027, 1, 5)))
        // `DateInterval.contains` sí incluye el final: por eso existe este ayudante.
        #expect(intervalo.contains(bogota(2026, 12, 31)))
    }

    @Test func elMesYElCicloSeMidenConElMismoCriterio() {
        let mes = Ciclos.mes(contiene: bogota(2026, 12, 6))
        #expect(Ciclos.contiene(mes, bogota(2026, 12, 1)))
        #expect(!Ciclos.contiene(mes, bogota(2027, 1, 1)))
    }

    // MARK: ciclo de la tarjeta

    @Test func cicloDeDiciembreVaDelPrimeroAlTreintaYUno() {
        let ciclo = Ciclos.tarjeta(contiene: bogota(2026, 12, 5), diaCorte: 30)
        #expect(ciclo == DateInterval(start: bogota(2026, 12, 1), end: bogota(2026, 12, 31)))
    }

    @Test func elTreintaYUnoYaEsElCicloSiguiente() {
        let ciclo = Ciclos.tarjeta(contiene: bogota(2026, 12, 31), diaCorte: 30)
        #expect(ciclo == DateInterval(start: bogota(2026, 12, 31), end: bogota(2027, 1, 31)))
    }

    @Test func febreroNoTieneDia30AsiQueElCorteSeMueveAl28() {
        let ciclo = Ciclos.tarjeta(contiene: bogota(2027, 2, 15), diaCorte: 30)
        #expect(ciclo == DateInterval(start: bogota(2027, 1, 31), end: bogota(2027, 3, 1)))
    }

    @Test func elDiaDeCorteTodaviaPerteneceAlCicloQueCierra() {
        let ultimoInstante = bogota(2026, 12, 30, 23, 59)
        #expect(Ciclos.tarjeta(contiene: ultimoInstante, diaCorte: 30).end == bogota(2026, 12, 31))
        let primerInstanteDelSiguiente = bogota(2026, 12, 31)
        #expect(Ciclos.tarjeta(contiene: primerInstanteDelSiguiente, diaCorte: 30).start == bogota(2026, 12, 31))
    }

    @Test func elCorteDeFebreroEnAnioBisiestoEsElDia29() {
        let ciclo = Ciclos.tarjeta(contiene: bogota(2028, 2, 29, 23, 59), diaCorte: 30)
        #expect(ciclo == DateInterval(start: bogota(2028, 1, 31), end: bogota(2028, 3, 1)))
    }

    @Test func despuesDeFebreroElCicloArrancaElPrimeroDeMarzo() {
        let ciclo = Ciclos.tarjeta(contiene: bogota(2027, 3, 1), diaCorte: 30)
        #expect(ciclo == DateInterval(start: bogota(2027, 3, 1), end: bogota(2027, 3, 31)))
    }

    @Test func cicloQueCruzaDeAnio() {
        let ciclo = Ciclos.tarjeta(contiene: bogota(2027, 1, 15), diaCorte: 30)
        #expect(ciclo == DateInterval(start: bogota(2026, 12, 31), end: bogota(2027, 1, 31)))
    }

    @Test func otroDiaDeCorteArrancaElDiaSiguienteAlCorte() {
        let ciclo = Ciclos.tarjeta(contiene: bogota(2026, 12, 20), diaCorte: 15)
        #expect(ciclo == DateInterval(start: bogota(2026, 12, 16), end: bogota(2027, 1, 16)))
    }

    // MARK: mes calendario

    @Test func elMesVaDelPrimeroAlPrimeroDelSiguiente() {
        let mes = Ciclos.mes(contiene: bogota(2026, 12, 5))
        #expect(mes == DateInterval(start: bogota(2026, 12, 1), end: bogota(2027, 1, 1)))
    }

    @Test func las2330DeBogotaDel31DeDiciembreSiguenSiendoDiciembre() {
        let desdeBogota = bogota(2026, 12, 31, 23, 30)
        let desdeUTC = utc("2027-01-01T04:30:00Z")
        #expect(desdeBogota == desdeUTC)

        let esperado = DateInterval(start: bogota(2026, 12, 1), end: bogota(2027, 1, 1))
        #expect(Ciclos.mes(contiene: desdeBogota) == esperado)
        #expect(Ciclos.mes(contiene: desdeUTC) == esperado)
    }

    @Test func febreroBisiestoTiene29Dias() {
        let mes = Ciclos.mes(contiene: bogota(2028, 2, 10))
        #expect(mes == DateInterval(start: bogota(2028, 2, 1), end: bogota(2028, 3, 1)))
    }

    // MARK: calcular

    @Test func calculaElCasoDelEstadoDeCuenta() {
        let movs = [
            mov(bogota(2026, 12, 5, 14, 0), 54_300, .credito, .comida),
            mov(bogota(2026, 12, 2, 9, 0), 40_000, .debito, .transporte),
            mov(bogota(2026, 12, 3, 9, 0), 1_500_000, .credito, .servicios, .gastoFijo),
            mov(bogota(2026, 12, 4, 9, 0), 1_500_000, .transferencia, .otros, .entreCuentas),
            mov(bogota(2026, 12, 4, 10, 0), 3_379_900, .credito, .otros, .prestamo)
        ]
        let resumen = ResumenMes.calcular(movs, en: bogota(2026, 12, 6), topes: Topes())

        #expect(resumen.tarjeta == 54_300)
        #expect(resumen.debito == 40_000)
        #expect(resumen.hormiga == 40_000)
        #expect(resumen.finDeSemana == 54_300)
        #expect(resumen.porCategoria[.comida] == 54_300)
        #expect(resumen == ResumenMes(
            tarjeta: 54_300,
            debito: 40_000,
            hormiga: 40_000,
            finDeSemana: 54_300,
            porCategoria: [.comida: 54_300, .transporte: 40_000]
        ))
    }

    @Test func sinMovimientosTodoEsCero() {
        let resumen = ResumenMes.calcular([], en: bogota(2026, 12, 6), topes: Topes())
        #expect(resumen == ResumenMes(tarjeta: 0, debito: 0, hormiga: 0, finDeSemana: 0, porCategoria: [:]))
    }

    @Test func soloLaClaseGastoCuenta() {
        let noCuentan: [Clase] = [.gastoFijo, .entreCuentas, .prestamo, .noEsMio, .ingreso]
        for clase in noCuentan {
            let movs = [
                mov(bogota(2026, 12, 5), 30_000, .credito, .comida, clase),
                mov(bogota(2026, 12, 5), 30_000, .debito, .comida, clase)
            ]
            let resumen = ResumenMes.calcular(movs, en: bogota(2026, 12, 6), topes: Topes())
            #expect(resumen == ResumenMes(tarjeta: 0, debito: 0, hormiga: 0, finDeSemana: 0, porCategoria: [:]),
                    "la clase \(clase) no debe contar")
        }
    }

    @Test func todoMedioQueNoEsCreditoVaAlDebito() {
        let movs = [
            mov(bogota(2026, 12, 2), 5_000, .debito),
            mov(bogota(2026, 12, 2), 10_000, .efectivo),
            mov(bogota(2026, 12, 2), 20_000, .nequi),
            mov(bogota(2026, 12, 2), 30_000, .transferencia),
            mov(bogota(2026, 12, 2), 70_000, .credito)
        ]
        let resumen = ResumenMes.calcular(movs, en: bogota(2026, 12, 6), topes: Topes())
        #expect(resumen.debito == 65_000)
        #expect(resumen.tarjeta == 70_000)
    }

    @Test func hormigaIncluyeElUmbralExactoYCualquierMedio() {
        let movs = [
            mov(bogota(2026, 12, 2), 50_000, .credito),
            mov(bogota(2026, 12, 2), 50_001, .credito),
            mov(bogota(2026, 12, 2), 49_999, .efectivo),
            mov(bogota(2026, 12, 2), 10_000, .nequi)
        ]
        let resumen = ResumenMes.calcular(movs, en: bogota(2026, 12, 6), topes: Topes())
        #expect(resumen.hormiga == 50_000 + 49_999 + 10_000)
    }

    @Test func hormigaUsaElUmbralDeLosTopes() {
        var topes = Topes()
        topes.umbralHormiga = 20_000
        let movs = [mov(bogota(2026, 12, 2), 20_000), mov(bogota(2026, 12, 2), 20_001)]
        let resumen = ResumenMes.calcular(movs, en: bogota(2026, 12, 6), topes: topes)
        #expect(resumen.hormiga == 20_000)
    }

    @Test func unReembolsoNoCuentaComoHormigaPeroSiDescuentaDeLaTarjeta() {
        let movs = [
            mov(bogota(2026, 12, 2), 30_000, .credito),
            mov(bogota(2026, 12, 3), -20_000, .credito),   // devolución
            mov(bogota(2026, 12, 4), -5_000, .debito),
            mov(bogota(2026, 12, 5), 0, .debito)
        ]
        let resumen = ResumenMes.calcular(movs, en: bogota(2026, 12, 6), topes: Topes())
        #expect(resumen.hormiga == 30_000)
        #expect(resumen.tarjeta == 10_000)
        #expect(resumen.debito == -5_000)
    }

    @Test func finDeSemanaSoloCuentaCreditoDeSabadoYDomingo() {
        let movs = [
            mov(bogota(2026, 12, 5), 100_000, .credito),   // sábado
            mov(bogota(2026, 12, 6), 200_000, .credito),   // domingo
            mov(bogota(2026, 12, 7), 400_000, .credito),   // lunes
            mov(bogota(2026, 12, 5), 800_000, .debito)     // sábado, pero no es crédito
        ]
        let resumen = ResumenMes.calcular(movs, en: bogota(2026, 12, 6), topes: Topes())
        #expect(resumen.finDeSemana == 300_000)
    }

    @Test func elDiaDeLaSemanaSeMideEnBogotaNoEnUTC() {
        let movs = [
            // Domingo 6 dic 23:30 en Bogotá = lunes 7 dic 04:30 UTC: es fin de semana.
            mov(utc("2026-12-07T04:30:00Z"), 100_000, .credito),
            // Viernes 4 dic 23:30 en Bogotá = sábado 5 dic 04:30 UTC: NO es fin de semana.
            mov(utc("2026-12-05T04:30:00Z"), 200_000, .credito)
        ]
        let resumen = ResumenMes.calcular(movs, en: bogota(2026, 12, 8), topes: Topes())
        #expect(resumen.finDeSemana == 100_000)
    }

    @Test func movimientosDeOtroMesNoCuentan() {
        let movs = [
            mov(bogota(2026, 11, 29, 23, 59), 90_000, .debito, .comida),
            mov(bogota(2027, 1, 1, 0, 0), 90_000, .debito, .comida),
            mov(bogota(2026, 12, 15), 10_000, .debito, .comida)
        ]
        let resumen = ResumenMes.calcular(movs, en: bogota(2026, 12, 6), topes: Topes())
        #expect(resumen.debito == 10_000)
        #expect(resumen.porCategoria == [.comida: 10_000])
    }

    @Test func fueraDelCicloPeroDentroDelMesSoloCuentaParaElMes() {
        // Con corte el 30, el 31 de diciembre ya es del ciclo siguiente.
        let movs = [
            mov(bogota(2026, 12, 3), 100_000, .credito, .comida),
            mov(bogota(2026, 12, 31, 23, 30), 30_000, .credito, .comida)
        ]
        let resumen = ResumenMes.calcular(movs, en: bogota(2026, 12, 6), topes: Topes())
        #expect(resumen.tarjeta == 100_000)
        #expect(resumen.hormiga == 30_000)
        #expect(resumen.porCategoria == [.comida: 130_000])
    }

    @Test func laTarjetaSigueElCicloYElRestoElMesCalendario() {
        var topes = Topes()
        topes.diaCorteTarjeta = 15
        // Ciclo del 20 dic: [16 dic, 16 ene). Mes: [1 dic, 1 ene).
        let movs = [
            mov(bogota(2026, 12, 12), 100_000, .credito, .comida),   // sábado: en el mes, fuera del ciclo
            mov(bogota(2027, 1, 10), 200_000, .credito, .mercado)    // domingo: en el ciclo, fuera del mes
        ]
        let resumen = ResumenMes.calcular(movs, en: bogota(2026, 12, 20), topes: topes)
        #expect(resumen == ResumenMes(
            tarjeta: 200_000,
            debito: 0,
            hormiga: 0,
            finDeSemana: 100_000,
            porCategoria: [.comida: 100_000]
        ))
    }

    @Test func elPrimerInstanteDelMesSiguienteQuedaFuera() {
        let movs = [mov(bogota(2027, 1, 1, 0, 0), 10_000, .debito, .comida)]
        let resumen = ResumenMes.calcular(movs, en: bogota(2026, 12, 6), topes: Topes())
        #expect(resumen.debito == 0)
        #expect(resumen.porCategoria.isEmpty)
    }

    @Test func porCategoriaSumaTodosLosMedios() {
        let movs = [
            mov(bogota(2026, 12, 2), 60_000, .credito, .domicilios),
            mov(bogota(2026, 12, 3), 40_000, .debito, .domicilios),
            mov(bogota(2026, 12, 4), 15_000, .nequi, .comida)
        ]
        let resumen = ResumenMes.calcular(movs, en: bogota(2026, 12, 6), topes: Topes())
        #expect(resumen.porCategoria == [.domicilios: 100_000, .comida: 15_000])
    }

    // MARK: topes

    @Test func losTopesPorDefectoSonLosDelPresupuesto() {
        let topes = Topes()
        #expect(topes.tarjeta == 4_500_000)
        #expect(topes.debito == 2_500_000)
        #expect(topes.hormiga == 600_000)
        #expect(topes.finDeSemana == 2_000_000)
        #expect(topes.umbralHormiga == 50_000)
        #expect(topes.diaCorteTarjeta == 30)
        #expect(topes.porCategoria == [
            .domicilios: 150_000,
            .comida: 600_000,
            .suscripciones: 370_000,
            .online: 500_000,
            .ropa: 300_000
        ])
    }

    @Test func losTopesSePuedenGuardarYLeer() throws {
        var topes = Topes()
        topes.tarjeta = 5_000_000
        topes.porCategoria[.hogar] = 250_000
        let datos = try JSONEncoder().encode(topes)
        let leidos = try JSONDecoder().decode(Topes.self, from: datos)
        #expect(leidos == topes)
        #expect(leidos.tarjeta == 5_000_000)
        #expect(leidos.debito == 2_500_000)
    }

    @Test func topesSinCamposSeLeenConLosValoresPorDefecto() throws {
        let leidos = try JSONDecoder().decode(Topes.self, from: Data(#"{}"#.utf8))
        #expect(leidos == Topes())
    }

    @Test func topesParcialesConservanLoQueTraenYCompletanLoDemas() throws {
        let leidos = try JSONDecoder().decode(
            Topes.self, from: Data(#"{"tarjeta":5000000,"porCategoria":{"hogar":250000}}"#.utf8)
        )
        #expect(leidos.tarjeta == 5_000_000)
        #expect(leidos.porCategoria == [.hogar: 250_000])
        #expect(leidos.debito == 2_500_000)
        #expect(leidos.diaCorteTarjeta == 30)
    }

    @Test func losTopesGuardanPorCategoriaComoObjetoConLaLlaveDelCaso() throws {
        let datos = try JSONEncoder().encode(Topes())
        let json = try #require(try JSONSerialization.jsonObject(with: datos) as? [String: Any])
        let porCategoria = try #require(json["porCategoria"] as? [String: Int])
        #expect(porCategoria["comida"] == 600_000)
        #expect(porCategoria.count == 5)
        #expect(Set(porCategoria.keys) == ["domicilios", "comida", "suscripciones", "online", "ropa"])
    }

    @Test func topeTotalSumaTarjetaDebitoYFijos() {
        #expect(topeTotal(topes: Topes(), fijosDelTope: 1_930_000) == 8_930_000)
    }

    // MARK: gasto total de Inicio

    @Test func gastoTotalSumaTarjetaDebitoYFijosPagados() {
        let resumen = ResumenMes(tarjeta: 1_000_000, debito: 400_000, hormiga: 90_000, finDeSemana: 300_000, porCategoria: [.comida: 50_000])
        #expect(gastoTotal(resumen: resumen, fijosPagados: 250_000) == 1_650_000)
    }

    @Test func gastoTotalNoSumaDosVecesLaHormigaNiElFinDeSemana() {
        // Hormiga, fin de semana y categorías son cortes de la tarjeta y el débito, no gasto aparte.
        let resumen = ResumenMes(tarjeta: 100, debito: 10, hormiga: 1_000, finDeSemana: 10_000, porCategoria: [.comida: 100_000])
        #expect(gastoTotal(resumen: resumen, fijosPagados: 0) == 110)
    }

    @Test func gastoTotalSeComparaContraElTopeTotal() {
        let tope = topeTotal(topes: Topes(), fijosDelTope: 2_221_384)
        let resumen = ResumenMes(tarjeta: 4_500_000, debito: 2_500_000)
        #expect(gastoTotal(resumen: resumen, fijosPagados: 2_221_384) == tope)
        #expect(gastoTotal(resumen: ResumenMes(), fijosPagados: 0) == 0)
    }

    @Test func topeTotalSigueLosTopesConfigurados() {
        var topes = Topes()
        topes.tarjeta = 1_000_000
        topes.debito = 500_000
        #expect(topeTotal(topes: topes, fijosDelTope: 0) == 1_500_000)
    }

    // MARK: umbrales

    @Test func cruzaElCincuentaYElOchentaPorCiento() {
        #expect(Umbrales.cruzados(antes: 2_000_000, despues: 3_700_000, tope: 4_500_000) == [0.5, 0.8])
    }

    @Test func sinCruceNoHayAlertas() {
        #expect(Umbrales.cruzados(antes: 3_700_000, despues: 3_800_000, tope: 4_500_000) == [])
        #expect(Umbrales.cruzados(antes: 1_000_000, despues: 1_000_000, tope: 4_500_000) == [])
    }

    @Test func cruzaElCienPorCiento() {
        #expect(Umbrales.cruzados(antes: 4_400_000, despues: 4_600_000, tope: 4_500_000) == [1.0])
    }

    @Test func conTopeCeroNoHayAlertas() {
        #expect(Umbrales.cruzados(antes: 0, despues: 100_000, tope: 0) == [])
    }

    @Test func llegarExactoAlUmbralCuentaYNoSeRepite() {
        // 80 % de 4.500.000 es 3.600.000.
        #expect(Umbrales.cruzados(antes: 3_599_999, despues: 3_600_000, tope: 4_500_000) == [0.8])
        #expect(Umbrales.cruzados(antes: 3_600_000, despues: 3_600_001, tope: 4_500_000) == [])
    }

    @Test func puedeCruzarTodosLosNivelesDeUnSaltoEnOrden() {
        #expect(Umbrales.cruzados(antes: 0, despues: 5_000_000, tope: 4_500_000) == [0.5, 0.8, 1.0])
    }

    @Test func unNivelPersonalizadoCuentaAlLlegarExactoAlUmbral() {
        // 70 % de 1.000 es 700.
        #expect(Umbrales.cruzados(antes: 699, despues: 700, tope: 1_000, niveles: [0.7]) == [0.7])
        #expect(Umbrales.cruzados(antes: 700, despues: 701, tope: 1_000, niveles: [0.7]) == [])
    }

    @Test func elRedondeoBinarioNoPierdeElBordeDeUnNivel() {
        // 0,07 × 100 da 7,000000000000001 en Double; el umbral entero es 7.
        #expect(Umbrales.cruzados(antes: 6, despues: 7, tope: 100, niveles: [0.07]) == [0.07])
        // 0,57 × 100 da 56,99999999999999; el umbral entero es 57.
        #expect(Umbrales.cruzados(antes: 56, despues: 57, tope: 100, niveles: [0.57]) == [0.57])
        #expect(Umbrales.cruzados(antes: 57, despues: 58, tope: 100, niveles: [0.57]) == [])
    }

    @Test func conUnUmbralConDecimalesSeCruzaAlPasarAlEnteroSiguiente() {
        // 50 % de 1.001 es 500,5: se cruza con 501.
        #expect(Umbrales.cruzados(antes: 500, despues: 501, tope: 1_001, niveles: [0.5]) == [0.5])
        #expect(Umbrales.cruzados(antes: 499, despues: 500, tope: 1_001, niveles: [0.5]) == [])
    }

    @Test func aceptaOtrosNiveles() {
        #expect(Umbrales.cruzados(antes: 0, despues: 300_000, tope: 1_000_000, niveles: [0.25, 0.75]) == [0.25])
    }

    // MARK: alcanza (el mismo umbral que `cruzados`, para quien solo necesita saber si ya se llegó)

    @Test func alcanzaUnNivelDesdeElUmbralEntero() {
        // 80 % de 100 es 80: desde 80 ya se llegó.
        #expect(!Umbrales.alcanza(valor: 79, tope: 100, nivel: 0.8))
        #expect(Umbrales.alcanza(valor: 80, tope: 100, nivel: 0.8))
        #expect(Umbrales.alcanza(valor: 250, tope: 100, nivel: 0.8))
    }

    @Test func alcanzaUsaElMismoUmbralQueCruzados() {
        // 80 % de 4.933.333 es 3.946.666,4: el umbral entero es 3.946.667.
        #expect(!Umbrales.alcanza(valor: 3_946_666, tope: 4_933_333, nivel: 0.8))
        #expect(Umbrales.alcanza(valor: 3_946_667, tope: 4_933_333, nivel: 0.8))
        #expect(Umbrales.cruzados(antes: 3_946_666, despues: 3_946_667, tope: 4_933_333, niveles: [0.8]) == [0.8])
        // El redondeo binario tampoco lo mueve: 0,07 × 100 da 7,000000000000001 y el umbral es 7.
        #expect(Umbrales.alcanza(valor: 7, tope: 100, nivel: 0.07))
    }

    @Test func sinTopeNuncaSeAlcanzaNingunNivel() {
        #expect(!Umbrales.alcanza(valor: 50, tope: 0, nivel: 0.8))
        #expect(!Umbrales.alcanza(valor: 0, tope: 0, nivel: 0.8))
        #expect(!Umbrales.alcanza(valor: 50, tope: -10, nivel: 0.8))
    }
}
