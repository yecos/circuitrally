# Circuit Rally

Videojuego de carreras 3D hecho con Godot 4.7.2: coches GT con física propia, cinco rivales, circuito de 2,8 km con boxes, clima, ciclo de día y noche, repetición de TV y editor de circuitos.

## Jugar
Abre `project.godot` con Godot 4.7.2 y pulsa F5, o ejecuta `godot --path .`

También puedes descargar el juego compilado para Windows o Linux en los artefactos de la última ejecución de [GitHub Actions](https://github.com/yecos/circuitrally/actions/workflows/godot.yml). En Linux: `chmod +x CircuitRally.x86_64`.

| Tecla | Acción |
| --- | --- |
| W / S, flechas | Acelerar / frenar y marcha atrás |
| A / D, flechas | Girar |
| Espacio | Turbo |
| E | Servicio en boxes |
| R | Repetición |
| T / Y | Hora del día / lluvia |

## Desarrollar
1. Prepara tu equipo: [Windows](docs/ONBOARDING_WINDOWS.md) o [Linux](docs/ONBOARDING_LINUX.md). Ambos instalan **Circuit Rally Hub**, el launcher del proyecto.
2. Lee [AGENTS.md](AGENTS.md), válido para personas y agentes de IA.
3. Trabaja en la rama `develop` con tres instrucciones: **INICIAR**, **SINCRONIZAR** y **FINALIZAR** (botones del Hub o `node tools/hub/rally.mjs …`).

| Carpeta | Responsable | Contenido |
| --- | --- | --- |
| `presentation/`, `assets/` | yecos | Arte, presentación y audio |
| `gameplay/` | niyes112 | Física, rivales y reglas |
| `core/` | Ambos | Circuito, contratos e integración |
| `tests/`, `tools/`, `scripts/dev/` | Ambos | Pruebas y herramientas, incluido el Hub (`tools/hub/`) |
| `studio/` | Ambos | Contexto compartido: estado, coordinación y sesiones |

## Documentación
- [Arquitectura](docs/ARCHITECTURE.md) y [contratos entre departamentos](docs/CONTRACTS.md)
- [Flujo de trabajo](docs/WORKFLOW.md), [propiedad de archivos](docs/OWNERSHIP.md), [recursos grandes](docs/RECURSOS.md) y [Circuit Rally Hub](tools/hub/README.md)
- [Dirección artística](docs/ART_DIRECTION.md), [diseño del juego](docs/GAME_DESIGN.md), [hoja de ruta](docs/ROADMAP.md) y [cambios](docs/CHANGELOG.md)
- Sistemas: [pista y editor](V5_TRACK_EDITOR.md), [conducción](V7_DRIVING_PHYSICS.md), [colisiones y rivales](V7_2_COLLISIONS_AI.md), [recursos visuales de la versión 4](docs/history/V4_VISUALS.md)
- [Tablero de tareas](https://github.com/users/yecos/projects/2) (privado)

## Recursos
Los modelos de `assets/generated/` son propios y se generan con Blender mediante `tools/generate_assets_blender.py`. No hay recursos de terceros.
