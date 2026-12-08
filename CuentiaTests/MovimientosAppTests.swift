import CuentiaCore
import Foundation
import SwiftData
import Testing
@testable import Cuentia

/// Agregar, editar, reclasificar y borrar movimientos, y lo que eso hace con los gastos fijos que habían pagado.
@Suite @MainActor struct MovimientosAppTests {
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

    private func categorias(en contexto: ModelContext) throws -> [CategoriaGuardada] {
        try contexto.fetch(FetchDescriptor<CategoriaGuardada>(sortBy: [SortDescriptor(\.orden)]))
    }

    private func pagos(en contexto: ModelContext) throws -> [PagoFijo] {
        try contexto.fetch(FetchDescriptor<PagoFijo>())
    }

    private func movimientos(en contexto: ModelContext) throws -> [Movimiento] {
        try contexto.fetch(FetchDescriptor<Movimiento>())
    }

    private func alias(en contexto: ModelContext) throws -> [AliasComercio] {
        try contexto.fetch(FetchDescriptor<AliasComercio>())
    }

    /// Lo que Inicio muestra con lo que hay en la base.
    private func inicio(_ contexto: ModelContext, hoy dia: Date? = nil) throws -> ResumenInicio {
        Tablero.resumen(
            movimientos: try movimientos(en: contexto),
            fijos: try fijos(en: contexto),
            categorias: try categorias(en: contexto),
            topes: Topes(),
            hoy: dia ?? hoy
        )
    }

