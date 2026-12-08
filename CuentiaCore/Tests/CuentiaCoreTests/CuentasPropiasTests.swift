import Testing
import Foundation
@testable import CuentiaCore

@Suite struct CuentasPropiasTests {
    let titular = CuentasPropias.titular

    // MARK: titular

    @Test func titularTraeLasVariantesDelNombre() {
        #expect(titular.nombres == [
            "JUAN PEREZ",
            "PEREZ GOMEZ JUAN CARLOS"
        ])
        #expect(titular.llaves.isEmpty)
    }

    // MARK: por nombre

    @Test func reconoceElNombreExacto() {
        #expect(titular.esPropia(destinatario: "JUAN PEREZ", llave: nil))
    }

    @Test func ignoraTildesMayusculasYEspacios() {
        #expect(titular.esPropia(destinatario: "juan pérez", llave: nil))
        #expect(titular.esPropia(destinatario: "  Juan   Perez ", llave: nil))
    }

    @Test func reconoceLasOtrasVariantes() {
        #expect(titular.esPropia(destinatario: "JUAN PEREZ G", llave: nil))
        #expect(titular.esPropia(destinatario: "PEREZ GOMEZ JUAN CARLOS", llave: nil))
    }

    @Test func reconoceVariantesSeguidasDeMasTexto() {
        // "JUAN PEREZ G" es el nombre truncado por el banco: la variante base más una inicial.
        let propias = CuentasPropias(nombres: ["JUAN PEREZ"], llaves: [])
        #expect(propias.esPropia(destinatario: "JUAN PEREZ G", llave: nil))
    }

    @Test func aceptaUnaSolaInicialDespuesDeLaVariante() {
        #expect(titular.esPropia(destinatario: "JUAN PEREZ G", llave: nil))
        #expect(titular.esPropia(destinatario: "juan pérez g", llave: nil))
    }

    @Test func rechazaMasDeUnaInicialOPalabrasCompletasDespuesDeLaVariante() {
        #expect(!titular.esPropia(destinatario: "JUAN PEREZ GOMEZ", llave: nil))
        #expect(!titular.esPropia(destinatario: "JUAN PEREZ HIJO", llave: nil))
        #expect(!titular.esPropia(destinatario: "JUAN PEREZ JR", llave: nil))
        #expect(!titular.esPropia(destinatario: "JUAN PEREZ C D", llave: nil))
        #expect(!titular.esPropia(destinatario: "JUAN PEREZ 1", llave: nil))
    }

    @Test func noReconocePersonasDistintas() {
        #expect(!titular.esPropia(destinatario: "JUAN HIJO", llave: nil))
        #expect(!titular.esPropia(destinatario: "MARIA PEREZ", llave: nil))
    }

    @Test func variantePegadaAOtraPalabraNoCuenta() {
        // Debe haber un espacio después de la variante: "JUAN PEREZZ" es otra persona.
        #expect(!titular.esPropia(destinatario: "JUAN PEREZZ", llave: nil))
    }

    @Test func sinDestinatarioNiLlaveNoEsPropia() {
        #expect(!titular.esPropia(destinatario: nil, llave: nil))
        #expect(!titular.esPropia(destinatario: "", llave: nil))
        #expect(!titular.esPropia(destinatario: "   ", llave: nil))
    }

    @Test func variantesVaciasNoCoincidenConNada() {
        let propias = CuentasPropias(nombres: ["", "   "], llaves: [])
        #expect(!propias.esPropia(destinatario: "", llave: nil))
        #expect(!propias.esPropia(destinatario: "CUALQUIERA", llave: nil))
    }

    // MARK: por llave

    @Test func reconoceUnaLlaveGuardada() {
        let propias = CuentasPropias(nombres: [], llaves: ["32XXXXXXXX"])
        #expect(propias.esPropia(destinatario: nil, llave: "32XXXXXXXX"))
    }

    @Test func laLlaveIgnoraEspaciosEnLosExtremos() {
        let propias = CuentasPropias(nombres: [], llaves: ["32XXXXXXXX"])
        #expect(propias.esPropia(destinatario: nil, llave: " 32XXXXXXXX\n"))
    }

    @Test func laLlaveDebeSerExacta() {
        let propias = CuentasPropias(nombres: [], llaves: ["32XXXXXXXX"])
        #expect(!propias.esPropia(destinatario: nil, llave: "32xxxxxxxx"))
        #expect(!propias.esPropia(destinatario: nil, llave: "32XXXXXXX"))
        #expect(!propias.esPropia(destinatario: nil, llave: ""))
    }

    @Test func llaveDesconocidaNoEsPropia() {
        #expect(!titular.esPropia(destinatario: nil, llave: "32XXXXXXXX"))
    }

    @Test func nombreOLlaveBasta() {
        let propias = CuentasPropias(nombres: ["JUAN PEREZ"], llaves: ["32XXXXXXXX"])
        #expect(propias.esPropia(destinatario: "OTRA PERSONA", llave: "32XXXXXXXX"))
        #expect(propias.esPropia(destinatario: "JUAN PEREZ", llave: "000"))
        #expect(!propias.esPropia(destinatario: "OTRA PERSONA", llave: "000"))
    }

    // MARK: Codable

    @Test func sePuedeGuardarYLeer() throws {
        let propias = CuentasPropias(nombres: ["JUAN PEREZ"], llaves: ["32XXXXXXXX"])
        let datos = try JSONEncoder().encode(propias)
        let leidas = try JSONDecoder().decode(CuentasPropias.self, from: datos)
        #expect(leidas == propias)
    }

    @Test func sinCamposSeLeeConLosNombresDelTitularYSinLlaves() throws {
        let leidas = try JSONDecoder().decode(CuentasPropias.self, from: Data(#"{}"#.utf8))
        #expect(leidas == CuentasPropias.titular)
        #expect(leidas.llaves.isEmpty)
    }

    @Test func conSoloLasLlavesConservaLasLlavesYCompletaLosNombres() throws {
        let leidas = try JSONDecoder().decode(CuentasPropias.self, from: Data(#"{"llaves":["32XXXXXXXX"]}"#.utf8))
        #expect(leidas.nombres == CuentasPropias.titular.nombres)
        #expect(leidas.llaves == ["32XXXXXXXX"])
    }

    @Test func conSoloLosNombresConservaLosNombresYDejaSinLlaves() throws {
        let leidas = try JSONDecoder().decode(CuentasPropias.self, from: Data(#"{"nombres":["JUAN PEREZ"]}"#.utf8))
        #expect(leidas.nombres == ["JUAN PEREZ"])
        #expect(leidas.llaves.isEmpty)
    }
}
