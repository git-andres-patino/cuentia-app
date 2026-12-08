import CuentiaCore
import Foundation
import SwiftData
import Testing
@testable import Cuentia

@Suite @MainActor struct TableroTests {
    /// Cada prueba crea su propio contenedor en memoria y lo mantiene en una constante local hasta el final
    /// de la prueba: nada se comparte entre pruebas.
    private func contenedor() throws -> ModelContainer {
        try ModelContainer(
            for: Schema(Esquema.modelos),
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
    }

    /// Un contenedor ya con los datos iniciales: 6 fijos (4 en el tope), 13 categorías y los topes del núcleo.
    private func conSemilla() throws -> ModelContainer {
        let contenedor = try contenedor()
        try Semilla.cargarSiHaceFalta(contenedor.mainContext)
        return contenedor
    }

    /// Una fecha a partir de sus componentes en Bogotá.
    private func fecha(_ año: Int, _ mes: Int, _ dia: Int, hora: Int = 12) -> Date {
        let componentes = DateComponents(year: año, month: mes, day: dia, hour: hora)
        return Bogota.calendario.date(from: componentes)!
    }

    private func gasto(
        _ monto: Int, _ medio: Medio, el dia: Date, categoria: String = "comida", clase: String = "gasto"
    ) -> Movimiento {
        let m = Movimiento()
        m.fecha = dia
        m.monto = monto
        m.categoriaID = categoria
        m.medio = medio
        m.claseRaw = clase
        return m
    }

    private func fijo(_ id: String, en contexto: ModelContext) throws -> GastoFijo {
        try #require(try contexto.fetch(FetchDescriptor<GastoFijo>()).first { $0.id == id })
    }

    private func pagar(_ fijo: GastoFijo, mes: String, en contexto: ModelContext) {
        let pago = PagoFijo()
        pago.mes = mes
        pago.monto = fijo.valor
        pago.fijo = fijo
        contexto.insert(pago)
    }

    private func calcular(_ contexto: ModelContext, _ movimientos: [Movimiento], hoy: Date) throws -> ResumenInicio {
        for m in movimientos { contexto.insert(m) }
        try contexto.save()
        let preferencias = try #require(try contexto.fetch(FetchDescriptor<Preferencias>()).first)
        return Tablero.resumen(
            movimientos: try contexto.fetch(FetchDescriptor<Movimiento>()),
            fijos: try contexto.fetch(FetchDescriptor<GastoFijo>()),
            categorias: try contexto.fetch(FetchDescriptor<CategoriaGuardada>()),
            topes: preferencias.topes,
            hoy: hoy
        )
    }

    // MARK: Sin movimientos

    @Test func sinMovimientosElTableroEstaEnCero() throws {
        let contenedor = try conSemilla()
        let hoy = fecha(2026, 12, 6)

        let r = try calcular(contenedor.mainContext, [], hoy: hoy)

        #expect(r.gastado == 0)
        #expect(r.topeTotal == 4_930_000)
        #expect(r.tarjeta == 0)
        #expect(r.topeTarjeta == 2_000_000)
        #expect(r.debito == 0)
        #expect(r.topeDebito == 1_000_000)
        #expect(r.fijosPagados == 0)
        #expect(r.fijosTotal == 6)
        #expect(r.diasRestantes == 26)
    }

    // MARK: Tarjeta y débito

    @Test func laTarjetaYElDebitoSumanAlGastado() throws {
        let contenedor = try conSemilla()
        let movimientos = [
            gasto(54_300, .credito, el: fecha(2026, 12, 5)),
            gasto(40_000, .debito, el: fecha(2026, 12, 2))
        ]

        let r = try calcular(contenedor.mainContext, movimientos, hoy: fecha(2026, 12, 6))

        #expect(r.tarjeta == 54_300)
        #expect(r.debito == 40_000)
        #expect(r.gastado == 94_300)
        #expect(r.topeTotal == 4_930_000)
    }

    @Test func elEfectivoCuentaConElDebito() throws {
        let contenedor = try conSemilla()

        let r = try calcular(
            contenedor.mainContext, [gasto(25_000, .efectivo, el: fecha(2026, 12, 3))], hoy: fecha(2026, 12, 6)
        )

        #expect(r.debito == 25_000)
        #expect(r.tarjeta == 0)
        #expect(r.gastado == 25_000)
    }

    @Test func unaCategoriaQueNoEstaGuardadaIgualCuenta() throws {
        let contenedor = try conSemilla()

        let r = try calcular(
            contenedor.mainContext,
            [gasto(30_000, .debito, el: fecha(2026, 12, 3), categoria: "categoria-borrada")],
            hoy: fecha(2026, 12, 6)
        )

        #expect(r.debito == 30_000)
        #expect(r.gastado == 30_000)
    }

    // MARK: Gastos fijos

    @Test func unFijoPagadoEnElMesSumaAlGastadoYSeCuenta() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        pagar(try fijo("arriendo", en: contexto), mes: "2026-12", en: contexto)
        let movimientos = [
            gasto(54_300, .credito, el: fecha(2026, 12, 5)),
            gasto(40_000, .debito, el: fecha(2026, 12, 2))
        ]

        let r = try calcular(contexto, movimientos, hoy: fecha(2026, 12, 6))

        #expect(r.fijosPagados == 1)
        #expect(r.fijosTotal == 6)
        #expect(r.gastado == 94_300 + 1_500_000)
        // Los fijos no cambian lo de la tarjeta ni lo del débito.
        #expect(r.tarjeta == 54_300)
        #expect(r.debito == 40_000)
    }

