import CuentiaCore
import Foundation
import SwiftUI
import Testing
@testable import Cuentia

@Suite @MainActor struct AparienciaTests {
    @Test func cadaOpcionDaSuEsquemaDeColor() {
        #expect(Apariencia.claro.esquema == .light)
        #expect(Apariencia.oscuro.esquema == .dark)
        #expect(Apariencia.automatico.esquema == nil)
    }

    @Test func losNombresVanEnEspañol() {
        #expect(Apariencia.automatico.nombre == "Automático")
        #expect(Apariencia.claro.nombre == "Claro")
        #expect(Apariencia.oscuro.nombre == "Oscuro")
    }

    @Test func lasOpcionesSalenEnOrden() {
        #expect(Apariencia.allCases == [.automatico, .claro, .oscuro])
    }

    @Test func laAparienciaPorDefectoEsAutomatica() {
        #expect(Apariencia.porDefecto == .automatico)
    }

    @Test func unValorDesconocidoNoEsUnaApariencia() {
        #expect(Apariencia(rawValue: "x") == nil)
        #expect(Apariencia(rawValue: "") == nil)
        #expect(Apariencia(rawValue: "oscuro") == .oscuro)
    }

    /// `@AppStorage("apariencia")` lee lo guardado, cae en `Apariencia.porDefecto` si no hay nada y también si
    /// lo guardado ya no es una opción conocida.
    @Test func loGuardadoEmpiezaEnLoPorDefecto() throws {
        let nombre = "AparienciaTests-\(UUID().uuidString)"
        let almacen = try #require(UserDefaults(suiteName: nombre))
        defer { almacen.removePersistentDomain(forName: nombre) }

        let guardada = AppStorage(wrappedValue: Apariencia.porDefecto, Apariencia.clave, store: almacen)
        #expect(guardada.wrappedValue == Apariencia.porDefecto)
        #expect(guardada.wrappedValue == .automatico)

        almacen.set("oscuro", forKey: Apariencia.clave)
        #expect(guardada.wrappedValue == .oscuro)

        almacen.set("x", forKey: Apariencia.clave)
        #expect(guardada.wrappedValue == Apariencia.porDefecto)
    }
}

@Suite struct BarraProgresoTests {
    @Test func laBarraSeLlenaEnProporcion() {
        #expect(BarraProgreso.fraccion(valor: 0, tope: 100) == 0)
        #expect(BarraProgreso.fraccion(valor: 25, tope: 100) == 0.25)
        #expect(BarraProgreso.fraccion(valor: 100, tope: 100) == 1)
    }

    @Test func laBarraNoPasaDelCien() {
        #expect(BarraProgreso.fraccion(valor: 250, tope: 100) == 1)
    }

    @Test func sinTopeOConValorNegativoLaBarraEstaVacia() {
        #expect(BarraProgreso.fraccion(valor: 50, tope: 0) == 0)
        #expect(BarraProgreso.fraccion(valor: 50, tope: -10) == 0)
        #expect(BarraProgreso.fraccion(valor: -5, tope: 100) == 0)
    }

    @Test func laAlertaEmpiezaAlLlegarAlOchentaPorCiento() {
        // El mismo umbral del núcleo (`Umbrales`): desde el 80 % exacto ya es alerta.
        #expect(!BarraProgreso.enAlerta(valor: 79, tope: 100))
        #expect(BarraProgreso.enAlerta(valor: 80, tope: 100))
        #expect(BarraProgreso.enAlerta(valor: 81, tope: 100))
        #expect(BarraProgreso.enAlerta(valor: 100, tope: 100))
        #expect(BarraProgreso.enAlerta(valor: 250, tope: 100))
    }

    @Test func sinTopeNuncaHayAlerta() {
        #expect(!BarraProgreso.enAlerta(valor: 50, tope: 0))
        #expect(!BarraProgreso.enAlerta(valor: 0, tope: 0))
    }

    @Test func elOchentaPorCientoDeUnTopeGrandeEsExacto() {
        // 80 % de $ 4.933.333 = 3.946.666,4: un peso menos no alerta, un peso más sí.
        #expect(!BarraProgreso.enAlerta(valor: 3_946_666, tope: 4_933_333))
        #expect(BarraProgreso.enAlerta(valor: 3_946_667, tope: 4_933_333))
    }

