# Cambios

## v7.3 — en desarrollo
### Corregido
- Los coches flotaban unos 0,41 m sobre la pista. El origen del coche es su base (la caja de colisión va de 0 a 0,72 m y los modelos tienen las ruedas a la altura 0), pero `ride_height` lo colocaba 0,48 m sobre el asfalto. Ahora `ride_height` vale 0,07 m (antes 0,48): el fondo de los neumáticos GT queda entre 0 y 5 mm del asfalto y el centro de las ruedas a 0,31-0,32 m, igual que `wheel_radius`. La caja de colisión baja lo mismo; las pruebas de colisiones y barreras siguen pasando.
- El coche avanzaba a tirones en monitores de más de 60 Hz: la física va a 60 Hz y la cámara lo seguía en cada fotograma. Se activa la interpolación de física, la cámara sigue la posición interpolada y el coche la reinicia al teletransportarse y durante la repetición. La simulación no cambia (huella `sim` idéntica).
- Cada reconstrucción de la pista dejaba en memoria los árboles rechazados por falta de espacio. Era la causa de los fallos de CI al cerrar Godot.
- Editar la pista de noche ya no devuelve los focos a su intensidad inicial.
- Cerrar la ventana del juego ya no deja generadores de sonido sin liberar: se espera a que el servidor de audio los suelte antes de salir.
- Art Studio y las pruebas que crean sonido también esperan antes de salir. La espera es común (`CleanExit`, 0,25 s). En Linux, 0,05 s no siempre bastaba y 0,1 s sí; se deja margen para la CI de Windows.
- Los coches ya no se dibujan 0,48 m por encima de la calzada: `VehicleState.ride_height` dice al presentador cuánto bajar el modelo. Ocurría desde la v7.2 en todas las pistas.