    @Test func unFijoPagadoSeCuentaPorLoQueSeCobroNoPorSuValor() throws {
        // Servicios públicos vale 180.000 en la lista, pero la factura de este mes fue de 192.500: Inicio suma lo que de verdad se pagó,
        // igual que la pantalla Fijos.
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let servicios = try fijo("servicios", en: contexto)
        let pago = PagoFijo()
        pago.mes = "2026-12"
        pago.fecha = fecha(2026, 12, 4)
        pago.monto = 192_500
        pago.manual = false
        pago.fijo = servicios
        contexto.insert(pago)

        let r = try calcular(contexto, [], hoy: fecha(2026, 12, 6))

        #expect(r.gastado == 192_500)
        #expect(r.fijosPagados == 1)
        // El tope sí sale del valor de la lista: no cambia con lo que se cobró.
        #expect(r.topeTotal == 4_930_000)
    }

    @Test func unFijoPagadoPorMenosDeSuValorTambienCuentaLoCobrado() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let arriendo = try fijo("arriendo", en: contexto)
        let pago = PagoFijo()
        pago.mes = "2026-12"
        pago.monto = 1_000_000
        pago.fijo = arriendo
        contexto.insert(pago)

        let r = try calcular(contexto, [], hoy: fecha(2026, 12, 6))