    @Test func laBarraYElAvisoDelNucleoCoincidenEnElBorde() throws {
        // Donde `Umbrales` dice que el gasto cruzó el 80 %, la barra ya está en alerta, y un peso antes no.
        for tope in [100, 1_001, 4_500_000, 4_933_333] {
            let borde = (0...tope).first { Umbrales.cruzados(antes: $0 - 1, despues: $0, tope: tope, niveles: [0.8]) == [0.8] }
            let umbral = try #require(borde)
            #expect(BarraProgreso.enAlerta(valor: umbral, tope: tope), "tope \(tope)")
            #expect(!BarraProgreso.enAlerta(valor: umbral - 1, tope: tope), "tope \(tope)")
        }
    }
}

@Suite @MainActor struct TextosInicioTests {
    private func fecha(_ año: Int, _ mes: Int, _ dia: Int, hora: Int = 12) -> Date {
        let componentes = DateComponents(year: año, month: mes, day: dia, hour: hora)
        return Bogota.calendario.date(from: componentes)!
    }

    private func movimiento(
        _ comercio: String, mostrado: String = "", el dia: Date, monto: Int = 1_000,
        categoria: String = "comida", clase: Clase = .gasto, medio: Medio = .debito
    ) -> Movimiento {
        let m = Movimiento()
        m.comercioOriginal = comercio
        m.comercioMostrado = mostrado
        m.fecha = dia
        m.monto = monto
        m.categoriaID = categoria
        m.clase = clase
        m.medio = medio
        return m
    }

    @Test func elMesVaEnEspañolConMayuscula() {
        #expect(TextosInicio.mesYAño(fecha(2026, 12, 6)) == "Diciembre 2026")
        #expect(TextosInicio.mesYAño(fecha(2027, 1, 1)) == "Enero 2027")
        #expect(TextosInicio.mesYAño(fecha(2027, 9, 15)) == "Septiembre 2027")
    }

    @Test func elMesSeCuentaEnBogota() {
        // 2027-01-01 03:00 UTC son las 22:00 del 31 de diciembre en Bogotá.
        let finDeAño = Date(timeIntervalSince1970: 1_798_772_400)
        #expect(Bogota.calendario.component(.month, from: finDeAño) == 12)
        #expect(TextosInicio.mesYAño(finDeAño) == "Diciembre 2026")
    }

    @Test func losDiasQueFaltanVanEnSingularYPlural() {
        #expect(TextosInicio.faltan(26) == "faltan 26 días")
        #expect(TextosInicio.faltan(2) == "faltan 2 días")
        #expect(TextosInicio.faltan(1) == "falta 1 día")
    }

    @Test func loQueQuedaNuncaEsNegativo() {
        let sobra = TextosInicio.restante(gastado: 1_690_000, topeTotal: 4_930_000)
        #expect(sobra.texto == "Te quedan $ 3.240.000")
        #expect(!sobra.excedido)

        // Justo en el tope todavía no se pasó.
        let justo = TextosInicio.restante(gastado: 4_930_000, topeTotal: 4_930_000)
        #expect(justo.texto == "Te quedan $ 0")
        #expect(!justo.excedido)
    }

    @Test func siSePasaDiceCuantoSePasoYLoMarcaComoExcedido() {
        let pasado = TextosInicio.restante(gastado: 5_000_000, topeTotal: 4_930_000)
        #expect(pasado.texto == "Te pasaste por $ 70.000")
        #expect(pasado.excedido)
    }

    @Test func sinTopeNoSePasaNadie() {
        let sinTope = TextosInicio.restante(gastado: 500_000, topeTotal: 0)
        #expect(sinTope.texto == "Sin tope definido")
        #expect(!sinTope.excedido)

        let negativo = TextosInicio.restante(gastado: 500_000, topeTotal: -1)
        #expect(negativo.texto == "Sin tope definido")
        #expect(!negativo.excedido)

        let nadaGastado = TextosInicio.restante(gastado: 0, topeTotal: 0)
        #expect(nadaGastado.texto == "Sin tope definido")
        #expect(!nadaGastado.excedido)
    }

    @Test func elEstiloYElTextoSalenDelMismoCalculo() {
        // `excedido` y el texto "Te pasaste" van siempre juntos.
        for (gastado, tope) in [(0, 100), (100, 100), (101, 100), (5, 0), (5, -3)] {
            let r = TextosInicio.restante(gastado: gastado, topeTotal: tope)
            #expect(r.excedido == r.texto.hasPrefix("Te pasaste"))
        }
    }

