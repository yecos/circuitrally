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
- Valle Andino Rally, fase 2 (#40): ruta de punto a punto de 25.000 m medidos en 3D, seis sectores, 120 curvas, de 1.450 a 2.300 m. Se genera de forma determinista desde `core/track_data/rally/valle_andino.json` y se conduce con la física actual (16:57 con el piloto automático). Aún sin mallas ni colisiones: ver `docs/VALLE_ANDINO_RALLY.md`.
- Valle Andino Rally, fase 8 (#47): catálogo de 26 recursos provisionales con medidas y anclaje, que se pueden sustituir por modelos de Blender sin tocar el código. Incluye casas coloniales, iglesia, fincas cafeteras, vegetación por bioma, rocas, guardarraíles, muros, señales, público y pórticos. Se colocan de forma determinista por segmento con MultiMesh.
- Rally Track Studio (#46): `rally.sh track-studio` abre una escena para inspeccionar Valle Andino. Permite volar y ver la ruta desde arriba, ir a cualquier km y ver sectores, curvas, minimapa, perfil de pendientes, iluminación y medidas de rendimiento.
- Valle Andino Rally, fase 5 (#44): `RallyStreamer` carga y libera los segmentos alrededor del jugador y los rivales. Prepara las mallas en hilos y las monta repartidas entre fotogramas, sin tirones medidos al cruzar segmentos. Capas separadas para mallas y colisiones (`SegmentStreamLayer`).
- Valle Andino Rally, fase 4A (#42): mallas de la ruta por segmentos de 500 m, sin costuras. Incluye calzada con su superficie (asfalto, adoquín, grava), arcenes, marcas viales colombianas, puentes con pilas, túneles iluminados, ríos y terreno por teselas en tres detalles más el horizonte. Todo con materiales procedurales.
- Valle Andino Rally, fase 3 (#41): terreno determinista adaptado a la carretera, con taludes, muros, precipicios, tres ríos bajo los puentes, montaña sobre los túneles y plataformas para edificios. Lo comparten la física y las futuras mallas.
- Herramientas `tools/dev/rally_route_report.gd` (validación, vista cenital y perfil) y `tools/dev/rally_full_drive.gd` (recorrido completo).
- Contratos `VehicleState`, `RaceState` y `WeatherState`.
- Compilación y arranque automáticos en Windows y Linux, con artefactos descargables.
- Comprobaciones de recursos, arquitectura y propiedad de archivos.
- Comandos `rally` para el flujo de trabajo.
- Escenas Art Studio y Gameplay Lab.

## v7.2
- Base importada: Hermes Racing Runtime v7.2, commit eb683bd.
