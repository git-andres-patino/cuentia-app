import Foundation
import Testing
@testable import CuentiaCore

@Suite struct ImportadorTests {
    // MARK: Avisos de ejemplo (nombres, llaves y cuentas inventados; *1234 y *9876 son las cuentas del usuario)

    let compraCredito = "Bancolombia: Compraste COP97.640,00 en EXITO CENTRO con tu T.Cred *9876, el 03/12/2026 a las 13:52."
    let compraAsociada = "Bancolombia: Compraste COP39.900,00 en Netflix.com, el 30/11/2026 a las 05:11. Esta compra esta asociada a T.Cred *9876."
    let pagoQR = "Bancolombia: JUAN CARLOS PEREZ GOMEZ pagaste $15500.00 por codigo QR desde tu cuenta *1234 a la llave 9000000004 el 30/11/2026 a las 19:29."
    let factura = "Bancolombia: Pagaste $58900.00 a OPERADOR MOVIL EJEMPLO S desde tu producto 1234 el 30/11/2026 08:05:13."
    let servicios = "Bancolombia: Pagaste $138200.00 a Servicios publicos p desde tu producto *1234 el 01/12/2026 10:25."
    let aOtraPersona = "Bancolombia: JUAN, transferiste $25000.00 a la llave 9000000006 desde tu cuenta *1234 a MARTA LOPEZ DIAZ el 02/12/26 a las 12:09."
    let aMiCuenta = "Bancolombia: JUAN, transferiste $1500000.00 a la llave 9000000009 desde tu cuenta *1234 a JUAN PEREZ el 04/12/26 a las 09:42."
    let aUnaCuenta = "Bancolombia: Transferiste $148700 desde tu cuenta *1234 a la cuenta *10000000001 el 01/12/2026 a las 16:12."
    let salario = "Bancolombia: Recibiste un pago por $6500000.00 de EMPRESA EJEMPLO SAS a tu cuenta AHORROS, el 09:26 a las 01/12/2026."
    let recibida = "Bancolombia: Recibiste una transferencia por $118000 de PEDRO RAMIREZ en tu cuenta **1234, el 03/12/2026 a las 10:39."
    let apagado = "Bancolombia: Apagaste tu tarjeta credito *9876 el 05/12/2026 09:55."
    let noExitosa = "Notificación Transaccional Bancolombia: tu compra en RAPPI por COP47.300,00 no fue exitosa. Intenta de nuevo."

    /// El correo llega unos segundos después de la compra.
    private func aviso(_ texto: String, correo: Date? = nil) -> AvisoCorreo {
        AvisoCorreo(fecha: correo ?? fechaBogota(2026, 12, 6, 12, 0), texto: texto)
    }

    private func plan(_ textos: [String], existentes: [HuellaGuardada] = []) -> PlanDeImportacion {
        Importador.planear(textos.map { aviso($0) }, existentes: existentes)
    }

    // MARK: Una compra con tarjeta

    @Test func unaCompraConTarjetaDeCreditoEsUnGastoNuevo() throws {
        let nuevo = try #require(plan([compraCredito]).nuevos.first)
        #expect(nuevo.fecha == fechaBogota(2026, 12, 3, 13, 52))
        #expect(nuevo.monto == 97_640)
        #expect(nuevo.comercio == "EXITO CENTRO")
        #expect(nuevo.medio == .credito)
        #expect(nuevo.cuenta == "9876")
        #expect(nuevo.clase == .gasto)
        #expect(nuevo.categoria == .mercado)
        #expect(nuevo.textoOriginal == compraCredito)
    }

    @Test func laCompraAsociadaTambienEsUnGastoConSuCategoria() throws {
        let nuevo = try #require(plan([compraAsociada]).nuevos.first)
        #expect(nuevo.comercio == "Netflix.com")
        #expect(nuevo.categoria == .suscripciones)
        #expect(nuevo.fecha == fechaBogota(2026, 11, 30, 5, 11))
    }

