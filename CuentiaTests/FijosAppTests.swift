import CuentiaCore
import Foundation
import SwiftData
import Testing
@testable import Cuentia

@Suite @MainActor struct FijosAppTests {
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

    private func fecha(_ año: Int, _ mes: Int, _ dia: Int, hora: Int = 12) -> Date {
        Bogota.calendario.date(from: DateComponents(year: año, month: mes, day: dia, hour: hora))!
    }

    /// "Hoy" en estas pruebas: 6 de diciembre de 2026, en Bogotá.
    private var hoy: Date { fecha(2026, 12, 6) }

    private func fijo(_ id: String, en contexto: ModelContext) throws -> GastoFijo {
        try #require(try contexto.fetch(FetchDescriptor<GastoFijo>()).first { $0.id == id })
    }

    private func fijos(en contexto: ModelContext) throws -> [GastoFijo] {
        try contexto.fetch(FetchDescriptor<GastoFijo>(sortBy: [SortDescriptor(\.orden)]))
    }

    private func credito(_ nombre: String, en contexto: ModelContext) throws -> Credito {
        try #require(try contexto.fetch(FetchDescriptor<Credito>()).first { $0.nombre.hasPrefix(nombre) })
    }

    private func pagos(en contexto: ModelContext) throws -> [PagoFijo] {
        try contexto.fetch(FetchDescriptor<PagoFijo>())
    }

    /// Un movimiento ya guardado en el contexto, como queda después de `NuevoMovimientoView.guardar()`.
    private func movimiento(
        _ comercio: String, _ monto: Int, el dia: Date? = nil, clase: String = "gasto", en contexto: ModelContext
    ) throws -> Movimiento {
        let m = Movimiento()
        m.fecha = dia ?? hoy
        m.monto = monto
        m.comercioOriginal = comercio
        m.comercioMostrado = comercio
        m.claseRaw = clase
        contexto.insert(m)
        try contexto.save()
        return m
    }

    // MARK: Marcar a mano

    @Test func alternarMarcaYDesmarcaElArriendo() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let arriendo = try fijo("arriendo", en: contexto)
        #expect(!Tablero.estaPagado(arriendo, en: hoy))

        MarcadorFijos.alternar(arriendo, hoy: hoy, en: contexto)
        #expect(Tablero.estaPagado(arriendo, en: hoy))
        #expect(try pagos(en: contexto).count == 1)

