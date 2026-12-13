---
id: interfaz
titulo: Interfaz
categoria: Arte y sonido
orden: 19
estado: en revisión
etiquetas: [hud, tacometro, copiloto, menus]
fuentes: [studio/galeria/img-20261212-01bff0.json, studio/galeria/img-20261212-5ed7fa.json, studio/galeria/img-20261212-6467aa.json]
---

Hoy existe el HUD de carrera (`presentation/ui/race_hud.gd`). HUD, menús e interfaz: ART-08 (#14).

## Estado actual — revisión del 12/12/2026

`race_hud.gd` construye etiquetas de texto dentro de paneles con posiciones absolutas para 1280×720 (`window/stretch/mode="canvas_items"`), con la fuente por defecto y textos en inglés. Muestra posición, vuelta y sector, tiempos, velocidad, marcha, RPM con una barra fina, gasolina/neumáticos/daño en porcentaje, derrape, semáforo de salida, bandera y una barra fija de controles. No hay ningún menú ni pausa en el juego.

## HUD propuesto, según los referentes de la Galería

Los conceptos `01bff0`, `5ed7fa` y `6467aa` coinciden en un HUD compacto de paneles oscuros, cifras blancas en cursiva y amarillo para el copiloto:

| Zona | Elemento | Dato del juego | Estado del dato |
| --- | --- | --- | --- |
| Arriba izquierda | Posición y clasificación (jugador resaltado en rojo) | `race.position` | Existe |
| Arriba centro | Progreso del tramo con parciales y rival fantasma | distancia recorrida sobre `TrackSpline` | Nuevo |
| Bajo el progreso | Notas del copiloto: ficha amarilla con flecha y grado, la anterior y la siguiente en pequeño, y la distancia | curvas anotadas en `core/track_data/rally` | Nuevo |
| Arriba derecha | Tiempo, parciales S1–S3 con diferencia en verde o rojo, mejor tiempo | `current_lap_time`, `best_lap_time`, `last_sector_time` | Existe; parciales de rivales nuevos |
| Abajo izquierda | Minimapa redondo | puntos de `TrackSpline` | Derivable |
| Abajo derecha | Tacómetro analógico: marcha, velocidad, zona roja, luces de cambio, turbo, testigos TC/ABS | `engine_rpm`, `redline_rpm`, `gear_display()`, `speed_kmh`, `is_shifting` | Existe; turbo por exponer en `VehicleState` |
| Junto al tacómetro | Silueta del coche con daño por zona y desgaste por rueda | `fuel_ratio`, `tire_health`, `damage` | Existe como valor único; por zona y rueda es nuevo |
| Centro | Contador de derrape solo al derrapar, con multiplicador | `vehicle_slip_angle_deg`, `drift_intensity` | Existe |

Maqueta interactiva (concepto, no captura de Godot): https://claude.ai/artifact/87ZsqCzA3Sxjx6gVSwyBjd — privada de Mateo hasta que la comparta.

## Cambios técnicos necesarios

- Anclar cada bloque a su esquina (anchors y contenedores) en lugar de posiciones absolutas, para pantallas anchas.
- Fuente propia y textos en español; estilo final según la identidad visual (ART-01, #7).
- Mover la ayuda de controles a la pausa o mostrarla solo al empezar.
- Datos nuevos del tramo (progreso, notas, parciales de rivales) por los contratos de `core/contracts/`, sin que `presentation/` llame a `gameplay/`.

## Menús pendientes

Inicio, selección de coche y tramo, pausa, opciones (gráficos, sonido, controles, mando) y resultados con acceso a la repetición.

Pendiente de definir: identidad visual del HUD (#7), conformidad de ambos desarrolladores (#4) y si el modo circuito usa el mismo HUD sin notas del copiloto.
