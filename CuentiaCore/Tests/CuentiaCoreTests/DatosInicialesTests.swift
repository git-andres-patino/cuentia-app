import Testing
import Foundation
@testable import CuentiaCore

@Suite struct DatosInicialesTests {
    private func fijo(_ id: String) throws -> FijoInicial {
        try #require(DatosIniciales.fijos.first { $0.id == id })
    }

    // MARK: gastos fijos

    @Test func losFijosQueEntranAlTopeTotalSuman1930000() {
        let suma = DatosIniciales.fijos.filter(\.entraEnTopeTotal).map(\.valor).reduce(0, +)
        #expect(suma == 1_930_000)
    }

    @Test func elTopeTotalDeInicioDa4930000() {
        let suma = DatosIniciales.fijos.filter(\.entraEnTopeTotal).map(\.valor).reduce(0, +)
        #expect(topeTotal(topes: DatosIniciales.topes, fijosDelTope: suma) == 4_930_000)
    }

    @Test func cadaGastoFijoTraeSuIdNombreValorYSiEntraAlTope() {
        let esperado: [(id: String, nombre: String, valor: Pesos, entra: Bool)] = [
            ("arriendo", "Arriendo", 1_500_000, true),
            ("servicios", "Servicios públicos", 180_000, true),
            ("internet", "Internet hogar", 130_000, true),
            ("cuota-celular", "Cuota celular", 120_000, true),
            ("cuota-prestamo", "Cooperativa Ejemplo", 600_000, false),
            ("salud", "Salud Seguros Ejemplo", 250_000, false)
        ]
        #expect(DatosIniciales.fijos.count == esperado.count)
        for (fijo, esperado) in zip(DatosIniciales.fijos, esperado) {
            #expect(fijo.id == esperado.id)
            #expect(fijo.nombre == esperado.nombre, "\(esperado.id)")
            #expect(fijo.valor == esperado.valor, "\(esperado.id)")
            #expect(fijo.entraEnTopeTotal == esperado.entra, "\(esperado.id)")
        }
    }

    @Test func losIdsDeLosFijosNoSeRepiten() {
        let ids = DatosIniciales.fijos.map(\.id)
        #expect(Set(ids).count == ids.count)
    }

    @Test func laCuotaDelCelularEs120000EnElFijoYEnSuRegla() throws {
        let celular = try fijo("cuota-celular")
        #expect(celular.valor == 120_000)
        #expect(celular.regla.texto == "BILLETERA DIGITAL")
        #expect(celular.regla.monto == 120_000)
        #expect(celular.regla.coincide(comercio: "BILLETERA DIGITAL", monto: 120_000))
        #expect(!celular.regla.coincide(comercio: "BILLETERA DIGITAL", monto: 140_000))
    }

    @Test func laReglaDelArriendoCoincideConArrendamientosYSuMonto() throws {
        let regla = try fijo("arriendo").regla
        #expect(regla.coincide(comercio: "ARRENDAMIENTOS", monto: 1_500_000))
    }

    @Test func laReglaDeServiciosSoloMiraElTexto() throws {
        let servicios = try fijo("servicios")
        let regla = servicios.regla
        #expect(servicios.nombre == "Servicios públicos")
        #expect(regla.texto == "SERVICIOS PUBLICOS")
        #expect(regla.monto == nil)
        #expect(servicios.valor == 180_000)
        #expect(servicios.entraEnTopeTotal)
        #expect(regla.coincide(comercio: "SERVICIOS PUBLICOS", monto: 180_000))
        #expect(regla.coincide(comercio: "PAGO SERVICIOS PUBLICOS CIUDAD", monto: 310_000))   // la factura varía: el monto no importa
        #expect(!regla.coincide(comercio: nil, monto: 180_000))                  // el monto solo no basta
        #expect(!regla.coincide(comercio: "MAKRO", monto: 180_000))
    }