    @Test func unAliasDelUsuarioGanaSobreLasReglasDeCategoria() throws {
        let categorizador = Categorizador(alias: ["EXITO CENTRO": .comida])
        let resultado = Importador.planear([aviso(compraCredito)], categorizador: categorizador)
        #expect(resultado.nuevos.first?.categoria == .comida)
    }

    // MARK: Pagos desde la cuenta

    @Test func unPagoConQRSaleDeLaCuentaDeDebitoComoPagoQR() throws {
        let nuevo = try #require(plan([pagoQR]).nuevos.first)
        #expect(nuevo.comercio == "Pago QR")
        #expect(nuevo.monto == 15_500)
        #expect(nuevo.medio == .debito)
        #expect(nuevo.cuenta == "1234")
        #expect(nuevo.clase == .gasto)
        #expect(nuevo.categoria == .otros)
        #expect(nuevo.fecha == fechaBogota(2026, 11, 30, 19, 29))
    }

    @Test func elPagoDeUnaFacturaTomaElNombreYSinReglaVaAServicios() throws {
        let nuevo = try #require(plan([factura]).nuevos.first)
        #expect(nuevo.comercio == "OPERADOR MOVIL EJEMPLO S")
        #expect(nuevo.medio == .debito)
        #expect(nuevo.cuenta == "1234")
        #expect(nuevo.clase == .gasto)
        // Ninguna regla de categoría la reconoce, pero pagar una factura es pagar un servicio.
        #expect(nuevo.categoria == .servicios)
        #expect(nuevo.fecha == fechaBogota(2026, 11, 30, 8, 5))
    }

    @Test func laCategoriaDeUnaFacturaQueUnaReglaReconoceNoSeCambiaAServicios() throws {
        let velez = "Bancolombia: Pagaste $289450.00 a Cueros Velez SAS desde tu producto 1234 el 01/12/2026 15:16:31."
        #expect(try #require(plan([velez]).nuevos.first).categoria == .ropa)
    }

    @Test func unAliasTambienGanaSobreServiciosEnUnaFactura() throws {
        let categorizador = Categorizador(alias: ["OPERADOR MOVIL EJEMPLO S": .hogar])
        let resultado = Importador.planear([aviso(factura)], categorizador: categorizador)
        #expect(resultado.nuevos.first?.categoria == .hogar)
    }

    // MARK: Transferencias

    @Test func unaTransferenciaAOtraPersonaEsUnGastoPorTransferencia() throws {
        let nuevo = try #require(plan([aOtraPersona]).nuevos.first)
        #expect(nuevo.comercio == "Transferencia a MARTA LOPEZ DIAZ")
        #expect(nuevo.monto == 25_000)
        #expect(nuevo.medio == .transferencia)
        #expect(nuevo.cuenta == "1234")
        #expect(nuevo.clase == .gasto)
        #expect(nuevo.categoria == .otros)
    }

    @Test func unaTransferenciaAUnaCuentaMuestraSoloSusUltimosCuatroDigitos() throws {
        let nuevo = try #require(plan([aUnaCuenta]).nuevos.first)
        #expect(nuevo.comercio == "Transferencia a la cuenta *0001")
        #expect(nuevo.clase == .gasto)
        #expect(nuevo.medio == .transferencia)
        #expect(!nuevo.comercio.contains("10000000001"))
    }

    @Test func laTransferenciaALaPropiaCuentaEsEntreCuentas() throws {
        let nuevo = try #require(plan([aMiCuenta]).nuevos.first)
        #expect(nuevo.clase == .entreCuentas)
        #expect(nuevo.monto == 1_500_000)
        #expect(nuevo.comercio == "Transferencia a JUAN PEREZ")
    }

    @Test func unaLlaveGuardadaComoPropiaTambienHaceEntreCuentas() throws {
        let propias = CuentasPropias(nombres: [], llaves: ["9000000006"])
        let resultado = Importador.planear([aviso(aOtraPersona)], cuentasPropias: propias)
        #expect(resultado.nuevos.first?.clase == .entreCuentas)
    }

    // MARK: Entradas

