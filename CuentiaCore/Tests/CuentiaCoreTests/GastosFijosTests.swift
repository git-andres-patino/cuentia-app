import Testing
import Foundation
@testable import CuentiaCore

@Suite struct GastosFijosTests {
    let arriendo = ReglaFijo(texto: "ARRENDAMIENTOS", monto: 1_500_000)
    let servicios = ReglaFijo(texto: "SERVICIOS PUBLICOS", monto: 289_000)

    // MARK: texto y monto juntos

    @Test func arriendoCoincideConTextoYMontoExacto() {
        #expect(arriendo.coincide(comercio: "PAGO ARRENDAMIENTOS", monto: 1_500_000))
    }

    @Test func arriendoNoCoincideSiElMontoDifiere() {
        #expect(!arriendo.coincide(comercio: "PAGO ARRENDAMIENTOS", monto: 900_000))
    }

    @Test func arriendoNoCoincideSiElTextoDifiere() {
        #expect(!arriendo.coincide(comercio: "EXITO", monto: 1_500_000))
    }

    // MARK: tolerancia

    @Test func serviciosAceptaUnaVariacionDentroDeLaTolerancia() {
        #expect(servicios.coincide(comercio: "SERVICIOS PUBLICOS", monto: 310_000))   // +7,3 %
        #expect(servicios.coincide(comercio: "SERVICIOS PUBLICOS", monto: 270_000))   // −6,6 %
    }

    @Test func serviciosRechazaUnaVariacionFueraDeLaTolerancia() {
        #expect(!servicios.coincide(comercio: "SERVICIOS PUBLICOS", monto: 330_000))  // +14,2 %
        #expect(!servicios.coincide(comercio: "SERVICIOS PUBLICOS", monto: 250_000))  // −13,5 %
    }

    @Test func toleranciaExactaEnElBordeCuentaComoCoincidencia() {
        let regla = ReglaFijo(texto: "SERVICIOS PUBLICOS", monto: 100_000, tolerancia: 0.10)
        #expect(regla.coincide(comercio: "SERVICIOS PUBLICOS", monto: 110_000))
        #expect(regla.coincide(comercio: "SERVICIOS PUBLICOS", monto: 90_000))
        #expect(!regla.coincide(comercio: "SERVICIOS PUBLICOS", monto: 110_001))
        #expect(!regla.coincide(comercio: "SERVICIOS PUBLICOS", monto: 89_999))
    }

    @Test func toleranciaPersonalizada() {
        let regla = ReglaFijo(monto: 200_000, tolerancia: 0.05)
        #expect(regla.coincide(comercio: nil, monto: 210_000))
        #expect(!regla.coincide(comercio: nil, monto: 210_001))
    }

    @Test func toleranciaCeroExigeMontoExacto() {
        let regla = ReglaFijo(monto: 50_000, tolerancia: 0)
        #expect(regla.coincide(comercio: nil, monto: 50_000))
        #expect(!regla.coincide(comercio: nil, monto: 50_001))
    }

    @Test func toleranciaPorDefectoEsDiezPorCiento() {
        #expect(ReglaFijo(texto: "SERVICIOS PUBLICOS").tolerancia == 0.10)
    }

    // MARK: solo texto o solo monto

    @Test func soloTextoDecidePorElTexto() {
        let regla = ReglaFijo(texto: "NETFLIX")
        #expect(regla.coincide(comercio: "NETFLIX.COM", monto: 1))
        #expect(regla.coincide(comercio: "NETFLIX.COM", monto: 99_999_999))
        #expect(!regla.coincide(comercio: "SPOTIFY", monto: 1))
    }

    @Test func soloMontoDecidePorElMontoSinImportarElComercio() {
        let regla = ReglaFijo(monto: 120_000)
        #expect(regla.coincide(comercio: "CUALQUIER COSA", monto: 120_000))
        #expect(regla.coincide(comercio: nil, monto: 125_000))
        #expect(!regla.coincide(comercio: "CUALQUIER COSA", monto: 200_000))
    }

    @Test func sinTextoNiMontoNuncaCoincide() {
        let regla = ReglaFijo()
        #expect(!regla.coincide(comercio: "SERVICIOS PUBLICOS", monto: 289_000))
        #expect(!regla.coincide(comercio: nil, monto: 289_000))
    }

    // MARK: normalización y comercio nulo

    @Test func comparaTextoSinTildesMayusculasNiEspaciosSobrantes() {
        let regla = ReglaFijo(texto: "  Administración   Edificio ")
        #expect(regla.coincide(comercio: "pago ADMINISTRACION  edificio MAYO", monto: 1))
    }

    @Test func comercioNuloNuncaCoincideConUnaReglaConTexto() {
        #expect(!servicios.coincide(comercio: nil, monto: 289_000))
        #expect(!ReglaFijo(texto: "SERVICIOS PUBLICOS").coincide(comercio: nil, monto: 289_000))
    }