    @Test func laReglaDeInternetSoloMiraElTextoComoLaDeServicios() throws {
        // Internet subió a 130.000 y su factura puede volver a cambiar: se reconoce por el texto, no por el monto.
        let internet = try fijo("internet")
        let regla = internet.regla
        #expect(internet.nombre == "Internet hogar")
        #expect(regla.texto == "INTERNET HOGAR")
        #expect(regla.monto == nil)
        #expect(internet.valor == 130_000)
        #expect(internet.entraEnTopeTotal)
        #expect(regla.coincide(comercio: "INTERNET HOGAR", monto: 130_000))
        #expect(regla.coincide(comercio: "Internet hogar servicios", monto: 130_000))
        #expect(regla.coincide(comercio: "PAGO INTERNET HOGAR", monto: 110_000))   // el precio de antes
        #expect(regla.coincide(comercio: "PAGO INTERNET HOGAR", monto: 150_000))   // una subida futura
        #expect(!regla.coincide(comercio: nil, monto: 130_000))          // el monto solo no basta
        #expect(!regla.coincide(comercio: "MAKRO", monto: 130_000))
    }

    @Test func serviciosEInternetSonDosFijosQueSumanLoQueCuestanJuntos() throws {
        #expect(try fijo("servicios").valor + fijo("internet").valor == 180_000 + 130_000)
        #expect(DatosIniciales.fijos.filter { $0.id == "servicios" || $0.id == "internet" }.count == 2)
    }

    @Test func serviciosYInternetNoSeConfundenPorqueCadaUnoPideSuPropioTexto() {
        let reglas = DatosIniciales.fijos.map { (id: $0.id, regla: $0.regla) }
        // Las dos facturas tal como las escribe el banco.
        #expect(DetectorFijos.fijoPagado(por: "Servicios publicos p", monto: 138_200, reglas: reglas, yaPagados: []) == "servicios")
        #expect(DetectorFijos.fijoPagado(por: "Internet hogar servicios", monto: 130_000, reglas: reglas, yaPagados: []) == "internet")
        // Con uno ya pagado, el otro sigue reconociéndose.
        #expect(DetectorFijos.fijoPagado(por: "Internet hogar servicios", monto: 130_000, reglas: reglas, yaPagados: ["servicios"]) == "internet")
        #expect(DetectorFijos.fijoPagado(por: "Servicios publicos p", monto: 138_200, reglas: reglas, yaPagados: ["internet"]) == "servicios")
        // Y ninguna de las dos reglas reconoce la factura de la otra.
        let porId = Dictionary(uniqueKeysWithValues: reglas.map { ($0.id, $0.regla) })
        #expect(porId["servicios"]?.coincide(comercio: "Internet hogar servicios", monto: 130_000) == false)
        #expect(porId["internet"]?.coincide(comercio: "Servicios publicos p", monto: 138_200) == false)
    }

    @Test func laFacturaRealDeInternetDe130000MarcaInternet() {
        let reglas = DatosIniciales.fijos.map { (id: $0.id, regla: $0.regla) }
        #expect(DetectorFijos.fijoPagado(por: "Internet hogar servicios", monto: 130_000, reglas: reglas, yaPagados: []) == "internet")
    }

    @Test func laFacturaDelOperadorMovilNoMarcaNingunFijo() {
        // El pago al operador móvil de $ 58.900 fue de una sola vez: no hay un fijo para él.
        let reglas = DatosIniciales.fijos.map { (id: $0.id, regla: $0.regla) }
        #expect(DetectorFijos.fijoPagado(por: "OPERADOR MOVIL EJEMPLO S", monto: 58_900, reglas: reglas, yaPagados: []) == nil)
    }

    @Test func unCobroDe300000DeMakroNoMarcaNingunFijo() {
        let reglas = DatosIniciales.fijos.map { (id: $0.id, regla: $0.regla) }
        #expect(DetectorFijos.fijoPagado(por: "MAKRO", monto: 300_000, reglas: reglas, yaPagados: []) == nil)
    }

    @Test func unCobroDeServiciosDe310000MarcaServicios() {
        let reglas = DatosIniciales.fijos.map { (id: $0.id, regla: $0.regla) }
        #expect(DetectorFijos.fijoPagado(por: "SERVICIOS PUBLICOS", monto: 310_000, reglas: reglas, yaPagados: []) == "servicios")
    }

    @Test func unCobroDeInternetDe110000TambienMarcaInternet() {
        let reglas = DatosIniciales.fijos.map { (id: $0.id, regla: $0.regla) }
        #expect(DetectorFijos.fijoPagado(por: "INTERNET HOGAR", monto: 110_000, reglas: reglas, yaPagados: []) == "internet")
    }