    @Test func elSalarioEsUnIngresoNoUnGasto() throws {
        let nuevo = try #require(plan([salario]).nuevos.first)
        #expect(nuevo.clase == .ingreso)
        #expect(nuevo.monto == 6_500_000)
        #expect(nuevo.comercio == "Recibido de EMPRESA EJEMPLO SAS")
        #expect(nuevo.cuenta == "AHORROS")
        #expect(nuevo.categoria == .otros)
        #expect(nuevo.fecha == fechaBogota(2026, 12, 1, 9, 26))
    }

    @Test func unaTransferenciaRecibidaEsUnIngreso() throws {
        let nuevo = try #require(plan([recibida]).nuevos.first)
        #expect(nuevo.clase == .ingreso)
        #expect(nuevo.monto == 118_000)
        #expect(nuevo.comercio == "Recibido de PEDRO RAMIREZ")
        #expect(nuevo.cuenta == "1234")
    }

    @Test func unaEntradaDeMiMismoEsEntreCuentasNoIngreso() throws {
        // La plata que llega de una cuenta propia (por ejemplo, de otra billetera a Bancolombia) no es un ingreso nuevo.
        let deMiMismo = "Bancolombia: Recibiste una transferencia por $1500000 de JUAN PEREZ en tu cuenta **1234, el 04/12/2026 a las 09:44."
        let nuevo = try #require(plan([deMiMismo]).nuevos.first)
        #expect(nuevo.clase == .entreCuentas)
        #expect(nuevo.esEntrada)
        #expect(nuevo.monto == 1_500_000)
        #expect(nuevo.comercio == "Recibido de JUAN PEREZ")
    }

    @Test func unaEntradaDeUnaPersonaOUnaEmpresaSigueSiendoIngreso() throws {
        let nuevo = try #require(plan([recibida]).nuevos.first)
        #expect(nuevo.clase == .ingreso)
        #expect(nuevo.esEntrada)
    }

    @Test func unaEntradaDeUnaCuentaPropiaGuardadaPorSuNombreTambienEsEntreCuentas() throws {
        let propias = CuentasPropias(nombres: ["PEDRO RAMIREZ"], llaves: [])
        let resultado = Importador.planear([aviso(recibida)], cuentasPropias: propias)
        #expect(resultado.nuevos.first?.clase == .entreCuentas)
    }

    @Test func laEntradaDeMiMismoYLaSalidaAMiCuentaNoSeConfundenAunqueSeanDelMismoMonto() throws {
        let entraDeMiCuenta = "Bancolombia: Recibiste una transferencia por $1500000 de JUAN PEREZ en tu cuenta **1234, el 04/12/2026 a las 09:44."
        let salida = try #require(plan([aMiCuenta]).nuevos.first)
        #expect(salida.clase == .entreCuentas)
        #expect(!salida.esEntrada)
        let resultado = plan([entraDeMiCuenta], existentes: [huella(de: salida)])
        #expect(resultado.nuevos.count == 1)
        #expect(resultado.repetidos.isEmpty)
    }

    @Test func unMovimientoGuardadoComoEntradaPropiaSeReconoceAunSinSuDireccion() {
        // En la base la dirección no se guarda: el nombre "Recibido de …" y la clase la dicen.
        #expect(Importador.esEntradaGuardada(clase: .ingreso, comercio: "Recibido de PEDRO RAMIREZ"))
        #expect(Importador.esEntradaGuardada(clase: .entreCuentas, comercio: "Recibido de JUAN PEREZ"))
        #expect(!Importador.esEntradaGuardada(clase: .entreCuentas, comercio: "Transferencia a JUAN PEREZ"))
        #expect(!Importador.esEntradaGuardada(clase: .gasto, comercio: "Recibido de alguien"))
    }

    // MARK: Lo que no se guarda

    @Test func encenderApagarYComprasNoExitosasSeIgnoran() {
        let resultado = plan([apagado, noExitosa])
        #expect(resultado.nuevos.isEmpty)
        #expect(resultado.ignorados.map(\.texto) == [apagado, noExitosa])
        #expect(resultado.noLeidos.isEmpty)
    }

