# Propiedad de archivos

La fuente de verdad es `.github/CODEOWNERS`. Este documento explica cómo se aplica.

| Responsable | Archivos |
| --- | --- |
| **yecos** — arte, presentación y audio | `presentation/`, `assets/`, `tests/presentation/`, `tools/generate_assets_blender.py`, `scenes/development/art_studio*`, `docs/ART_DIRECTION.md` |
| **niyes112** — jugabilidad | `gameplay/`, `tests/gameplay/`, `scenes/development/gameplay_lab*`, `docs/GAME_DESIGN.md` |
| **Ambos** | Todo lo demás: `core/`, `scenes/main.tscn`, `project.godot`, `tests/integration/`, `tools/`, `.github/`, documentación |

## Qué hace cada mecanismo
- **CODEOWNERS** avisa al responsable para que revise si quiere. No impide editar archivos ni fusionar.
- **Cambios entre departamentos** (`.github/workflows/ownership.yml`) falla si un PR modifica archivos del otro departamento sin coordinación. Mover un archivo ajeno también cuenta.
- **Protección de `main`**: exige un PR y que pasen los trabajos de *Godot validation* (pruebas en Linux y Windows, compilación, juego exportado, recursos y arquitectura). No exige aprobaciones, para que nadie quede bloqueado esperando al otro. *Cambios entre departamentos* no es obligatoria: si falla, se espera la revisión del responsable antes de fusionar.

## Cambios entre departamentos
1. Abre un issue de integración con el archivo, el motivo y el comportamiento esperado.
2. Asígnalo al responsable del archivo. Lo habitual es que haga él el cambio.
3. Si acordáis que lo haga quien lo pide, añade `Coordinación: #N` a la descripción del PR o la etiqueta `coordinado`.
4. El responsable del archivo revisa el PR.

Para cambiar el reparto, modifica CODEOWNERS y este documento en un mismo PR de integración.