    @Test func unaSubidaDePrecioDeSegurosEjemploSigueMarcandoSalud() {
        // 262.000 es 4,8 % más que 250.000: con la tolerancia de 10 % sigue siendo el plan de salud.
        let reglas = DatosIniciales.fijos.map { (id: $0.id, regla: $0.regla) }
        #expect(DetectorFijos.fijoPagado(por: "SEGUROS EJEMPLO", monto: 262_000, reglas: reglas, yaPagados: []) == "salud")
    }

    @Test func unCobroDeSegurosEjemploMuyDistintoNoMarcaNingunFijo() {
        // 300.000 está fuera del 10 % de 250.000 (y ningún otro fijo se llama SEGUROS EJEMPLO).
        let reglas = DatosIniciales.fijos.map { (id: $0.id, regla: $0.regla) }
        #expect(DetectorFijos.fijoPagado(por: "SEGUROS EJEMPLO", monto: 300_000, reglas: reglas, yaPagados: []) == nil)
    }

    @Test func laCooperativaSeReconoceSoloPorElTexto() throws {
        let regla = try fijo("cuota-prestamo").regla
        #expect(regla.coincide(comercio: "PAGO COOPERATIVA EJEMPLO", monto: 600_000))
        #expect(regla.coincide(comercio: "PAGO COOPERATIVA EJEMPLO", monto: 100_000))
        #expect(!regla.coincide(comercio: "EXITO", monto: 600_000))
    }

    @Test func segurosEjemploEsUnSoloFijoDeSalud() throws {
        // Seguros Ejemplo es un solo pago mensual (el plan de salud): el "seguro de vida" que sale en la factura es el
        // mismo cobro y no existe como fijo.
        #expect(DatosIniciales.fijos.contains { $0.id == "vida" } == false)
        #expect(DatosIniciales.fijos.filter { $0.regla.texto == "SEGUROS EJEMPLO" }.map(\.id) == ["salud"])
    }

    @Test func laReglaDeSaludReconoceLaFacturaConSuNombreCompleto() throws {
        let salud = try fijo("salud").regla
        // La factura llega a nombre de la aseguradora, no del plan.
        #expect(salud.coincide(comercio: "Seguros Ejemplo Vida S.A", monto: 250_000))
        #expect(salud.coincide(comercio: "SEGUROS EJEMPLO", monto: 250_000))
    }

    @Test func laReglaDeSaludAguantaUnaSubidaDePrecioDeHastaElDiezPorCiento() throws {
        let salud = try fijo("salud").regla
        #expect(salud.tolerancia == 0.10)
        #expect(salud.coincide(comercio: "SEGUROS EJEMPLO", monto: 275_000))   // +10 %, el borde
        #expect(salud.coincide(comercio: "SEGUROS EJEMPLO", monto: 225_000))   // −10 %, el borde
        #expect(!salud.coincide(comercio: "SEGUROS EJEMPLO", monto: 275_001))
        #expect(!salud.coincide(comercio: "SEGUROS EJEMPLO", monto: 224_999))
        #expect(!salud.coincide(comercio: "EXITO", monto: 250_000))
    }

    @Test func unCobroDeSegurosEjemploDe250000MarcaSalud() {
        let reglas = DatosIniciales.fijos.map { (id: $0.id, regla: $0.regla) }
        #expect(DetectorFijos.fijoPagado(por: "SEGUROS EJEMPLO", monto: 250_000, reglas: reglas, yaPagados: []) == "salud")
    }

    // MARK: préstamo a papá

    @Test func elPrestamoAPapaQuedaEn2500000TrasLosDosAbonos() {
        #expect(DatosIniciales.prestamos[0].saldo == 2_500_000)
    }

    @Test func losAbonosDePapaTienenSusFechasEnBogota() {
        let abonos = DatosIniciales.prestamos[0].abonos
        let calendario = Bogota.calendario
        let dias = abonos.map { calendario.dateComponents([.year, .month, .day], from: $0.fecha) }
        #expect(abonos.count == 2)
        #expect(dias.map(\.year) == [2026, 2026])
        #expect(dias.map(\.month) == [11, 11])
        #expect(dias.map(\.day) == [4, 25])
        #expect(abonos.map(\.valor) == [1_000_000, 500_000])
        #expect(abonos.map(\.como) == ["transferencia", "consignación"])
    }