    @Test func loQueNoSeEntiendeQuedaComoNoLeidoConSuTexto() {
        let raro = "Bancolombia: Retiraste $200000 del cajero el 05/12/2026 a las 09:14."
        let resultado = plan([raro, compraCredito])
        #expect(resultado.noLeidos.map(\.texto) == [raro])
        #expect(resultado.nuevos.count == 1)
    }

    // MARK: La fecha

    @Test func sinFechaLegibleEnElTextoSeUsaLaDelCorreo() throws {
        let sinFecha = "Bancolombia: Compraste COP54.300,00 en Restaurante Plaza con tu T.Cred *9876, el 31/02/2026 a las 14:45."
        let correo = fechaBogota(2026, 12, 5, 15, 32)
        let resultado = Importador.planear([AvisoCorreo(fecha: correo, texto: sinFecha)])
        let nuevo = try #require(resultado.nuevos.first)
        #expect(nuevo.fecha == correo)
        #expect(nuevo.monto == 54_300)
    }

    @Test func avisoSinHoraUsaLaDelCorreoYNoEsExacto() throws {
        let sinHora = "Bancolombia: Compraste COP54.300,00 en Restaurante Plaza con tu T.Cred *9876, el 31/02/2026 a las 14:45."
        let correo = fechaBogota(2026, 12, 5, 15, 32)
        let resultado = Importador.planear([AvisoCorreo(fecha: correo, texto: sinHora)])
        #expect(resultado.nuevos.count == 1)
        #expect(resultado.nuevos[0].fecha == correo)
        #expect(resultado.nuevos[0].horaExacta == false)
        #expect(resultado.nuevos[0].huella.horaExacta == false)
    }

    @Test func laHoraDelTextoEsExactaAunqueElCorreoTraigaOtra() throws {
        let correo = fechaBogota(2026, 12, 10, 9, 0)
        let resultado = Importador.planear([AvisoCorreo(fecha: correo, texto: compraCredito)])
        #expect(resultado.nuevos[0].horaExacta)
        #expect(resultado.nuevos[0].huella.horaExacta)
    }

    @Test func laFechaDelTextoGanaSobreLaDelCorreo() throws {
        let correo = fechaBogota(2026, 12, 10, 9, 0)
        let resultado = Importador.planear([AvisoCorreo(fecha: correo, texto: compraCredito)])
        #expect(resultado.nuevos.first?.fecha == fechaBogota(2026, 12, 3, 13, 52))
    }

    @Test func sinFechaEnElTextoNiEnElCorreoNoSePuedeGuardar() {
        let sinFecha = "Bancolombia: Compraste COP54.300,00 en Restaurante Plaza con tu T.Cred *9876, el 31/02/2026 a las 14:45."
        let resultado = Importador.planear([AvisoCorreo(fecha: nil, texto: sinFecha)])
        #expect(resultado.nuevos.isEmpty)
        #expect(resultado.noLeidos.map(\.texto) == [sinFecha])
    }

    // MARK: Sin duplicar

    private func huella(de movimiento: MovimientoImportable) -> HuellaGuardada {
        HuellaGuardada(huella: movimiento.huella, esIngreso: movimiento.esEntrada)
    }

    @Test func loQueYaEstabaEnLaBaseEsRepetido() throws {
        let primera = plan([compraCredito, factura, salario])
        let existentes = primera.nuevos.map(huella(de:))

        let segunda = plan([compraCredito, factura, salario], existentes: existentes)

        #expect(segunda.nuevos.isEmpty)
        #expect(segunda.repetidos.count == 3)
    }

    @Test func importarDosVecesElMismoArchivoNoAgregaNada() {
        let textos = [compraCredito, compraAsociada, pagoQR, factura, servicios, aOtraPersona, aMiCuenta, aUnaCuenta, salario, recibida]
        let primera = plan(textos)
        #expect(primera.nuevos.count == textos.count)

        let segunda = plan(textos, existentes: primera.nuevos.map(huella(de:)))
        #expect(segunda.nuevos.isEmpty)
        #expect(segunda.repetidos.count == textos.count)
    }

