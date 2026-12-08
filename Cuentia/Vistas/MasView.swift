import SwiftUI

/// "Más": la apariencia de la app y las secciones que no caben en la barra de pestañas.
struct MasView: View {
    @AppStorage(Apariencia.clave) private var apariencia: Apariencia = .porDefecto
    /// El mismo interruptor que lee `AvisosApp.revisar`: sin valor guardado está prendido.
    @AppStorage(AvisosApp.claveActivados) private var avisosDeTopes = true

    var body: some View {
        NavigationStack {
            Form {
                Section("Apariencia") {
                    Picker("Apariencia", selection: $apariencia) {
                        ForEach(Apariencia.allCases, id: \.self) { opcion in
                            Text(opcion.nombre).tag(opcion)
                        }
                    }
                    .pickerStyle(.segmented)
                }
                .listRowBackground(Color("Tarjeta"))

                Section {
                    NavigationLink("Importar movimientos") {
                        ImportarView()
                    }
                    NavigationLink("Captura automática (SMS)") {
                        CapturaView()
                    }
                    NavigationLink("Ahorros y patrimonio") {
                        AhorrosView()
                    }
                    NavigationLink("Préstamos") {
                        PrestamosView()
                    }
                }
                .listRowBackground(Color("Tarjeta"))

                Section {
                    Toggle("Avisos de topes", isOn: $avisosDeTopes)
                        .tint(Color("Acento"))
                } footer: {
                    Text("Una notificación cuando el gasto del mes llega al 50, 80 o 100 % del tope de la tarjeta o del débito, o al 80 % del de una categoría.")
                }
                .listRowBackground(Color("Tarjeta"))
            }
            .scrollContentBackground(.hidden)
            .background(Color("Fondo").ignoresSafeArea())
            .navigationTitle("Más")
        }
    }
}
