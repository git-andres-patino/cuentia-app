import Foundation

/// Qué es un movimiento para el presupuesto. Solo `.gasto` cuenta contra los topes.
public enum Clase: String, Codable, Sendable {
    case gasto, gastoFijo, entreCuentas, prestamo, noEsMio, ingreso
}

/// Lo mínimo de un movimiento que se necesita para contar el mes.
public struct MovimientoBase: Hashable, Sendable {
    public var fecha: Date
    public var monto: Pesos
    public var medio: Medio
    public var categoria: Categoria
    public var clase: Clase

    public init(fecha: Date, monto: Pesos, medio: Medio, categoria: Categoria, clase: Clase) {
        self.fecha = fecha
        self.monto = monto
        self.medio = medio
        self.categoria = categoria
        self.clase = clase
    }
}

/// Los topes mensuales y el día de corte de la tarjeta.
public struct Topes: Codable, Hashable, Sendable {
    public var tarjeta: Pesos
    public var debito: Pesos
    public var hormiga: Pesos
    public var finDeSemana: Pesos
    /// Una compra de este valor o menos es gasto hormiga.
    public var umbralHormiga: Pesos
    public var diaCorteTarjeta: Int
    public var porCategoria: [Categoria: Pesos]

    public init(
        tarjeta: Pesos = 4_500_000,
        debito: Pesos = 2_500_000,
        hormiga: Pesos = 600_000,
        finDeSemana: Pesos = 2_000_000,
        umbralHormiga: Pesos = 50_000,
        diaCorteTarjeta: Int = 30,
        porCategoria: [Categoria: Pesos] = [
            .domicilios: 150_000,
            .comida: 600_000,
            .suscripciones: 370_000,
            .online: 500_000,
            .ropa: 300_000
        ]
    ) {
        self.tarjeta = tarjeta
        self.debito = debito
        self.hormiga = hormiga
        self.finDeSemana = finDeSemana
        self.umbralHormiga = umbralHormiga
        self.diaCorteTarjeta = diaCorteTarjeta
        self.porCategoria = porCategoria
    }

    /// Lee lo guardado aunque falte un campo: lo que no está toma el valor por defecto de `init`.
    public init(from decoder: Decoder) throws {
        let porDefecto = Topes()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        tarjeta = try c.decodeIfPresent(Pesos.self, forKey: .tarjeta) ?? porDefecto.tarjeta
        debito = try c.decodeIfPresent(Pesos.self, forKey: .debito) ?? porDefecto.debito
        hormiga = try c.decodeIfPresent(Pesos.self, forKey: .hormiga) ?? porDefecto.hormiga
        finDeSemana = try c.decodeIfPresent(Pesos.self, forKey: .finDeSemana) ?? porDefecto.finDeSemana
        umbralHormiga = try c.decodeIfPresent(Pesos.self, forKey: .umbralHormiga) ?? porDefecto.umbralHormiga
        diaCorteTarjeta = try c.decodeIfPresent(Int.self, forKey: .diaCorteTarjeta) ?? porDefecto.diaCorteTarjeta
        porCategoria = try c.decodeIfPresent([Categoria: Pesos].self, forKey: .porCategoria) ?? porDefecto.porCategoria
    }
}

/// Tope total del mes: tarjeta + débito + los gastos fijos que entran en el tope.
public func topeTotal(topes: Topes, fijosDelTope: Pesos) -> Pesos {
    topes.tarjeta + topes.debito + fijosDelTope
}

/// Lo gastado en el mes para compararlo con `topeTotal`: la tarjeta (en su ciclo) + el débito y el efectivo
/// (del mes) + los gastos fijos que ya se pagaron este mes. `hormiga`, `finDeSemana` y `porCategoria` no se
/// suman: son cortes de lo mismo, no gasto aparte. Los fijos no pasan por `ResumenMes` porque tienen su clase
/// (`.gastoFijo`) y la app los marca como pagados aparte; por eso llegan como `fijosPagados`.
public func gastoTotal(resumen: ResumenMes, fijosPagados: Pesos) -> Pesos {
    resumen.tarjeta + resumen.debito + fijosPagados
}

/// Lo gastado en el mes. La tarjeta sigue su ciclo de corte; lo demás, el mes calendario.
public struct ResumenMes: Equatable, Sendable {
    public var tarjeta: Pesos
    public var debito: Pesos
    public var hormiga: Pesos
    public var finDeSemana: Pesos
    /// Solo trae las categorías con algo gastado.
    public var porCategoria: [Categoria: Pesos]

    public init(
        tarjeta: Pesos = 0,
        debito: Pesos = 0,
        hormiga: Pesos = 0,
        finDeSemana: Pesos = 0,
        porCategoria: [Categoria: Pesos] = [:]
    ) {
        self.tarjeta = tarjeta
        self.debito = debito
        self.hormiga = hormiga
        self.finDeSemana = finDeSemana
        self.porCategoria = porCategoria
    }

