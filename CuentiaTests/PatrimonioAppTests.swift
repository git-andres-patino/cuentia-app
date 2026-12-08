import CuentiaCore
import Foundation
import SwiftData
import Testing
@testable import Cuentia

@Suite @MainActor struct PatrimonioAppTests {
    /// Cada prueba crea su propio contenedor en memoria con los datos iniciales y lo mantiene en una constante
    /// local hasta el final de la prueba: nada se comparte entre pruebas.
    private func conSemilla() throws -> ModelContainer {
        let contenedor = try ModelContainer(
            for: Schema(Esquema.modelos),
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        try Semilla.cargarSiHaceFalta(contenedor.mainContext)
        return contenedor
    }

    private func fecha(_ año: Int, _ mes: Int, _ dia: Int) -> Date {
        Bogota.calendario.date(from: DateComponents(year: año, month: mes, day: dia, hour: 12))!
    }

    private func cuentas(en contexto: ModelContext) throws -> [CuentaAhorro] {
        try contexto.fetch(FetchDescriptor<CuentaAhorro>(sortBy: [SortDescriptor(\.orden)]))
    }

    private func cuenta(_ nombre: String, en contexto: ModelContext) throws -> CuentaAhorro {
        try #require(try cuentas(en: contexto).first { $0.nombre == nombre })
    }

    private func prestamos(en contexto: ModelContext) throws -> [PrestamoHecho] {
        try contexto.fetch(FetchDescriptor<PrestamoHecho>())
    }

    private func papa(en contexto: ModelContext) throws -> PrestamoHecho {
        try #require(try prestamos(en: contexto).first { $0.aQuien == "Papá" })
    }

    private func bienes(en contexto: ModelContext) throws -> [Bien] {
        try contexto.fetch(FetchDescriptor<Bien>())
    }

    private func cuantos<M: PersistentModel>(_ tipo: M.Type, en contexto: ModelContext) throws -> Int {
        try contexto.fetchCount(FetchDescriptor<M>())
    }

    private func patrimonio(en contexto: ModelContext, tasaUSD: Int = PatrimonioApp.tasaUSD) throws
        -> (activos: Int, deudas: Int, neto: Int) {
        PatrimonioApp.calcular(
            cuentas: try cuentas(en: contexto),
            creditos: try contexto.fetch(FetchDescriptor<Credito>()),
            prestamos: try prestamos(en: contexto),
            bienes: try bienes(en: contexto),
            tasaUSD: tasaUSD
        )
    }

    // MARK: Patrimonio

    @Test func elPatrimonioConLosDatosInicialesIncluyeLaMoto() throws {
        let contenedor = try conSemilla()
        let p = try patrimonio(en: contenedor.mainContext)

        #expect(p.activos == 38_795_000)
        #expect(p.deudas == 20_325_000)
        #expect(p.neto == 18_470_000)
    }

    @Test func laTasaDelDolarEsUnaSolaYValeTresMilCuatrocientosCincuenta() {
        #expect(PatrimonioApp.tasaUSD == 3_450)
    }

    @Test func unBienNuevoSumaALosActivos() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext

        let portatil = GestorBienes.agregar(nombre: "Portátil", tipo: .otro, valor: 2_000_000, en: contexto)

        #expect(portatil != nil)
        let p = try patrimonio(en: contexto)
        #expect(p.activos == 40_795_000)
        #expect(p.deudas == 20_325_000)
        #expect(p.neto == 20_470_000)
    }

    @Test func conOtraTasaDelDolarCambianLosActivosYLasDeudas() throws {
        let contenedor = try conSemilla()
        // Ahorros en dólares: 110.000 centavos a 4.000 son $ 4.400.000 (a 3.450 eran $ 3.795.000).
        // La MasterCard debe 50.000 centavos: $ 2.000.000 (a 3.450 eran $ 1.725.000).
        let p = try patrimonio(en: contenedor.mainContext, tasaUSD: 4_000)

        #expect(p.activos == 39_400_000)
        #expect(p.deudas == 20_600_000)
        #expect(p.neto == 18_800_000)
    }