        MarcadorFijos.alternar(arriendo, hoy: hoy, en: contexto)
        #expect(!Tablero.estaPagado(arriendo, en: hoy))
        #expect(try pagos(en: contexto).isEmpty)
    }

    @Test func alternarGuardaUnPagoManualConElValorDelFijo() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let arriendo = try fijo("arriendo", en: contexto)

        MarcadorFijos.alternar(arriendo, hoy: hoy, en: contexto)

        let pago = try #require(try pagos(en: contexto).first)
        #expect(pago.manual)
        #expect(pago.monto == 1_500_000)
        #expect(pago.mes == "2026-12")
        #expect(pago.fecha == hoy)
        #expect(pago.fijo?.id == "arriendo")
    }

    @Test func alternarSoloTocaElMesDeHoy() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let arriendo = try fijo("arriendo", en: contexto)
        let enero = fecha(2027, 1, 3)

        MarcadorFijos.alternar(arriendo, hoy: hoy, en: contexto)
        // En enero todavía no está pagado: marcarlo no borra el pago de diciembre.
        #expect(!Tablero.estaPagado(arriendo, en: enero))
        MarcadorFijos.alternar(arriendo, hoy: enero, en: contexto)
        #expect(try pagos(en: contexto).map(\.mes).sorted() == ["2026-12", "2027-01"])

        MarcadorFijos.alternar(arriendo, hoy: enero, en: contexto)
        #expect(try pagos(en: contexto).map(\.mes) == ["2026-12"])
        #expect(Tablero.estaPagado(arriendo, en: hoy))
    }

    @Test func alternarNoDejaPagosDeMasEnElMes() throws {
        // La base no impide dos pagos del mismo mes (por ejemplo, tras sincronizar dos teléfonos):
        // desmarcar los quita todos, para que el fijo no quede pagado por un pago repetido.
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let internet = try fijo("internet", en: contexto)
        for _ in 0..<2 {
            let pago = PagoFijo()
            pago.mes = "2026-12"
            pago.monto = internet.valor
            pago.fijo = internet
            contexto.insert(pago)
        }
        try contexto.save()

        MarcadorFijos.alternar(internet, hoy: hoy, en: contexto)

        #expect(!Tablero.estaPagado(internet, en: hoy))
        #expect(try pagos(en: contexto).isEmpty)
    }

    // MARK: Desmarcar un fijo que se reconoció solo

    @Test func desmarcarUnFijoReconocidoDevuelveElMovimientoAGasto() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let internet = try fijo("internet", en: contexto)
        let m = try movimiento("INTERNET HOGAR", 110_000, en: contexto)
        #expect(MarcadorFijos.detectar(m, fijos: try fijos(en: contexto), hoy: hoy, en: contexto)?.id == "internet")
        #expect(m.claseRaw == "gastoFijo")

        MarcadorFijos.alternar(internet, hoy: hoy, en: contexto)

        #expect(!Tablero.estaPagado(internet, en: hoy))
        #expect(m.claseRaw == "gasto")
        #expect(m.fijoID == nil)
        #expect(try pagos(en: contexto).isEmpty)
    }

    @Test func alDesmarcarElGastoVuelveAContarseEnInicio() throws {
        // Sin esto la plata desaparece de Inicio: un `gastoFijo` no cuenta como gasto y el fijo sin pagar tampoco.
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let internet = try fijo("internet", en: contexto)
        let m = try movimiento("INTERNET HOGAR", 110_000, en: contexto)
        func inicio() throws -> ResumenInicio {
            Tablero.resumen(
                movimientos: try contexto.fetch(FetchDescriptor<Movimiento>()),
                fijos: try fijos(en: contexto),
                categorias: try contexto.fetch(FetchDescriptor<CategoriaGuardada>()),
                topes: Topes(),
                hoy: hoy
            )
        }
        MarcadorFijos.detectar(m, fijos: try fijos(en: contexto), hoy: hoy, en: contexto)
        #expect(try inicio().gastado == 110_000)
        #expect(try inicio().debito == 0)

        MarcadorFijos.alternar(internet, hoy: hoy, en: contexto)

        #expect(try inicio().debito == 110_000)
        #expect(try inicio().gastado == 110_000)
    }

    @Test func desmarcarSoloDevuelveLosMovimientosDeEseFijoEnEseMes() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let lista = try fijos(en: contexto)
        let internet = try fijo("internet", en: contexto)
        let delInternet = try movimiento("INTERNET HOGAR", 110_000, en: contexto)
        let delServicios = try movimiento("SERVICIOS PUBLICOS", 192_500, en: contexto)
        MarcadorFijos.detectar(delInternet, fijos: lista, hoy: hoy, en: contexto)
        MarcadorFijos.detectar(delServicios, fijos: lista, hoy: hoy, en: contexto)
        // El Internet de noviembre también quedó como fijo, pero es de otro mes.
        let deNoviembre = try movimiento("INTERNET HOGAR", 110_000, el: fecha(2026, 11, 3), clase: "gastoFijo", en: contexto)
        deNoviembre.fijoID = "internet"
        try contexto.save()

        MarcadorFijos.alternar(internet, hoy: hoy, en: contexto)

        #expect(delInternet.claseRaw == "gasto")
        #expect(delInternet.fijoID == nil)
        #expect(delServicios.claseRaw == "gastoFijo")
        #expect(delServicios.fijoID == "servicios")
        #expect(deNoviembre.claseRaw == "gastoFijo")
        #expect(deNoviembre.fijoID == "internet")
    }

    @Test func marcarYDesmarcarAManoNoTocaUnGastoSuelto() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let internet = try fijo("internet", en: contexto)
        // Un cobro de Internet que no se reconoció (por ejemplo, otro monto) sigue siendo un gasto suelto.
        let suelto = try movimiento("INTERNET HOGAR", 55_000, en: contexto)
        MarcadorFijos.alternar(internet, hoy: hoy, en: contexto)

        MarcadorFijos.alternar(internet, hoy: hoy, en: contexto)

        #expect(suelto.claseRaw == "gasto")
        #expect(suelto.fijoID == nil)
    }

    @Test func volverAMarcarUnFijoDesmarcadoLoDejaComoPagoManual() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let internet = try fijo("internet", en: contexto)
        let m = try movimiento("INTERNET HOGAR", 110_000, en: contexto)
        MarcadorFijos.detectar(m, fijos: try fijos(en: contexto), hoy: hoy, en: contexto)
        MarcadorFijos.alternar(internet, hoy: hoy, en: contexto)

        MarcadorFijos.alternar(internet, hoy: hoy, en: contexto)

        #expect(Tablero.estaPagado(internet, en: hoy))
        #expect(try #require(try pagos(en: contexto).first).manual)
        #expect(m.claseRaw == "gasto")
    }

    // MARK: Soltar un fijo que un movimiento pagó

    @Test func soltarQuitaElPagoDelMesDelMovimientoYLoDevuelveAGasto() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let internet = try fijo("internet", en: contexto)
        let m = try movimiento("INTERNET HOGAR", 110_000, en: contexto)
        MarcadorFijos.detectar(m, fijos: try fijos(en: contexto), hoy: hoy, en: contexto)

        try MarcadorFijos.soltar(m, en: contexto)
        // `soltar` no guarda: lo hace quien la llama junto con el cambio que la motivó.
        try contexto.save()

        #expect(m.claseRaw == "gasto")
        #expect(m.fijoID == nil)
        #expect(!Tablero.estaPagado(internet, en: hoy))
        #expect(try pagos(en: contexto).isEmpty)
    }

    @Test func soltarNoTocaUnPagoAManoNiElDeOtroMes() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let internet = try fijo("internet", en: contexto)
        let enero = fecha(2027, 1, 3)
        // Un pago a mano de enero, un pago a mano de diciembre y el movimiento que "pagó" diciembre.
        MarcadorFijos.alternar(internet, hoy: enero, en: contexto)
        MarcadorFijos.alternar(internet, hoy: hoy, en: contexto)
        let m = try movimiento("INTERNET HOGAR", 110_000, clase: "gastoFijo", en: contexto)
        m.fijoID = "internet"

        try MarcadorFijos.soltar(m, en: contexto)
        try contexto.save()

        #expect(m.fijoID == nil)
        #expect(try pagos(en: contexto).map(\.mes).sorted() == ["2026-12", "2027-01"])
        #expect(try pagos(en: contexto).allSatisfy(\.manual))
    }

    @Test func soltarUnMovimientoQueNoPagoNingunFijoNoCambiaNada() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let m = try movimiento("MAKRO", 300_000, en: contexto)
        MarcadorFijos.alternar(try fijo("arriendo", en: contexto), hoy: hoy, en: contexto)

        try MarcadorFijos.soltar(m, en: contexto)

        #expect(m.claseRaw == "gasto")
        #expect(Tablero.estaPagado(try fijo("arriendo", en: contexto), en: hoy))
    }

    // MARK: Reconocer un movimiento como fijo

    @Test func laFacturaRealDeInternetMarcaElFijoConLoQueSeCobro() throws {
        // Internet se reconoce por el texto, como servicios públicos: la factura real fue de 130.000 y "Internet hogar servicios" la marca.
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let internet = try fijo("internet", en: contexto)
        let m = try movimiento("Internet hogar servicios", 130_000, en: contexto)

        let resultado = MarcadorFijos.detectar(m, fijos: try fijos(en: contexto), hoy: hoy, en: contexto)

        #expect(resultado?.id == "internet")
        #expect(m.claseRaw == "gastoFijo")
        #expect(m.fijoID == "internet")
        #expect(Tablero.estaPagado(internet, en: hoy))
        #expect(!Tablero.estaPagado(try fijo("servicios", en: contexto), en: hoy))
        let pago = try #require(try pagos(en: contexto).first)
        #expect(!pago.manual)
        #expect(pago.mes == "2026-12")
        #expect(pago.monto == 130_000)
        #expect(pago.fecha == m.fecha)
        #expect(pago.fijo?.id == "internet")
    }

    @Test func serviciosYInternetSeMarcanCadaUnoConSuFactura() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let lista = try fijos(en: contexto)
        let servicios = try movimiento("Servicios publicos p", 138_200, en: contexto)
        let internet = try movimiento("Internet hogar servicios", 130_000, en: contexto)

        #expect(MarcadorFijos.detectar(servicios, fijos: lista, hoy: hoy, en: contexto)?.id == "servicios")
        #expect(MarcadorFijos.detectar(internet, fijos: lista, hoy: hoy, en: contexto)?.id == "internet")
        #expect(try pagos(en: contexto).count == 2)
    }

    @Test func elPagoUnicoAlOperadorMovilNoMarcaNingunFijo() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let m = try movimiento("OPERADOR MOVIL EJEMPLO S", 58_900, en: contexto)

        #expect(MarcadorFijos.detectar(m, fijos: try fijos(en: contexto), hoy: hoy, en: contexto) == nil)
        #expect(m.claseRaw == "gasto")
    }

    @Test func unSegundoInternetDelMismoMesNoMarcaNada() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let lista = try fijos(en: contexto)
        let primero = try movimiento("INTERNET HOGAR", 110_000, en: contexto)
        #expect(MarcadorFijos.detectar(primero, fijos: lista, hoy: hoy, en: contexto)?.id == "internet")

        let segundo = try movimiento("INTERNET HOGAR", 110_000, en: contexto)
        let resultado = MarcadorFijos.detectar(segundo, fijos: lista, hoy: hoy, en: contexto)

        #expect(resultado == nil)
        #expect(segundo.claseRaw == "gasto")
        #expect(segundo.fijoID == nil)
        #expect(try pagos(en: contexto).count == 1)
    }

    @Test func unComercioQueNoEsFijoNoSeMarca() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let m = try movimiento("MAKRO", 300_000, en: contexto)

        let resultado = MarcadorFijos.detectar(m, fijos: try fijos(en: contexto), hoy: hoy, en: contexto)

        #expect(resultado == nil)
        #expect(m.claseRaw == "gasto")
        #expect(m.fijoID == nil)
        #expect(try pagos(en: contexto).isEmpty)
    }

    @Test func laFacturaDeSegurosEjemploMarcaSaludYSoloSalud() throws {
        // Seguros Ejemplo es un solo pago mensual (el plan de salud); no hay un fijo "vida".
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let m = try movimiento("Seguros Ejemplo Vida S.A", 250_000, en: contexto)

        let resultado = MarcadorFijos.detectar(m, fijos: try fijos(en: contexto), hoy: hoy, en: contexto)

        #expect(resultado?.id == "salud")
        #expect(try contexto.fetchCount(FetchDescriptor<GastoFijo>(predicate: #Predicate { $0.id == "vida" })) == 0)
    }

    @Test func unaSubidaDePrecioDeSegurosEjemploSigueMarcandoSalud() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let m = try movimiento("SEGUROS EJEMPLO", 265_000, en: contexto)

        let resultado = MarcadorFijos.detectar(m, fijos: try fijos(en: contexto), hoy: hoy, en: contexto)

        #expect(resultado?.id == "salud")
        let pago = try #require(try pagos(en: contexto).first)
        #expect(pago.monto == 265_000)
    }

    @Test func laFacturaDeServiciosQuedaConLoQueSeCobro() throws {
        // Servicios públicos se reconoce solo por el texto: el cobro real no es el valor aproximado del fijo.
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let m = try movimiento("PAGO SERVICIOS PUBLICOS", 192_500, en: contexto)

        let resultado = MarcadorFijos.detectar(m, fijos: try fijos(en: contexto), hoy: hoy, en: contexto)

        #expect(resultado?.id == "servicios")
        let pago = try #require(try pagos(en: contexto).first)
        #expect(pago.monto == 192_500)
    }

    @Test func sinNombreDelBancoSeUsaElNombreMostrado() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let m = try movimiento("", 110_000, en: contexto)
        m.comercioMostrado = "Internet hogar"

        let resultado = MarcadorFijos.detectar(m, fijos: try fijos(en: contexto), hoy: hoy, en: contexto)

        #expect(resultado?.id == "internet")
    }

    @Test func soloUnGastoPuedePagarUnFijo() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let lista = try fijos(en: contexto)

        for clase in ["ingreso", "entreCuentas", "prestamo", "noEsMio", "gastoFijo"] {
            let m = try movimiento("INTERNET HOGAR", 110_000, clase: clase, en: contexto)
            #expect(MarcadorFijos.detectar(m, fijos: lista, hoy: hoy, en: contexto) == nil, "clase \(clase)")
            #expect(m.claseRaw == clase)
        }
        #expect(try pagos(en: contexto).isEmpty)
    }

    @Test func unMovimientoDeOtroMesNoMarcaElFijoDeEsteMes() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let m = try movimiento("INTERNET HOGAR", 110_000, el: fecha(2026, 11, 28), en: contexto)

        let resultado = MarcadorFijos.detectar(m, fijos: try fijos(en: contexto), hoy: hoy, en: contexto)

        #expect(resultado == nil)
        #expect(m.claseRaw == "gasto")
        #expect(try pagos(en: contexto).isEmpty)
    }

    @Test func elMesSeCuentaEnBogotaNoEnUTC() throws {
        // 1 de diciembre 21:00 en Bogotá ya es 2 de diciembre en UTC: sigue siendo diciembre.
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let noche = fecha(2026, 12, 1, hora: 21)
        let m = try movimiento("INTERNET HOGAR", 110_000, el: noche, en: contexto)

        #expect(MarcadorFijos.detectar(m, fijos: try fijos(en: contexto), hoy: noche, en: contexto)?.id == "internet")
        #expect(try pagos(en: contexto).first?.mes == "2026-12")
    }

    // MARK: Adoptar un pago marcado a mano (al importar)

    private func inicio(_ contexto: ModelContext) throws -> ResumenInicio {
        Tablero.resumen(
            movimientos: try contexto.fetch(FetchDescriptor<Movimiento>()),
            fijos: try fijos(en: contexto),
            categorias: try contexto.fetch(FetchDescriptor<CategoriaGuardada>()),
            topes: Topes(),
            hoy: hoy
        )
    }

    @Test func conAdoptarElCobroRealTomaElLugarDelPagoMarcadoAMano() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let servicios = try fijo("servicios", en: contexto)
        MarcadorFijos.alternar(servicios, hoy: hoy, en: contexto)   // a mano, con el valor del fijo: 180.000
        let m = try movimiento("Servicios publicos p", 138_200, el: fecha(2026, 12, 1, hora: 11), en: contexto)

        let resultado = MarcadorFijos.detectar(
            m, fijos: try fijos(en: contexto), hoy: hoy, adoptandoPagosAMano: true, en: contexto
        )

        #expect(resultado?.id == "servicios")
        #expect(m.claseRaw == "gastoFijo")
        #expect(m.fijoID == "servicios")
        let pago = try #require(try pagos(en: contexto).first)
        #expect(try pagos(en: contexto).count == 1)
        #expect(!pago.manual)
        #expect(pago.monto == 138_200)
        #expect(pago.fecha == m.fecha)
        #expect(pago.fijo?.id == "servicios")
        // Inicio cuenta lo cobrado una sola vez y el movimiento no suma aparte.
        let r = try inicio(contexto)
        #expect(r.gastado == 138_200)
        #expect(r.debito == 0)
    }

    @Test func sinAdoptarUnFijoMarcadoAManoNoSeMarcaOtraVezComoSiempre() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        MarcadorFijos.alternar(try fijo("servicios", en: contexto), hoy: hoy, en: contexto)
        let m = try movimiento("Servicios publicos p", 138_200, en: contexto)

        let resultado = MarcadorFijos.detectar(m, fijos: try fijos(en: contexto), hoy: hoy, en: contexto)

        #expect(resultado == nil)
        #expect(m.claseRaw == "gasto")
        #expect(try #require(try pagos(en: contexto).first).manual)
    }

    @Test func trasAdoptarUnSegundoCobroIgualQuedaComoGasto() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        MarcadorFijos.alternar(try fijo("servicios", en: contexto), hoy: hoy, en: contexto)
        let primero = try movimiento("Servicios publicos p", 138_200, en: contexto)
        let segundo = try movimiento("Servicios publicos p", 150_000, en: contexto)
        let lista = try fijos(en: contexto)

        #expect(MarcadorFijos.detectar(primero, fijos: lista, hoy: hoy, adoptandoPagosAMano: true, en: contexto)?.id == "servicios")
        #expect(MarcadorFijos.detectar(segundo, fijos: lista, hoy: hoy, adoptandoPagosAMano: true, en: contexto) == nil)

        #expect(segundo.claseRaw == "gasto")
        #expect(try pagos(en: contexto).count == 1)
    }

    @Test func desmarcarUnFijoAdoptadoDevuelveElMovimientoAGasto() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let servicios = try fijo("servicios", en: contexto)
        MarcadorFijos.alternar(servicios, hoy: hoy, en: contexto)
        let m = try movimiento("Servicios publicos p", 138_200, en: contexto)
        MarcadorFijos.detectar(m, fijos: try fijos(en: contexto), hoy: hoy, adoptandoPagosAMano: true, en: contexto)

        MarcadorFijos.alternar(servicios, hoy: hoy, en: contexto)

        #expect(!Tablero.estaPagado(servicios, en: hoy))
        #expect(m.claseRaw == "gasto")
        #expect(m.fijoID == nil)
        #expect(try pagos(en: contexto).isEmpty)
        #expect(try inicio(contexto).debito == 138_200)
    }

    @Test func alAdoptarNoSeTocaUnPagoDeOtroMes() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let servicios = try fijo("servicios", en: contexto)
        MarcadorFijos.alternar(servicios, hoy: fecha(2026, 11, 10), en: contexto)   // noviembre, a mano
        let m = try movimiento("Servicios publicos p", 138_200, en: contexto)

        let resultado = MarcadorFijos.detectar(
            m, fijos: try fijos(en: contexto), hoy: hoy, adoptandoPagosAMano: true, en: contexto
        )

        // El de noviembre queda intacto; el de diciembre es un pago nuevo.
        #expect(resultado?.id == "servicios")
        let todos = try pagos(en: contexto).sorted { $0.mes < $1.mes }
        #expect(todos.map(\.mes) == ["2026-11", "2026-12"])
        #expect(todos[0].manual)
        #expect(!todos[1].manual)
    }

    // MARK: Resumen de la pantalla Fijos

    @Test func sinPagosTodoFaltaPorPagar() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext

        let r = ResumenFijos.calcular(try fijos(en: contexto), hoy: hoy)

        #expect(r.pagados == 0)
        #expect(r.total == 6)
        #expect(r.montoPagado == 0)
        #expect(r.montoPendiente == 2_780_000)
        #expect(r.fraccion == 0)
    }

    @Test func elResumenSigueLosPagosDelMes() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let lista = try fijos(en: contexto)
        MarcadorFijos.alternar(try fijo("arriendo", en: contexto), hoy: hoy, en: contexto)
        let servicios = try movimiento("SERVICIOS PUBLICOS", 192_500, en: contexto)
        _ = MarcadorFijos.detectar(servicios, fijos: lista, hoy: hoy, en: contexto)

        let r = ResumenFijos.calcular(lista, hoy: hoy)

        #expect(r.pagados == 2)
        #expect(r.total == 6)
        // Lo pagado es lo que de verdad se cobró; lo que falta, el valor de los fijos sin pagar.
        #expect(r.montoPagado == 1_500_000 + 192_500)
        #expect(r.montoPendiente == 2_780_000 - 1_500_000 - 180_000)
        #expect(r.fraccion == 2.0 / 6.0)
    }

    @Test func elResumenIgnoraLosPagosDeOtrosMeses() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        MarcadorFijos.alternar(try fijo("arriendo", en: contexto), hoy: fecha(2026, 11, 5), en: contexto)

        let r = ResumenFijos.calcular(try fijos(en: contexto), hoy: hoy)

        #expect(r.pagados == 0)
        #expect(r.montoPagado == 0)
    }

    @Test func sinFijosElResumenEstaVacio() {
        let r = ResumenFijos.calcular([], hoy: hoy)

        #expect(r == ResumenFijos(pagados: 0, total: 0, montoPagado: 0, montoPendiente: 0))
        #expect(r.fraccion == 0)
    }

    @Test func elTextoDelPagoDiceCuandoYComoSePago() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let lista = try fijos(en: contexto)
        let arriendo = try fijo("arriendo", en: contexto)
        let internet = try fijo("internet", en: contexto)
        let celular = try fijo("cuota-celular", en: contexto)
        celular.dia = 3
        MarcadorFijos.alternar(arriendo, hoy: hoy, en: contexto)
        let m = try movimiento("INTERNET HOGAR", 110_000, el: fecha(2026, 12, 4), en: contexto)
        _ = MarcadorFijos.detectar(m, fijos: lista, hoy: hoy, en: contexto)

        #expect(TextosFijos.detalle(arriendo, hoy: hoy) == "Pagado 6 dic · a mano")
        #expect(TextosFijos.detalle(internet, hoy: hoy) == "Pagado 4 dic · automático")
        #expect(TextosFijos.detalle(celular, hoy: hoy) == "Pendiente · día 3")
        #expect(TextosFijos.detalle(try fijo("servicios", en: contexto), hoy: hoy) == "Pendiente")
    }

    // MARK: Créditos

    @Test func laDeudaTotalYLasCuotasSalenDeLosCreditosIniciales() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let creditos = try contexto.fetch(FetchDescriptor<Credito>())

        let r = ResumenCreditos.calcular(creditos)

        #expect(r.deudaTotal == 20_325_000)
        #expect(r.cuotasDelMes == 446_000 + 120_000)
        // Las dos tarjetas no tienen cuota.
        #expect(creditos.filter { $0.tipo == .tarjeta }.allSatisfy { $0.cuota == 0 })
    }

    @Test func losDolaresSeConvierenConLaTasaQueSePide() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let mastercard = try credito("MasterCard", en: contexto)

        // US$ 500 a 4.000 son $ 2.000.000.
        #expect(ResumenCreditos.deuda(de: mastercard, tasaUSD: 4_000) == 3_800_000 + 2_000_000)
        #expect(ResumenCreditos.deuda(de: mastercard) == 3_800_000 + 1_725_000)
        #expect(ResumenCreditos.calcular([mastercard], tasaUSD: 4_000).deudaTotal == 3_800_000 + 2_000_000)
    }

    @Test func sinCreditosNoHayDeudaNiCuotas() {
        #expect(ResumenCreditos.calcular([]) == ResumenCreditos(deudaTotal: 0, cuotasDelMes: 0))
    }

    @Test func laTasaVaConDosDecimalesYComa() {
        #expect(TextosCreditos.tasa(0.2273) == "22,73 % EA")
        #expect(TextosCreditos.tasa(0.2540) == "25,40 % EA")
        #expect(TextosCreditos.tasa(0.05) == "5,00 % EA")
        #expect(TextosCreditos.tasa(0.0) == "0,00 % EA")
    }

    @Test func losDolaresSeEscribenConCentavosSoloSiLosHay() {
        #expect(TextosCreditos.dolares(50_000) == "US$ 500")
        #expect(TextosCreditos.dolares(50_050) == "US$ 500,50")
        #expect(TextosCreditos.dolares(123_405) == "US$ 1.234,05")
        #expect(TextosCreditos.dolares(0) == "US$ 0")
    }

    @Test func elSaldoDeLaMasterCardLlevaLosDolares() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext

        #expect(TextosCreditos.saldo(try credito("MasterCard", en: contexto)) == "$ 3.800.000 + US$ 500")
        #expect(TextosCreditos.saldo(try credito("Cooperativa Ejemplo", en: contexto)) == "$ 12.000.000")

        let soloDolares = Credito()
        soloDolares.saldoUSDCentavos = 12_000
        #expect(TextosCreditos.saldo(soloDolares) == "US$ 120")
    }

    @Test func soloUnaTarjetaEnCeroEstaSinDeuda() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext

        #expect(TextosCreditos.sinDeuda(try credito("Tarjeta Tienda", en: contexto)))
        #expect(!TextosCreditos.sinDeuda(try credito("MasterCard", en: contexto)))
        #expect(!TextosCreditos.sinDeuda(try credito("Cooperativa Ejemplo", en: contexto)))

        // Una tarjeta con solo dólares sí tiene deuda.
        let soloDolares = Credito()
        soloDolares.tipo = .tarjeta
        soloDolares.saldoUSDCentavos = 100
        #expect(!TextosCreditos.sinDeuda(soloDolares))
    }

    @Test func laLineaDeLaCuotaTraeCuotaDiaYTasa() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext

        #expect(
            TextosCreditos.cuota(try credito("Cooperativa Ejemplo", en: contexto)) == "Cuota $ 446.000 · 22,00 % EA"
        )
        #expect(
            TextosCreditos.cuota(try credito("Billetera Digital", en: contexto)) == "Cuota $ 120.000 · día 3 · 24,00 % EA"
        )
        // Las tarjetas no tienen cuota ni tasa: no hay línea.
        #expect(TextosCreditos.cuota(try credito("MasterCard", en: contexto)) == nil)
        #expect(TextosCreditos.cuota(try credito("Tarjeta Tienda", en: contexto)) == nil)
    }

    @Test func elAvanceDiceLasCuotasPagadasOLasPendientes() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext

        // Cooperativa: ninguna pagada, así que son las 36 pendientes y la barra va vacía.
        let cooperativa = try #require(TextosCreditos.avance(try credito("Cooperativa Ejemplo", en: contexto)))
        #expect(cooperativa.texto == "36 cuotas pendientes")
        #expect(cooperativa.pagadas == 0)
        #expect(cooperativa.totales == 36)

        let celular = try #require(TextosCreditos.avance(try credito("Billetera Digital", en: contexto)))
        #expect(celular.texto == "5 de 36 cuotas")
        #expect(celular.pagadas == 5)
        #expect(celular.totales == 36)

        // Sin plazo conocido no hay avance.
        #expect(TextosCreditos.avance(try credito("MasterCard", en: contexto)) == nil)
    }

    @Test func elAvanceTratalosCasosBorde() {
        let sinContar = Credito()
        sinContar.cuotasTotales = 1
        #expect(TextosCreditos.avance(sinContar)?.texto == "1 cuota pendiente")

        let sinPagadas = Credito()
        sinPagadas.cuotasTotales = 12
        sinPagadas.cuotasPagadas = nil
        #expect(TextosCreditos.avance(sinPagadas)?.texto == "12 cuotas pendientes")

        let terminado = Credito()
        terminado.cuotasTotales = 12
        terminado.cuotasPagadas = 12
        #expect(TextosCreditos.avance(terminado)?.texto == "12 de 12 cuotas")

        // Pagadas de más no pasan del total; un plazo de 0 no es un plazo.
        let demas = Credito()
        demas.cuotasTotales = 12
        demas.cuotasPagadas = 15
        #expect(TextosCreditos.avance(demas)?.pagadas == 12)
        let sinPlazo = Credito()
        sinPlazo.cuotasTotales = 0
        #expect(TextosCreditos.avance(sinPlazo) == nil)
    }

    @Test func elSubtituloJuntaLaEntidadYElTipo() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext

        #expect(TextosCreditos.subtitulo(try credito("Cooperativa Ejemplo", en: contexto)) == "Cooperativa Ejemplo · Préstamo")
        #expect(
            TextosCreditos.subtitulo(try credito("MasterCard", en: contexto)) == "Banco Uno · Tarjeta de crédito"
        )
        #expect(TextosCreditos.subtitulo(try credito("Billetera Digital", en: contexto)) == "Billetera Digital · Compra a cuotas")

        let sinEntidad = Credito()
        sinEntidad.tipo = .prestamo
        #expect(TextosCreditos.subtitulo(sinEntidad) == "Préstamo")
    }

    @Test func elTipoSeEscribeEnEspanol() {
        #expect(TextosCreditos.tipo(.prestamo) == "Préstamo")
        #expect(TextosCreditos.tipo(.tarjeta) == "Tarjeta de crédito")
        #expect(TextosCreditos.tipo(.compraACuotas) == "Compra a cuotas")
    }
}
