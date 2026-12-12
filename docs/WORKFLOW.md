# Flujo de trabajo

Los comandos están descritos en `AGENTS.md`. En Windows, sustituye `rally.sh` por `rally.ps1`.

1. **Iniciar.** `scripts/dev/rally.sh iniciar` muestra tus tareas y los archivos que otros PR tienen en uso.
2. **Elegir tarea.** En el [tablero](https://github.com/users/yecos/projects/2), toma una tuya en *Ready*. Las que tienen dependencias abiertas esperan en *Backlog*.
3. **Desarrollar.** `scripts/dev/rally.sh desarrollar 12 audio/yecos/sonido-motor` crea la rama desde `origin/main`. Haz commits pequeños y solo con archivos de la tarea.
4. **Revisar.** `scripts/dev/rally.sh revisar`, más una comprobación visual en Godot si el cambio se ve o se oye.
5. **Finalizar.** Actualiza `docs/CHANGELOG.md` y ejecuta `scripts/dev/rally.sh finalizar 12 cuerpo.md`.
6. **Fusionar.** Cuando la CI está en verde, quien abrió el PR lo fusiona. No hace falta la aprobación del otro desarrollador, salvo si el PR toca archivos de su departamento (`Coordinación: #N`).

## Estados del tablero
| Estado | Significado |
| --- | --- |
| Backlog | Sin preparar o con dependencias abiertas |
| Ready | Se puede empezar |
| In Progress | Hay una rama activa |
| Blocked | Detenida; el motivo está en el issue |
| Review | PR abierto |
| Testing | Aprobada, en prueba manual |
| Done | Fusionada y comprobada |

*Responsable* es el campo Assignees y *versión objetivo* es el campo Milestone. Las dependencias están en cada issue («Blocked by») y en el campo Dependencias.

## Varias sesiones a la vez
Cada agente necesita su propia carpeta. `rally.sh desarrollar ISSUE RAMA --worktree` la crea junto al proyecto. Al terminar, `git worktree remove ../circuitrally-NOMBRE`. Solo una copia del juego puede usar el puerto local 8650 del puente Hermes; las demás muestran un error de puerto.

## Pruebas
`scripts/dev/test.sh` (Linux) y `scripts/dev/test.ps1` (Windows) ejecutan todo. Para una parte: `test.sh gameplay` o `test.ps1 -Suites gameplay`. Suites: `validate`, `presentation`, `gameplay`, `integration`.

Para demostrar que una refactorización no cambia el juego, genera la huella antes y después y compárala:

    godot --headless --fixed-fps 60 --path . --script tools/dev/regression_fingerprint.gd -- sim antes.txt

GitHub Actions repite las pruebas en ambos sistemas, compila y arranca los juegos exportados y publica los artefactos durante 14 días.

## PR apilados
Si una rama parte de otra aún sin fusionar, su PR usa esa rama como base. Se fusionan en orden, empezando por el más antiguo. Usa `RALLY_BASE=origin/otra-rama` con los comandos.
