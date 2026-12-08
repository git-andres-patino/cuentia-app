import CuentiaCore
import Foundation
import SwiftData
import Testing
@testable import Cuentia

@Suite @MainActor struct MapeoTests {
    /// Cada prueba crea su propio contenedor en memoria: nada se comparte entre pruebas.
    private func contenedor() throws -> ModelContainer {
        try ModelContainer(
            for: Schema(Esquema.modelos),
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
    }

    private func instante(_ iso8601: String) -> Date {
        ISO8601DateFormatter().date(from: iso8601)!
    }

    // MARK: Movimiento

    @Test func movimientoSeMapeaAlNucleo() {
        let m = Movimiento()
        m.fecha = instante("2026-12-06T15:00:00Z")
        m.monto = 85_000
        m.categoriaID = "comida"
        m.medioRaw = "credito"
        m.claseRaw = "gasto"

        let base = m.base(categorias: [Categoria.comida.id: .comida])

        #expect(base.categoria == .comida)
        #expect(base.categoria.nombre == "Comida y restaurantes")
        #expect(base.medio == .credito)
        #expect(base.clase == .gasto)
        #expect(base.monto == 85_000)
        #expect(base.fecha == m.fecha)
    }

    @Test func categoriaDesconocidaUsaElIdComoNombre() {
        let m = Movimiento()
        m.categoriaID = "mascotas"

        let base = m.base(categorias: [Categoria.comida.id: .comida])

        #expect(base.categoria.id == "mascotas")
        #expect(base.categoria.nombre == "mascotas")
    }

    @Test func categoriaPropiaTomaElNombreGuardado() {
        let guardada = CategoriaGuardada()
        guardada.id = "mascotas"
        guardada.nombre = "Mascotas"
        let m = Movimiento()
        m.categoriaID = "mascotas"

        let base = m.base(categorias: [guardada.id: guardada.categoria])

        #expect(guardada.categoria == Categoria(id: "mascotas", nombre: "Mascotas"))
        #expect(base.categoria.nombre == "Mascotas")
    }

    @Test func movimientoNuevoTieneLosValoresPorDefecto() {
        let m = Movimiento()

        #expect(m.categoriaID == "otros")
        #expect(m.medio == .debito)
        #expect(m.clase == .gasto)
        #expect(m.fuenteRaw == "manual")
        #expect(m.porRevisar == false)
        #expect(m.montoUSDCentavos == nil)
    }

    @Test func medioYClaseDesconocidosCaenEnDebitoYGasto() {
        let m = Movimiento()
        m.medioRaw = "cripto"
        m.claseRaw = "regalo"

        #expect(m.medio == .debito)
        #expect(m.clase == .gasto)

        m.medio = .nequi
        m.clase = .gastoFijo
        #expect(m.medioRaw == "nequi")
        #expect(m.claseRaw == "gastoFijo")
    }

    // MARK: mesClave

    @Test func mesClaveUsaElMesDeBogota() {
        // 2026-12-31 23:30 en Bogotá (-05:00) es 2027-01-01 04:30 UTC.
        #expect(mesClave(instante("2027-01-01T04:30:00Z")) == "2026-12")
        #expect(mesClave(instante("2027-01-01T05:00:00Z")) == "2027-01")
    }

    @Test func mesClaveRellenaElMesConCero() {
        #expect(mesClave(instante("2026-01-15T17:00:00Z")) == "2026-01")
    }

    // MARK: Preferencias

    @Test func preferenciasNuevasTienenLosTopesPorDefecto() {
        #expect(Preferencias().topes == Topes())
    }

    @Test func topesSobreviveAGuardarYLeer() throws {
        let contenedor = try contenedor()
        let p = Preferencias()
        p.salario = 6_500_000
        p.topes.tarjeta = 4_000_000
        p.topes.porCategoria[Categoria(id: "mascotas", nombre: "Mascotas")] = 90_000
        contenedor.mainContext.insert(p)
        try contenedor.mainContext.save()

        // Un contexto nuevo lee de la base, no del objeto que ya tiene en memoria.
        let leidas = try ModelContext(contenedor).fetch(FetchDescriptor<Preferencias>())

        #expect(leidas.count == 1)
        #expect(leidas.first?.salario == 6_500_000)
        #expect(leidas.first?.topes.tarjeta == 4_000_000)
        #expect(leidas.first?.topes.debito == Topes().debito)
        #expect(leidas.first?.topes.porCategoria[Categoria(id: "mascotas", nombre: "")] == 90_000)
    }

    @Test func topesIlegiblesVuelvenALosPorDefecto() {
        let p = Preferencias()
        p.topesJSON = Data("no es json".utf8)

        #expect(p.topes == Topes())
    }

    // MARK: Préstamos

    @Test func saldoDelPrestamoDescuentaLosAbonos() throws {
        let contenedor = try contenedor()
        let contexto = contenedor.mainContext
        let prestamo = PrestamoHecho()
        prestamo.aQuien = "Papá"
        prestamo.prestado = 4_000_000
        contexto.insert(prestamo)
        for valor in [1_000_000, 500_000] {
            let abono = Abono()
            abono.valor = valor
            abono.prestamo = prestamo
            contexto.insert(abono)
        }
        try contexto.save()

        #expect(prestamo.saldo == 2_500_000)
        #expect(prestamo.inicial.saldo == 2_500_000)
        #expect(prestamo.inicial.abonos.count == 2)
    }

    @Test func saldoDelPrestamoNuncaBajaDeCero() {
        let prestamo = PrestamoHecho()
        prestamo.prestado = 100_000
        let abono = Abono()
        abono.valor = 150_000
        prestamo.abonos = [abono]

        #expect(prestamo.saldo == 0)
        #expect(PrestamoHecho().saldo == 0)
    }

    @Test func prestamoSeMapeaConLosAbonosEnOrdenDeFecha() {
        let prestamo = PrestamoHecho()
        prestamo.aQuien = "Papá"
        prestamo.concepto = "Vitrina"
        prestamo.prestado = 4_000_000
        let tarde = Abono()
        tarde.fecha = instante("2026-11-25T17:00:00Z")
        tarde.valor = 500_000
        tarde.como = "consignación"
        let temprano = Abono()
        temprano.fecha = instante("2026-11-04T17:00:00Z")
        temprano.valor = 1_000_000
        prestamo.abonos = [tarde, temprano]

        let inicial = prestamo.inicial

        #expect(inicial.aQuien == "Papá")
        #expect(inicial.concepto == "Vitrina")
        #expect(inicial.prestado == 4_000_000)
        #expect(inicial.abonos.map(\.valor) == [1_000_000, 500_000])
        #expect(inicial.abonos.map(\.como) == ["a mano", "consignación"])
    }

    // MARK: Gastos fijos

    @Test func borrarUnGastoFijoBorraSusPagos() throws {
        let contenedor = try contenedor()
        let contexto = contenedor.mainContext
        let fijo = GastoFijo()
        fijo.id = "arriendo"
        contexto.insert(fijo)
        for mes in ["2026-11", "2026-12"] {
            let pago = PagoFijo()
            pago.mes = mes
            pago.fijo = fijo
            contexto.insert(pago)
        }
        try contexto.save()
        #expect(try contexto.fetchCount(FetchDescriptor<PagoFijo>()) == 2)

        contexto.delete(fijo)
        try contexto.save()

        #expect(try contexto.fetchCount(FetchDescriptor<GastoFijo>()) == 0)
        #expect(try contexto.fetchCount(FetchDescriptor<PagoFijo>()) == 0)
    }

    @Test func reglaDelGastoFijoSaleDeSusCampos() {
        let fijo = GastoFijo()
        fijo.reglaTexto = "SEGUROS EJEMPLO"
        fijo.reglaMonto = 250_000
        fijo.tolerancia = 0.01

        #expect(fijo.regla == ReglaFijo(texto: "SEGUROS EJEMPLO", monto: 250_000, tolerancia: 0.01))
        #expect(GastoFijo().regla == ReglaFijo())
    }

    // MARK: Créditos, ahorros y bienes

    @Test func creditoSeMapeaAlNucleo() {
        let c = Credito()
        c.nombre = "Billetera Digital celular"
        c.entidad = "Billetera Digital"
        c.tipoRaw = "compraACuotas"
        c.saldo = 2_800_000
        c.saldoUSDCentavos = 0
        c.cuota = 120_000
        c.tasaEA = 0.24
        c.cuotasTotales = 36
        c.cuotasPagadas = 5
        c.diaPago = 3
        c.cupo = nil

        let inicial = c.inicial

        #expect(inicial.nombre == "Billetera Digital celular")
        #expect(inicial.entidad == "Billetera Digital")
        #expect(inicial.tipo == .compraACuotas)
        #expect(inicial.saldo == 2_800_000)
        #expect(inicial.saldoUSDCentavos == 0)
        #expect(inicial.cuota == 120_000)
        #expect(inicial.tasaEA == 0.24)
        #expect(inicial.cuotasTotales == 36)
        #expect(inicial.cuotasPagadas == 5)
        #expect(inicial.diaPago == 3)
        #expect(inicial.cupo == nil)
    }

    @Test func tipoDesconocidoDeCreditoYBienTieneRespaldo() {
        let c = Credito()
        c.tipoRaw = "hipoteca"
        let b = Bien()
        b.tipoRaw = "yate"

        #expect(c.tipo == .prestamo)
        #expect(c.inicial.tipo == .prestamo)
        #expect(b.tipo == .otro)
        #expect(b.inicial.tipo == .otro)
    }

    @Test func cuentaDeAhorroSeMapeaAlNucleo() {
        let a = CuentaAhorro()
        a.nombre = "USDs"
        a.moneda = "USD"
        a.saldo = 80_050
        a.manual = true

        let inicial = a.inicial

        #expect(inicial.nombre == "USDs")
        #expect(inicial.moneda == "USD")
        #expect(inicial.saldo == 80_050)
        #expect(inicial.manual == true)
        #expect(CuentaAhorro().moneda == "COP")
    }

    @Test func bienSeMapeaAlNucleo() {
        let b = Bien()
        b.nombre = "Moto"
        b.tipoRaw = "vehiculo"
        b.valor = 9_000_000

        #expect(b.inicial == BienInicial(nombre: "Moto", tipo: .vehiculo, valor: 9_000_000))
    }

    // MARK: Esquema

    @Test func elEsquemaListaTodosLosModelos() {
        let nombres = Set(Esquema.modelos.map { String(describing: $0) })

        #expect(nombres == [
            "Movimiento", "CategoriaGuardada", "AliasComercio", "GastoFijo", "PagoFijo", "Credito",
            "CuentaAhorro", "Bien", "PrestamoHecho", "Abono", "PasoPlan", "Preferencias"
        ])
    }
}