### Cambiado
- «Juego» abre Valle Andino (25 km, punto a punto) en lugar del circuito: se fusiona la rama `exp/valle-andino-camera-playtest` (PR #61) y `run/main_scene` pasa a `scenes/development/valle_andino_playtest.tscn`. La escena usa el HUD de carrera en modo tramo (km recorridos, sector por nombre, seis marcas de sector, posición frente a los 5 rivales, minimapa de la ruta). El circuito de 2,8 km sigue en `scenes/main.tscn` y en el Hub como «Circuito de entrenamiento». El arte completo necesita el paquete privado (`node tools/dev/install_valle_art.mjs`).
- HUD de carrera nuevo según los referentes de la Galería (`studio/gdd/19-interfaz.md`): tacómetro analógico con zona roja y luces de cambio, marcha y velocidad; minimapa con el jugador y los rivales; barra de progreso de la vuelta con sectores; panel de tiempos; silueta del coche con daño y neumáticos; contador de derrape que solo aparece al derrapar; ayuda de controles solo antes de la salida y los primeros 8 s. Textos en español, fuentes del sistema (sin archivos nuevos) y bloques anclados a las esquinas. Solo cambia la presentación.
- Derrape más fluido con teclado (jugador y rivales). Nueva asistencia de derrape: con gas y ya derrapando, el ángulo se acerca de forma progresiva al que pide el volante (de 10° contravolanteando a 28° girando hacia la curva) y se apaga al soltar el gas. El tope de ángulo y el límite de giro dejan de actuar en seco. Valores anterior → nuevo: `stability_assist` 0.36 → 0.24, `max_controlled_slip_deg` 25 → 32, nuevos `drift_assist_strength` 0 → 5, `slip_limit_softness` 0 → 0.35, `yaw_cap_smoothing` 0 → 14 (con 0 se recupera el comportamiento anterior). Medido sosteniendo un derrape a 75 km/h con el teclado: oscilación del ángulo ±1,1° (antes ±8,1°), brusquedad del giro 14 °/s² (antes 34), ángulo medio 21,2° (antes 12,4°), entra en 0,98 s (antes 1,13 s). Sin cambios en estabilidad: curva a fondo a 90 km/h 27,0° sin trompo (antes 26,9°) y volantazo a 120 km/h estable en 0,72 s.
- Controles: Espacio frena sin meter nunca la marcha atrás (acción `brake`); la marcha atrás sigue en S/↓. El turbo pasa de Espacio a Shift.
- Conducción más ágil y estable (jugador y rivales comparten física). Valores anterior → nuevo: `tire_mu` 1.18 → 1.26, `rear_cornering_stiffness` 80000 → 90000, `stability_assist` 0.24 → 0.36, `max_controlled_slip_deg` 30 → 25, `spin_recovery_strength` 12 → 15, `max_steer_high_speed_deg` 8.5 → 5.0, `steering_return_rate` 7.0 → 8.5. Medido: tras un volantazo a 120 km/h se estabiliza en 0,70 s (antes 0,85 s); curva a fondo a 90 km/h, deslizamiento máximo 26,9° (antes 32,7°); derrape 20,2° con recuperación en 0,83 s (antes 31,2° y 1,16 s); 0-100 en 6,55 s (antes 7,08 s); frenada 100-0 en 33,7 m (antes 34,4 m).
- Nuevo flujo de trabajo: el día a día se publica directamente en `develop`, sin issues ni pull requests obligatorios. `main` queda como rama estable protegida. Los comandos `desarrollar`, `revisar`, `integrar` y `finalizar ISSUE` se sustituyen por INICIAR, SINCRONIZAR y FINALIZAR.
- El código se divide en `presentation/`, `gameplay/` y `core/`. La simulación, el contenido del mundo y la imagen no cambian: ver las huellas en los PR.
- `demo_world.gd` queda como composición. Clima, luces, entorno, HUD, colisiones y mallas de la pista tienen su propio módulo.
- Las pruebas se agrupan por departamento.
- Los PR se fusionan cuando la CI pasa, sin esperar la aprobación del otro desarrollador, salvo si tocan archivos de su departamento. `main` exige las pruebas de Linux y Windows en lugar de una aprobación.

### Añadido
- **Studio Core** (V1 de Circuit Rally Studio Hub): panel del proyecto con portada, estado del repositorio, validación, últimas imágenes y modelos, tareas prioritarias, actividad y versiones; **Game Design Bible** en `studio/gdd/` (23 secciones creadas solo con datos de la documentación existente, edición, estados, documentos enlazados e historial de Git); **galería** con fichas de metadatos, distinción entre concepto y captura, importación por arrastre sin duplicados; **catálogo de assets** leído de los GLB (triángulos, materiales, texturas, LOD, pivotes de rueda, dónde se usa cada modelo, procedencia documentada) con fichas editables e importación de modelos; **búsqueda global** en el GDD, la galería, los assets y la documentación.
- **Circuit Rally Hub** (`tools/hub/`): launcher de escritorio para Linux y Windows. Abre el juego, Godot, Art Studio, Gameplay Lab y Blender; actualiza, publica y sincroniza con una acción; muestra la actividad de ambos desarrolladores, las tareas (Issues) en cuatro estados, el contexto compartido, los registros del juego y las pruebas; abre Claude Code y Codex en el proyecto.
- Instrucciones **INICIAR**, **SINCRONIZAR** y **FINALIZAR** (`node tools/hub/rally.mjs`), las mismas que usa el Hub: respaldo local de lo no guardado, integración sin force push, rama `rescate/…` ante conflictos, bloqueo de secretos, temporales y archivos de más de 50 MB, y comprobaciones antes de publicar.
- Contexto compartido para los asistentes en `studio/`: estado, coordinación y un registro de sesiones por desarrollador.
- Estrategia de recursos grandes en `docs/RECURSOS.md`.
- Valle Andino Rally, fase 2 (#40): ruta de punto a punto de 25.000 m medidos en 3D, seis sectores, 120 curvas, de 1.450 a 2.300 m. Se genera de forma determinista desde `core/track_data/rally/valle_andino.json` y se conduce con la física actual (16:57 con el piloto automático). Aún sin mallas ni colisiones: ver `docs/VALLE_ANDINO_RALLY.md`.
- Valle Andino Rally, fase 4A (#42): mallas de la ruta por segmentos de 500 m, sin costuras. Incluye calzada con su superficie (asfalto, adoquín, grava), arcenes, marcas viales colombianas, puentes con pilas, túneles iluminados, ríos y terreno por teselas en tres detalles más el horizonte. Todo con materiales procedurales.
- Valle Andino Rally, fase 3 (#41): terreno determinista adaptado a la carretera, con taludes, muros, precipicios, tres ríos bajo los puentes, montaña sobre los túneles y plataformas para edificios. Lo comparten la física y las futuras mallas.
- Herramientas `tools/dev/rally_route_report.gd` (validación, vista cenital y perfil) y `tools/dev/rally_full_drive.gd` (recorrido completo).
- Contratos `VehicleState`, `RaceState` y `WeatherState`.
- Compilación y arranque automáticos en Windows y Linux, con artefactos descargables.
- Comprobaciones de recursos, arquitectura y propiedad de archivos.
- Comandos `rally` para el flujo de trabajo.
- Escenas Art Studio y Gameplay Lab.
- Cuatro coches GT (gt_r1 a gt_r4) en la parrilla, con tres niveles de detalle según la distancia y faros proyectados. Solo cambia el aspecto: la física no se toca.

## v7.2
- Base importada: Hermes Racing Runtime v7.2, commit eb683bd.
