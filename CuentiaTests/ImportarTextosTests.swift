import CuentiaCore
import Foundation
import Testing
@testable import Cuentia

@Suite struct ImportarTextosTests {
    private func fecha(_ día: Int, _ hora: Int, _ minuto: Int, mes: Int = 12) -> Date {
        Bogota.calendario.date(from: DateComponents(year: 2026, month: mes, day: día, hour: hora, minute: minuto))!
    }

    private func movimiento(
        _ monto: Int, clase: Clase = .gasto, medio: Medio = .credito, el fecha: Date
    ) -> MovimientoImportable {
        MovimientoImportable(
            fecha: fecha, monto: monto, comercio: "EXITO", medio: medio, cuenta: "9876", clase: clase,
            categoria: .mercado, textoOriginal: "", camposConDato: 1
        )
    }

    @Test func elBotonDiceCuantosMovimientosSeImportan() {
        #expect(TextosImportar.botonImportar(45) == "Importar 45 movimientos")
        #expect(TextosImportar.botonImportar(1) == "Importar 1 movimiento")
    }

    @Test func elTituloDeLosNuevosLlevaLaCuenta() {
        #expect(TextosImportar.tituloDeLosNuevos(45) == "Movimientos nuevos (45)")
    }

    @Test func elTituloDeLosRepetidosLlevaLaCuenta() {
        #expect(TextosImportar.tituloDeLosRepetidos(3) == "Ya estaban (3)")
    }

    @Test func laFechaSeEscribeConElDiaElMesYLaHoraDeBogota() {
        #expect(TextosImportar.fechaYHora(fecha(5, 15, 31)) == "5 dic · 15:31")
        #expect(TextosImportar.fechaYHora(fecha(30, 5, 7, mes: 11)) == "30 nov · 05:07")
    }

    @Test func elDetalleDeUnGastoLlevaLaCategoriaYElMedio() {
        let m = movimiento(54_300, el: fecha(5, 15, 31))
        #expect(TextosImportar.detalle(m, categoria: "Mercado") == "5 dic · 15:31 · Mercado · Crédito")
    }

    @Test func elDetalleDeUnIngresoYDeLoQueVaEntreCuentasLoDice() {
        let ingreso = movimiento(118_000, clase: .ingreso, medio: .transferencia, el: fecha(3, 11, 25))
        #expect(TextosImportar.detalle(ingreso, categoria: "Otros") == "3 dic · 11:25 · Ingreso · Transferencia")
        let entre = movimiento(1_500_000, clase: .entreCuentas, medio: .transferencia, el: fecha(4, 10, 28))
        #expect(TextosImportar.detalle(entre, categoria: "Otros") == "4 dic · 10:28 · Entre tus cuentas · no es gasto · Transferencia")
    }

    @Test func elImporteTraeSuSignoComoEnMovimientos() {
        #expect(TextosImportar.importe(movimiento(54_300, el: fecha(5, 15, 31))) == "−$ 54.300")
        #expect(TextosImportar.importe(movimiento(1_500_000, clase: .entreCuentas, el: fecha(4, 10, 28))) == "→ $ 1.500.000")
        #expect(TextosImportar.importe(movimiento(6_500_000, clase: .ingreso, el: fecha(1, 10, 12))) == "$ 6.500.000")
    }

    @Test func elResumenDiceLoQuePaso() {
        func resumen(_ guardados: Int, repetidos: Int = 0, noLeidos: Int = 0) -> ResumenDeImportacion {
            ResumenDeImportacion(
                guardados: guardados, repetidos: repetidos, ignorados: 0,
                noLeidos: Array(repeating: AvisoCorreo(fecha: nil, texto: "x"), count: noLeidos), fijosMarcados: []
            )
        }
        #expect(TextosImportar.tituloDelResumen(resumen(45)) == "Se importaron 45 movimientos")
        #expect(TextosImportar.tituloDelResumen(resumen(1)) == "Se importó 1 movimiento")
        #expect(TextosImportar.tituloDelResumen(resumen(0, repetidos: 45)) == "No se agregó nada")
        #expect(TextosImportar.subtituloDelResumen(resumen(0, repetidos: 45)) == "Todo lo del archivo ya estaba guardado.")
        #expect(TextosImportar.subtituloDelResumen(resumen(0, noLeidos: 2)) == "Ningún aviso del archivo era un movimiento nuevo.")
        #expect(TextosImportar.subtituloDelResumen(resumen(45)) == "Ya puedes verlos en Movimientos y en Inicio.")
    }

    @Test func laListaDeFijosSeEscribeConComasYUnaY() {
        #expect(TextosImportar.lista([]) == "")
        #expect(TextosImportar.lista(["Arriendo"]) == "Arriendo")
        #expect(TextosImportar.lista(["Arriendo", "Servicios públicos"]) == "Arriendo y Servicios públicos")
        #expect(TextosImportar.lista(["A", "B", "C"]) == "A, B y C")
    }
}