    @Test func elSaldoDelPrestamoNuncaEsNegativo() {
        let pagado = PrestamoInicial(
            aQuien: "X", concepto: "Y", prestado: 100_000,
            abonos: [(fecha: Date(timeIntervalSince1970: 0), valor: 150_000, como: "transferencia")]
        )
        #expect(pagado.saldo == 0)
    }

    // MARK: patrimonio

    @Test func elPatrimonioConLaTasaPorDefectoDaLosTotalesEsperados() {
        // Incluye la moto (9.000.000) entre los activos.
        let p = DatosIniciales.patrimonio()
        #expect(p.activos == 38_795_000)
        #expect(p.deudas == 20_325_000)
        #expect(p.neto == 18_470_000)
    }

    @Test func sinBienesElPatrimonioDaLosTotalesDeAntes() {
        let p = DatosIniciales.patrimonio(bienes: [])
        #expect(p.activos == 29_795_000)
        #expect(p.deudas == 20_325_000)
        #expect(p.neto == 9_470_000)
    }

    @Test func elPatrimonioCambiaConLaTasaDelDolar() {
        // Con el dólar a 4.000 los US$ 1.100 de ahorro valen 4.400.000 y los US$ 500 de deuda, 2.000.000.
        let p = DatosIniciales.patrimonio(tasaUSD: 4_000)
        #expect(p.activos == 23_500_000 + 4_400_000 + 2_500_000 + 9_000_000)
        #expect(p.deudas == 18_600_000 + 2_000_000)
        #expect(p.neto == p.activos - p.deudas)
    }

    @Test func elPatrimonioSeCalculaSobreLosDatosQueSeLePasen() {
        let ahorros = [
            AhorroInicial(nombre: "Cuenta", moneda: "COP", saldo: 1_000_000, manual: false),
            AhorroInicial(nombre: "Dólares", moneda: "USD", saldo: 10_000, manual: true)   // US$ 100
        ]
        let creditos = [
            CreditoInicial(nombre: "Tarjeta", entidad: "Banco", tipo: .tarjeta, saldo: 300_000, saldoUSDCentavos: 5_000, cuota: 0)   // + US$ 50
        ]
        let prestamos = [
            PrestamoInicial(
                aQuien: "X", concepto: "Y", prestado: 500_000,
                abonos: [(fecha: Date(timeIntervalSince1970: 0), valor: 100_000, como: "transferencia")]
            )
        ]
        let bienes = [
            BienInicial(nombre: "Bicicleta", tipo: .vehiculo, valor: 700_000),
            BienInicial(nombre: "Lote", tipo: .inmueble, valor: 2_000_000)
        ]
        let p = DatosIniciales.patrimonio(
            ahorros: ahorros, creditos: creditos, prestamos: prestamos, bienes: bienes, tasaUSD: 4_000
        )
        #expect(p.activos == 1_000_000 + 400_000 + 400_000 + 700_000 + 2_000_000)
        #expect(p.deudas == 300_000 + 200_000)
        #expect(p.neto == 4_500_000 - 500_000)
    }

    @Test func sinDatosElPatrimonioEsCero() {
        let p = DatosIniciales.patrimonio(ahorros: [], creditos: [], prestamos: [], bienes: [])
        #expect(p.activos == 0)
        #expect(p.deudas == 0)
        #expect(p.neto == 0)
    }

    @Test func pasarSoloUnaListaDejaLasDemasConLosDatosIniciales() {
        let sinPrestamos = DatosIniciales.patrimonio(prestamos: [])
        let conTodo = DatosIniciales.patrimonio()
        #expect(sinPrestamos.activos == conTodo.activos - 2_500_000)
        #expect(sinPrestamos.deudas == conTodo.deudas)
    }

    // MARK: bienes

    @Test func losBienesInicialesSonLaMoto() {
        #expect(DatosIniciales.bienes == [BienInicial(nombre: "Moto", tipo: .vehiculo, valor: 9_000_000)])
    }

    @Test func losTiposDeBienEnOrden() {
        #expect(TipoBien.allCases == [.vehiculo, .inmueble, .otro])
        #expect(TipoBien.allCases.map(\.rawValue) == ["vehiculo", "inmueble", "otro"])
    }

    @Test func unBienSeGuardaYSeLeeIgual() throws {
        let original = BienInicial(nombre: "Lote", tipo: .inmueble, valor: 90_000_000)
        let copia = try JSONDecoder().decode(BienInicial.self, from: JSONEncoder().encode(original))
        #expect(copia == original)
    }

