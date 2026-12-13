# Circuit Rally — reglas compartidas

Videojuego de carreras 3D. Godot 4.7.2, GDScript tipado, Forward+. Dos desarrolladores con agentes de IA trabajan a la vez en departamentos separados.

## Identidad y departamento
Identifica al desarrollador por su cuenta de GitHub autenticada, nunca por el sistema operativo:

    gh api user --jq .login

| Cuenta | Departamento | Carpeta | Ramas |
| --- | --- | --- | --- |
| yecos | Arte, presentación y audio | `presentation/`, `assets/` | `art/yecos/…`, `audio/yecos/…`, `visual/yecos/…` |
| niyes112 | Jugabilidad | `gameplay/` | `gameplay/niyes112/…`, `physics/niyes112/…`, `ai/niyes112/…` |
| ambos | Integración | `core/`, escenas, CI, documentación | `integration/…` |

Si la cuenta no es ninguna de las dos, pregunta antes de modificar nada. Detalle por archivo: `docs/OWNERSHIP.md`.

## Antes de modificar archivos
1. Ejecuta **INICIAR** (abajo) y lee `docs/WORKFLOW.md`, `docs/ARCHITECTURE.md` y el `AGENTS.md` de la carpeta afectada.
2. Comprueba que la tarea está asignada a tu desarrollador y no tiene dependencias abiertas.
3. Comprueba que ningún PR abierto tiene en uso los mismos archivos.
4. Trabaja en una rama propia creada desde `origin/main`.

Si hay trabajo local sin guardar, no cambies de rama: usa un worktree.

## Comandos
Son scripts de este repositorio, no funciones de Git, Godot ni del agente. En Windows usa `scripts/dev/rally.ps1`. En Claude Code también existen como skills: `/iniciar`, `/desarrollar`…

| Petición | Comando | Qué hace |
| --- | --- | --- |
| INICIAR | `scripts/dev/rally.sh iniciar` | Identidad, estado, tareas y archivos en uso |
| DESARROLLAR | `scripts/dev/rally.sh desarrollar ISSUE RAMA [--worktree]` | Comprueba la tarea y crea la rama |
| REVISAR | `scripts/dev/rally.sh revisar` | Propiedad, recursos y pruebas |
| FINALIZAR | `scripts/dev/rally.sh finalizar ISSUE CUERPO.md` | Publica la rama y abre el PR |
| ESTADO | `scripts/dev/rally.sh estado` | Avance de ambos departamentos |
| INTEGRAR | `scripts/dev/rally.sh integrar PR…` | Prueba varios PR juntos en una copia temporal |
| ART STUDIO | `scripts/dev/rally.sh art-studio` | Abre la escena de arte |
| TRACK STUDIO | `scripts/dev/rally.sh track-studio` | Abre la escena de inspección de rutas de rally |
| GAMEPLAY LAB | `scripts/dev/rally.sh gameplay-lab` | Abre la escena de jugabilidad |

## Reglas
- No edites archivos del otro departamento. Si hace falta, acuérdalo en un issue y añade `Coordinación: #N` al PR.
- `presentation/` y `gameplay/` no se llaman entre sí: se comunican con los contratos de `core/contracts/` (`docs/CONTRACTS.md`). La CI lo comprueba.
- Los cambios visuales no alteran la física; los de jugabilidad no rompen la presentación.
- No trabajes en `main` ni hagas force push. Fusiona tu PR cuando la CI pase; la revisión del otro desarrollador es opcional, salvo si el PR toca archivos de su departamento.
- Conserva los `.uid` y `.import`. Al mover un script, mueve también su `.uid`. Respeta mayúsculas y minúsculas: Linux las distingue.
- No subas `.godot`, compilaciones, secretos ni recursos sin licencia. No añadas servicios ni dependencias de pago sin permiso.
- No desactives comprobaciones ni afirmes que una prueba pasó sin haberla ejecutado.
- Registra decisiones y avances en issues, PR y `docs/`, no solo en un chat.
