import Foundation

public enum Bogota {
    public static let zona = TimeZone(identifier: "America/Bogota")!

    /// Calendario gregoriano en la zona de Bogotá; la semana empieza el lunes.
    public static var calendario: Calendar {
        var calendario = Calendar(identifier: .gregorian)
        calendario.timeZone = zona
        calendario.firstWeekday = 2
        return calendario
    }
}
