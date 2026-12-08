import SwiftData
import SwiftUI

@main
struct CuentiaApp: App {
    var body: some Scene {
        WindowGroup {
            RaizView()
        }
        // El mismo contenedor que usa el atajo del SMS; se abre y se pone al día la primera vez que se pide (aquí, antes de
        // que se dibuje la primera pantalla).
        .modelContainer(Almacen.contenedor)
    }
}