    @Test func unRangoQueSeSolapaSoloAgregaLoNuevo() {
        let viejo = plan([compraCredito, compraAsociada])
        let solapado = plan([compraAsociada, compraCredito, pagoQR], existentes: viejo.nuevos.map(huella(de:)))
        #expect(solapado.nuevos.map(\.comercio) == ["Pago QR"])
        #expect(solapado.repetidos.count == 2)
    }

    @Test func elMismoAvisoDosVecesEnElArchivoSoloCuentaUna() {
        let resultado = plan([compraCredito, compraCredito])
        #expect(resultado.nuevos.count == 1)
        #expect(resultado.repetidos.count == 1)
    }

    // En una misma lista (todos los avisos vienen del correo) dos avisos solo son el mismo si dicen lo mismo:
    // la misma tarjeta, el mismo monto, el mismo comercio y el mismo minuto. Dos compras distintas e iguales de
    // monto, a pocos minutos, son dos compras.

    @Test func dosComprasDelMismoMontoDeComerciosDistintosSeguidasSonDos() {
        let enUnaTienda = "Bancolombia: Compraste COP17.500,00 en EL KIOSKO con tu T.Cred *9876, el 30/11/2026 a las 13:43."
        let enOtra = "Bancolombia: Compraste COP17.500,00 en PANADERIA CENTRAL con tu T.Cred *9876, el 30/11/2026 a las 13:47."
        let resultado = plan([enUnaTienda, enOtra])
        #expect(resultado.nuevos.count == 2)
        #expect(resultado.repetidos.isEmpty)
    }

    @Test func dosComprasIgualesEnElMismoComercioAMinutosDistintosSonDos() {
        let primera = "Bancolombia: Compraste COP17.500,00 en EL KIOSKO con tu T.Cred *9876, el 30/11/2026 a las 13:43."
        let segunda = "Bancolombia: Compraste COP17.500,00 en EL KIOSKO con tu T.Cred *9876, el 30/11/2026 a las 13:48."
        let resultado = plan([primera, segunda])
        #expect(resultado.nuevos.count == 2)
        #expect(resultado.repetidos.isEmpty)
    }

    @Test func dosPagosConQRDelMismoMontoALlavesDistintasSonDos() {
        let uno = "Bancolombia: JUAN CARLOS PEREZ GOMEZ pagaste $5000.00 por codigo QR desde tu cuenta *1234 a la llave 9000000001 el 02/12/2026 a las 10:56."
        let otro = "Bancolombia: JUAN CARLOS PEREZ GOMEZ pagaste $5000.00 por codigo QR desde tu cuenta *1234 a la llave 9000000002 el 02/12/2026 a las 10:56."
        let resultado = plan([uno, otro])
        #expect(resultado.nuevos.count == 2)
        #expect(resultado.repetidos.isEmpty)
    }

    @Test func elMismoAvisoConOtroEspaciadoSigueSiendoElMismo() {
        let igual = compraCredito.replacingOccurrences(of: "EXITO CENTRO", with: "EXITO  CENTRO")
        let resultado = plan([compraCredito, igual])
        #expect(resultado.nuevos.count == 1)
        #expect(resultado.repetidos.count == 1)
    }

    @Test func frenteAloGuardadoSiSigueElCriterioTolerante() throws {
        // Lo ya guardado se compara con la tolerancia de siempre: misma tarjeta y monto a 10 minutos o menos.
        let guardada = try #require(plan([compraCredito]).nuevos.first)
        let otroComercioAlMinuto = "Bancolombia: Compraste COP97.640,00 en OTRO LUGAR con tu T.Cred *9876, el 03/12/2026 a las 13:54."
        let resultado = plan([otroComercioAlMinuto], existentes: [huella(de: guardada)])
        #expect(resultado.repetidos.count == 1)
        #expect(resultado.nuevos.isEmpty)
    }

