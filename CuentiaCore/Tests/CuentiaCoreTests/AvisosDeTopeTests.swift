import Testing
import Foundation
@testable import CuentiaCore

@Suite struct AvisosDeTopeTests {
    private let mes = "2026-12"

    private let topes = Topes(tarjeta: 4_500_000, debito: 2_500_000, porCategoria: [.comida: 600_000])

    private func nuevos(
        antes: ResumenMes,
        despues: ResumenMes,
        diasRestantes: Int = 12,
        yaEnviados: Set<String> = []
    ) -> [AvisoTope] {
        AvisosDeTope.nuevos(
            antes: antes, despues: despues, topes: topes, mes: mes,
            diasRestantes: diasRestantes, yaEnviados: yaEnviados
        )
    }

    // MARK: tarjeta

    @Test func tarjetaAl80Avisa() {
        let avisos = nuevos(antes: ResumenMes(tarjeta: 3_500_000), despues: ResumenMes(tarjeta: 3_600_000))
        #expect(avisos.count == 1)
        #expect(avisos[0].clave == "2026-12|tarjeta|80")
        #expect(avisos[0].titulo == "Tarjeta al 80 %")
        #expect(avisos[0].cuerpo.contains("Llevas $ 3.600.000 de $ 4.500.000 en la tarjeta este mes (80 %)."))
        #expect(avisos[0].cuerpo.contains("Faltan 12 días."))
    }

    @Test func tarjetaAl50Avisa() {
        let avisos = nuevos(antes: ResumenMes(tarjeta: 2_000_000), despues: ResumenMes(tarjeta: 2_300_000))
        #expect(avisos.map(\.clave) == ["2026-12|tarjeta|50"])
        #expect(avisos[0].cuerpo.contains("(50 %)."))
    }

    @Test func noRepiteLoYaEnviado() {
        let avisos = nuevos(
            antes: ResumenMes(tarjeta: 3_500_000), despues: ResumenMes(tarjeta: 3_600_000),
            yaEnviados: ["2026-12|tarjeta|80"]
        )
        #expect(avisos.isEmpty)
    }

    @Test func saltoGrandeSoloElMayor() {
        let avisos = nuevos(antes: ResumenMes(tarjeta: 0), despues: ResumenMes(tarjeta: 4_600_000))
        #expect(avisos.count == 1)
        #expect(avisos[0].clave == "2026-12|tarjeta|100")
        #expect(avisos[0].titulo == "Tarjeta al 100 %")
        #expect(avisos[0].cuerpo.contains("Llevas $ 4.600.000 de $ 4.500.000 en la tarjeta este mes (100 %)."))
    }

    @Test func sinCruzarUnNivelNoAvisa() {
        let avisos = nuevos(antes: ResumenMes(tarjeta: 3_600_000), despues: ResumenMes(tarjeta: 3_700_000))
        #expect(avisos.isEmpty)
    }

    @Test func loQueYaEstabaCruzadoNoVuelveSiSeGastaMas() {
        // El 80 % ya se cruzó antes de este gasto: solo cuenta el nivel que se cruza ahora.
        let avisos = nuevos(antes: ResumenMes(tarjeta: 3_700_000), despues: ResumenMes(tarjeta: 4_550_000))
        #expect(avisos.map(\.clave) == ["2026-12|tarjeta|100"])
    }

    @Test func sinTopeDeTarjetaNoAvisa() {
        let sinTope = Topes(tarjeta: 0, debito: 0, porCategoria: [:])
        let avisos = AvisosDeTope.nuevos(
            antes: ResumenMes(tarjeta: 0), despues: ResumenMes(tarjeta: 1_000_000), topes: sinTope,
            mes: mes, diasRestantes: 12, yaEnviados: []
        )
        #expect(avisos.isEmpty)
    }

    // MARK: débito

    @Test func debitoAl80Avisa() {
        let avisos = nuevos(antes: ResumenMes(debito: 1_900_000), despues: ResumenMes(debito: 2_050_000))
        #expect(avisos.count == 1)
        #expect(avisos[0].clave == "2026-12|debito|80")
        #expect(avisos[0].titulo == "Débito al 80 %")
        #expect(avisos[0].cuerpo.contains("Llevas $ 2.050.000 de $ 2.500.000 en el débito este mes (80 %)."))
    }

    @Test func tarjetaYDebitoAvisanPorSeparado() {
        let avisos = nuevos(
            antes: ResumenMes(tarjeta: 3_500_000, debito: 1_900_000),
            despues: ResumenMes(tarjeta: 3_600_000, debito: 2_050_000)
        )
        #expect(avisos.map(\.clave) == ["2026-12|tarjeta|80", "2026-12|debito|80"])
    }

