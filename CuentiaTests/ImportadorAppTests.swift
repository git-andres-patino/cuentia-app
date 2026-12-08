import CuentiaCore
import Foundation
import SwiftData
import Testing
@testable import Cuentia

@Suite @MainActor struct ImportadorAppTests {
    /// Cada prueba crea su propio contenedor en memoria, sembrado, y lo mantiene hasta el final de la prueba.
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

    /// "Hoy" en estas pruebas: el día después del último aviso.
    private var hoy: Date { fecha(2026, 12, 7) }

    private func movimientos(en contexto: ModelContext) throws -> [Movimiento] {
        try contexto.fetch(FetchDescriptor<Movimiento>(sortBy: [SortDescriptor(\.fecha)]))
    }

    private func fijo(_ id: String, en contexto: ModelContext) throws -> GastoFijo {
        try #require(try contexto.fetch(FetchDescriptor<GastoFijo>()).first { $0.id == id })
    }

    private func movimiento(_ comercio: String, monto: Int, en contexto: ModelContext) throws -> Movimiento {
        try #require(try movimientos(en: contexto).first { $0.comercioOriginal.contains(comercio) && $0.monto == monto })
    }

    private func resumenDeInicio(_ contexto: ModelContext) throws -> ResumenInicio {
        let topes = try #require(try contexto.fetch(FetchDescriptor<Preferencias>()).first).topes
        return Tablero.resumen(
            movimientos: try movimientos(en: contexto),
            fijos: try contexto.fetch(FetchDescriptor<GastoFijo>(sortBy: [SortDescriptor(\.orden)])),
            categorias: try contexto.fetch(FetchDescriptor<CategoriaGuardada>()),
            topes: topes,
            hoy: hoy
        )
    }

    // MARK: Los 45 avisos de ejemplo

    @Test func losAvisosDeEjemploSonLos45DelArchivo() {
        #expect(AvisosDeEjemplo.avisos.count == 45)
        #expect(AvisosDeEjemplo.avisos.allSatisfy { $0.fecha != nil })
    }

    @Test func importarLos45AvisosGuardaTodosYNoDejaNingunoSinLeer() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext

        let resumen = try ImportadorApp.importar(AvisosDeEjemplo.avisos, en: contexto)

