import Testing
import Foundation
@testable import CuentiaCore

/// Los tipos de datos se pueden comparar y usar en conjuntos: la app los compara para saber si algo cambió.
@Suite struct ConformidadesTests {
    private let fecha = Date(timeIntervalSince1970: 1_796_502_660)

    @Test func topesIgualesSonIgualesYUnoDistintoNo() {
        var otro = Topes()
        #expect(Topes() == Topes())
        otro.porCategoria[.hogar] = 1
        #expect(Topes() != otro)
        otro = Topes()
        otro.diaCorteTarjeta = 15
        #expect(Topes() != otro)
        #expect(Set([Topes(), Topes(), otro]).count == 2)
    }

    @Test func reglasFijoSeComparanPorTodosSusCampos() {
        #expect(ReglaFijo(texto: "SERVICIOS PUBLICOS") == ReglaFijo(texto: "SERVICIOS PUBLICOS"))
        #expect(ReglaFijo(texto: "SERVICIOS PUBLICOS") != ReglaFijo(texto: "SERVICIOS PUBLICOS", monto: 1))
        #expect(ReglaFijo(texto: "SERVICIOS PUBLICOS") != ReglaFijo(texto: "SERVICIOS PUBLICOS", tolerancia: 0.2))
        #expect(Set([ReglaFijo(texto: "SERVICIOS PUBLICOS"), ReglaFijo(texto: "SERVICIOS PUBLICOS")]).count == 1)
    }

    @Test func cuentasPropiasSeComparanPorNombresYLlaves() {
        let a = CuentasPropias(nombres: ["A"], llaves: ["1", "2"])
        #expect(a == CuentasPropias(nombres: ["A"], llaves: ["2", "1"]))
        #expect(a != CuentasPropias(nombres: ["A"], llaves: ["1"]))
        #expect(a != CuentasPropias(nombres: ["B"], llaves: ["1", "2"]))
        #expect(Set([a, a]).count == 1)
    }

    @Test func costosYMetaDelCarroSeComparan() {
        #expect(CostosCarro() == CostosCarro())
        #expect(CostosCarro() != CostosCarro(kmMes: 1))
        #expect(MetaCarro(cuotaInicial: 1, usarPrimas: true) == MetaCarro(cuotaInicial: 1, usarPrimas: true))
        #expect(MetaCarro(cuotaInicial: 1, usarPrimas: true) != MetaCarro(cuotaInicial: 1, usarPrimas: true, mesActual: 6))
        #expect(MetaCarro(cuotaInicial: 1, usarPrimas: true) != MetaCarro(cuotaInicial: 1, usarPrimas: true, primaDelMesPendiente: false))
        #expect(Set([CostosCarro(), CostosCarro()]).count == 1)
    }

    @Test func movimientosBaseSeComparanPorTodosSusCampos() {
        let base = MovimientoBase(fecha: fecha, monto: 100, medio: .credito, categoria: .comida, clase: .gasto)
        #expect(base == MovimientoBase(fecha: fecha, monto: 100, medio: .credito, categoria: .comida, clase: .gasto))
        #expect(base != MovimientoBase(fecha: fecha, monto: 101, medio: .credito, categoria: .comida, clase: .gasto))
        #expect(base != MovimientoBase(fecha: fecha, monto: 100, medio: .debito, categoria: .comida, clase: .gasto))
        #expect(base != MovimientoBase(fecha: fecha, monto: 100, medio: .credito, categoria: .mercado, clase: .gasto))
        #expect(base != MovimientoBase(fecha: fecha, monto: 100, medio: .credito, categoria: .comida, clase: .ingreso))
        #expect(Set([base, base]).count == 1)
    }

    @Test func huellasCobrosYResultadosSeComparan() {
        let huella = HuellaMovimiento(cuenta: "9876", monto: 1, fecha: fecha, camposConDato: 3)
        #expect(huella == HuellaMovimiento(cuenta: "9876", monto: 1, fecha: fecha, camposConDato: 3))
        #expect(huella != HuellaMovimiento(cuenta: "1234", monto: 1, fecha: fecha, camposConDato: 3))
        #expect(huella != HuellaMovimiento(cuenta: "9876", monto: 1, fecha: fecha, camposConDato: 4))
        #expect(huella != HuellaMovimiento(cuenta: "9876", monto: 1, fecha: fecha, camposConDato: 3, horaExacta: false))

        let cobro = Cobro(comercio: "A", monto: 1, fecha: fecha)
        #expect(cobro == Cobro(comercio: "A", monto: 1, fecha: fecha))
        #expect(cobro != Cobro(comercio: "a", monto: 1, fecha: fecha))
        #expect(Set([cobro, cobro]).count == 1)

        let resultado = ResultadoAbonos(cuotaPorAno: [1, 2], interesesAhorrados: 3, terminaAntes: true)
        #expect(resultado == ResultadoAbonos(cuotaPorAno: [1, 2], interesesAhorrados: 3, terminaAntes: true))
        #expect(resultado != ResultadoAbonos(cuotaPorAno: [1, 2], interesesAhorrados: 3, terminaAntes: false))
    }
}
