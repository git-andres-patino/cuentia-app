import CoreLocation
import CuentiaCore
import MapKit
import SwiftData
import SwiftUI

/// El mapa de dónde se compra: un marcador por cada compra del mes que llegó con ubicación (por el atajo del SMS), y
/// debajo las zonas donde más se gasta. Se cambia de mes con las flechas. Tocar un marcador abre el movimiento para
/// editarlo.
struct MapaGastosView: View {
    @Query(sort: \Movimiento.fecha) private var movimientos: [Movimiento]

    /// El "ahora" con el que se arma la pantalla (`hoyVigente` lo mantiene al día).
    @State private var hoy = Date.now
    /// Un día cualquiera del mes que se está viendo.
    @State private var mes = Date.now
    @State private var camara = MapCameraPosition.automatic
    /// El marcador que se tocó (el `id` del movimiento). Se limpia en cuanto se abre el movimiento.
    @State private var seleccion: UUID?
    /// El movimiento que se abrió para editar.
    @State private var editando: Movimiento?

    var body: some View {
        let delMes = MapaApp.delMes(movimientos, mes: mes)
        let marcadores = delMes.compactMap(Marcador.init)
        let zonas = MapaApp.zonas(movimientos, mes: mes)

        ScrollView {
            VStack(spacing: 16) {
                SelectorDeMes(
                    mes: mes,
                    puedeAvanzar: MapaApp.sePuedeAvanzar(desde: mes, hoy: hoy),
                    anterior: { mes = MapaApp.desplazar(mes, meses: -1) },
                    siguiente: { mes = MapaApp.desplazar(mes, meses: 1) }
                )

                if marcadores.isEmpty {
                    SinUbicaciones()
                } else {
                    Map(position: $camara, selection: $seleccion) {
                        ForEach(marcadores) { marcador in
                            Marker(marcador.nombre, coordinate: marcador.coordenada)
                                .tint(marcador.alto ? Color("Alerta") : Color("Acento"))
                                .tag(marcador.id)
                        }
                    }
                    .frame(height: 340)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color("Borde"))
                    }

                    ZonasQueMasGastan(zonas: zonas)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .background(Color("Fondo").ignoresSafeArea())
        .navigationTitle("Mapa")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $editando) { movimiento in
            EditarMovimientoView(movimiento: movimiento)
        }
        .onChange(of: seleccion) { _, tocado in
            guard let tocado else { return }
            editando = delMes.first { $0.id == tocado }
            seleccion = nil
        }
        // Cada mes se encuadra solo, a la medida de sus compras.
        .onChange(of: mesClave(mes)) { camara = .automatic }
        .hoyVigente($hoy)
    }
}

// MARK: - Piezas

/// Una compra lista para dibujarse: su `id`, el nombre del marcador, el punto y si se pasó de $ 200.000.
private struct Marcador: Identifiable {
    let id: UUID
    let nombre: String
    let coordenada: CLLocationCoordinate2D
    let alto: Bool

    init?(_ movimiento: Movimiento) {
        guard let latitud = movimiento.latitud, let longitud = movimiento.longitud else { return nil }
        id = movimiento.id
        nombre = MapaApp.nombre(movimiento)
        coordenada = CLLocationCoordinate2D(latitude: latitud, longitude: longitud)
        alto = MapaApp.esMontoAlto(movimiento.monto)
    }
}

/// "‹  Diciembre 2026  ›": el mes que se ve y las flechas para cambiarlo. No se puede pasar del mes de hoy.
private struct SelectorDeMes: View {
    let mes: Date
    let puedeAvanzar: Bool
    let anterior: () -> Void
    let siguiente: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            flecha("chevron.left", etiqueta: "Mes anterior", accion: anterior, activa: true)
            Text(TextosInicio.mesYAño(mes))
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Color("TextoSuave"))
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .accessibilityAddTraits(.isHeader)
            flecha("chevron.right", etiqueta: "Mes siguiente", accion: siguiente, activa: puedeAvanzar)
        }
        .frame(maxWidth: .infinity)
    }

    private func flecha(_ icono: String, etiqueta: String, accion: @escaping () -> Void, activa: Bool) -> some View {
        Button(action: accion) {
            Image(systemName: icono)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color("Acento"))
                .frame(width: 44, height: 44)
        }
        .buttonStyle(.plain)
        .disabled(!activa)
        .opacity(activa ? 1 : 0.3)
        .accessibilityLabel(etiqueta)
    }
}

private struct SinUbicaciones: View {
    var body: some View {
        ContentUnavailableView {
            Label {
                Text(MapaApp.textoSinUbicaciones)
            } icon: {
                Image(systemName: "mappin.slash")
            }
        }
        .foregroundStyle(Color("TextoSuave"))
        .padding(.top, 40)
    }
}

/// "Dónde gastas más": las zonas con su nombre, cuántas compras y cuánto se llevan.
private struct ZonasQueMasGastan: View {
    let zonas: [ZonaDeGasto]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Dónde gastas más")
                .font(.footnote)
                .foregroundStyle(Color("TextoSuave"))
                .accessibilityAddTraits(.isHeader)
                .padding(.bottom, 4)
            ForEach(Array(zonas.enumerated()), id: \.offset) { posicion, zona in
                if posicion > 0 { Divider().overlay(Color("Borde")) }
                FilaDeZona(zona: zona)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fondoDeTarjeta()
    }
}

private struct FilaDeZona: View {
    let zona: ZonaDeGasto

    @Environment(\.dynamicTypeSize) private var tamañoDeTexto

    var body: some View {
        // Con letra muy grande el monto va debajo del nombre.
        let layout = tamañoDeTexto.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))

        layout {
            VStack(alignment: .leading, spacing: 2) {
                Text(zona.nombre)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color("Texto"))
                Text(MapaApp.compras(zona.cantidad))
                    .font(.caption)
                    .foregroundStyle(Color("TextoSuave"))
            }
            if !tamañoDeTexto.isAccessibilitySize { Spacer(minLength: 8) }
            Text(Montos.formato(zona.total))
                .font(.system(.subheadline, design: .rounded, weight: .bold))
                .foregroundStyle(Color("Texto"))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(minHeight: 44)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(zona.nombre), \(MapaApp.compras(zona.cantidad)), \(Montos.formato(zona.total))")
    }
}
