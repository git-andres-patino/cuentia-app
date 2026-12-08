# Cuentia

App de finanzas personales para iPhone, hecha en SwiftUI. Lee los avisos de compra del banco (por SMS con una automatización de Atajos, o importando los correos) y te muestra en qué se va la plata, sin duplicar una compra que llega por SMS y por correo.

## Qué hace
- **Inicio:** cuánto llevas gastado en el mes contra tus topes, por tarjeta y por débito.
- **Movimientos:** lista con búsqueda y filtros, categorías automáticas (y las tuyas), y un mapa de dónde compras.
- **Gastos fijos:** se marcan solos cuando llega el pago que coincide.
- **Créditos, ahorros, bienes y préstamos:** deuda total, cuotas del mes y patrimonio.
- **Captura en tiempo real:** una acción de Atajos ("Registrar aviso del banco") anota cada compra apenas llega el SMS, con la ubicación.
- **Avisos de topes:** notificaciones cuando cruzas el 50, 80 o 100 % de un tope.

Hoy entiende los avisos de Bancolombia (Colombia, pesos).

## Datos de ejemplo
Todos los datos de este repositorio (salario, gastos fijos, créditos, ahorros, avisos de prueba y las pantallas de `docs/diseno/`) son **inventados**.

## Cómo compilar
Requisitos: macOS con Xcode 16 o más nuevo, iOS 17+, y [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
xcodegen generate
open Cuentia.xcodeproj
```

En Xcode elige tu equipo de firma y cambia el identificador `com.ejemplo.cuentia` por uno tuyo.

Pruebas:
- Núcleo: `cd CuentiaCore && swift test`
- App: `xcodebuild test -project Cuentia.xcodeproj -scheme Cuentia -destination 'platform=iOS Simulator,name=iPhone 16'`

## Estructura
- `CuentiaCore/`: lógica sin interfaz (lector de avisos, importador sin duplicados, categorías, topes, créditos).
- `Cuentia/`: la app SwiftUI + SwiftData.
- `CuentiaTests/`: pruebas de la app.
- `docs/diseno/`: las pantallas del diseño.
