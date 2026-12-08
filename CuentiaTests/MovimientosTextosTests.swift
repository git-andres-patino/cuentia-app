import CuentiaCore
import Foundation
import Testing
@testable import Cuentia

@Suite @MainActor struct MovimientosTextosTests {
    /// Una fecha a partir de sus componentes en Bogotá.
    private func fecha(_ año: Int, _ mes: Int, _ dia: Int, _ hora: Int = 12, _ minuto: Int = 0) -> Date {
        let componentes = DateComponents(year: año, month: mes, day: dia, hour: hora, minute: minuto)
        return Bogota.calendario.date(from: componentes)!
    }

    private func movimiento(
        _ comercio: String = "Éxito Centro",
        monto: Int = 187_450,
        medio: Medio = .credito,
        clase: Clase = .gasto,
        fuente: String = "sms",
        el dia: Date
    ) -> Movimiento {
        let m = Movimiento()
        m.comercioOriginal = comercio.uppercased()
        m.comercioMostrado = comercio
        m.monto = monto
        m.medio = medio
        m.clase = clase
        m.fuenteRaw = fuente
        m.fecha = dia
        return m
    }

    // MARK: Filtro

    @Test func elFiltroDebitoAgrupaTodoLoQueNoEsTarjeta() {
        #expect(TextosMovimientos.Filtro.todos.admite(.credito))
        #expect(TextosMovimientos.Filtro.todos.admite(.nequi))
        #expect(TextosMovimientos.Filtro.credito.admite(.credito))
        #expect(!TextosMovimientos.Filtro.credito.admite(.debito))
        // Igual que el núcleo: lo que no es crédito cuenta con el débito.
        for medio in [Medio.debito, .efectivo, .nequi, .transferencia] {
            #expect(TextosMovimientos.Filtro.debito.admite(medio))
            #expect(!TextosMovimientos.Filtro.credito.admite(medio))
        }
        #expect(!TextosMovimientos.Filtro.debito.admite(.credito))
    }

