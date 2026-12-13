# Arquitectura

```text
presentation/  ──lee──▶  core/contracts/  ◀──escribe──  gameplay/
      ▲                  core/track_data/                   ▲
      │                  core/game_state/                   │
      └───────────────  core/integration/  ─────────────────┘
                        (crea y conecta)
```

`presentation/` y `gameplay/` no se conocen. `core/` no depende de ninguno, salvo `core/integration/`, que crea ambos y los conecta. `tools/ci/check_architecture.py` lo comprueba en cada PR.

## Módulos

| Carpeta | Responsable | Contenido |
| --- | --- | --- |
| `core/contracts/` | Ambos | `VehicleState`, `RaceState`, `WeatherState` y `SegmentStreamLayer`. Ver [CONTRACTS.md](CONTRACTS.md) |
| `core/track_data/` | Ambos | `TrackSpline`: trazado, peralte, boxes, sectores y posición de barreras. `TerrainProfile`: altura del terreno |
| `core/track_data/rally/` | Ambos | Rutas de punto a punto: `RallyRouteBuilder` genera `RallyRouteData` desde un diseño JSON, `RallyRouteValidator` lo comprueba, `RallyTerrain` da la altura del terreno adaptado a la carretera y `RallyRoute` lo ofrece todo con la interfaz de `TrackSpline`. Ver [VALLE_ANDINO_RALLY.md](VALLE_ANDINO_RALLY.md) |
| `core/game_state/` | Ambos | `WeatherController`: hora, lluvia y agua en la pista |
| `core/integration/` | Ambos | `demo_world.gd`: escena principal. `TrackAssembly`: une un circuito con sus colisiones y mallas. `RallyStreamer`: carga y libera por segmentos las capas de una ruta de punto a punto. `HermesRuntimeBridge`: control externo por TCP local |
| `gameplay/vehicles/` | niyes112 | `ArcadeCarController3D`: conducción, transmisión, colisiones, daños y consumos |
| `gameplay/opponents/` | niyes112 | `AIRacer3D`: decisiones de los rivales sobre la misma física |
| `gameplay/race/` | niyes112 | `RaceManager3D`: formación, salida, vueltas, tiempos y posiciones |
| `gameplay/collisions/` | niyes112 | `TrackBarriers3D`: barreras físicas |
| `gameplay/controls/` | niyes112 | `InputActions`: acciones y teclas |
| `presentation/vehicles/` | yecos | `VehiclePresenter3D`: carrocería, ruedas y luces. `VehicleLiveries`: colores |
| `presentation/effects/` | yecos | `VehicleEffects3D`: humo, polvo, agua, chispas y marcas |
| `presentation/audio/` | yecos | Motor, neumáticos, impactos y tormenta |
| `presentation/tracks/` | yecos | `TrackVisuals3D`: asfalto, pianos, escapatorias y aspecto de las barreras |
| `presentation/environment/` | yecos | `TracksideBuilder3D`: boxes, gradas, vegetación y paisaje. `TerrainBuilder3D`: malla del terreno |
| `presentation/lighting/`, `weather/`, `materials/` | yecos | Cielo y luces, lluvia y relámpagos, shaders |
| `presentation/cameras/`, `ui/` | yecos | Cámara de carrera, repetición y HUD |

Las carpetas previstas `gameplay/physics/`, `damage/`, `progression/`, `multiplayer/`, `presentation/animations/` y `shaders/` se crean con su primera tarea. Hoy el modelo físico y los daños están dentro de `ArcadeCarController3D`.

## Decisiones

- **Contratos y señales en lugar de un EventBus.** Cada productor crea su objeto de estado y `core/integration/` lo entrega a quien lo lee. Se puede seguir cualquier dato con una búsqueda.
- **El presentador es hijo del vehículo.** Sigue su posición sin copiarla. Sin presentador, el coche funciona igual: así corren las pruebas de jugabilidad.
- **Un solo cálculo para las barreras.** `TrackSpline` decide dónde van; `TrackBarriers3D` y `TrackVisuals3D` construyen cada uno su parte. No pueden quedar desalineadas.
- **La repetición pide, no mueve.** `ReplayManager3D` emite señales y el coche aplica la posición con `set_replay_pose()`.
- **Escenas.** El juego es `scenes/main.tscn`. Las de trabajo de cada departamento usan los mismos sistemas, sin copias.

## Escenas de desarrollo

**Art Studio** (`rally art-studio`) funciona sin carrera ni física. El vehículo recibe un `VehicleState` simulado con los controles del panel: RPM, velocidad, dirección, derrape, impactos. Permite elegir escenario, librea, hora y lluvia, ver muestras de materiales, escuchar el sonido y medir el rendimiento durante 5 s. Botón derecho para orbitar y rueda para acercar.

**Gameplay Lab** (`rally gameplay-lab`) usa el vehículo, las barreras y los rivales reales con luz sencilla. Permite conducir, lanzar choques repetibles, añadir rivales, ver la telemetría y ajustar parámetros. «Medir» compara la configuración actual con la de producción mediante `VehicleBenchmark`. Los ajustes no se guardan: «Copiar cambios» los lleva al portapapeles.

El juego no simula la suspensión: el movimiento de las ruedas es solo visual. Gameplay Lab podrá medirla cuando GAME-03 la incorpore.

## Deuda conocida

- En el circuito corto, que el juego principal no usa, el terreno supera la calzada hasta 0,44 m. Las escenas de desarrollo bajan el terreno para verla. Corresponde a ART-03.

- `arcade_car.gd` (unas 1200 líneas) reúne dinámica, transmisión, colisiones, daños y piloto automático. Dividirlo corresponde a GAME-03, GAME-04 y GAME-07, junto con sus cambios.
- `trackside_builder.gd` (unas 870 líneas) se puede dividir por zonas en ART-03.
- `legacy_scenery.gd` no se usa. ART-03 decide si se recupera o se elimina.
- Los tiempos de vuelta y la iniciación del derrape de los rivales usan el reloj del sistema. Ver GAME-05 y GAME-06.
- El puente Hermes abre el puerto local 8650 también en el juego exportado. Solo acepta conexiones del propio equipo.

Detalles de sistemas anteriores: [pista y editor](../V5_TRACK_EDITOR.md), [conducción](../V7_DRIVING_PHYSICS.md), [colisiones y rivales](../V7_2_COLLISIONS_AI.md).