        #expect(r.gastado == 1_000_000)
    }

    @Test func unFijoFueraDelTopeSeCuentaPeroNoSumaAlGastado() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        pagar(try fijo("cuota-prestamo", en: contexto), mes: "2026-12", en: contexto)

        let r = try calcular(contexto, [], hoy: fecha(2026, 12, 6))

        #expect(r.fijosPagados == 1)
        #expect(r.gastado == 0)
    }

    @Test func variosFijosPagadosSeCuentanUnoPorUno() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        pagar(try fijo("arriendo", en: contexto), mes: "2026-12", en: contexto)
        pagar(try fijo("servicios", en: contexto), mes: "2026-12", en: contexto)
        pagar(try fijo("cuota-prestamo", en: contexto), mes: "2026-12", en: contexto)

        let r = try calcular(contexto, [], hoy: fecha(2026, 12, 6))

        #expect(r.fijosPagados == 3)
        #expect(r.gastado == 1_500_000 + 180_000)
    }

    @Test func dosPagosDelMismoFijoEnElMesSeContanUnaVez() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let arriendo = try fijo("arriendo", en: contexto)
        pagar(arriendo, mes: "2026-12", en: contexto)
        pagar(arriendo, mes: "2026-12", en: contexto)

        let r = try calcular(contexto, [], hoy: fecha(2026, 12, 6))

        #expect(r.fijosPagados == 1)
        #expect(r.gastado == 1_500_000)
    }

    // MARK: estaPagado

    @Test func estaPagadoMiraSoloElMesDeHoy() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let arriendo = try fijo("arriendo", en: contexto)
        let servicios = try fijo("servicios", en: contexto)
        pagar(arriendo, mes: "2026-12", en: contexto)
        pagar(servicios, mes: "2026-11", en: contexto)
        try contexto.save()

        #expect(Tablero.estaPagado(arriendo, en: fecha(2026, 12, 6)))
        #expect(!Tablero.estaPagado(servicios, en: fecha(2026, 12, 6)))
        // El mismo pago de diciembre no cuenta para noviembre, y el de noviembre sí cuenta en noviembre.
        #expect(!Tablero.estaPagado(arriendo, en: fecha(2026, 11, 30)))
        #expect(Tablero.estaPagado(servicios, en: fecha(2026, 11, 30)))
    }

    @Test func unFijoSinPagosNoEstaPagado() throws {
        let contenedor = try conSemilla()
        let internet = try fijo("internet", en: contenedor.mainContext)

        #expect(!Tablero.estaPagado(internet, en: fecha(2026, 12, 6)))
    }

    @Test func elMesDelPagoSeLeeEnBogotaNoEnUTC() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        pagar(try fijo("arriendo", en: contexto), mes: "2026-12", en: contexto)
        try contexto.save()
        let arriendo = try fijo("arriendo", en: contexto)

        // 2026-12-31 22:00 en Bogotá ya es 2027-01-01 03:00 UTC: en Bogotá sigue siendo diciembre.
        #expect(Tablero.estaPagado(arriendo, en: fecha(2026, 12, 31, hora: 22)))
        #expect(!Tablero.estaPagado(arriendo, en: fecha(2027, 1, 1, hora: 0)))
    }

    // MARK: Cambio de mes (Review Focus 3)

    @Test func elPagoDeNoviembreNoCuentaEnDiciembre() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        pagar(try fijo("arriendo", en: contexto), mes: "2026-11", en: contexto)

        let r = try calcular(contexto, [], hoy: fecha(2026, 12, 6))

        #expect(r.fijosPagados == 0)
        #expect(r.gastado == 0)
    }

    @Test func laTarjetaDel30DeNoviembreCuentaEseDiaYNoElSeisDeDiciembre() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let compra = gasto(50_000, .credito, el: fecha(2026, 11, 30, hora: 10))

        let el30 = try calcular(contexto, [compra], hoy: fecha(2026, 11, 30))
        let el6 = try calcular(contexto, [], hoy: fecha(2026, 12, 6))

        #expect(el30.tarjeta == 50_000)
        #expect(el30.gastado == 50_000)
        // El corte es el 30: lo del 30 de noviembre ya cerró con el ciclo anterior.
        #expect(el6.tarjeta == 0)
        #expect(el6.gastado == 0)
    }

    @Test func elDebitoDeNoviembreNoCuentaEnDiciembre() throws {
        let contenedor = try conSemilla()

        let r = try calcular(
            contenedor.mainContext, [gasto(80_000, .debito, el: fecha(2026, 11, 30))], hoy: fecha(2026, 12, 6)
        )

        #expect(r.debito == 0)
        #expect(r.gastado == 0)
    }

    // MARK: Lo que no cuenta

    @Test func unMovimientoEntreCuentasNoSumaNada() throws {
        let contenedor = try conSemilla()

        let r = try calcular(
            contenedor.mainContext,
            [
                gasto(1_500_000, .debito, el: fecha(2026, 12, 4), clase: "entreCuentas"),
                gasto(1_500_000, .credito, el: fecha(2026, 12, 4), clase: "entreCuentas")
            ],
            hoy: fecha(2026, 12, 6)
        )

        #expect(r.tarjeta == 0)
        #expect(r.debito == 0)
        #expect(r.gastado == 0)
    }

    @Test func losOtrosTiposQueNoSonGastoTampocoSuman() throws {
        let contenedor = try conSemilla()

        let r = try calcular(
            contenedor.mainContext,
            [
                gasto(900_000, .debito, el: fecha(2026, 12, 4), clase: "ingreso"),
                gasto(200_000, .debito, el: fecha(2026, 12, 4), clase: "prestamo"),
                gasto(120_000, .debito, el: fecha(2026, 12, 4), clase: "noEsMio"),
                gasto(110_000, .debito, el: fecha(2026, 12, 4), clase: "gastoFijo")
            ],
            hoy: fecha(2026, 12, 6)
        )

        #expect(r.debito == 0)
        #expect(r.gastado == 0)
    }

    // MARK: Topes

    @Test func losTopesSalenDeLasPreferencias() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let preferencias = try #require(try contexto.fetch(FetchDescriptor<Preferencias>()).first)
        var topes = preferencias.topes
        topes.tarjeta = 3_000_000
        topes.debito = 1_000_000
        preferencias.topes = topes

        let r = try calcular(contexto, [], hoy: fecha(2026, 12, 6))

        #expect(r.topeTarjeta == 3_000_000)
        #expect(r.topeDebito == 1_000_000)
        #expect(r.topeTotal == 3_000_000 + 1_000_000 + 1_930_000)
    }

    @Test func elDiaDeCorteDeLasPreferenciasMuevelaTarjeta() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let preferencias = try #require(try contexto.fetch(FetchDescriptor<Preferencias>()).first)
        var topes = preferencias.topes
        topes.diaCorteTarjeta = 5
        preferencias.topes = topes
        // Con corte el 5, el ciclo de hoy (6 de diciembre) arranca el 6: la compra del 5 ya es del ciclo anterior.
        let movimientos = [
            gasto(54_300, .credito, el: fecha(2026, 12, 5)),
            gasto(20_000, .credito, el: fecha(2026, 12, 6, hora: 8))
        ]

        let r = try calcular(contexto, movimientos, hoy: fecha(2026, 12, 6))

        #expect(r.tarjeta == 20_000)
    }

    // MARK: Días restantes

    @Test func losDiasRestantesIncluyenHoyYElUltimoDiaDelMes() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext

        #expect(try calcular(contexto, [], hoy: fecha(2026, 12, 6)).diasRestantes == 26)
        #expect(try calcular(contexto, [], hoy: fecha(2026, 12, 1, hora: 0)).diasRestantes == 31)
        #expect(try calcular(contexto, [], hoy: fecha(2026, 12, 31, hora: 23)).diasRestantes == 1)
        #expect(try calcular(contexto, [], hoy: fecha(2026, 11, 30)).diasRestantes == 1)
    }

    @Test func losDiasRestantesDeFebreroDependenDelAnoBisiesto() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext

        #expect(try calcular(contexto, [], hoy: fecha(2027, 2, 10)).diasRestantes == 19)
        #expect(try calcular(contexto, [], hoy: fecha(2028, 2, 10)).diasRestantes == 20)
    }

    @Test func losDiasRestantesSeCuentanEnBogotaNoEnUTC() throws {
        let contenedor = try conSemilla()

        // 2026-12-31 22:00 en Bogotá es 2027-01-01 03:00 UTC, pero en Bogotá es el último día de diciembre.
        let r = try calcular(contenedor.mainContext, [], hoy: fecha(2026, 12, 31, hora: 22))

        #expect(r.diasRestantes == 1)
    }
}
