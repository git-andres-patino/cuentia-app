import CoreLocation
import CuentiaCore
import Foundation
import MapKit

/// Busca en Mapas los sitios que hay cerca de donde llegó un aviso, para afinar la categoría ("¿fue en un café?") y para
/// la pista "¿Fue aquí?". Mapas es un extra: si no responde a tiempo o falla, la captura sigue sin lugares.
enum BuscadorDeLugares {
    /// A cuántos metros a la redonda se busca.
    static let radioEnMetros: Double = 150
    /// Cuánto se espera a Mapas. El atajo corre al llegar el SMS y no debe quedarse esperando.
    static let limite: Duration = .seconds(3)

    /// Los sitios a `radioEnMetros` o menos de `ubicacion`, del más cercano al más lejano. Si Mapas falla, no hay
    /// internet o no contesta en `limite`, devuelve `[]`: la captura nunca falla por esto.
    static func cercanos(a ubicacion: CLLocation) async -> [LugarCercano] {
        let latitud = ubicacion.coordinate.latitude
        let longitud = ubicacion.coordinate.longitude
        return await conLimite(limite) { await buscar(latitud: latitud, longitud: longitud) } ?? []
    }

    /// El tipo de lugar que le corresponde a una categoría de Mapas: cafeterías y panaderías son `.cafe`; todo lo demás
    /// (o sin categoría) es `.otro`.
    static func tipo(de categoria: MKPointOfInterestCategory?) -> TipoLugar {
        switch categoria {
        case .cafe, .bakery: .cafe
        case .restaurant: .restaurante
        case .foodMarket: .supermercado
        default: .otro
        }
    }

    /// Los sitios que encontró Mapas, sin los que no tienen nombre y del más cercano al más lejano.
    static func ordenar(
        _ encontrados: [(nombre: String?, categoria: MKPointOfInterestCategory?, distancia: Double)]
    ) -> [LugarCercano] {
        encontrados
            .compactMap { sitio -> LugarCercano? in
                guard let nombre = sitio.nombre?.trimmingCharacters(in: .whitespacesAndNewlines), !nombre.isEmpty else {
                    return nil
                }
                return LugarCercano(nombre: nombre, tipo: tipo(de: sitio.categoria), distanciaMetros: sitio.distancia)
            }
            .sorted { $0.distanciaMetros < $1.distanciaMetros }
    }

    /// Corre `trabajo` y espera su resultado hasta `limite`. Si se acaba el tiempo antes, cancela el trabajo y devuelve
    /// `nil`; así se espera a lo más `limite` aunque el trabajo se demore (siempre que atienda la cancelación).
    static func conLimite<T: Sendable>(
        _ limite: Duration, _ trabajo: @escaping @Sendable () async -> T
    ) async -> T? {
        await withTaskGroup(of: T?.self) { grupo in
            grupo.addTask { await trabajo() }
            grupo.addTask {
                try? await Task.sleep(for: limite)
                return nil
            }
            // El primero que termine: el trabajo (con su resultado) o el reloj (con `nil`).
            let primero = await grupo.next() ?? nil
            grupo.cancelAll()
            return primero
        }
    }

    /// La búsqueda en Mapas. Cualquier error da `[]`. Se cancela si la tarea se cancela (el límite de tiempo).
    private static func buscar(latitud: Double, longitud: Double) async -> [LugarCercano] {
        let centro = CLLocationCoordinate2D(latitude: latitud, longitude: longitud)
        let origen = CLLocation(latitude: latitud, longitude: longitud)
        let busqueda = MKLocalSearch(
            request: MKLocalPointsOfInterestRequest(center: centro, radius: radioEnMetros)
        )
        let cancelable = Cancelable(busqueda)
        do {
            let respuesta = try await withTaskCancellationHandler {
                try await busqueda.start()
            } onCancel: {
                cancelable.cancelar()
            }
            return ordenar(respuesta.mapItems.map { sitio in
                let coordenada = sitio.placemark.coordinate
                let lugar = CLLocation(latitude: coordenada.latitude, longitude: coordenada.longitude)
                return (sitio.name, sitio.pointOfInterestCategory, lugar.distance(from: origen))
            })
        } catch {
            return []
        }
    }

    /// Deja cancelar la búsqueda desde el manejador de cancelación, que corre en otro hilo. `MKLocalSearch.cancel()` se
    /// puede llamar desde cualquier hilo.
    private final class Cancelable: @unchecked Sendable {
        private let busqueda: MKLocalSearch

        init(_ busqueda: MKLocalSearch) { self.busqueda = busqueda }

        func cancelar() { busqueda.cancel() }
    }
}
