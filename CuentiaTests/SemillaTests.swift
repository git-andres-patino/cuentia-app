import CuentiaCore
import Foundation
import SwiftData
import Testing
@testable import Cuentia

@Suite @MainActor struct SemillaTests {
    /// Cada prueba crea su propio contenedor en memoria y lo mantiene en una constante local hasta el final
    /// de la prueba: nada se comparte entre pruebas.
    private func contenedor() throws -> ModelContainer {
        try ModelContainer(
            for: Schema(Esquema.modelos),
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
    }

    private func cuantos<M: PersistentModel>(_ tipo: M.Type, en contexto: ModelContext) throws -> Int {
        try contexto.fetchCount(FetchDescriptor<M>())
    }

    // MARK: Lo que se carga

    @Test func primeraVezCargaLosDatosIniciales() throws {
        let contenedor = try contenedor()
        let contexto = contenedor.mainContext

        try Semilla.cargarSiHaceFalta(contexto)

        #expect(try cuantos(Preferencias.self, en: contexto) == 1)
        #expect(try cuantos(CategoriaGuardada.self, en: contexto) == 13)
        #expect(try cuantos(GastoFijo.self, en: contexto) == 6)
        #expect(try cuantos(Credito.self, en: contexto) == 4)
        #expect(try cuantos(CuentaAhorro.self, en: contexto) == 6)
        #expect(try cuantos(PrestamoHecho.self, en: contexto) == 1)
        #expect(try cuantos(Abono.self, en: contexto) == 2)
        #expect(try cuantos(Bien.self, en: contexto) == 1)
        #expect(try cuantos(PasoPlan.self, en: contexto) == 5)
    }

    @Test func unaSegundaLlamadaNoDuplicaNada() throws {
        let contenedor = try contenedor()
        let contexto = contenedor.mainContext

        try Semilla.cargarSiHaceFalta(contexto)
        try Semilla.cargarSiHaceFalta(contexto)

        #expect(try cuantos(Preferencias.self, en: contexto) == 1)
        #expect(try cuantos(CategoriaGuardada.self, en: contexto) == 13)
        #expect(try cuantos(GastoFijo.self, en: contexto) == 6)
        #expect(try cuantos(Credito.self, en: contexto) == 4)
        #expect(try cuantos(CuentaAhorro.self, en: contexto) == 6)
        #expect(try cuantos(PrestamoHecho.self, en: contexto) == 1)
        #expect(try cuantos(Abono.self, en: contexto) == 2)
        #expect(try cuantos(Bien.self, en: contexto) == 1)
        #expect(try cuantos(PasoPlan.self, en: contexto) == 5)
    }

    @Test func conPreferenciasYaGuardadasNoCargaNada() throws {
        let contenedor = try contenedor()
        let contexto = contenedor.mainContext
        let existente = Preferencias()
        existente.salario = 5_000_000
        contexto.insert(existente)
        try contexto.save()

        try Semilla.cargarSiHaceFalta(contexto)

        let preferencias = try contexto.fetch(FetchDescriptor<Preferencias>())
        #expect(preferencias.count == 1)
        #expect(preferencias.first?.salario == 5_000_000)
        #expect(try cuantos(CategoriaGuardada.self, en: contexto) == 0)
        #expect(try cuantos(GastoFijo.self, en: contexto) == 0)
        #expect(try cuantos(Credito.self, en: contexto) == 0)
        #expect(try cuantos(CuentaAhorro.self, en: contexto) == 0)
        #expect(try cuantos(PrestamoHecho.self, en: contexto) == 0)
        #expect(try cuantos(Bien.self, en: contexto) == 0)
        #expect(try cuantos(PasoPlan.self, en: contexto) == 0)
    }

    @Test func losDatosCargadosSeGuardanEnLaBase() throws {
        let contenedor = try contenedor()
        try Semilla.cargarSiHaceFalta(contenedor.mainContext)

        // Un contexto nuevo solo ve lo que de verdad se guardó.
        let otro = ModelContext(contenedor)
        #expect(try cuantos(Preferencias.self, en: otro) == 1)
        #expect(try cuantos(GastoFijo.self, en: otro) == 6)
    }

    // MARK: Preferencias y categorías

    @Test func preferenciasTraenElSalarioYLosTopes() throws {
        let contenedor = try contenedor()
        let contexto = contenedor.mainContext

        try Semilla.cargarSiHaceFalta(contexto)

        let preferencias = try #require(try contexto.fetch(FetchDescriptor<Preferencias>()).first)
        #expect(preferencias.salario == DatosIniciales.salario)
        #expect(preferencias.topes == DatosIniciales.topes)
    }

    @Test func comidaTieneTopeDe600Mil() throws {
        let contenedor = try contenedor()
        let contexto = contenedor.mainContext

        try Semilla.cargarSiHaceFalta(contexto)

        let categorias = try contexto.fetch(FetchDescriptor<CategoriaGuardada>())
        let comida = try #require(categorias.first { $0.id == "comida" })
        #expect(comida.tope == 600_000)
        #expect(comida.nombre == Categoria.comida.nombre)
        #expect(comida.esPorDefecto)
    }

    @Test func lasTreceCategoriasVanEnOrdenYConSuTope() throws {
        let contenedor = try contenedor()
        let contexto = contenedor.mainContext

        try Semilla.cargarSiHaceFalta(contexto)

        let guardadas = try contexto.fetch(FetchDescriptor<CategoriaGuardada>(sortBy: [SortDescriptor(\.orden)]))
        #expect(guardadas.map(\.id) == Categoria.porDefecto.map(\.id))
        #expect(guardadas.map(\.nombre) == Categoria.porDefecto.map(\.nombre))
        #expect(guardadas.map(\.orden) == Array(0..<13))
        #expect(guardadas.allSatisfy { $0.esPorDefecto })
        for guardada in guardadas {
            #expect(guardada.tope == (DatosIniciales.topes.porCategoria[guardada.categoria] ?? 0))
        }
        // Las que no tienen tope quedan en 0 y las que sí, con el valor del núcleo.
        #expect(guardadas.first { $0.id == "mercado" }?.tope == 0)
        #expect(guardadas.first { $0.id == "domicilios" }?.tope == 150_000)
    }

    // MARK: Gastos fijos

    @Test func losFijosDelTopeSuman1930000() throws {
        let contenedor = try contenedor()
        let contexto = contenedor.mainContext

        try Semilla.cargarSiHaceFalta(contexto)

        let fijos = try contexto.fetch(FetchDescriptor<GastoFijo>())
        let suma = fijos.filter(\.entraEnTopeTotal).reduce(0) { $0 + $1.valor }
        #expect(suma == 1_930_000)
    }

    @Test func losFijosConservanSusReglasYSuOrden() throws {
        let contenedor = try contenedor()
        let contexto = contenedor.mainContext

        try Semilla.cargarSiHaceFalta(contexto)

        let fijos = try contexto.fetch(FetchDescriptor<GastoFijo>(sortBy: [SortDescriptor(\.orden)]))
        #expect(fijos.map(\.orden) == Array(0..<6))
        #expect(fijos.map(\.id) == DatosIniciales.fijos.map(\.id))
        for (guardado, inicial) in zip(fijos, DatosIniciales.fijos) {
            #expect(guardado.nombre == inicial.nombre)
            #expect(guardado.valor == inicial.valor)
            #expect(guardado.dia == inicial.dia)
            #expect(guardado.regla == inicial.regla)
            #expect(guardado.entraEnTopeTotal == inicial.entraEnTopeTotal)
        }
    }

    // MARK: Deudas, ahorros, préstamos, bienes y plan

    @Test func elPatrimonioDeLosModelosEsElDelNucleo() throws {
        let contenedor = try contenedor()
        let contexto = contenedor.mainContext

        try Semilla.cargarSiHaceFalta(contexto)

        let ahorros = try contexto.fetch(FetchDescriptor<CuentaAhorro>(sortBy: [SortDescriptor(\.orden)]))
        let creditos = try contexto.fetch(FetchDescriptor<Credito>(sortBy: [SortDescriptor(\.orden)]))
        let prestamos = try contexto.fetch(FetchDescriptor<PrestamoHecho>())
        let bienes = try contexto.fetch(FetchDescriptor<Bien>())

        let patrimonio = DatosIniciales.patrimonio(
            ahorros: ahorros.map(\.inicial),
            creditos: creditos.map(\.inicial),
            prestamos: prestamos.map(\.inicial),
            bienes: bienes.map(\.inicial)
        )

        #expect(patrimonio.activos == 38_795_000)
        #expect(patrimonio.deudas == 20_325_000)
        #expect(patrimonio.neto == 18_470_000)
    }

    @Test func creditosYAhorrosConservanOrdenYValores() throws {
        let contenedor = try contenedor()
        let contexto = contenedor.mainContext

        try Semilla.cargarSiHaceFalta(contexto)

        let creditos = try contexto.fetch(FetchDescriptor<Credito>(sortBy: [SortDescriptor(\.orden)]))
        #expect(creditos.map(\.orden) == Array(0..<4))
        #expect(creditos.map(\.nombre) == DatosIniciales.creditos.map(\.nombre))
        for (guardado, inicial) in zip(creditos, DatosIniciales.creditos) {
            #expect(guardado.tipo == inicial.tipo)
            #expect(guardado.saldo == inicial.saldo)
            #expect(guardado.saldoUSDCentavos == inicial.saldoUSDCentavos)
            #expect(guardado.cuota == inicial.cuota)
            #expect(guardado.tasaEA == inicial.tasaEA)
            #expect(guardado.cuotasTotales == inicial.cuotasTotales)
            #expect(guardado.cuotasPagadas == inicial.cuotasPagadas)
            #expect(guardado.diaPago == inicial.diaPago)
            #expect(guardado.cupo == inicial.cupo)
        }

        let ahorros = try contexto.fetch(FetchDescriptor<CuentaAhorro>(sortBy: [SortDescriptor(\.orden)]))
        #expect(ahorros.map(\.orden) == Array(0..<6))
        #expect(ahorros.map(\.nombre) == DatosIniciales.ahorros.map(\.nombre))
        #expect(ahorros.map(\.moneda) == DatosIniciales.ahorros.map(\.moneda))
        #expect(ahorros.map(\.saldo) == DatosIniciales.ahorros.map(\.saldo))
        #expect(ahorros.map(\.manual) == DatosIniciales.ahorros.map(\.manual))
    }

    @Test func elPrestamoTraeSusDosAbonosConFechaYForma() throws {
        let contenedor = try contenedor()
        let contexto = contenedor.mainContext

        try Semilla.cargarSiHaceFalta(contexto)

        let prestamo = try #require(try contexto.fetch(FetchDescriptor<PrestamoHecho>()).first)
        let esperado = try #require(DatosIniciales.prestamos.first)
        #expect(prestamo.aQuien == esperado.aQuien)
        #expect(prestamo.concepto == esperado.concepto)
        #expect(prestamo.prestado == esperado.prestado)
        #expect(prestamo.saldo == esperado.saldo)

        let abonos = prestamo.inicial.abonos
        #expect(abonos.count == 2)
        #expect(abonos.map(\.fecha) == esperado.abonos.map(\.fecha))
        #expect(abonos.map(\.valor) == esperado.abonos.map(\.valor))
        #expect(abonos.map(\.como) == esperado.abonos.map(\.como))
        // Cada abono quedó enlazado a su préstamo.
        let todos = try contexto.fetch(FetchDescriptor<Abono>())
        #expect(todos.allSatisfy { $0.prestamo === prestamo })
    }

    @Test func elBienYLosPasosDelPlanVienenDelNucleo() throws {
        let contenedor = try contenedor()
        let contexto = contenedor.mainContext

        try Semilla.cargarSiHaceFalta(contexto)

        let bien = try #require(try contexto.fetch(FetchDescriptor<Bien>()).first)
        #expect(bien.inicial == DatosIniciales.bienes[0])

        let pasos = try contexto.fetch(FetchDescriptor<PasoPlan>(sortBy: [SortDescriptor(\.orden)]))
        #expect(pasos.map(\.orden) == Array(0..<5))
        #expect(pasos.map(\.titulo) == DatosIniciales.pasos.map(\.titulo))
        #expect(pasos.map(\.detalle) == DatosIniciales.pasos.map(\.detalle))
        #expect(pasos.map(\.impactoMensual) == DatosIniciales.pasos.map(\.impactoMensual))
        #expect(pasos.allSatisfy { !$0.hecho })
    }

    // MARK: Limpieza de lo que la semilla vieja sembró de más

    /// Lo que dejó la semilla vieja en el iPhone: el fijo "vida" (≈ 200.000) y "salud" con su tolerancia de 1 %.
    /// Sembramos la semilla de hoy y le agregamos a mano el fijo que ya no existe.
    private func conSemillaVieja(en contexto: ModelContext) throws -> GastoFijo {
        try Semilla.cargarSiHaceFalta(contexto)
        let salud = try #require(try contexto.fetch(FetchDescriptor<GastoFijo>()).first { $0.id == "salud" })
        salud.tolerancia = 0.01

        let vida = GastoFijo()
        vida.id = "vida"
        vida.nombre = "Seguro de vida Seguros Ejemplo"
        vida.valor = 200_000
        vida.reglaTexto = "SEGUROS EJEMPLO"
        vida.reglaMonto = 200_000
        vida.tolerancia = 0.01
        vida.orden = 6
        contexto.insert(vida)
        try contexto.save()
        return vida
    }

    private func pagar(_ fijo: GastoFijo, mes: String, en contexto: ModelContext) {
        let pago = PagoFijo()
        pago.mes = mes
        pago.monto = fijo.valor
        pago.fijo = fijo
        contexto.insert(pago)
    }

    @Test func laLimpiezaQuitaElFijoVidaYSusPagos() throws {
        let contenedor = try contenedor()
        let contexto = contenedor.mainContext
        let vida = try conSemillaVieja(en: contexto)
        pagar(vida, mes: "2026-12", en: contexto)
        let salud = try #require(try contexto.fetch(FetchDescriptor<GastoFijo>()).first { $0.id == "salud" })
        pagar(salud, mes: "2026-12", en: contexto)
        try contexto.save()
        #expect(try cuantos(GastoFijo.self, en: contexto) == 7)
        #expect(try cuantos(PagoFijo.self, en: contexto) == 2)

        try Semilla.ponerAlDiaLosFijos(contexto)

        let ids = try contexto.fetch(FetchDescriptor<GastoFijo>()).map(\.id)
        #expect(ids.count == 6)
        #expect(!ids.contains("vida"))
        // Solo se fue el pago de vida; el de salud sigue.
        let pagos = try contexto.fetch(FetchDescriptor<PagoFijo>())
        #expect(pagos.count == 1)
        #expect(pagos.first?.fijo?.id == "salud")
        // Y quedó guardado: un contexto nuevo ve lo mismo.
        #expect(try cuantos(GastoFijo.self, en: ModelContext(contenedor)) == 6)
    }

    @Test func laLimpiezaDevuelveAGastoElMovimientoQueVidaHabiaReconocido() throws {
        let contenedor = try contenedor()
        let contexto = contenedor.mainContext
        _ = try conSemillaVieja(en: contexto)
        let m = Movimiento()
        m.comercioOriginal = "SEGUROS EJEMPLO"
        m.monto = 200_000
        m.claseRaw = "gastoFijo"
        m.fijoID = "vida"
        contexto.insert(m)
        try contexto.save()

        try Semilla.ponerAlDiaLosFijos(contexto)

        // Un gastoFijo sin fijo dejaría la plata fuera de Inicio: vuelve a ser un gasto normal.
        #expect(m.claseRaw == "gasto")
        #expect(m.fijoID == nil)
    }

    @Test func laLimpiezaAflojaLaToleranciaDeSaludSoloSiEsLaDeLaSemillaVieja() throws {
        let contenedor = try contenedor()
        let contexto = contenedor.mainContext
        _ = try conSemillaVieja(en: contexto)

        try Semilla.ponerAlDiaLosFijos(contexto)

        let salud = try #require(try contexto.fetch(FetchDescriptor<GastoFijo>()).first { $0.id == "salud" })
        #expect(salud.regla == DatosIniciales.fijos.first { $0.id == "salud" }?.regla)
    }

    @Test func laLimpiezaRespetaLaToleranciaQueLaPersonaPusoASalud() throws {
        let contenedor = try contenedor()
        let contexto = contenedor.mainContext
        _ = try conSemillaVieja(en: contexto)
        let salud = try #require(try contexto.fetch(FetchDescriptor<GastoFijo>()).first { $0.id == "salud" })
        salud.tolerancia = 0.05
        try contexto.save()

        try Semilla.ponerAlDiaLosFijos(contexto)

        #expect(salud.tolerancia == 0.05)
    }

    @Test func laLimpiezaCorridaDosVecesNoFalla() throws {
        let contenedor = try contenedor()
        let contexto = contenedor.mainContext
        let vida = try conSemillaVieja(en: contexto)
        pagar(vida, mes: "2026-12", en: contexto)
        try contexto.save()

        try Semilla.ponerAlDiaLosFijos(contexto)
        try Semilla.ponerAlDiaLosFijos(contexto)

        #expect(try cuantos(GastoFijo.self, en: contexto) == 6)
        #expect(try cuantos(PagoFijo.self, en: contexto) == 0)
    }

    @Test func laLimpiezaEnUnaBaseVaciaOSinVidaNoHaceNada() throws {
        let vacia = try contenedor()
        try Semilla.ponerAlDiaLosFijos(vacia.mainContext)
        #expect(try cuantos(GastoFijo.self, en: vacia.mainContext) == 0)

        let nueva = try contenedor()
        try Semilla.cargarSiHaceFalta(nueva.mainContext)
        try Semilla.ponerAlDiaLosFijos(nueva.mainContext)
        #expect(try cuantos(GastoFijo.self, en: nueva.mainContext) == 6)
    }

    // MARK: Internet subió a 130.000 y se reconoce solo por el texto

    /// La semilla vieja de Internet: valor 110.000 y regla con texto y monto (110.000 ± 10 %).
    private func conInternetViejo(en contexto: ModelContext) throws -> GastoFijo {
        try Semilla.cargarSiHaceFalta(contexto)
        let internet = try #require(try contexto.fetch(FetchDescriptor<GastoFijo>()).first { $0.id == "internet" })
        internet.valor = 110_000
        internet.reglaTexto = "INTERNET HOGAR"
        internet.reglaMonto = 110_000
        internet.tolerancia = 0.10
        try contexto.save()
        return internet
    }

    @Test func laLimpiezaSubeInternetA130000YLoReconocePorElTexto() throws {
        let contenedor = try contenedor()
        let contexto = contenedor.mainContext
        let internet = try conInternetViejo(en: contexto)

        try Semilla.ponerAlDiaLosFijos(contexto)

        #expect(internet.valor == 130_000)
        #expect(internet.reglaTexto == "INTERNET HOGAR")
        #expect(internet.reglaMonto == nil)
        #expect(internet.regla == DatosIniciales.fijos.first { $0.id == "internet" }?.regla)
        // La factura real (130.000) ya se reconoce.
        #expect(internet.regla.coincide(comercio: "Internet hogar servicios", monto: 130_000))
        // Quedó guardado.
        let otro = ModelContext(contenedor)
        let guardado = try #require(try otro.fetch(FetchDescriptor<GastoFijo>()).first { $0.id == "internet" })
        #expect(guardado.valor == 130_000)
    }

    @Test func laLimpiezaDeInternetCorridaDosVecesNoCambiaNada() throws {
        let contenedor = try contenedor()
        let contexto = contenedor.mainContext
        let internet = try conInternetViejo(en: contexto)

        try Semilla.ponerAlDiaLosFijos(contexto)
        try Semilla.ponerAlDiaLosFijos(contexto)

        #expect(internet.valor == 130_000)
        #expect(internet.reglaMonto == nil)
        #expect(try cuantos(GastoFijo.self, en: contexto) == 6)
    }

    @Test func laLimpiezaNoTocaUnInternetQueLaPersonaCambio() throws {
        let contenedor = try contenedor()
        let contexto = contenedor.mainContext
        let internet = try conInternetViejo(en: contexto)
        internet.valor = 125_000
        internet.reglaMonto = 125_000
        internet.tolerancia = 0.05
        try contexto.save()

        try Semilla.ponerAlDiaLosFijos(contexto)

        #expect(internet.valor == 125_000)
        #expect(internet.reglaMonto == 125_000)
        #expect(internet.tolerancia == 0.05)
    }

    @Test func laLimpiezaDeInternetNoBorraSuPagoDelMes() throws {
        let contenedor = try contenedor()
        let contexto = contenedor.mainContext
        let internet = try conInternetViejo(en: contexto)
        pagar(internet, mes: "2026-12", en: contexto)
        try contexto.save()

        try Semilla.ponerAlDiaLosFijos(contexto)

        #expect(try cuantos(PagoFijo.self, en: contexto) == 1)
        #expect(internet.pagos?.count == 1)
    }

    @Test func conLaSemillaNuevaLaLimpiezaNoCambiaNada() throws {
        let contenedor = try contenedor()
        let contexto = contenedor.mainContext
        try Semilla.cargarSiHaceFalta(contexto)
        let antes = try contexto.fetch(FetchDescriptor<GastoFijo>(sortBy: [SortDescriptor(\.orden)]))
            .map { "\($0.id)|\($0.valor)|\($0.reglaTexto ?? "-")|\($0.reglaMonto.map(String.init) ?? "-")|\($0.tolerancia)" }

        try Semilla.ponerAlDiaLosFijos(contexto)

        let despues = try contexto.fetch(FetchDescriptor<GastoFijo>(sortBy: [SortDescriptor(\.orden)]))
            .map { "\($0.id)|\($0.valor)|\($0.reglaTexto ?? "-")|\($0.reglaMonto.map(String.init) ?? "-")|\($0.tolerancia)" }
        #expect(despues == antes)
    }

    // MARK: Café

    @Test func semillaNuevaTraeCafe() throws {
        let contenedor = try contenedor()
        let contexto = contenedor.mainContext

        try Semilla.cargarSiHaceFalta(contexto)

        let guardadas = try contexto.fetch(FetchDescriptor<CategoriaGuardada>(sortBy: [SortDescriptor(\.orden)]))
        #expect(guardadas.count == 13)
        let cafe = try #require(guardadas.first { $0.id == "cafe" })
        #expect(cafe.nombre == "Café")
        #expect(cafe.esPorDefecto)
        // Va justo después de comida.
        #expect(guardadas.prefix(2).map(\.id) == ["comida", "cafe"])

        // Y en una instalación nueva, ponerla al día no cambia nada.
        try Semilla.ponerAlDiaCafe(contexto)
        let despues = try contexto.fetch(FetchDescriptor<CategoriaGuardada>(sortBy: [SortDescriptor(\.orden)]))
        #expect(despues.map(\.id) == guardadas.map(\.id))
        #expect(despues.map(\.orden) == Array(0..<13))
    }

    /// La base de antes de Café: las 12 categorías, con su orden de 0 a 11.
    private func conLasDoceViejas(en contexto: ModelContext) throws {
        try Semilla.cargarSiHaceFalta(contexto)
        let guardadas = try contexto.fetch(FetchDescriptor<CategoriaGuardada>(sortBy: [SortDescriptor(\.orden)]))
        if let cafe = guardadas.first(where: { $0.id == "cafe" }) { contexto.delete(cafe) }
        for (orden, categoria) in guardadas.filter({ $0.id != "cafe" }).enumerated() { categoria.orden = orden }
        try contexto.save()
    }

    private func compra(_ comercio: String, categoria: String = "comida", en contexto: ModelContext) -> Movimiento {
        let m = Movimiento()
        m.comercioOriginal = comercio
        m.comercioMostrado = comercio
        m.categoriaID = categoria
        m.monto = 10_000
        contexto.insert(m)
        return m
    }

    private func conAlias(_ comercio: String, categoriaID: String?, en contexto: ModelContext) {
        let alias = AliasComercio()
        alias.clave = Texto.normalizar(comercio)
        alias.nombreReal = comercio
        alias.categoriaID = categoriaID
        contexto.insert(alias)
    }

    @Test func ponerAlDiaAgregaCafeUnaVez() throws {
        let contenedor = try contenedor()
        let contexto = contenedor.mainContext
        try conLasDoceViejas(en: contexto)
        #expect(try cuantos(CategoriaGuardada.self, en: contexto) == 12)
        let juanValdez = compra("JUAN VALDEZ CAFE", en: contexto)
        let kiosko = compra("EL KIOSKO", en: contexto)
        let tostao = compra("TOSTAO CAFE", en: contexto)
        conAlias("TOSTAO CAFE", categoriaID: "comida", en: contexto)
        try contexto.save()

        try Semilla.ponerAlDiaCafe(contexto)

        // Café quedó justo después de comida y las demás corrieron un puesto.
        let guardadas = try contexto.fetch(FetchDescriptor<CategoriaGuardada>(sortBy: [SortDescriptor(\.orden)]))
        #expect(guardadas.map(\.id) == Categoria.porDefecto.map(\.id))
        #expect(guardadas.map(\.orden) == Array(0..<13))
        let cafe = try #require(guardadas.first { $0.id == "cafe" })
        #expect(cafe.nombre == "Café")
        #expect(cafe.esPorDefecto)
        #expect(cafe.tope == 0)
        // Los cafés que la regla de antes mandó a comida pasan a Café; los demás y los que tienen alias, no.
        #expect(juanValdez.categoriaID == "cafe")
        #expect(kiosko.categoriaID == "comida")
        #expect(tostao.categoriaID == "comida")
        // Quedó guardado: un contexto nuevo ve lo mismo.
        let otro = ModelContext(contenedor)
        #expect(try otro.fetch(FetchDescriptor<CategoriaGuardada>()).filter { $0.id == "cafe" }.count == 1)
        #expect(try otro.fetch(FetchDescriptor<Movimiento>()).first { $0.comercioOriginal == "JUAN VALDEZ CAFE" }?.categoriaID == "cafe")

        // Una segunda vez no hace nada: sigue habiendo una sola Café, y un movimiento que la persona devolvió a mano a
        // comida se queda en comida.
        juanValdez.categoriaID = "comida"
        try contexto.save()
        try Semilla.ponerAlDiaCafe(contexto)
        try Semilla.ponerAlDiaCafe(contexto)

        let despues = try contexto.fetch(FetchDescriptor<CategoriaGuardada>(sortBy: [SortDescriptor(\.orden)]))
        #expect(despues.filter { $0.id == "cafe" }.count == 1)
        #expect(despues.map(\.orden) == Array(0..<13))
        #expect(juanValdez.categoriaID == "comida")
    }

    @Test func ponerAlDiaCafeSoloMueveLosDeComida() throws {
        let contenedor = try contenedor()
        let contexto = contenedor.mainContext
        try conLasDoceViejas(en: contexto)
        let deMercado = compra("CAFE QUINDIO", categoria: "mercado", en: contexto)
        let conOtroAlias = compra("STARBUCKS", en: contexto)
        conAlias("STARBUCKS", categoriaID: "domicilios", en: contexto)
        let aliasSinCategoria = compra("COFFEE STATION", en: contexto)
        conAlias("COFFEE STATION", categoriaID: nil, en: contexto)
        let enMinusculas = compra("café de la esquina", en: contexto)
        try contexto.save()

        try Semilla.ponerAlDiaCafe(contexto)

        // Solo cambian los que estaban en comida: uno de mercado se queda, y un alias con categoría manda.
        #expect(deMercado.categoriaID == "mercado")
        #expect(conOtroAlias.categoriaID == "comida")
        // Un alias que solo le puso nombre (sin categoría) no frena el cambio.
        #expect(aliasSinCategoria.categoriaID == "cafe")
        #expect(enMinusculas.categoriaID == "cafe")
    }

    @Test func ponerAlDiaCafeCorreLasCategoriasQueLaPersonaCreo() throws {
        let contenedor = try contenedor()
        let contexto = contenedor.mainContext
        try conLasDoceViejas(en: contexto)
        let mascotas = try GestorCategorias.crear(nombre: "Mascotas", en: contexto)
        #expect(mascotas.orden == 12)
        try contexto.save()

        try Semilla.ponerAlDiaCafe(contexto)

        let guardadas = try contexto.fetch(FetchDescriptor<CategoriaGuardada>(sortBy: [SortDescriptor(\.orden)]))
        #expect(guardadas.map(\.id) == Categoria.porDefecto.map(\.id) + ["mascotas"])
        #expect(guardadas.map(\.orden) == Array(0..<14))
        #expect(mascotas.orden == 13)
    }

    @Test func ponerAlDiaCafeSinCategoriasNoCreaNada() throws {
        let contenedor = try contenedor()
        let contexto = contenedor.mainContext

        try Semilla.ponerAlDiaCafe(contexto)

        // Sin la lista de categorías (la semilla todavía no corrió) no se inventa una sola: ya vendrá completa.
        #expect(try cuantos(CategoriaGuardada.self, en: contexto) == 0)
    }
}