    @Test func elMismoAvisoQueLlegaTresHorasDespuesEsRepetido() throws {
        // Lo que cuenta es la hora del texto, no la de llegada: el correo y el SMS de una compra dicen lo mismo.
        let primero = Importador.planear([AvisoCorreo(fecha: fechaBogota(2026, 12, 5, 15, 32), texto: compraCredito)])
        let guardadas = primero.nuevos.map(huella(de:))
        let tresHorasDespues = AvisoCorreo(fecha: fechaBogota(2026, 12, 5, 18, 32), texto: compraCredito)
        let segundo = Importador.planear([tresHorasDespues], existentes: guardadas)
        #expect(segundo.repetidos.count == 1)
        #expect(segundo.nuevos.isEmpty)
    }

    // MARK: Con qué guardado coincide

    private func unaCompra(
        monto: Pesos = 24_800, cuenta: String? = "9876", esEntrada: Bool = false, exacta: Bool = true,
        a hora: (Int, Int) = (15, 31)
    ) -> MovimientoImportable {
        MovimientoImportable(
            fecha: fechaBogota(2026, 12, 5, hora.0, hora.1), monto: monto, comercio: "CAFE DEL PARQUE", medio: .credito,
            cuenta: cuenta, clase: esEntrada ? .ingreso : .gasto, categoria: .cafe,
            textoOriginal: "texto de ejemplo", camposConDato: 3, esEntrada: esEntrada, horaExacta: exacta
        )
    }

    private func guardada(_ m: MovimientoImportable) -> HuellaGuardada {
        HuellaGuardada(huella: m.huella, esIngreso: m.esEntrada)
    }

    @Test func coincidenciaDaElIndice() {
        let nueva = unaCompra()
        let otra = guardada(unaCompra(monto: 99_000))
        let igual = guardada(unaCompra(a: (15, 36)))
        #expect(Importador.coincidencia(nueva, en: [otra, igual]) == 1)
        #expect(Importador.coincidencia(nueva, en: [igual, otra]) == 0)
        #expect(Importador.coincidencia(nueva, en: []) == nil)
        #expect(Importador.coincidencia(nueva, en: [otra]) == nil)
    }

    @Test func coincidenciaDevuelveLaPrimeraDeVarias() {
        let nueva = unaCompra()
        let igual = guardada(unaCompra())
        #expect(Importador.coincidencia(nueva, en: [igual, igual]) == 0)
    }

    @Test func coincidenciaRespetaLaDireccion() {
        let nueva = unaCompra()
        let entrada = guardada(unaCompra(esEntrada: true))
        #expect(Importador.coincidencia(nueva, en: [entrada]) == nil)
        #expect(Importador.coincidencia(unaCompra(esEntrada: true), en: [entrada]) == 0)
    }

    @Test func coincidenciaUsaLaVentanaAnchaSiFaltaLaHoraDelTexto() {
        // Un aviso sin hora en el texto trae la de llegada: 2 h 39 min después sigue siendo la misma compra.
        let sinHora = unaCompra(exacta: false, a: (18, 10))
        let guardadaALas1531 = guardada(unaCompra())
        #expect(Importador.coincidencia(sinHora, en: [guardadaALas1531]) == 0)
        #expect(Importador.coincidencia(unaCompra(exacta: true, a: (18, 10)), en: [guardadaALas1531]) == nil)
    }

    @Test func elMismoMontoEnOtraTarjetaONoCercaEnElTiempoNoEsRepetido() throws {
        let existente = try #require(plan([compraCredito]).nuevos.first)
        let guardadas = [huella(de: existente)]

        // Misma compra pero por la cuenta de débito.
        let enDebito = "Bancolombia: Compraste COP97.640,00 en EXITO CENTRO con tu cuenta *1234, el 03/12/2026 a las 13:52."
        #expect(plan([enDebito], existentes: guardadas).nuevos.count == 1)
        // Mismo monto y tarjeta, pero una hora después.
        let masTarde = "Bancolombia: Compraste COP97.640,00 en EXITO CENTRO con tu T.Cred *9876, el 03/12/2026 a las 14:52."
        #expect(plan([masTarde], existentes: guardadas).nuevos.count == 1)
        // Mismo monto y tarjeta, 5 minutos después: la ventana del núcleo es de 10 minutos.
        let cincoMinutos = "Bancolombia: Compraste COP97.640,00 en EXITO CENTRO con tu T.Cred *9876, el 03/12/2026 a las 13:57."
        #expect(plan([cincoMinutos], existentes: guardadas).repetidos.count == 1)
    }