        #expect(resumen.guardados == 45)
        #expect(resumen.repetidos == 0)
        #expect(resumen.ignorados == 0)
        #expect(resumen.noLeidos.isEmpty)
        #expect(try movimientos(en: contexto).count == 45)
    }

    @Test func todoLoImportadoQuedaConFuenteCorreoYSinRevisar() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext

        try ImportadorApp.importar(AvisosDeEjemplo.avisos, en: contexto)

        let todos = try movimientos(en: contexto)
        #expect(todos.allSatisfy { $0.fuenteRaw == "correo" })
        #expect(todos.allSatisfy { !$0.porRevisar })
        #expect(todos.allSatisfy { !$0.comercioMostrado.isEmpty && $0.comercioMostrado == $0.comercioOriginal })
    }

    @Test func elArriendoQuedaMarcadoComoFijoPagado() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext

        let resumen = try ImportadorApp.importar(AvisosDeEjemplo.avisos, en: contexto)

        let arriendo = try fijo("arriendo", en: contexto)
        #expect(Tablero.estaPagado(arriendo, en: hoy))
        let pago = try #require(MarcadorFijos.pago(de: arriendo, en: hoy))
        #expect(pago.monto == 1_500_000)
        #expect(!pago.manual)
        #expect(pago.fecha == fecha(2026, 12, 1, hora: 16).addingTimeInterval(10 * 60))   // 1 dic, 16:10 en Bogotá
        let m = try movimiento("Arrendamientos", monto: 1_500_000, en: contexto)
        #expect(m.clase == .gastoFijo)
        #expect(m.fijoID == "arriendo")
        #expect(resumen.fijosMarcados.contains("Arriendo"))
    }

    @Test func serviciosSeMarcaConLoQueDeVerdadSeCobro() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext

        try ImportadorApp.importar(AvisosDeEjemplo.avisos, en: contexto)

        let servicios = try fijo("servicios", en: contexto)
        let pago = try #require(MarcadorFijos.pago(de: servicios, en: hoy))
        #expect(pago.monto == 138_200)
        #expect(try movimiento("Servicios", monto: 138_200, en: contexto).clase == .gastoFijo)
    }

    @Test func internetSeMarcaPorSuTextoYGuardaLoQueDeVerdadSeCobro() throws {
        // La factura de Internet cambia cada mes: la regla pide solo el texto y el pago guarda el monto del correo (130.000).
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext

        let resumen = try ImportadorApp.importar(AvisosDeEjemplo.avisos, en: contexto)

        let internet = try fijo("internet", en: contexto)
        #expect(Tablero.estaPagado(internet, en: hoy))
        #expect(try #require(MarcadorFijos.pago(de: internet, en: hoy)).monto == 130_000)
        #expect(try movimiento("Internet hogar", monto: 130_000, en: contexto).clase == .gastoFijo)
        // En el orden en que se pagaron: servicios públicos 10:25, Internet 10:26 y el arriendo 16:10 del 1 de diciembre.
        #expect(resumen.fijosMarcados == ["Servicios públicos", "Internet hogar", "Arriendo"])
        // La cuota del celular y la de la cooperativa no aparecen en los avisos: siguen pendientes.
        #expect(!Tablero.estaPagado(try fijo("cuota-celular", en: contexto), en: hoy))
        #expect(!Tablero.estaPagado(try fijo("cuota-prestamo", en: contexto), en: hoy))
    }

    @Test func elPagoUnicoAlOperadorMovilEsUnGastoNormalYNoUnFijo() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext

        try ImportadorApp.importar(AvisosDeEjemplo.avisos, en: contexto)

        let operador = try movimiento("OPERADOR MOVIL", monto: 58_900, en: contexto)
        #expect(operador.clase == .gasto)
        #expect(operador.fijoID == nil)
        #expect(operador.medio == .debito)
    }

    @Test func laTransferenciaALaPropiaCuentaEsEntreCuentasYNoCuentaComoGasto() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext

        try ImportadorApp.importar(AvisosDeEjemplo.avisos, en: contexto)

        let propia = try movimiento("JUAN PEREZ", monto: 1_500_000, en: contexto)
        #expect(propia.clase == .entreCuentas)
        #expect(propia.medio == .transferencia)
        #expect(propia.cuenta == "1234")
    }

    @Test func elSalarioYLasTransferenciasRecibidasSonIngresos() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext

        try ImportadorApp.importar(AvisosDeEjemplo.avisos, en: contexto)

        let salario = try movimiento("EMPRESA EJEMPLO", monto: 6_500_000, en: contexto)
        #expect(salario.clase == .ingreso)
        #expect(salario.comercioOriginal == "Recibido de EMPRESA EJEMPLO SAS")
        #expect(salario.categoriaID == "otros")
        let recibida = try movimiento("PEDRO RAMIREZ", monto: 118_000, en: contexto)
        #expect(recibida.clase == .ingreso)
        let ingresos = try movimientos(en: contexto).filter { $0.clase == .ingreso }
        #expect(ingresos.count == 2)
    }

    @Test func lasComprasConTarjetaSonCreditoYLosPagosDeLaCuentaSonDebito() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext

        try ImportadorApp.importar(AvisosDeEjemplo.avisos, en: contexto)

        let todos = try movimientos(en: contexto)
        #expect(todos.filter { $0.medio == .credito }.allSatisfy { $0.cuenta == "9876" })
        #expect(todos.filter { $0.medio == .credito }.count == 19)
        #expect(todos.filter { $0.comercioOriginal == "Pago QR" }.count == 7)
        #expect(todos.filter { $0.comercioOriginal == "Pago QR" }.allSatisfy { $0.medio == .debito && $0.cuenta == "1234" })
    }

    @Test func lasCategoriasSalenDeLasReglasYUnaFacturaSinReglaEsDeServicios() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext

        try ImportadorApp.importar(AvisosDeEjemplo.avisos, en: contexto)

        #expect(try movimiento("EXITO CENTRO", monto: 97_640, en: contexto).categoriaID == "mercado")
        #expect(try movimiento("Netflix", monto: 39_900, en: contexto).categoriaID == "suscripciones")
        #expect(try movimiento("Rappi", monto: 47_300, en: contexto).categoriaID == "domicilios")
        #expect(try movimiento("PUMA", monto: 1_186_400, en: contexto).categoriaID == "ropa")
        #expect(try movimiento("OPERADOR MOVIL", monto: 58_900, en: contexto).categoriaID == "servicios")
        // Todas las categorías que se guardan existen en la lista de la persona.
        let ids = Set(try contexto.fetch(FetchDescriptor<CategoriaGuardada>()).map(\.id))
        #expect(try movimientos(en: contexto).allSatisfy { ids.contains($0.categoriaID) })
    }

    @Test func inicioDespuesDeImportarCuentaLaTarjetaElDebitoYLosFijos() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext

        try ImportadorApp.importar(AvisosDeEjemplo.avisos, en: contexto)

        let r = try resumenDeInicio(contexto)
        // Tarjeta: las compras con la T.Cred del ciclo (1 al 30 de dic). Las del 29 y 30 de nov son del ciclo anterior.
        #expect(r.tarjeta == 2_131_730)
        // Débito: lo que salió de la cuenta en diciembre sin contar los fijos (arriendo, servicios públicos y Internet), lo que pasó a la
        // cuenta propia ni las entradas.
        #expect(r.debito == 791_350)
        #expect(r.fijosPagados == 3)
        #expect(r.fijosTotal == 6)
        // Lo gastado suma la tarjeta, el débito y lo que de verdad se pagó de los fijos del tope:
        // 1.500.000 (arriendo) + 138.200 (servicios públicos) + 130.000 (Internet).
        #expect(r.gastado == 2_131_730 + 791_350 + 1_500_000 + 138_200 + 130_000)
    }

    // MARK: Sin duplicar

    @Test func importarDeNuevoElMismoArchivoNoAgregaNada() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        try ImportadorApp.importar(AvisosDeEjemplo.avisos, en: contexto)
        let pagosAntes = try contexto.fetchCount(FetchDescriptor<PagoFijo>())
        let antes = try resumenDeInicio(contexto)

        let segundo = try ImportadorApp.importar(AvisosDeEjemplo.avisos, en: contexto)

        #expect(segundo.guardados == 0)
        #expect(segundo.repetidos == 45)
        #expect(segundo.noLeidos.isEmpty)
        #expect(segundo.fijosMarcados.isEmpty)
        #expect(try movimientos(en: contexto).count == 45)
        #expect(try contexto.fetchCount(FetchDescriptor<PagoFijo>()) == pagosAntes)
        #expect(try resumenDeInicio(contexto) == antes)
    }

    @Test func ningunGastoQuedaDuplicado() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext

        try ImportadorApp.importar(AvisosDeEjemplo.avisos, en: contexto)
        try ImportadorApp.importar(AvisosDeEjemplo.avisos, en: contexto)

        let todos = try movimientos(en: contexto)
        let llaves = todos.map { "\($0.cuenta ?? "-")|\($0.monto)|\($0.fecha.timeIntervalSince1970)" }
        #expect(Set(llaves).count == todos.count)
    }

    @Test func unRangoQueSeSolapaSoloAgregaLoQueFalta() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let avisos = AvisosDeEjemplo.avisos
        try ImportadorApp.importar(Array(avisos[0..<30]), en: contexto)

        let resumen = try ImportadorApp.importar(Array(avisos[15..<45]), en: contexto)

        #expect(resumen.guardados == 15)
        #expect(resumen.repetidos == 15)
        #expect(try movimientos(en: contexto).count == 45)
    }

    @Test func unMovimientoEscritoALaManoSinCuentaNoSeConfundeConUnAviso() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let manual = Movimiento()
        manual.fecha = fecha(2026, 12, 5, hora: 18)
        manual.monto = 1_186_400
        manual.comercioOriginal = "Puma"
        manual.comercioMostrado = "Puma"
        contexto.insert(manual)
        try contexto.save()

        let resumen = try ImportadorApp.importar(AvisosDeEjemplo.avisos, en: contexto)

        #expect(resumen.guardados == 45)
    }

    @Test func dosComprasIgualesDeMontoYDeComercioDistintoSeguidasSeGuardanLasDos() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let a = "Bancolombia: Compraste COP17.500,00 en EL KIOSKO con tu T.Cred *9876, el 30/11/2026 a las 13:43."
        let b = "Bancolombia: Compraste COP17.500,00 en PANADERIA CENTRAL con tu T.Cred *9876, el 30/11/2026 a las 13:47."

        let resumen = try ImportadorApp.importar([a, b].map { AvisoCorreo(fecha: nil, texto: $0) }, en: contexto)

        #expect(resumen.guardados == 2)
        #expect(resumen.repetidos == 0)
        // Y al importar de nuevo, las dos ya estaban.
        let otra = try ImportadorApp.importar([a, b].map { AvisoCorreo(fecha: nil, texto: $0) }, en: contexto)
        #expect(otra.guardados == 0)
        #expect(otra.repetidos == 2)
    }

    @Test func laEntradaDeUnoMismoSeGuardaEntreCuentasYNoCuentaComoIngreso() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let deMiMismo = "Bancolombia: Recibiste una transferencia por $1500000 de JUAN PEREZ en tu cuenta **1234, el 04/12/2026 a las 09:44."

        try ImportadorApp.importar([AvisoCorreo(fecha: nil, texto: deMiMismo)], en: contexto)

        let m = try movimiento("Recibido de JUAN PEREZ", monto: 1_500_000, en: contexto)
        #expect(m.clase == .entreCuentas)
        #expect(m.categoriaID == "otros")
    }

    @Test func laEntradaDeUnoMismoNoSeConfundeConLaSalidaDelMismoMonto() throws {
        // La salida a la propia cuenta (09:42) ya está guardada; la entrada (09:44, mismo monto y cuenta) es otra cosa.
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        try ImportadorApp.importar(AvisosDeEjemplo.avisos, en: contexto)
        let deMiMismo = "Bancolombia: Recibiste una transferencia por $1500000 de JUAN PEREZ en tu cuenta **1234, el 04/12/2026 a las 09:44."

        let plan = try ImportadorApp.planear([AvisoCorreo(fecha: nil, texto: deMiMismo)], en: contexto)

        #expect(plan.nuevos.count == 1)
        #expect(plan.repetidos.isEmpty)
        // Y una vez guardada, volver a verla sí es repetido.
        try ImportadorApp.importar([AvisoCorreo(fecha: nil, texto: deMiMismo)], en: contexto)
        let otra = try ImportadorApp.planear([AvisoCorreo(fecha: nil, texto: deMiMismo)], en: contexto)
        #expect(otra.nuevos.isEmpty)
        #expect(otra.repetidos.count == 1)
    }

    @Test func laVistaPreviaListaLosRepetidos() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let avisos = AvisosDeEjemplo.avisos
        try ImportadorApp.importar(Array(avisos[0..<10]), en: contexto)

        let plan = try ImportadorApp.planear(Array(avisos[5..<15]), en: contexto)

        #expect(plan.repetidos.count == 5)
        #expect(plan.nuevos.count == 5)
        #expect(plan.repetidos.allSatisfy { !$0.comercio.isEmpty && $0.monto > 0 })
    }

    // MARK: Ignorados y no leídos

    @Test func losAvisosQueNoSonMovimientosSeIgnoranYLosDesconocidosSeDevuelven() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let apagado = "Bancolombia: Apagaste tu tarjeta credito *9876 el 05/12/2026 09:55."
        let noExitosa = "Notificación Transaccional Bancolombia: tu compra en RAPPI por COP47.300,00 no fue exitosa."
        let raro = "Bancolombia: Retiraste $200000 del cajero el 05/12/2026 a las 09:14."
        let correo = fecha(2026, 12, 6)
        let avisos = [apagado, noExitosa, raro].map { AvisoCorreo(fecha: correo, texto: $0) } + AvisosDeEjemplo.avisos

        let resumen = try ImportadorApp.importar(avisos, en: contexto)

        #expect(resumen.ignorados == 2)
        #expect(resumen.noLeidos.map(\.texto) == [raro])
        #expect(resumen.guardados == 45)
        #expect(try movimientos(en: contexto).count == 45)
    }

    @Test func sinFechaEnElTextoSeUsaLaDelCorreo() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let correo = fecha(2026, 12, 5, hora: 15)
        let sinFecha = "Bancolombia: Compraste COP54.300,00 en Restaurante Plaza con tu T.Cred *9876, el 31/02/2026 a las 14:45."

        try ImportadorApp.importar([AvisoCorreo(fecha: correo, texto: sinFecha)], en: contexto)

        let m = try #require(try movimientos(en: contexto).first)
        #expect(m.fecha == correo)
        #expect(m.monto == 54_300)
    }

    // MARK: La vista previa no guarda nada

    @Test func planearNoGuardaNadaYDiceLoQueSeGuardaria() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext

        let plan = try ImportadorApp.planear(AvisosDeEjemplo.avisos, en: contexto)

        #expect(plan.nuevos.count == 45)
        #expect(plan.repetidos.isEmpty && plan.ignorados.isEmpty && plan.noLeidos.isEmpty)
        #expect(try movimientos(en: contexto).isEmpty)
        #expect(try contexto.fetchCount(FetchDescriptor<PagoFijo>()) == 0)
    }

    @Test func despuesDeImportarLaVistaPreviaDiceQueTodoYaEstaba() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        try ImportadorApp.importar(AvisosDeEjemplo.avisos, en: contexto)

        let plan = try ImportadorApp.planear(AvisosDeEjemplo.avisos, en: contexto)

        #expect(plan.nuevos.isEmpty)
        #expect(plan.repetidos.count == 45)
    }

    // MARK: Alias de la persona y fijos ya pagados

    @Test func unAliasDeLaPersonaPonePrimeroElNombreRealYLaCategoria() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        Clasificador.recordar(
            comercioOriginal: "CAFE DEL PARQUE", nombreReal: "Café del Parque Real", categoriaID: "domicilios", en: contexto
        )
        try contexto.save()

        try ImportadorApp.importar(AvisosDeEjemplo.avisos, en: contexto)

        let m = try movimiento("PARQUE", monto: 38_700, en: contexto)
        #expect(m.comercioOriginal == "CAFE DEL PARQUE")
        #expect(m.comercioMostrado == "Café del Parque Real")
        #expect(m.categoriaID == "domicilios")   // sin el alias sería "cafe" (CAFE)
    }

    @Test func unAliasConUnaCategoriaQueYaNoExisteCaeEnOtros() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        Clasificador.recordar(comercioOriginal: "SUPERMERCADO CENTRAL", nombreReal: "Supermercado Central", categoriaID: "borrada", en: contexto)
        try contexto.save()

        try ImportadorApp.importar(AvisosDeEjemplo.avisos, en: contexto)

        #expect(try movimiento("SUPERMERCADO CENTRAL", monto: 31_850, en: contexto).categoriaID == "otros")
    }

    @Test func unFijoMarcadoALaManoAdoptaElPagoRealYNoSeCuentaDosVeces() throws {
        // La persona marcó el arriendo a mano (con el valor del fijo) y después llega el aviso con el pago real: el
        // movimiento pasa a ser el pago del fijo, en lugar de contarse otra vez como gasto.
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        MarcadorFijos.alternar(try fijo("arriendo", en: contexto), hoy: fecha(2026, 12, 3), en: contexto)
        MarcadorFijos.alternar(try fijo("internet", en: contexto), hoy: fecha(2026, 12, 3), en: contexto)
        #expect(try #require(MarcadorFijos.pago(de: try fijo("internet", en: contexto), en: hoy)).monto == 130_000)

        let resumen = try ImportadorApp.importar(AvisosDeEjemplo.avisos, en: contexto)

        // El arriendo: un solo pago del mes, ahora automático, con la fecha de la plata que salió de verdad.
        let arriendo = try fijo("arriendo", en: contexto)
        #expect(MarcadorFijos.pagos(de: arriendo, en: hoy).count == 1)
        let pago = try #require(MarcadorFijos.pago(de: arriendo, en: hoy))
        #expect(!pago.manual)
        #expect(pago.monto == 1_500_000)
        #expect(pago.fecha == fecha(2026, 12, 1, hora: 16).addingTimeInterval(10 * 60))
        let m = try movimiento("Arrendamientos", monto: 1_500_000, en: contexto)
        #expect(m.clase == .gastoFijo)
        #expect(m.fijoID == "arriendo")
        #expect(resumen.fijosMarcados.contains("Arriendo"))
        // Internet: el pago a mano (130.000) toma el monto real del aviso (el mismo, aquí) y también queda automático.
        let internet = try #require(MarcadorFijos.pago(de: try fijo("internet", en: contexto), en: hoy))
        #expect(!internet.manual)
        #expect(MarcadorFijos.pagos(de: try fijo("internet", en: contexto), en: hoy).count == 1)
        // Inicio cuenta la plata una sola vez: lo mismo que sin el pago a mano.
        let r = try resumenDeInicio(contexto)
        #expect(r.fijosPagados == 3)
        #expect(r.debito == 791_350)
        #expect(r.gastado == 2_131_730 + 791_350 + 1_500_000 + 138_200 + 130_000)
    }

    @Test func elPagoAManoTomaElMontoRealCuandoNoEsElDelFijo() throws {
        // Servicios públicos se marcó a mano con su valor de referencia (180.000); el aviso trae lo que de verdad se cobró (138.200).
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        MarcadorFijos.alternar(try fijo("servicios", en: contexto), hoy: fecha(2026, 12, 3), en: contexto)

        try ImportadorApp.importar(AvisosDeEjemplo.avisos, en: contexto)

        let servicios = try fijo("servicios", en: contexto)
        #expect(MarcadorFijos.pagos(de: servicios, en: hoy).count == 1)
        let pago = try #require(MarcadorFijos.pago(de: servicios, en: hoy))
        #expect(!pago.manual)
        #expect(pago.monto == 138_200)
        #expect(try movimiento("Servicios", monto: 138_200, en: contexto).clase == .gastoFijo)
        let r = try resumenDeInicio(contexto)
        #expect(r.gastado == 2_131_730 + 791_350 + 1_500_000 + 138_200 + 130_000)
    }

    @Test func unFijoYaMarcadoPorUnAvisoNoSeMarcaOtraVez() throws {
        // Si el pago ya es automático, un segundo cobro igual es un gasto normal.
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let segundo = "Bancolombia: Pagaste $150000.00 a Servicios publicos p desde tu producto *1234 el 05/12/2026 10:25."
        try ImportadorApp.importar(AvisosDeEjemplo.avisos, en: contexto)

        let resumen = try ImportadorApp.importar([AvisoCorreo(fecha: nil, texto: segundo)], en: contexto)

        #expect(resumen.guardados == 1)
        #expect(resumen.fijosMarcados.isEmpty)
        #expect(MarcadorFijos.pagos(de: try fijo("servicios", en: contexto), en: hoy).count == 1)
        #expect(try movimiento("Servicios", monto: 150_000, en: contexto).clase == .gasto)
    }

    @Test func losMovimientosDeNoviembreNoMarcanFijosDeDiciembre() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let serviciosDeNoviembre = "Bancolombia: Pagaste $150000.00 a Servicios publicos p desde tu producto *1234 el 20/11/2026 09:14."

        let resumen = try ImportadorApp.importar([AvisoCorreo(fecha: nil, texto: serviciosDeNoviembre)], en: contexto)

        // Marca el fijo en su mes (noviembre), no en diciembre.
        let servicios = try fijo("servicios", en: contexto)
        #expect(!Tablero.estaPagado(servicios, en: hoy))
        #expect(Tablero.estaPagado(servicios, en: fecha(2026, 11, 20)))
        #expect(resumen.fijosMarcados == ["Servicios públicos"])
    }

    // MARK: La hora del aviso

    @Test func elMovimientoImportadoCopiaSiLaHoraEsLaDelTexto() {
        func importable(horaExacta: Bool) -> MovimientoImportable {
            MovimientoImportable(
                fecha: fecha(2026, 12, 6, hora: 10), monto: 38_700, comercio: "TIENDA DE PRUEBA", medio: .credito,
                cuenta: "*9876", clase: .gasto, categoria: .otros, textoOriginal: "aviso", camposConDato: 3,
                horaExacta: horaExacta
            )
        }

        let conHora = Movimiento.importado(importable(horaExacta: true), categorias: [], alias: [])
        let sinHora = Movimiento.importado(importable(horaExacta: false), categorias: [], alias: [])

        #expect(conHora.horaExacta == true)
        #expect(sinHora.horaExacta == false)
    }
}
