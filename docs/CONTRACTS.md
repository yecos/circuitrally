# Contratos entre departamentos

Objetos tipados en `core/contracts/`. Un productor escribe y los demás solo leen. GDScript no puede impedir la escritura: es una regla que se comprueba en la revisión.

Para añadir un campo: issue de integración, campo con tipo y unidad, valor publicado por el productor y esta página actualizada, todo en el mismo PR.

## VehicleState
**Escribe:** `ArcadeCarController3D.publish_state()`, al final de cada paso de física (60 Hz). **Leen:** `VehiclePresenter3D`, `VehicleEffects3D`, audio, cámara, HUD, repetición y equipo de boxes. En Art Studio lo escribe la propia escena con valores simulados.

| Campo | Tipo | Unidad o rango |
| --- | --- | --- |
| `active` | bool | Falso si el coche no se está simulando |
| `ride_height` | float | m, altura del origen del coche sobre la superficie que pisa. El presentador baja el modelo esta distancia. 0 por defecto (Art Studio) |
| `speed_kmh` | float | km/h, sin signo |
| `longitudinal_speed` | float | m/s, positivo hacia delante |
| `lateral_speed_body` | float | m/s, positivo hacia la derecha |
| `planar_velocity` | Vector3 | m/s, ejes del mundo, sin componente vertical |
| `longitudinal_accel_g`, `lateral_accel_g` | float | g |
| `wheel_angular_speed` | float | rad/s, positivo hacia delante |
| `vehicle_slip_angle_deg` | float | grados |
| `drift_intensity` | float | 0 a 1 |
| `engine_rpm`, `idle_rpm`, `redline_rpm` | float | rpm |
| `current_gear` | int | -1 marcha atrás, 0 punto muerto, 1 o más |
| `is_shifting` | bool | Cambio de marcha en curso |
| `shift_kick` | float | 0 a 1, sacudida del cambio |
| `throttle_input`, `brake_input` | float | 0 a 1 |
| `steering_input` | float | -1 izquierda a 1 derecha |
| `steering_angle_deg` | float | grados en las ruedas, positivo a la derecha |
| `fuel_ratio` | float | 0 a 1 |
| `tire_health` | float | 0 gastado a 1 nuevo |
| `damage` | float | 0 intacto a 1 máximo; media ponderada de `part_damage` |
| `part_damage` | PackedFloat32Array | 13 valores de 0 intacta a 1 rota, uno por pieza; índices en el enum `VehicleState.Part` (parachoques delanteros y traseros por lado, radiador, motor, suspensión de cada rueda, costados y caja de cambios). `part(i)` lo lee sin salirse del rango |
| `engine_heat` | float | 0 normal a 1 sobrecalentado; sube si el radiador está dañado |
| `is_offroad`, `in_pit_lane`, `pit_servicing` | bool | |

Señal `impact_registered(impact_speed_mps: float, impulse_ns: float)`: contacto nuevo a más de 1 m/s, con la velocidad de choque en m/s y el impulso en N·s.

## RaceState
**Escribe:** `RaceManager3D.publish_state()`, en cada fotograma. **Leen:** `RaceHUD` y `TracksideBuilder3D`.

| Campo | Tipo | Unidad o rango |
| --- | --- | --- |
| `phase` | String | `formation`, `grid`, `lights`, `race`, `finished` |
| `flag` | String | `green`, `yellow`, `red`, `checkered` |
| `start_lights` | int | 0 a 5 |
| `position` | int | 1 es el primero |
| `lap`, `total_laps` | int | Vueltas completadas y totales |
| `sector` | int | 1 a 3 |
| `current_lap_time`, `last_lap_time`, `best_lap_time`, `last_sector_time` | float | Segundos; 0 si aún no existe |

Señales `phase_changed(phase)`, `flag_changed(flag)` y `start_lights_changed(count, green)`.

## WeatherState
**Escribe:** `WeatherController`. **Leen:** `LightingRig3D`, `WeatherEffects3D`, presentadores de vehículos, entorno y pista.

| Campo | Tipo | Unidad o rango |
| --- | --- | --- |
| `time_preset` | String | `day`, `golden_hour`, `night` |
| `rain_intensity` | float | 0 a 1, lluvia actual |
| `rain_target` | float | 0 a 1, lluvia hacia la que evoluciona |
| `surface_wetness` | float | 0 a 1, agua en la pista |