    @Test func unaEntradaYUnaSalidaDelMismoMontoNoSeConfunden() throws {
        let salida = "Bancolombia: Transferiste $118000 desde tu cuenta *1234 a la cuenta *10000000001 el 03/12/2026 a las 10:40."
        let existente = try #require(plan([recibida]).nuevos.first)
        let resultado = plan([salida], existentes: [huella(de: existente)])
        #expect(resultado.nuevos.count == 1)
        #expect(resultado.repetidos.isEmpty)
    }

    @Test func lasCuentasQueNoSePuedenComparar() throws {
        // Un movimiento guardado sin cuenta (por ejemplo, uno escrito a mano) nunca se fusiona con un aviso.
        let sinCuenta = HuellaGuardada(
            huella: HuellaMovimiento(cuenta: nil, monto: 97_640, fecha: fechaBogota(2026, 12, 3, 13, 52), camposConDato: 1),
            esIngreso: false
        )
        #expect(plan([compraCredito], existentes: [sinCuenta]).nuevos.count == 1)
    }

    // MARK: El resumen

    @Test func loQueSeLeeSumaTantoComoAvisosHay() {
        let raro = "texto que no es de Bancolombia"
        let textos = [compraCredito, compraCredito, apagado, raro, salario, noExitosa]
        let resultado = plan(textos)
        #expect(resultado.nuevos.count + resultado.repetidos.count + resultado.ignorados.count + resultado.noLeidos.count == textos.count)
        #expect(resultado.nuevos.count == 2)
        #expect(resultado.repetidos.count == 1)
        #expect(resultado.ignorados.count == 2)
        #expect(resultado.noLeidos.count == 1)
    }

    @Test func losNuevosConservanElOrdenDeLosAvisos() {
        let resultado = plan([salario, compraCredito, pagoQR])
        #expect(resultado.nuevos.map(\.monto) == [6_500_000, 97_640, 15_500])
    }

    // MARK: Leer el archivo de texto

    @Test func elArchivoTraeUnAvisoPorLineaConLaFechaDelCorreoAlPrincipio() throws {
        let archivo = "2026-12-03T19:38:55Z\t\(compraCredito)\n2026-12-01T21:56:19Z\t\(factura)\n"
        let avisos = Importador.avisos(desdeArchivo: archivo)
        #expect(avisos.count == 2)
        #expect(avisos[0].texto == compraCredito)
        #expect(avisos[0].fecha == Date(timeIntervalSince1970: 1_796_326_735))   // 2026-12-03T19:38:55Z
        #expect(avisos[1].texto == factura)
    }

    @Test func elArchivoIgnoraLineasEnBlancoSaltosDeWindowsYElBOM() {
        let archivo = "\u{FEFF}2026-12-03T19:38:55Z\t\(compraCredito)\r\n\r\n   \n2026-12-01T21:56:19Z\t\(factura)"
        let avisos = Importador.avisos(desdeArchivo: archivo)
        #expect(avisos.map(\.texto) == [compraCredito, factura])
        #expect(avisos.allSatisfy { $0.fecha != nil })
    }

    @Test func unaLineaSinFechaDeCorreoConservaTodoElTexto() {
        let avisos = Importador.avisos(desdeArchivo: compraCredito)
        #expect(avisos == [AvisoCorreo(fecha: nil, texto: compraCredito)])
        // Con la fecha en el texto del aviso se puede guardar igual.
        #expect(Importador.planear(avisos).nuevos.count == 1)
    }

    @Test func unaFechaDeCorreoQueNoSeEntiendeNoSePierdeElAviso() {
        let avisos = Importador.avisos(desdeArchivo: "ayer\t\(compraCredito)")
        #expect(avisos.count == 1)
        #expect(avisos[0].fecha == nil)
        #expect(avisos[0].texto.contains("EXITO CENTRO"))
        #expect(Importador.planear(avisos).nuevos.count == 1)
    }
}