    @Test func sinNingunDatoElPatrimonioEsCero() {
        let p = PatrimonioApp.calcular(cuentas: [], creditos: [], prestamos: [], bienes: [])
        #expect(p.activos == 0)
        #expect(p.deudas == 0)
        #expect(p.neto == 0)
    }

    @Test func cambiarElSaldoDeUnaCuentaMueveElPatrimonio() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext

        #expect(GestorAhorros.fijarSaldo(try cuenta("Nu", en: contexto), a: 10_000_000, en: contexto))

        // Nu bajó 5.000.000.
        #expect(try patrimonio(en: contexto).activos == 33_795_000)
    }

    // MARK: Dólares

    @Test func losDolaresDeLasCuentasSeSumanYSeConvierten() throws {
        let contenedor = try conSemilla()
        let d = DolaresEnCuentas.calcular(try cuentas(en: contenedor.mainContext))

        // US$ 800,00 + US$ 300,00.
        #expect(d.centavos == 110_000)
        // 2.760.000 + 1.035.000: cada cuenta se convierte por separado, como en el patrimonio.
        #expect(d.enPesos == 3_795_000)
    }

    @Test func lasCuentasEnPesosNoEntranEnLosDolares() throws {
        let contenedor = try conSemilla()
        let soloPesos = try cuentas(en: contenedor.mainContext).filter { $0.moneda == "COP" }
        #expect(DolaresEnCuentas.calcular(soloPesos) == DolaresEnCuentas(centavos: 0, enPesos: 0))
    }

    @Test func losDolaresSeEscribenSiempreConCentavos() {
        #expect(TextosAhorros.dolares(80_050) == "US$ 800,50")
        #expect(TextosAhorros.dolares(30_000) == "US$ 300,00")
        #expect(TextosAhorros.dolares(123_405) == "US$ 1.234,05")
        #expect(TextosAhorros.dolares(0) == "US$ 0,00")
        #expect(TextosAhorros.dolares(5) == "US$ 0,05")
    }

    @Test func laEquivalenciaEnPesosSaleDelNucleo() {
        #expect(TextosAhorros.equivalencia(centavos: 80_050) == "≈ $ 2.761.725")
        #expect(TextosAhorros.equivalencia(centavos: 30_000) == "≈ $ 1.035.000")
        #expect(TextosAhorros.equivalencia(centavos: 30_000, tasaUSD: 4_000) == "≈ $ 1.200.000")
    }

    @Test func elSaldoEnDolaresVuelveAEscribirseComoLoLeeLaEntrada() {
        #expect(TextosAhorros.dolaresParaEditar(80_050) == "800,50")
        #expect(TextosAhorros.dolaresParaEditar(30_000) == "300,00")
        #expect(TextosAhorros.dolaresParaEditar(5) == "0,05")
        #expect(TextosAhorros.dolaresParaEditar(123_405) == "1234,05")
        #expect(Entrada.centavosUSD(TextosAhorros.dolaresParaEditar(123_405)) == 123_405)
    }

    // MARK: Cambiar el saldo de una cuenta

    @Test func fijarElSaldoGuardaElNuevoValor() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let bancoUno = try cuenta("Banco Uno", en: contexto)

        #expect(GestorAhorros.fijarSaldo(bancoUno, a: 1_250_000, en: contexto))

        #expect(try cuenta("Banco Uno", en: contexto).saldo == 1_250_000)
        #expect(!contexto.hasChanges)
    }

    @Test func unaCuentaEnDolaresGuardaCentavosDeDolar() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let usds = try cuenta("USDs", en: contexto)

        // US$ 500,50.
        #expect(GestorAhorros.fijarSaldo(usds, a: try #require(Entrada.centavosUSD("500,50")), en: contexto))

        #expect(usds.saldo == 50_050)
        #expect(usds.moneda == "USD")
    }

    @Test func unSaldoEnCeroSePuedeGuardar() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let efectivo = try cuenta("Efectivo en dólares", en: contexto)

        #expect(GestorAhorros.fijarSaldo(efectivo, a: 0, en: contexto))
        #expect(efectivo.saldo == 0)
    }

    @Test func unSaldoNegativoSeIgnora() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let nu = try cuenta("Nu", en: contexto)

        #expect(!GestorAhorros.fijarSaldo(nu, a: -1, en: contexto))
        #expect(nu.saldo == 15_000_000)
    }

    // MARK: Bienes

    @Test func laSemillaTraeLaMotoComoVehiculo() throws {
        let contenedor = try conSemilla()
        let moto = try #require(try bienes(en: contenedor.mainContext).first)

        #expect(moto.nombre == "Moto")
        #expect(moto.tipo == .vehiculo)
        #expect(moto.valor == 9_000_000)
    }

    @Test func agregarUnBienLoGuardaConElNombreSinEspacios() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext

        let lote = try #require(
            GestorBienes.agregar(nombre: "  Lote en el campo ", tipo: .inmueble, valor: 80_000_000, en: contexto)
        )

        #expect(lote.nombre == "Lote en el campo")
        #expect(lote.tipo == .inmueble)
        #expect(lote.valor == 80_000_000)
        #expect(try cuantos(Bien.self, en: contexto) == 2)
        #expect(!contexto.hasChanges)
    }

    @Test func unBienSinNombreOSinValorNoSeAgrega() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext

        #expect(GestorBienes.agregar(nombre: "", tipo: .otro, valor: 1_000, en: contexto) == nil)
        #expect(GestorBienes.agregar(nombre: "   ", tipo: .otro, valor: 1_000, en: contexto) == nil)
        #expect(GestorBienes.agregar(nombre: "Bicicleta", tipo: .vehiculo, valor: 0, en: contexto) == nil)
        #expect(GestorBienes.agregar(nombre: "Bicicleta", tipo: .vehiculo, valor: -5, en: contexto) == nil)
        #expect(try cuantos(Bien.self, en: contexto) == 1)
    }

    @Test func editarUnBienCambiaSusDatos() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let moto = try #require(try bienes(en: contexto).first)

        #expect(GestorBienes.actualizar(moto, nombre: " Moto Urbana ", tipo: .vehiculo, valor: 8_500_000, en: contexto))

        let guardada = try #require(try bienes(en: contexto).first)
        #expect(guardada.nombre == "Moto Urbana")
        #expect(guardada.valor == 8_500_000)
        #expect(try patrimonio(en: contexto).activos == 38_795_000 - 500_000)
    }

    @Test func editarUnBienConDatosInvalidosNoLoToca() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let moto = try #require(try bienes(en: contexto).first)

        #expect(!GestorBienes.actualizar(moto, nombre: "", tipo: .otro, valor: 5, en: contexto))
        #expect(!GestorBienes.actualizar(moto, nombre: "Moto", tipo: .otro, valor: 0, en: contexto))

        #expect(moto.nombre == "Moto")
        #expect(moto.tipo == .vehiculo)
        #expect(moto.valor == 9_000_000)
    }

    @Test func eliminarUnBienLoSacaDelPatrimonio() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let moto = try #require(try bienes(en: contexto).first)

        #expect(GestorBienes.eliminar(moto, en: contexto))

        #expect(try bienes(en: contexto).isEmpty)
        #expect(try patrimonio(en: contexto).activos == 29_795_000)
    }

    @Test func losTiposDeBienTienenNombreEnEspañol() {
        #expect(TipoBien.allCases.map(TextosAhorros.tipo) == ["Vehículo", "Inmueble", "Otro"])
    }

    // MARK: Abonos

    @Test func abonarTodoLoQueSeDebeDejaElSaldoEnCero() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let papa = try papa(en: contexto)
        #expect(papa.saldo == 2_500_000)

        GestorPrestamos.abonar(papa, valor: 2_500_000, en: contexto)

        #expect(papa.saldo == 0)
        #expect(try cuantos(Abono.self, en: contexto) == 3)
        // Lo que ya te pagaron deja de ser un activo.
        #expect(try patrimonio(en: contexto).activos == 38_795_000 - 2_500_000)
    }

    @Test func unAbonoParcialBajaElSaldoYQuedaRegistradoAMano() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let papa = try papa(en: contexto)
        let el = fecha(2026, 12, 6)

        GestorPrestamos.abonar(papa, valor: 1_000_000, fecha: el, en: contexto)

        #expect(papa.saldo == 1_500_000)
        let abono = try #require(papa.abonosPorFecha.last)
        #expect(abono.valor == 1_000_000)
        #expect(abono.fecha == el)
        #expect(abono.como == "a mano")
        #expect(abono.prestamo === papa)
        #expect(!contexto.hasChanges)
    }

    @Test func unAbonoDeCeroONegativoSeIgnora() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let papa = try papa(en: contexto)

        #expect(!GestorPrestamos.abonar(papa, valor: 0, en: contexto))
        #expect(!GestorPrestamos.abonar(papa, valor: -500_000, en: contexto))

        #expect(try cuantos(Abono.self, en: contexto) == 2)
        #expect(papa.saldo == 2_500_000)
    }

    @Test func abonarDeMasNuncaDejaElSaldoBajoCeroNiElPagadoSobreLoPrestado() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let papa = try papa(en: contexto)

        GestorPrestamos.abonar(papa, valor: 9_000_000, en: contexto)

        #expect(papa.saldo == 0)
        #expect(papa.pagado == 4_000_000)
        #expect(ResumenPrestamos.calcular([papa]) == ResumenPrestamos(teDeben: 0, yaPagaron: 4_000_000))
    }

    @Test func losAbonosSalenOrdenadosPorFecha() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let papa = try papa(en: contexto)

        GestorPrestamos.abonar(papa, valor: 100_000, fecha: fecha(2026, 10, 30), en: contexto)

        #expect(papa.abonosPorFecha.map(\.valor) == [100_000, 1_000_000, 500_000])
    }

    // MARK: Borrar abonos y préstamos

    @Test func quitarUnAbonoDevuelveElSaldoDelPrestamo() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let papa = try papa(en: contexto)
        // El error de dedo: 1.500.000 en vez de 150.000.
        GestorPrestamos.abonar(papa, valor: 1_500_000, en: contexto)
        let equivocado = try #require(papa.abonosPorFecha.last)
        #expect(equivocado.valor == 1_500_000)
        #expect(papa.saldo == 1_000_000)

        #expect(GestorPrestamos.eliminarAbono(equivocado, en: contexto))

        #expect(papa.saldo == 2_500_000)
        #expect(papa.abonosPorFecha.map(\.valor) == [1_000_000, 500_000])
        #expect(try cuantos(Abono.self, en: contexto) == 2)
        #expect(ResumenPrestamos.calcular([papa]).teDeben == 2_500_000)
        #expect(!contexto.hasChanges)
    }

    @Test func quitarUnAbonoVuelveAContarLaPlataQueTeDeben() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let papa = try papa(en: contexto)
        let antes = try patrimonio(en: contexto).activos
        GestorPrestamos.abonar(papa, valor: 2_500_000, en: contexto)
        #expect(try patrimonio(en: contexto).activos == antes - 2_500_000)
        let ultimo = try #require(papa.abonosPorFecha.last { $0.valor == 2_500_000 })

        GestorPrestamos.eliminarAbono(ultimo, en: contexto)

        #expect(try patrimonio(en: contexto).activos == antes)
        #expect(papa.saldo == 2_500_000)
    }

    @Test func quitarUnAbonoNoTocaLosDeOtroPrestamo() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let papa = try papa(en: contexto)
        let hermana = try #require(GestorPrestamos.nuevo(aQuien: "Mi hermana", concepto: "", prestado: 100_000, en: contexto))
        GestorPrestamos.abonar(hermana, valor: 40_000, en: contexto)
        let delPapa = try #require(papa.abonosPorFecha.first)

        GestorPrestamos.eliminarAbono(delPapa, en: contexto)

        #expect(hermana.saldo == 60_000)
        #expect(papa.abonosPorFecha.count == 1)
    }

    @Test func eliminarUnPrestamoSeLlevaSusAbonos() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let papa = try papa(en: contexto)
        let hermana = try #require(GestorPrestamos.nuevo(aQuien: "Mi hermana", concepto: "", prestado: 100_000, en: contexto))
        GestorPrestamos.abonar(hermana, valor: 40_000, en: contexto)
        #expect(try cuantos(Abono.self, en: contexto) == 3)

        #expect(GestorPrestamos.eliminar(papa, en: contexto))

        let quedan = try contexto.fetch(FetchDescriptor<PrestamoHecho>())
        #expect(quedan.map(\.aQuien) == ["Mi hermana"])
        // Sus 2 abonos se van con él; el de la hermana queda.
        #expect(try cuantos(Abono.self, en: contexto) == 1)
        #expect(ResumenPrestamos.calcular(quedan) == ResumenPrestamos(teDeben: 60_000, yaPagaron: 40_000))
        #expect(!contexto.hasChanges)
    }

    @Test func eliminarUnPrestamoLoSacaDelPatrimonio() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let papa = try papa(en: contexto)
        let antes = try patrimonio(en: contexto).activos

        GestorPrestamos.eliminar(papa, en: contexto)

        #expect(try patrimonio(en: contexto).activos == antes - 2_500_000)
    }

    // MARK: Préstamos nuevos

    @Test func unPrestamoSinNombreONoSeCrea() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext

        #expect(GestorPrestamos.nuevo(aQuien: "", concepto: "Arreglo", prestado: 100_000, en: contexto) == nil)
        #expect(GestorPrestamos.nuevo(aQuien: "   ", concepto: "", prestado: 100_000, en: contexto) == nil)
        #expect(GestorPrestamos.nuevo(aQuien: "Mi hermana", concepto: "", prestado: 0, en: contexto) == nil)
        #expect(GestorPrestamos.nuevo(aQuien: "Mi hermana", concepto: "", prestado: -1, en: contexto) == nil)
        #expect(try cuantos(PrestamoHecho.self, en: contexto) == 1)
    }

    @Test func unPrestamoNuevoEmpiezaConTodoPorCobrar() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext

        let nuevo = try #require(
            GestorPrestamos.nuevo(aQuien: "Mi hermana", concepto: "", prestado: 300_000, en: contexto)
        )

        #expect(nuevo.saldo == 300_000)
        #expect(nuevo.aQuien == "Mi hermana")
        #expect(nuevo.concepto == "")
        #expect((nuevo.abonos ?? []).isEmpty)
        #expect(try cuantos(PrestamoHecho.self, en: contexto) == 2)
        #expect(!contexto.hasChanges)
        // Lo prestado también es lo que te deben: suma a los activos.
        #expect(try patrimonio(en: contexto).activos == 38_795_000 + 300_000)
    }

    @Test func elNombreYElConceptoSeGuardanSinEspaciosDeMas() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext

        let nuevo = try #require(
            GestorPrestamos.nuevo(aQuien: "  Mi hermana ", concepto: " Arreglo del carro\n", prestado: 1_200_000, en: contexto)
        )

        #expect(nuevo.aQuien == "Mi hermana")
        #expect(nuevo.concepto == "Arreglo del carro")
    }

    // MARK: Pantalla Préstamos

    @Test func teDebenYYaTePagaronSalenDeLosPrestamos() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext

        let r = ResumenPrestamos.calcular(try prestamos(en: contexto))
        #expect(r == ResumenPrestamos(teDeben: 2_500_000, yaPagaron: 1_500_000))

        GestorPrestamos.nuevo(aQuien: "Mi hermana", concepto: "", prestado: 300_000, en: contexto)
        let conOtro = ResumenPrestamos.calcular(try prestamos(en: contexto))
        #expect(conOtro == ResumenPrestamos(teDeben: 2_800_000, yaPagaron: 1_500_000))
    }

    @Test func sinPrestamosNoTeDebenNada() {
        #expect(ResumenPrestamos.calcular([]) == ResumenPrestamos(teDeben: 0, yaPagaron: 0))
    }

    @Test func losPendientesVanPrimeroYLosPagadosAlFinal() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let papa = try papa(en: contexto)
        let ana = try #require(GestorPrestamos.nuevo(aQuien: "Ana", concepto: "", prestado: 50_000, en: contexto))
        let luis = try #require(GestorPrestamos.nuevo(aQuien: "luis", concepto: "", prestado: 80_000, en: contexto))
        GestorPrestamos.abonar(ana, valor: 50_000, en: contexto)

        let orden = ResumenPrestamos.ordenar(try prestamos(en: contexto))

        // Pendientes por nombre sin importar mayúsculas; el pagado de último.
        #expect(orden.map(\.aQuien) == ["luis", "Papá", "Ana"])
        #expect(orden.first === luis)
        #expect(orden.dropFirst().first === papa)
    }

    @Test func elProgresoDiceCuantoSeHaPagado() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let papa = try papa(en: contexto)

        #expect(TextosPrestamos.progreso(papa) == "Ha pagado $ 1.500.000 de $ 4.000.000")

        GestorPrestamos.abonar(papa, valor: 2_500_000, en: contexto)
        #expect(TextosPrestamos.progreso(papa) == "Pagado completo de $ 4.000.000")
    }

    @Test func unPrestamoSinAbonosDiceQueNoHayNada() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let nuevo = try #require(GestorPrestamos.nuevo(aQuien: "Ana", concepto: "", prestado: 50_000, en: contexto))

        #expect(TextosPrestamos.progreso(nuevo) == "Todavía no te ha pagado nada de $ 50.000")
    }

    @Test func elConceptoVacioSeMuestraComoSinDetalle() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let papa = try papa(en: contexto)
        let ana = try #require(GestorPrestamos.nuevo(aQuien: "Ana", concepto: "", prestado: 50_000, en: contexto))

        #expect(TextosPrestamos.concepto(ana) == "Sin detalle")
        #expect(TextosPrestamos.concepto(papa).hasPrefix("Nevera y lavadora"))
    }

    @Test func elAvisoAlEliminarUnPrestamoDiceCuantosAbonosSeVan() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let papa = try papa(en: contexto)
        let ana = try #require(GestorPrestamos.nuevo(aQuien: "Ana", concepto: "", prestado: 50_000, en: contexto))
        GestorPrestamos.abonar(ana, valor: 10_000, en: contexto)

        #expect(TextosPrestamos.avisoAlEliminar(papa).hasPrefix("Se borra el préstamo y sus 2 abonos,"))
        #expect(TextosPrestamos.avisoAlEliminar(ana).hasPrefix("Se borra el préstamo y su abono,"))
        let sinAbonos = try #require(GestorPrestamos.nuevo(aQuien: "Luis", concepto: "", prestado: 1_000, en: contexto))
        #expect(TextosPrestamos.avisoAlEliminar(sinAbonos).hasPrefix("Se borra el préstamo,"))
        #expect(TextosPrestamos.avisoAlEliminar(sinAbonos).hasSuffix("No se puede deshacer."))
    }

    @Test func laFilaDeAhorrosDiceDeQuienEsLaPlataPrestada() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let papa = try papa(en: contexto)

        #expect(TextosPrestamos.resumenEnAhorros([]) == "Aún no has prestado")
        #expect(TextosPrestamos.resumenEnAhorros([papa]) == "Papá")

        let ana = try #require(GestorPrestamos.nuevo(aQuien: "Ana", concepto: "", prestado: 50_000, en: contexto))
        #expect(TextosPrestamos.resumenEnAhorros([papa, ana]) == "Ana, Papá")

        GestorPrestamos.abonar(papa, valor: 2_500_000, en: contexto)
        GestorPrestamos.abonar(ana, valor: 50_000, en: contexto)
        #expect(TextosPrestamos.resumenEnAhorros([papa, ana]) == "Todo está pagado")
    }

    @Test func laFechaDeUnAbonoSeEscribeConElMesEnBogota() throws {
        let contenedor = try conSemilla()
        let papa = try papa(en: contenedor.mainContext)

        let primero = try #require(papa.abonosPorFecha.first)
        #expect(TextosFijos.diaYMes(primero.fecha) == "4 nov")
        #expect(primero.como == "transferencia")
    }
}