Señal `changed()`. `night_factor()` devuelve 1 de noche y 0 en el resto.

Hoy `surface_wetness` es igual a `rain_intensity` y **no modifica la adherencia**; lo garantizan `weather_visual_smoke` y `contracts_smoke`. Si GAME-03 decide que la lluvia reduzca el agarre, debe leer `TrackSpline.surface_wetness` y actualizar esas pruebas.

## Circuito
`TrackSpline` es la geometría compartida. Se modifica solo con `set_control_point()`, `set_bank()`, `replace_control_points()` y `reset_active_layout()`.

| Parte | Responsable | Dónde |
| --- | --- | --- |
| Trazado, peralte, longitud, sectores | Ambos | `get_world_transform_at_ratio()`, `sample_frame()`, `get_progress_ratio()` |
| Superficie que pisa el coche | Ambos | `get_drivable_surface_height()`, `is_on_track()`, `is_in_pit_zone()` |
| Posición de las barreras | Ambos | `get_barrier_offset()`, `barrier_conflicts()` |
| Colisiones | niyes112 | `TrackBarriers3D` |
| Mallas y materiales | yecos | `TrackVisuals3D` |
| Decoración | yecos | `TracksideBuilder3D`, fuera de `get_barrier_offset()` |
| Salida y trayectoria de los rivales | niyes112 | `get_world_transform_at_ratio()`, con `ratio` de 0 a 1 desde la meta |

Señales `track_rebuilt()` cuando cambia la geometría y `surface_wetness_changed(wetness: float)`.

### Rutas de punto a punto
`RallyRoute` hereda de `TrackSpline` y responde a las mismas llamadas, con estas diferencias: `get_length()` es la distancia de salida a meta; las fracciones se recortan a 0..1 en lugar de dar la vuelta; `get_sector_index()` va de 1 a 6; no hay boxes; `contains_surface_corridor()` es siempre verdadero y `get_drivable_surface_height()` incluye el terreno de la ruta; los métodos de edición devuelven `false`.

Llamadas propias, por distancia en metros desde la salida: `stage_length()`, `distance_at(posición, pista = -1)`, `frame_at_distance()`, `transform_at_distance()`, `spawn_transform(distancia, elevación)`, `terrain_height(posición)`. El terreno está en `RallyRoute.terrain` (`RallyTerrain`): `height_at(x, z)`, `sample(x, z)` con las zonas de muro, `water_level_at(x, z)`, `rivers`, `platforms` y `reservations()`. Los datos completos (ancho, peralte, pendiente, superficie, sector, marcas, curvas, eventos y segmentos) están en `RallyRoute.data` (`RallyRouteData`). Detalle en [VALLE_ANDINO_RALLY.md](VALLE_ANDINO_RALLY.md).

### Capas de streaming

`SegmentStreamLayer` (`core/contracts/segment_stream_layer.gd`) es lo que `RallyStreamer` carga y libera por segmentos. Cada departamento implementa la suya sin conocer la del otro: las mallas, `RallyVisualLayer` (presentación); las colisiones, la de RALLY-04B (#43, jugabilidad).

| Método | Hilo | Qué hace |
| --- | --- | --- |
| `prepare_threads()` | Principal, una vez | Crea lo que comparten los hilos (materiales, índices) |
| `prepare_segment(i) -> Variant` | WorkerThreadPool | Calcula mallas o formas. No toca el árbol de escena; solo lee datos compartidos |
| `commit_segment(i, preparado)` | Principal | Crea y añade los nodos. Pocos milisegundos: se monta un segmento por fotograma |
| `release_segment(i)` | Principal | Retira los nodos con `queue_free()` |

`follows_rivals = true` mantiene la capa también en el segmento de cada rival y el siguiente, aunque el jugador esté lejos. Es lo que necesitan las colisiones; las mallas solo siguen al jugador.

## Repetición
`ReplayManager3D` emite `replay_started`, `replay_pose_requested(pose: Transform3D)` y `replay_finished`. El coche responde con `begin_replay()`, `set_replay_pose()` y `end_replay()`.