    @Test func textoEnBlancoNoCoincideConTodo() {
        #expect(!ReglaFijo(texto: "").coincide(comercio: "SERVICIOS PUBLICOS", monto: 1))
        #expect(!ReglaFijo(texto: "   ").coincide(comercio: "SERVICIOS PUBLICOS", monto: 1))
        // En blanco cuenta como "sin texto": el monto decide.
        let soloMonto = ReglaFijo(texto: " ", monto: 289_000)
        #expect(soloMonto.coincide(comercio: nil, monto: 289_000))
        #expect(!soloMonto.coincide(comercio: nil, monto: 500_000))
    }

    @Test func elBordeExactoDeUnaToleranciaConDecimalesCuentaComoDentro() {
        // 180 × 0,35 da 62,99999999999999 en Double: sin la holgura de 1e-9, 243 (el borde exacto) quedaría fuera.
        let regla = ReglaFijo(monto: 180, tolerancia: 0.35)
        #expect(regla.coincide(comercio: nil, monto: 243))
        #expect(!regla.coincide(comercio: nil, monto: 244))
        #expect(regla.coincide(comercio: nil, monto: 117))    // 180 − 63
        #expect(!regla.coincide(comercio: nil, monto: 116))
    }

    // MARK: Codable

    @Test func reglaSobreviveAlCodable() throws {
        let original = ReglaFijo(texto: "SERVICIOS PUBLICOS", monto: 289_000, tolerancia: 0.05)
        let datos = try JSONEncoder().encode(original)
        let copia = try JSONDecoder().decode(ReglaFijo.self, from: datos)
        #expect(copia == original)
    }

    @Test func reglaSinCamposSeLeeConSusValoresPorDefecto() throws {
        let regla = try JSONDecoder().decode(ReglaFijo.self, from: Data(#"{}"#.utf8))
        #expect(regla == ReglaFijo())
        #expect(regla.tolerancia == 0.10)
    }

    @Test func reglaParcialConservaLoQueTraeYCompletaLoDemas() throws {
        let regla = try JSONDecoder().decode(ReglaFijo.self, from: Data(#"{"texto":"SERVICIOS PUBLICOS"}"#.utf8))
        #expect(regla.texto == "SERVICIOS PUBLICOS")
        #expect(regla.monto == nil)
        #expect(regla.tolerancia == 0.10)

        let conMonto = try JSONDecoder().decode(ReglaFijo.self, from: Data(#"{"monto":289000,"tolerancia":0.15}"#.utf8))
        #expect(conMonto.texto == nil)
        #expect(conMonto.monto == 289_000)
        #expect(conMonto.tolerancia == 0.15)
    }

    // MARK: DetectorFijos

    let reglas: [(id: String, regla: ReglaFijo)] = [
        (id: "arriendo", regla: ReglaFijo(texto: "ARRENDAMIENTOS", monto: 1_500_000)),
        (id: "servicios", regla: ReglaFijo(texto: "SERVICIOS PUBLICOS", monto: 289_000))
    ]

    @Test func fijoPagadoDevuelveElIdDelGastoQueCoincide() {
        #expect(DetectorFijos.fijoPagado(por: "PAGO ARRENDAMIENTOS", monto: 1_500_000, reglas: reglas, yaPagados: []) == "arriendo")
        #expect(DetectorFijos.fijoPagado(por: "SERVICIOS PUBLICOS", monto: 310_000, reglas: reglas, yaPagados: []) == "servicios")
    }

    @Test func fijoPagadoDevuelveNilSiNingunoCoincide() {
        #expect(DetectorFijos.fijoPagado(por: "EXITO", monto: 80_000, reglas: reglas, yaPagados: []) == nil)
        #expect(DetectorFijos.fijoPagado(por: nil, monto: 289_000, reglas: reglas, yaPagados: []) == nil)
    }

    @Test func segundoCobroDeServiciosConServiciosPagadosDevuelveNil() {
        let id = DetectorFijos.fijoPagado(por: "SERVICIOS PUBLICOS", monto: 289_000, reglas: reglas, yaPagados: ["servicios"])
        #expect(id == nil)
    }

    @Test func fijoPagadoSaltaLosYaPagadosYTomaElSiguienteQueCoincide() {
        let dosLuz: [(id: String, regla: ReglaFijo)] = [
            (id: "luz-1", regla: ReglaFijo(texto: "SERVICIOS PUBLICOS", monto: 289_000)),
            (id: "luz-2", regla: ReglaFijo(texto: "SERVICIOS PUBLICOS", monto: 289_000))
        ]
        #expect(DetectorFijos.fijoPagado(por: "SERVICIOS PUBLICOS", monto: 289_000, reglas: dosLuz, yaPagados: []) == "luz-1")
        #expect(DetectorFijos.fijoPagado(por: "SERVICIOS PUBLICOS", monto: 289_000, reglas: dosLuz, yaPagados: ["luz-1"]) == "luz-2")
        #expect(DetectorFijos.fijoPagado(por: "SERVICIOS PUBLICOS", monto: 289_000, reglas: dosLuz, yaPagados: ["luz-1", "luz-2"]) == nil)
    }

    @Test func fijoPagadoSinReglasDevuelveNil() {
        #expect(DetectorFijos.fijoPagado(por: "SERVICIOS PUBLICOS", monto: 289_000, reglas: [], yaPagados: []) == nil)
    }
}