    // MARK: categorías

    @Test func categoriaSoloAl80() {
        // Pasar el 50 % de una categoría no avisa.
        let al50 = nuevos(
            antes: ResumenMes(porCategoria: [.comida: 250_000]),
            despues: ResumenMes(porCategoria: [.comida: 310_000])
        )
        #expect(al50.isEmpty)

        let al80 = nuevos(
            antes: ResumenMes(porCategoria: [.comida: 250_000]),
            despues: ResumenMes(porCategoria: [.comida: 480_000])
        )
        #expect(al80.count == 1)
        #expect(al80[0].clave == "2026-12|comida|80")
        #expect(al80[0].titulo == "Comida y restaurantes al 80 %")
        #expect(al80[0].cuerpo.contains("Llevas $ 480.000 de $ 600.000 en Comida y restaurantes este mes (80 %)."))
        #expect(al80[0].cuerpo.contains("Faltan 12 días."))
    }

    @Test func categoriaNoAvisaAl100() {
        let avisos = nuevos(
            antes: ResumenMes(porCategoria: [.comida: 500_000]),
            despues: ResumenMes(porCategoria: [.comida: 650_000])
        )
        #expect(avisos.isEmpty)
    }

    @Test func categoriaQueNoEstabaEnElResumenCuentaDesdeCero() {
        let avisos = nuevos(antes: ResumenMes(), despues: ResumenMes(porCategoria: [.comida: 500_000]))
        #expect(avisos.map(\.clave) == ["2026-12|comida|80"])
    }

    @Test func categoriaSinTopeNoAvisa() {
        let avisos = nuevos(
            antes: ResumenMes(porCategoria: [.mercado: 100_000]),
            despues: ResumenMes(porCategoria: [.mercado: 5_000_000])
        )
        #expect(avisos.isEmpty)
    }

    @Test func categoriaConTopeEnCeroNoAvisa() {
        let conCero = Topes(tarjeta: 0, debito: 0, porCategoria: [.comida: 0])
        let avisos = AvisosDeTope.nuevos(
            antes: ResumenMes(porCategoria: [.comida: 0]), despues: ResumenMes(porCategoria: [.comida: 100_000]),
            topes: conCero, mes: mes, diasRestantes: 12, yaEnviados: []
        )
        #expect(avisos.isEmpty)
    }

    // MARK: días que faltan

    @Test func conUnDiaDiceFalta() {
        let avisos = nuevos(
            antes: ResumenMes(tarjeta: 3_500_000), despues: ResumenMes(tarjeta: 3_600_000), diasRestantes: 1
        )
        #expect(avisos[0].cuerpo.contains("Falta 1 día."))
        #expect(!avisos[0].cuerpo.contains("Faltan"))
    }

    @Test func sinDiasPorDelanteNoDiceCuantosFaltan() {
        let avisos = nuevos(
            antes: ResumenMes(tarjeta: 3_500_000), despues: ResumenMes(tarjeta: 3_600_000), diasRestantes: 0
        )
        #expect(avisos.count == 1)
        #expect(avisos[0].cuerpo.hasSuffix("(80 %)."))
    }

    // MARK: claves cruzadas

    @Test func clavesCruzadasIncluyeLosNivelesBajos() {
        let claves = AvisosDeTope.clavesCruzadas(
            antes: ResumenMes(tarjeta: 0), despues: ResumenMes(tarjeta: 4_600_000), topes: topes, mes: mes
        )
        #expect(claves == ["2026-12|tarjeta|50", "2026-12|tarjeta|80", "2026-12|tarjeta|100"])
    }

    @Test func clavesCruzadasJuntaTarjetaDebitoYCategorias() {
        let claves = AvisosDeTope.clavesCruzadas(
            antes: ResumenMes(tarjeta: 0, debito: 0, porCategoria: [.comida: 0]),
            despues: ResumenMes(tarjeta: 2_300_000, debito: 2_050_000, porCategoria: [.comida: 480_000]),
            topes: topes, mes: mes
        )
        #expect(claves == [
            "2026-12|tarjeta|50", "2026-12|debito|50", "2026-12|debito|80", "2026-12|comida|80"
        ])
    }

    @Test func clavesCruzadasVaciasSiNoSeCruzaNada() {
        let claves = AvisosDeTope.clavesCruzadas(
            antes: ResumenMes(tarjeta: 100_000), despues: ResumenMes(tarjeta: 200_000), topes: topes, mes: mes
        )
        #expect(claves.isEmpty)
    }
}
