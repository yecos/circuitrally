# Propiedad de archivos

Cada desarrollador tiene carpetas propias para que los dos puedan trabajar a la vez sin tocar los mismos archivos. No es un permiso: es un acuerdo para evitar conflictos.

| Responsable | Archivos |
| --- | --- |
| **yecos** (Mateo) — diseño, vehículos, escenarios, materiales, luz y ambientación | `presentation/`, `assets/`, `tests/presentation/`, `tools/generate_assets_blender.py`, `scenes/development/art_studio*`, `docs/ART_DIRECTION.md` |
| **niyes112** — mecánicas, físicas, controles e IA | `gameplay/`, `tests/gameplay/`, `scenes/development/gameplay_lab*`, `docs/GAME_DESIGN.md` |
| **Ambos** | Todo lo demás: `core/`, `scenes/main.tscn`, `project.godot`, `tests/integration/`, `tools/`, `.github/`, `docs/`, `studio/` |

## Cambios en carpetas del otro o en archivos compartidos
Añade una línea en `studio/coordinacion.md` (fecha, quién, qué y por qué) y publica con SINCRONIZAR. El otro la verá al INICIAR. Si el cambio es grande, avisa antes.

Circuit Rally Hub muestra en *Actividad* los commits que tocan carpetas del otro departamento.

## Mecanismos
- `.github/CODEOWNERS` y la comprobación *Cambios entre departamentos* solo actúan en pull requests (por ejemplo, de develop a main). No bloquean el trabajo diario en develop.
- `main` exige un PR y que pasen las pruebas de Linux y Windows, la compilación y el juego exportado. No exige aprobaciones.