    @Test func losUltimosVanDelMasNuevoAlMasViejoYSonCinco() {
        let movimientos = (1...8).map { movimiento("Tienda \($0)", el: fecha(2026, 12, $0)) }
        let ultimos = TextosInicio.ultimos(movimientos.shuffled(), hoy: fecha(2026, 12, 8))
        #expect(ultimos.map(\.comercioOriginal) == ["Tienda 8", "Tienda 7", "Tienda 6", "Tienda 5", "Tienda 4"])
    }

    @Test func sinMovimientosNoHayUltimos() {
        #expect(TextosInicio.ultimos([], hoy: fecha(2026, 12, 8)).isEmpty)
    }

    @Test func conMenosDeCincoSalenTodos() {
        let movimientos = [movimiento("A", el: fecha(2026, 12, 1)), movimiento("B", el: fecha(2026, 12, 2))]
        #expect(TextosInicio.ultimos(movimientos, hoy: fecha(2026, 12, 8)).map(\.comercioOriginal) == ["B", "A"])
    }

    @Test func losUltimosSonSoloLosDeEsteMes() {
        // El texto vacío de Inicio dice "este mes": un movimiento de noviembre no se muestra, aunque sea el más reciente
        // de los que hay.
        let movimientos = [
            movimiento("Noviembre", el: fecha(2026, 11, 30)),
            movimiento("Diciembre", el: fecha(2026, 12, 2)),
            movimiento("Enero", el: fecha(2027, 1, 3))
        ]
        #expect(TextosInicio.ultimos(movimientos, hoy: fecha(2026, 12, 8)).map(\.comercioOriginal) == ["Diciembre"])
        #expect(TextosInicio.ultimos([movimientos[0]], hoy: fecha(2026, 12, 8)).isEmpty)
    }

    @Test func elMesDeLosUltimosSeLeeEnBogotaNoEnUTC() {
        // 1 de diciembre 21:00 en Bogotá ya es 2 de diciembre en UTC; 30 de noviembre 23:00 en Bogotá es 1 de diciembre
        // en UTC: el primero es de diciembre y el segundo todavía de noviembre.
        let delMes = movimiento("Noche del 1", el: fecha(2026, 12, 1, hora: 21))
        let delAnterior = movimiento("Noche del 30", el: fecha(2026, 11, 30, hora: 23))
        #expect(TextosInicio.ultimos([delMes, delAnterior], hoy: fecha(2026, 12, 8)).map(\.comercioOriginal) == ["Noche del 1"])
    }

    @Test func elComercioMostradoPasaAlOriginal() {
        let dia = fecha(2026, 12, 6)
        #expect(TextosInicio.comercio(movimiento("EXITO CENTRO 123", mostrado: "Éxito Centro", el: dia)) == "Éxito Centro")
        #expect(TextosInicio.comercio(movimiento("EXITO CENTRO 123", el: dia)) == "EXITO CENTRO 123")
        #expect(TextosInicio.comercio(movimiento("", el: dia)) == "Sin comercio")
        #expect(TextosInicio.comercio(movimiento("RAPPI", mostrado: "   ", el: dia)) == "RAPPI")
    }

    @Test func laCategoriaSalePorSuNombreOPorSuId() {
        let comida = CategoriaGuardada()
        comida.id = "comida"
        comida.nombre = "Comida"
        #expect(TextosInicio.categoria("comida", en: [comida]) == "Comida")
        #expect(TextosInicio.categoria("borrada", en: [comida]) == "borrada")
    }

    @Test func losGastosSeMuestranConSignoMenos() {
        let dia = fecha(2026, 12, 6)
        #expect(TextosInicio.importe(movimiento("A", el: dia, monto: 187_450)) == "−$ 187.450")
        #expect(TextosInicio.importe(movimiento("A", el: dia, monto: 500_000, clase: .gastoFijo)) == "−$ 500.000")
    }

    @Test func losIngresosYLosMovimientosEntreCuentasNoLlevanSigno() {
        let dia = fecha(2026, 12, 6)
        #expect(TextosInicio.importe(movimiento("A", el: dia, monto: 3_000_000, clase: .ingreso)) == "$ 3.000.000")
        #expect(TextosInicio.importe(movimiento("A", el: dia, monto: 800_000, clase: .entreCuentas)) == "$ 800.000")
    }

    @Test func lasSiglasDicenElMedio() {
        #expect(TextosInicio.siglas(.credito) == "TC")
        #expect(TextosInicio.siglas(.debito) == "TD")
        #expect(Set(Medio.allCases.map(TextosInicio.siglas)).count == Medio.allCases.count)
    }
}