    @Test func unBienGuardadoConCamposDeMenosSeLeeConLosValoresPorDefecto() throws {
        let vacio = try JSONDecoder().decode(BienInicial.self, from: Data(#"{}"#.utf8))
        #expect(vacio == BienInicial(nombre: "", tipo: .otro, valor: 0))

        let parcial = try JSONDecoder().decode(BienInicial.self, from: Data(#"{"nombre":"Moto","valor":9000000}"#.utf8))
        #expect(parcial.nombre == "Moto")
        #expect(parcial.valor == 9_000_000)
        #expect(parcial.tipo == .otro)
    }

    @Test func unTipoDeBienDesconocidoSeLeeComoOtro() throws {
        let bien = try JSONDecoder().decode(BienInicial.self, from: Data(#"{"nombre":"Barco","tipo":"embarcacion","valor":5}"#.utf8))
        #expect(bien.tipo == .otro)
        #expect(bien.nombre == "Barco")
    }

    // MARK: plan y valores base

    @Test func elPlanTiene5PasosConSusImpactosMensuales() {
        #expect(DatosIniciales.pasos.count == 5)
        #expect(DatosIniciales.pasos.map(\.impactoMensual) == [600_000, 0, 700_000, 400_000, 1_300_000])
    }

    @Test func losTitulosDeLosPasosSonLosDelPlan() {
        #expect(DatosIniciales.pasos.map(\.titulo) == [
            "Pagar el crédito de la cooperativa con Nu",
            "Pagar los US$ 500 de la MasterCard con Nu",
            "Tope de $ 2.000.000 en tarjeta",
            "Tope de $ 1.000.000 en débito y efectivo",
            "Ahorro automático de $ 1.300.000 a Nu"
        ])
        #expect(DatosIniciales.pasos.allSatisfy { !$0.detalle.isEmpty })
    }

    @Test func elSalarioYLosTopesSonLosDelDiseno() {
        #expect(DatosIniciales.salario == 6_500_000)
        #expect(DatosIniciales.topes.tarjeta == 2_000_000)
        #expect(DatosIniciales.topes.debito == 1_000_000)
    }

    @Test func losAhorrosEnDolaresVanEnCentavos() throws {
        let usd = DatosIniciales.ahorros.filter { $0.moneda == "USD" }
        #expect(usd.map(\.saldo) == [80_000, 30_000])
        #expect(DatosIniciales.ahorros.filter { $0.moneda == "COP" }.count == 4)
        #expect(try #require(DatosIniciales.ahorros.first { $0.nombre == "Banco Uno" }).manual)
    }

    @Test func losCreditosTraenSusDatos() throws {
        let creditos = DatosIniciales.creditos
        #expect(creditos.count == 4)

        let master = try #require(creditos.first { $0.nombre.contains("9876") })
        #expect(master.tipo == .tarjeta)
        #expect(master.saldo == 3_800_000)
        #expect(master.saldoUSDCentavos == 50_000)
        #expect(master.cupo == 12_000_000)

        let cooperativa = try #require(creditos.first { $0.entidad == "Cooperativa Ejemplo" })
        #expect(cooperativa.tipo == .prestamo)
        #expect(cooperativa.saldo == 12_000_000)
        #expect(cooperativa.cuota == 446_000)
        #expect(cooperativa.tasaEA == 0.22)
        #expect(cooperativa.cuotasTotales == 36)
        #expect(cooperativa.cuotasPagadas == 0)

        let tienda = try #require(creditos.first { $0.nombre == "Tarjeta Tienda Ejemplo" })
        #expect(tienda.entidad == "Tienda Ejemplo")
        #expect(tienda.tipo == .tarjeta)
        #expect(tienda.saldo == 0)
        #expect(tienda.saldoUSDCentavos == 0)
        #expect(tienda.cuota == 0)
        #expect(tienda.cupo == nil)

        let celular = try #require(creditos.first { $0.tipo == .compraACuotas })
        #expect(celular.saldo == 2_800_000)
        #expect(celular.cuota == 120_000)
        #expect(celular.tasaEA == 0.24)
        #expect(celular.cuotasTotales == 36)
        #expect(celular.cuotasPagadas == 5)
        #expect(celular.diaPago == 3)
    }
}
