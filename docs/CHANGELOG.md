# Cambios

## v7.3 — en desarrollo
### Corregido
- Cada reconstrucción de la pista dejaba en memoria los árboles rechazados por falta de espacio. Era la causa de los fallos de CI al cerrar Godot.
- Editar la pista de noche ya no devuelve los focos a su intensidad inicial.
- Cerrar la ventana del juego ya no deja generadores de sonido sin liberar: se espera 0,1 s a que el servidor de audio los suelte antes de salir.

### Cambiado
- El código se divide en `presentation/`, `gameplay/` y `core/`. La simulación, el contenido del mundo y la imagen no cambian: ver las huellas en los PR.
- `demo_world.gd` queda como composición. Clima, luces, entorno, HUD, colisiones y mallas de la pista tienen su propio módulo.
- Las pruebas se agrupan por departamento.
- Los PR se fusionan cuando la CI pasa, sin esperar la aprobación del otro desarrollador, salvo si tocan archivos de su departamento. `main` exige las pruebas de Linux y Windows en lugar de una aprobación.

### Añadido
- Contratos `VehicleState`, `RaceState` y `WeatherState`.
- Compilación y arranque automáticos en Windows y Linux, con artefactos descargables.
- Comprobaciones de recursos, arquitectura y propiedad de archivos.
- Comandos `rally` para el flujo de trabajo.
- Escenas Art Studio y Gameplay Lab.
- Cuatro coches GT (gt_r1 a gt_r4) en la parrilla, con tres niveles de detalle según la distancia y faros proyectados. Solo cambia el aspecto: la física no se toca.

## v7.2
- Base importada: Hermes Racing Runtime v7.2, commit eb683bd.
