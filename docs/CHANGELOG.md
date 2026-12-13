# Cambios

## v7.3 — en desarrollo
### Corregido
- Cada reconstrucción de la pista dejaba en memoria los árboles rechazados por falta de espacio. Era la causa de los fallos de CI al cerrar Godot.
- Editar la pista de noche ya no devuelve los focos a su intensidad inicial.
- Cerrar la ventana del juego ya no deja generadores de sonido sin liberar: se espera a que el servidor de audio los suelte antes de salir.
- Art Studio y las pruebas que crean sonido también esperan antes de salir. La espera es común (`CleanExit`, 0,25 s). En Linux, 0,05 s no siempre bastaba y 0,1 s sí; se deja margen para la CI de Windows.
- Cambiar de librea o de escenario en Art Studio ya no deja a veces colgado Godot al cerrar: el coche anterior se borra al final del fotograma en lugar de al instante (`art_studio_smoke` se colgaba en 3 de cada 10 ejecuciones; 0 de 40 después).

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

## v7.2
- Base importada: Hermes Racing Runtime v7.2, commit eb683bd.