    @Test func filtrarPorMedioYPorBusqueda() {
        let dia = fecha(2026, 12, 5)
        let exito = movimiento("Éxito Centro", medio: .credito, el: dia)
        let rappi = movimiento("Rappi", medio: .debito, el: dia)
        let chef = movimiento("Restaurante · Plaza", medio: .credito, el: dia)
        let todos = [exito, rappi, chef]

        #expect(TextosMovimientos.filtrar(todos, filtro: .todos, busqueda: "").count == 3)
        #expect(TextosMovimientos.filtrar(todos, filtro: .credito, busqueda: "").map(\.comercioMostrado)
            == ["Éxito Centro", "Restaurante · Plaza"])
        #expect(TextosMovimientos.filtrar(todos, filtro: .debito, busqueda: "").map(\.comercioMostrado) == ["Rappi"])
        // La búsqueda no distingue mayúsculas ni tildes y ignora los espacios de los extremos.
        #expect(TextosMovimientos.filtrar(todos, filtro: .todos, busqueda: " EXITO ").map(\.comercioMostrado)
            == ["Éxito Centro"])
        #expect(TextosMovimientos.filtrar(todos, filtro: .credito, busqueda: "rappi").isEmpty)
        #expect(TextosMovimientos.filtrar(todos, filtro: .todos, busqueda: "plaza").count == 1)
    }

    // MARK: Agrupar por día

    @Test func agruparPonePrimeroElDiaMasNuevoYDentroDelDiaLoMasNuevo() {
        let hoy = fecha(2026, 12, 6, 15)
        let manana = movimiento("A", el: fecha(2026, 12, 6, 8, 15))
        let tarde = movimiento("B", el: fecha(2026, 12, 6, 10, 42))
        let ayer = movimiento("C", el: fecha(2026, 12, 5, 21, 3))

        let grupos = TextosMovimientos.agrupar([ayer, manana, tarde], hoy: hoy)

        #expect(grupos.map(\.etiqueta) == ["Hoy · 6 dic", "Ayer · 5 dic"])
        #expect(grupos[0].movimientos.map(\.comercioMostrado) == ["B", "A"])
        #expect(grupos[1].movimientos.map(\.comercioMostrado) == ["C"])
        #expect(grupos.map(\.cuantos) == ["2 movimientos", "1 movimiento"])
    }

    @Test func agruparCortaLosDiasEnBogotaNoEnUTC() {
        let hoy = fecha(2026, 12, 7, 9)
        // 23:30 en Bogotá del 6 de dic son las 04:30 UTC del 7: sigue siendo del 6.
        let tarde = movimiento("Tarde", el: fecha(2026, 12, 6, 23, 30))
        let temprano = movimiento("Temprano", el: fecha(2026, 12, 7, 0, 10))

        let grupos = TextosMovimientos.agrupar([tarde, temprano], hoy: hoy)

        #expect(grupos.map(\.etiqueta) == ["Hoy · 7 dic", "Ayer · 6 dic"])
        #expect(grupos[0].movimientos.map(\.comercioMostrado) == ["Temprano"])
        #expect(grupos[1].movimientos.map(\.comercioMostrado) == ["Tarde"])
    }

    @Test func agruparSinMovimientosNoDaGrupos() {
        #expect(TextosMovimientos.agrupar([], hoy: fecha(2026, 12, 6)).isEmpty)
    }

    @Test func laEtiquetaDelDiaUsaElDiaDeLaSemanaYElAñoSoloSiEsOtro() {
        let hoy = fecha(2026, 12, 6)

        #expect(TextosMovimientos.etiquetaDia(fecha(2026, 12, 6, 0, 1), hoy: hoy) == "Hoy · 6 dic")
        #expect(TextosMovimientos.etiquetaDia(fecha(2026, 12, 5, 23, 59), hoy: hoy) == "Ayer · 5 dic")
        #expect(TextosMovimientos.etiquetaDia(fecha(2026, 12, 3), hoy: hoy) == "Jueves · 3 dic")
        #expect(TextosMovimientos.etiquetaDia(fecha(2026, 11, 30), hoy: hoy) == "Lunes · 30 nov")
        #expect(TextosMovimientos.etiquetaDia(fecha(2025, 12, 5), hoy: hoy) == "Viernes · 5 dic 2025")
    }

    @Test func elDiaDeAyerCruzaElCambioDeMes() {
        let hoy = fecha(2026, 12, 1, 8)

        #expect(TextosMovimientos.etiquetaDia(fecha(2026, 11, 30, 20), hoy: hoy) == "Ayer · 30 nov")
    }

    // MARK: Textos sueltos

    @Test func laHoraVaEnVeinticuatroHorasConCeros() {
        #expect(TextosMovimientos.hora(fecha(2026, 12, 5, 10, 42)) == "10:42")
        #expect(TextosMovimientos.hora(fecha(2026, 12, 5, 6, 0)) == "06:00")
        #expect(TextosMovimientos.hora(fecha(2026, 12, 5, 15, 31)) == "15:31")
    }

    @Test func laFechaCompletaLlevaDiaMesAñoYHora() {
        #expect(TextosMovimientos.fechaYHora(fecha(2026, 12, 5, 15, 31)) == "5 dic 2026 · 15:31")
        #expect(TextosMovimientos.fechaYHora(fecha(2026, 1, 20, 0, 5)) == "20 ene 2026 · 00:05")
    }

    @Test func losMediosYLasFuentesSeVenEnEspañol() {
        #expect(TextosMovimientos.nombre(.credito) == "Crédito")
        #expect(TextosMovimientos.nombre(.debito) == "Débito")
        #expect(TextosMovimientos.nombre(.efectivo) == "Efectivo")
        #expect(TextosMovimientos.nombre(.nequi) == "Nequi")
        #expect(TextosMovimientos.nombre(.transferencia) == "Transferencia")
        #expect(TextosMovimientos.fuente("sms") == "SMS")
        #expect(TextosMovimientos.fuente("correo") == "Correo")
        #expect(TextosMovimientos.fuente("wallet") == "Wallet")
        #expect(TextosMovimientos.fuente("manual") == "A mano")
        #expect(TextosMovimientos.fuente("pantallazo") == "Pantallazo")
        // Una fuente que esta versión no conoce se muestra tal cual.
        #expect(TextosMovimientos.fuente("otra") == "otra")
    }

    @Test func elImporteLlevaMenosSoloCuandoSaleLaPlata() {
        let dia = fecha(2026, 12, 5)

        #expect(TextosMovimientos.importe(movimiento(monto: 54_300, el: dia)) == "−$ 54.300")
        #expect(TextosMovimientos.importe(movimiento(monto: 1_500_000, clase: .entreCuentas, el: dia)) == "→ $ 1.500.000")
        #expect(TextosMovimientos.importe(movimiento(monto: 3_000_000, clase: .ingreso, el: dia)) == "$ 3.000.000")
        #expect(TextosMovimientos.importe(movimiento(monto: 500_000, clase: .prestamo, el: dia)) == "−$ 500.000")
    }

    @Test func laLineaDeDetalleDeUnGastoEsCategoriaHoraYFuente() {
        let m = movimiento(el: fecha(2026, 12, 6, 10, 42))

        #expect(TextosMovimientos.detalle(m, categoria: "Mercado") == "Mercado · 10:42 · SMS")
    }

    @Test func laLineaDeDetalleDeLoQueNoEsGastoDiceQueEs() {
        let dia = fecha(2026, 12, 4, 9, 5)

        #expect(TextosMovimientos.detalle(movimiento(clase: .entreCuentas, el: dia), categoria: "Otros")
            == "Entre tus cuentas · no es gasto")
        #expect(TextosMovimientos.detalle(movimiento(clase: .prestamo, fuente: "correo", el: dia), categoria: "Mercado")
            == "Préstamo · Mercado · 09:05 · Correo")
        #expect(TextosMovimientos.detalle(movimiento(clase: .noEsMio, fuente: "manual", el: dia), categoria: "Otros")
            == "No es gasto mío · Otros · 09:05 · A mano")
        #expect(TextosMovimientos.detalle(movimiento(clase: .gastoFijo, el: dia), categoria: "Hogar")
            == "Gasto fijo · Hogar · 09:05 · SMS")
        #expect(TextosMovimientos.detalle(movimiento(clase: .ingreso, el: dia), categoria: "Otros")
            == "Ingreso · Otros · 09:05 · SMS")
    }

    @Test func elAvisoAlEliminarDiceCualEsYQueNoSePuedeDeshacer() {
        let m = movimiento("Restaurante Plaza", monto: 54_300, el: fecha(2026, 12, 5))

        #expect(TextosMovimientos.avisoAlEliminar(m) == "Restaurante Plaza · −$ 54.300. No se puede deshacer.")
    }

    @Test func elAvisoAlEliminarUnFijoReconocidoDiceQueElFijoQuedaSinPagar() {
        let m = movimiento("Internet hogar", monto: 110_000, clase: .gastoFijo, el: fecha(2026, 12, 5))

        #expect(
            TextosMovimientos.avisoAlEliminar(m)
                == "Internet hogar · −$ 110.000. El gasto fijo que pagaba quedará sin pagar. No se puede deshacer."
        )
    }

    @Test func elTextoDeCuantosMovimientosEsSingularOPlural() {
        #expect(TextosMovimientos.cuantos(0) == "0 movimientos")
        #expect(TextosMovimientos.cuantos(1) == "1 movimiento")
        #expect(TextosMovimientos.cuantos(12) == "12 movimientos")
    }
}