    /// Un movimiento escrito a mano ya guardado y, si paga un fijo, reconocido (como lo deja `agregarManual`).
    @discardableResult
    private func agregar(
        _ comercio: String, _ monto: Int, el dia: Date? = nil, medio: Medio = .debito,
        categoria: String = "comida", hoy dia2: Date? = nil, en contexto: ModelContext
    ) throws -> Movimiento {
        try #require(
            GestorMovimientos.agregarManual(
                monto: monto, tienda: comercio, medio: medio, fecha: dia ?? hoy, categoriaID: categoria,
                categorias: try categorias(en: contexto), fijos: try fijos(en: contexto),
                hoy: dia2 ?? hoy, en: contexto
            )
        )
    }

    /// Los valores de hoy del movimiento, para cambiar solo lo que la prueba quiere.
    private func edicion(
        de m: Movimiento, tienda: String? = nil, categoria: String? = nil, monto: Int? = nil,
        fecha: Date? = nil, medio: Medio? = nil, recordar: Bool = false
    ) -> EdicionDeMovimiento {
        EdicionDeMovimiento(
            tienda: tienda ?? GestorMovimientos.nombreActual(m),
            categoriaID: categoria ?? m.categoriaID,
            monto: monto ?? m.monto,
            fecha: fecha ?? m.fecha,
            medio: medio ?? m.medio,
            recordar: recordar
        )
    }

    // MARK: Movimiento escrito a mano

    @Test func unMovimientoAManoQuedaManualYComoGasto() throws {
        let contenedor = try conSemilla()
        let el = fecha(2026, 12, 5, hora: 15)

        let m = Movimiento.manual(
            monto: 54_300, tienda: "  Restaurante Plaza  ", medio: .credito, fecha: el,
            categoriaID: "comida", categorias: try categorias(en: contenedor.mainContext)
        )

        #expect(m.fuenteRaw == "manual")
        #expect(m.claseRaw == "gasto")
        #expect(m.porRevisar == false)
        #expect(m.fijoID == nil)
        #expect(m.monto == 54_300)
        #expect(m.medio == .credito)
        #expect(m.fecha == el)
        // El nombre se guarda sin espacios de más, tanto el original como el que se muestra.
        #expect(m.comercioOriginal == "Restaurante Plaza")
        #expect(m.comercioMostrado == "Restaurante Plaza")
        #expect(m.categoriaID == "comida")
    }

    @Test func unaCategoriaQueNoEstaEnLaListaCaeEnOtros() throws {
        let contenedor = try conSemilla()
        let lista = try categorias(en: contenedor.mainContext)

        let m = Movimiento.manual(
            monto: 10_000, tienda: "X", medio: .debito, fecha: hoy, categoriaID: "ya-no-existe", categorias: lista
        )

        #expect(m.categoriaID == "otros")
        #expect(GestorMovimientos.categoriaValida("ya-no-existe", en: lista) == "otros")
        #expect(GestorMovimientos.categoriaValida("hogar", en: lista) == "hogar")
        // Sin lista de categorías (todavía no se cargó la semilla) también cae en otros.
        #expect(GestorMovimientos.categoriaValida("comida", en: []) == "otros")
    }

    @Test func agregarAManoLoGuardaYSinFijoQuedaComoGasto() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext

        let m = try agregar("MAKRO", 300_000, categoria: "mercado", en: contexto)

        #expect(try movimientos(en: contexto).count == 1)
        #expect(m.claseRaw == "gasto")
        #expect(m.fuenteRaw == "manual")
        #expect(try pagos(en: contexto).isEmpty)
        #expect(!contexto.hasChanges)
    }

    @Test func agregarAManoUnCobroDeInternetMarcaElFijo() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext

        let m = try agregar("INTERNET HOGAR", 110_000, en: contexto)

        #expect(m.claseRaw == "gastoFijo")
        #expect(m.fijoID == "internet")
        #expect(Tablero.estaPagado(try fijo("internet", en: contexto), en: hoy))
    }

    @Test func agregarAManoConUnaCategoriaQueNoExisteLaGuardaEnOtros() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext

        let m = try agregar("MAKRO", 300_000, categoria: "ya-no-existe", en: contexto)

        #expect(m.categoriaID == "otros")
    }

    // MARK: Editar nombre y categoría

    @Test func cambiarElNombreYLaCategoriaConRecordarEnseñaElComercio() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let m = try agregar("EXITO CENTRO 123", 50_000, en: contexto)

        let ok = GestorMovimientos.guardar(
            m, edicion: edicion(de: m, tienda: "Éxito Centro", categoria: "mercado", recordar: true),
            fijos: try fijos(en: contexto), hoy: hoy, en: contexto
        )

        #expect(ok)
        #expect(m.comercioMostrado == "Éxito Centro")
        #expect(m.comercioOriginal == "EXITO CENTRO 123")
        #expect(m.categoriaID == "mercado")
        let aprendido = try #require(try alias(en: contexto).first)
        #expect(aprendido.nombreReal == "Éxito Centro")
        #expect(aprendido.categoriaID == "mercado")
    }

    @Test func sinRecordarNoSeEnseñaNada() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let m = try agregar("EXITO CENTRO 123", 50_000, en: contexto)

        GestorMovimientos.guardar(
            m, edicion: edicion(de: m, categoria: "mercado", recordar: false),
            fijos: try fijos(en: contexto), hoy: hoy, en: contexto
        )

        #expect(m.categoriaID == "mercado")
        #expect(try alias(en: contexto).isEmpty)
    }

    @Test func sinCambiarNombreNiCategoriaNoSeEnseñaNada() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let m = try agregar("EXITO CENTRO 123", 50_000, en: contexto)

        // Solo el monto cambia, aunque "recordar" esté prendido.
        GestorMovimientos.guardar(
            m, edicion: edicion(de: m, monto: 55_000, recordar: true),
            fijos: try fijos(en: contexto), hoy: hoy, en: contexto
        )

        #expect(m.monto == 55_000)
        #expect(try alias(en: contexto).isEmpty)
    }

    @Test func alCambiarLaClaseNoSeEnseñaNada() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let m = try agregar("EXITO CENTRO 123", 50_000, en: contexto)

        GestorMovimientos.guardar(
            m, edicion: edicion(de: m, tienda: "Éxito Centro", categoria: "mercado", recordar: true),
            clase: .prestamo, fijos: try fijos(en: contexto), hoy: hoy, en: contexto
        )

        #expect(m.clase == .prestamo)
        #expect(m.comercioMostrado == "Éxito Centro")
        #expect(m.categoriaID == "mercado")
        #expect(try alias(en: contexto).isEmpty)
    }

    // MARK: Cambiar la clase de un movimiento que pagó un fijo

    /// Un cobro de Internet ya reconocido: el movimiento es `gastoFijo` y Internet está pagado este mes.
    private func internetReconocido(en contexto: ModelContext) throws -> Movimiento {
        let m = try agregar("INTERNET HOGAR", 110_000, en: contexto)
        #expect(m.claseRaw == "gastoFijo")
        #expect(try inicio(contexto).gastado == 110_000)
        return m
    }

    @Test func noEsMioSobreUnInternetReconocidoDejaInternetSinPagar() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let m = try internetReconocido(en: contexto)

        GestorMovimientos.guardar(
            m, edicion: edicion(de: m), clase: .noEsMio, fijos: try fijos(en: contexto), hoy: hoy, en: contexto
        )

        #expect(m.clase == .noEsMio)
        #expect(m.fijoID == nil)
        #expect(!Tablero.estaPagado(try fijo("internet", en: contexto), en: hoy))
        #expect(try pagos(en: contexto).isEmpty)
        // Lo que no es tuyo no cuenta: ni el movimiento ni el fijo.
        #expect(try inicio(contexto).gastado == 0)
    }

    @Test func prestamoSobreUnInternetReconocidoDejaInternetSinPagar() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let m = try internetReconocido(en: contexto)

        GestorMovimientos.guardar(
            m, edicion: edicion(de: m), clase: .prestamo, fijos: try fijos(en: contexto), hoy: hoy, en: contexto
        )

        #expect(m.clase == .prestamo)
        #expect(m.fijoID == nil)
        #expect(!Tablero.estaPagado(try fijo("internet", en: contexto), en: hoy))
        #expect(try pagos(en: contexto).isEmpty)
        #expect(try inicio(contexto).gastado == 0)
    }

    @Test func volverAContarloComoGastoCuentaUnInternetUnaSolaVez() throws {
        // El caso que contaba la misma compra dos veces: reconocido, "no es mío" y "volver a contarlo".
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let m = try internetReconocido(en: contexto)
        let lista = try fijos(en: contexto)
        GestorMovimientos.guardar(m, edicion: edicion(de: m), clase: .noEsMio, fijos: lista, hoy: hoy, en: contexto)

        GestorMovimientos.guardar(m, edicion: edicion(de: m), clase: .gasto, fijos: lista, hoy: hoy, en: contexto)

        // Vuelve a ser el pago del fijo: el movimiento no cuenta aparte y Internet cuenta una vez.
        #expect(m.clase == .gastoFijo)
        #expect(m.fijoID == "internet")
        #expect(Tablero.estaPagado(try fijo("internet", en: contexto), en: hoy))
        #expect(try pagos(en: contexto).count == 1)
        let r = try inicio(contexto)
        #expect(r.gastado == 110_000)
        #expect(r.debito == 0)
    }

    @Test func volverAContarloUnGastoQueNoPagabaNingunFijoLoDejaComoGasto() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let m = try agregar("MAKRO", 300_000, en: contexto)
        let lista = try fijos(en: contexto)
        GestorMovimientos.guardar(m, edicion: edicion(de: m), clase: .noEsMio, fijos: lista, hoy: hoy, en: contexto)
        #expect(try inicio(contexto).gastado == 0)

        GestorMovimientos.guardar(m, edicion: edicion(de: m), clase: .gasto, fijos: lista, hoy: hoy, en: contexto)

        #expect(m.clase == .gasto)
        #expect(try inicio(contexto).debito == 300_000)
    }

    @Test func volverAContarloUnMovimientoDeOtroMesNoMarcaElFijoDeEsteMes() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let noviembre = fecha(2026, 11, 20)
        let m = try agregar("INTERNET HOGAR", 110_000, el: noviembre, hoy: noviembre, en: contexto)
        #expect(m.claseRaw == "gastoFijo")
        let lista = try fijos(en: contexto)

        GestorMovimientos.guardar(m, edicion: edicion(de: m), clase: .noEsMio, fijos: lista, hoy: hoy, en: contexto)
        GestorMovimientos.guardar(m, edicion: edicion(de: m), clase: .gasto, fijos: lista, hoy: hoy, en: contexto)

        // Un gasto de noviembre no puede pagar el Internet de diciembre.
        #expect(m.clase == .gasto)
        #expect(m.fijoID == nil)
        #expect(!Tablero.estaPagado(try fijo("internet", en: contexto), en: hoy))
        #expect(!Tablero.estaPagado(try fijo("internet", en: contexto), en: noviembre))
    }

    @Test func soltarUnMovimientoNoQuitaUnPagoAMano() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let internet = try fijo("internet", en: contexto)
        MarcadorFijos.alternar(internet, hoy: hoy, en: contexto)
        // Internet ya está marcado a mano: un cobro igual queda como gasto suelto (no paga el fijo otra vez).
        let m = try agregar("INTERNET HOGAR", 110_000, en: contexto)
        #expect(m.claseRaw == "gasto")

        GestorMovimientos.guardar(
            m, edicion: edicion(de: m), clase: .noEsMio, fijos: try fijos(en: contexto), hoy: hoy, en: contexto
        )

        #expect(Tablero.estaPagado(internet, en: hoy))
        #expect(try #require(try pagos(en: contexto).first).manual)
    }

    // MARK: Borrar un movimiento

    @Test func borrarUnMovimientoReconocidoDejaElFijoSinPagar() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let m = try internetReconocido(en: contexto)

        #expect(GestorMovimientos.eliminar(m, en: contexto))

        #expect(try movimientos(en: contexto).isEmpty)
        #expect(!Tablero.estaPagado(try fijo("internet", en: contexto), en: hoy))
        #expect(try pagos(en: contexto).isEmpty)
        #expect(try inicio(contexto).gastado == 0)
    }

    @Test func borrarUnGastoSueltoSoloQuitaEseMovimiento() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        MarcadorFijos.alternar(try fijo("arriendo", en: contexto), hoy: hoy, en: contexto)
        let suelto = try agregar("MAKRO", 300_000, en: contexto)
        let otro = try agregar("RAPPI", 40_000, en: contexto)

        #expect(GestorMovimientos.eliminar(suelto, en: contexto))

        #expect(try movimientos(en: contexto).map(\.comercioOriginal) == ["RAPPI"])
        #expect(Tablero.estaPagado(try fijo("arriendo", en: contexto), en: hoy))
        #expect(try pagos(en: contexto).count == 1)
        #expect(try inicio(contexto).debito == 40_000)
        _ = otro
    }

    @Test func borrarUnMovimientoReconocidoDeOtroMesNoTocaElFijoDeEsteMes() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let noviembre = fecha(2026, 11, 20)
        let deNoviembre = try agregar("INTERNET HOGAR", 110_000, el: noviembre, hoy: noviembre, en: contexto)
        let deDiciembre = try agregar("INTERNET HOGAR", 110_000, en: contexto)
        #expect(try pagos(en: contexto).map(\.mes).sorted() == ["2026-11", "2026-12"])

        #expect(GestorMovimientos.eliminar(deNoviembre, en: contexto))

        let internet = try fijo("internet", en: contexto)
        #expect(Tablero.estaPagado(internet, en: hoy))
        #expect(!Tablero.estaPagado(internet, en: noviembre))
        #expect(deDiciembre.fijoID == "internet")
    }

    // MARK: Editar monto, fecha y medio

    @Test func corregirElMontoDeUnGastoLoCorrigeEnInicio() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        // El error de dedo: 638.070 en vez de 54.300.
        let m = try agregar("Restaurante Plaza", 638_070, medio: .credito, en: contexto)
        #expect(try inicio(contexto).tarjeta == 638_070)

        #expect(
            GestorMovimientos.guardar(
                m, edicion: edicion(de: m, monto: 54_300), fijos: try fijos(en: contexto), hoy: hoy, en: contexto
            )
        )

        #expect(m.monto == 54_300)
        #expect(try inicio(contexto).tarjeta == 54_300)
    }

    @Test func cambiarElMedioPasaElGastoDeUnaCuentaAOtra() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let m = try agregar("MAKRO", 300_000, medio: .credito, en: contexto)

        GestorMovimientos.guardar(
            m, edicion: edicion(de: m, medio: .debito), fijos: try fijos(en: contexto), hoy: hoy, en: contexto
        )

        #expect(m.medio == .debito)
        let r = try inicio(contexto)
        #expect(r.tarjeta == 0)
        #expect(r.debito == 300_000)
    }

    @Test func cambiarLaFechaMueveElGastoDeMes() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let m = try agregar("MAKRO", 300_000, en: contexto)
        let noviembre = fecha(2026, 11, 20)

        GestorMovimientos.guardar(
            m, edicion: edicion(de: m, fecha: noviembre), fijos: try fijos(en: contexto), hoy: hoy, en: contexto
        )

        #expect(m.fecha == noviembre)
        #expect(try inicio(contexto).debito == 0)
        #expect(try inicio(contexto, hoy: noviembre).debito == 300_000)
    }

    @Test func corregirElMontoDeUnFijoReconocidoCorrigeElPago() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let m = try agregar("PAGO SERVICIOS PUBLICOS", 192_500, en: contexto)
        #expect(m.claseRaw == "gastoFijo")

        GestorMovimientos.guardar(
            m, edicion: edicion(de: m, monto: 190_000), fijos: try fijos(en: contexto), hoy: hoy, en: contexto
        )

        // Sigue siendo el pago de servicios públicos, ahora con lo que de verdad se cobró; no queda un pago repetido.
        #expect(m.clase == .gastoFijo)
        #expect(m.fijoID == "servicios")
        let pago = try #require(try pagos(en: contexto).first)
        #expect(try pagos(en: contexto).count == 1)
        #expect(pago.monto == 190_000)
        #expect(!pago.manual)
        #expect(try inicio(contexto).gastado == 190_000)
    }

    @Test func corregirElMontoDeUnFijoReconocidoAUnoQueYaNoLoPagaLoSuelta() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let m = try agregar("BILLETERA DIGITAL", 120_000, en: contexto)
        #expect(m.fijoID == "cuota-celular")

        // La cuota del celular se reconoce por texto y monto: con 55.000 ya no es el pago del fijo.
        GestorMovimientos.guardar(
            m, edicion: edicion(de: m, monto: 55_000), fijos: try fijos(en: contexto), hoy: hoy, en: contexto
        )

        #expect(m.clase == .gasto)
        #expect(m.fijoID == nil)
        #expect(!Tablero.estaPagado(try fijo("cuota-celular", en: contexto), en: hoy))
        #expect(try pagos(en: contexto).isEmpty)
        #expect(try inicio(contexto).debito == 55_000)
    }

    @Test func corregirElMontoDeUnGastoSueltoQueAhoraPagaUnFijoLoReconoce() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let m = try agregar("BILLETERA DIGITAL", 12_000, en: contexto)
        #expect(m.claseRaw == "gasto")

        GestorMovimientos.guardar(
            m, edicion: edicion(de: m, monto: 120_000), fijos: try fijos(en: contexto), hoy: hoy, en: contexto
        )

        #expect(m.clase == .gastoFijo)
        #expect(m.fijoID == "cuota-celular")
        #expect(Tablero.estaPagado(try fijo("cuota-celular", en: contexto), en: hoy))
        #expect(try inicio(contexto).gastado == 120_000)
    }

    @Test func cambiarLaFechaDeUnFijoReconocidoAOtroMesLoSuelta() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let m = try internetReconocido(en: contexto)
        let noviembre = fecha(2026, 11, 20)

        GestorMovimientos.guardar(
            m, edicion: edicion(de: m, fecha: noviembre), fijos: try fijos(en: contexto), hoy: hoy, en: contexto
        )

        // El pago de diciembre se va con el movimiento; un gasto de noviembre no paga el Internet de diciembre.
        #expect(m.clase == .gasto)
        #expect(m.fijoID == nil)
        #expect(!Tablero.estaPagado(try fijo("internet", en: contexto), en: hoy))
        #expect(try pagos(en: contexto).isEmpty)
    }

    @Test func cambiarLaFechaDeUnGastoSueltoAEsteMesLoReconoceComoFijo() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let noviembre = fecha(2026, 11, 20)
        let m = try agregar("INTERNET HOGAR", 110_000, el: noviembre, hoy: hoy, en: contexto)
        #expect(m.claseRaw == "gasto")

        GestorMovimientos.guardar(
            m, edicion: edicion(de: m, fecha: fecha(2026, 12, 5)), fijos: try fijos(en: contexto), hoy: hoy, en: contexto
        )

        #expect(m.clase == .gastoFijo)
        #expect(Tablero.estaPagado(try fijo("internet", en: contexto), en: hoy))
    }

    @Test func cambiarSoloElMedioNoSueltaElFijo() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let m = try internetReconocido(en: contexto)

        GestorMovimientos.guardar(
            m, edicion: edicion(de: m, medio: .credito), fijos: try fijos(en: contexto), hoy: hoy, en: contexto
        )

        #expect(m.medio == .credito)
        #expect(m.clase == .gastoFijo)
        #expect(m.fijoID == "internet")
        #expect(try pagos(en: contexto).count == 1)
    }

    @Test func cambiarSoloLaCategoriaNoVuelveAMarcarUnFijoQueSeDesmarcoAMano() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let m = try internetReconocido(en: contexto)
        let internet = try fijo("internet", en: contexto)
        // La persona desmarca Internet (el movimiento vuelve a gasto) a propósito.
        MarcadorFijos.alternar(internet, hoy: hoy, en: contexto)
        #expect(m.claseRaw == "gasto")

        GestorMovimientos.guardar(
            m, edicion: edicion(de: m, categoria: "servicios"), fijos: try fijos(en: contexto), hoy: hoy, en: contexto
        )

        #expect(m.categoriaID == "servicios")
        #expect(m.clase == .gasto)
        #expect(!Tablero.estaPagado(internet, en: hoy))
    }

    @Test func editarElMontoDeUnPrestamoNoLoConvierteEnFijo() throws {
        let contenedor = try conSemilla()
        let contexto = contenedor.mainContext
        let m = try agregar("INTERNET HOGAR", 11_000, en: contexto)
        let lista = try fijos(en: contexto)
        GestorMovimientos.guardar(m, edicion: edicion(de: m), clase: .prestamo, fijos: lista, hoy: hoy, en: contexto)

        GestorMovimientos.guardar(m, edicion: edicion(de: m, monto: 110_000), fijos: lista, hoy: hoy, en: contexto)

        #expect(m.clase == .prestamo)
        #expect(try pagos(en: contexto).isEmpty)
    }
}