    public static func calcular(_ movs: [MovimientoBase], en fecha: Date, topes: Topes) -> ResumenMes {
        let calendario = Bogota.calendario
        let ciclo = Ciclos.tarjeta(contiene: fecha, diaCorte: topes.diaCorteTarjeta)
        let mes = Ciclos.mes(contiene: fecha)

        var resumen = ResumenMes()
        for mov in movs where mov.clase == .gasto {
            let enMes = Ciclos.contiene(mes, mov.fecha)

            if mov.medio == .credito {
                if Ciclos.contiene(ciclo, mov.fecha) { resumen.tarjeta += mov.monto }
            } else if enMes {
                resumen.debito += mov.monto
            }

            guard enMes else { continue }

            if mov.monto > 0, mov.monto <= topes.umbralHormiga { resumen.hormiga += mov.monto }
            if mov.medio == .credito, esFinDeSemana(mov.fecha, calendario) {
                resumen.finDeSemana += mov.monto
            }
            resumen.porCategoria[mov.categoria, default: 0] += mov.monto
        }
        resumen.porCategoria = resumen.porCategoria.filter { $0.value != 0 }
        return resumen
    }

    /// Sábado o domingo en Bogotá (en el calendario gregoriano: 7 y 1).
    private static func esFinDeSemana(_ fecha: Date, _ calendario: Calendar) -> Bool {
        let dia = calendario.component(.weekday, from: fecha)
        return dia == 1 || dia == 7
    }
}

public enum Ciclos {
    /// `true` si `fecha` está en el intervalo, con el inicio incluido y el final excluido. Es el criterio de
    /// todos los periodos (mes y ciclo de la tarjeta): el instante del final ya es del periodo siguiente.
    /// `DateInterval.contains` incluye el final, por eso no se usa.
    public static func contiene(_ intervalo: DateInterval, _ fecha: Date) -> Bool {
        fecha >= intervalo.start && fecha < intervalo.end
    }

    /// El ciclo de la tarjeta que contiene `fecha`: desde el día siguiente al corte
    /// anterior, a las 00:00 de Bogotá, hasta el día siguiente al corte de este ciclo (sin incluirlo).
    /// El corte de un mes es `min(diaCorte, último día del mes)`.
    public static func tarjeta(contiene fecha: Date, diaCorte: Int) -> DateInterval {
        let calendario = Bogota.calendario
        let inicioDelMes = mes(contiene: fecha).start
        let despuesDelCorteDeEsteMes = primerDiaDespuesDelCorte(de: inicioDelMes, diaCorte, calendario)

        if fecha < despuesDelCorteDeEsteMes {
            let mesAnterior = calendario.date(byAdding: .month, value: -1, to: inicioDelMes)!
            let inicio = primerDiaDespuesDelCorte(de: mesAnterior, diaCorte, calendario)
            return DateInterval(start: inicio, end: despuesDelCorteDeEsteMes)
        } else {
            let mesSiguiente = calendario.date(byAdding: .month, value: 1, to: inicioDelMes)!
            let fin = primerDiaDespuesDelCorte(de: mesSiguiente, diaCorte, calendario)
            return DateInterval(start: despuesDelCorteDeEsteMes, end: fin)
        }
    }

    /// El mes calendario de Bogotá que contiene `fecha`: del día 1 a las 00:00 al día 1 del mes siguiente.
    public static func mes(contiene fecha: Date) -> DateInterval {
        Bogota.calendario.dateInterval(of: .month, for: fecha)!
    }

    /// 00:00 del día que sigue al corte del mes que contiene `fechaDelMes`.
    private static func primerDiaDespuesDelCorte(de fechaDelMes: Date, _ diaCorte: Int, _ calendario: Calendar) -> Date {
        let inicioDelMes = calendario.dateInterval(of: .month, for: fechaDelMes)!.start
        let diasDelMes = calendario.range(of: .day, in: .month, for: inicioDelMes)!.count
        let dia = min(max(diaCorte, 1), diasDelMes)
        return calendario.date(byAdding: .day, value: dia, to: inicioDelMes)!
    }
}

public enum Umbrales {
    /// El menor monto, en pesos enteros, que ya llegó a `nivel` del `tope`. Los 1e-6 absorben el error binario
    /// (0,07 × 100 da 7,000000000000001, que sin ellos pediría 8).
    private static func umbral(tope: Pesos, nivel: Double) -> Pesos {
        Int((Double(tope) * nivel - 1e-6).rounded(.up))
    }

    /// `true` si `valor` ya llegó a `nivel` del `tope` (por ejemplo 0.8): `valor >= ceil(tope * nivel)`, el mismo
    /// umbral con el que `cruzados` decide si un nivel se cruzó. Sin tope (0 o menos) no se llega a ningún nivel.
    public static func alcanza(valor: Pesos, tope: Pesos, nivel: Double) -> Bool {
        tope > 0 && valor >= umbral(tope: tope, nivel: nivel)
    }

    /// Los niveles (por ejemplo 0.5, 0.8 y 1.0 del tope) que el gasto cruzó al pasar de `antes` a `despues`.
    /// Un nivel se cruza si `antes < umbral` y `despues >= umbral`, con `umbral = ceil(tope * nivel)` en pesos enteros.
    public static func cruzados(
        antes: Pesos,
        despues: Pesos,
        tope: Pesos,
        niveles: [Double] = [0.5, 0.8, 1.0]
    ) -> [Double] {
        guard tope > 0 else { return [] }
        return niveles.filter { nivel in
            let umbral = umbral(tope: tope, nivel: nivel)
            return antes < umbral && despues >= umbral
        }
    }
}
