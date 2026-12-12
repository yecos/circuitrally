# Flujo de trabajo

Dos ramas permanentes: `develop` para el día a día y `main` para versiones estables. Las reglas para asistentes están en `AGENTS.md`.

## Un día normal
1. **Abrir Circuit Rally Hub** (o decir **INICIAR** al asistente). Respalda lo no guardado, descarga lo que publicó el otro y te enseña su último resumen y tus tareas.
2. **Trabajar** en tu carpeta: `presentation/` y `assets/` (Mateo) o `gameplay/` (Niyes112). Godot, Art Studio y Gameplay Lab se abren desde el Hub.
3. **Publicar** cuando algo funcione: botón *Publicar mis avances* o **SINCRONIZAR**. No hace falta issue ni pull request.
4. **Finalizar** al terminar: botón *Finalizar sesión* o **FINALIZAR**. Ejecuta las pruebas, guarda un resumen en `studio/sesiones/` y publica.

Desde la terminal, los mismos pasos son `node tools/hub/rally.mjs iniciar | sincronizar | finalizar`.

## Qué protege a cada uno
| Riesgo | Protección |
| --- | --- |
| Perder trabajo sin guardar | Antes de actualizar se crea un respaldo local en `refs/respaldos/…` que no toca la carpeta |
| Pisar lo que publicó el otro | Nunca hay force push. Si el remoto cambia durante la publicación, se vuelve a integrar y a comprobar |
| Conflictos | Se detiene la integración, no se pierde nada y tu trabajo queda también en la rama `rescate/…` en GitHub |
| Romper develop | Antes de publicar: recursos, arquitectura y validación de scripts. FINALIZAR ejecuta además las pruebas |
| Publicar secretos o basura | Se bloquean `.env`, claves, tokens, `.godot/`, compilaciones, temporales y archivos de más de 50 MB |
| Dos operaciones a la vez | Cola de operaciones y bloqueo en `.git/circuitrally-hub.lock` compartido por el Hub y la terminal |
| Actualizar mientras un asistente edita | La actualización automática (opcional) solo actúa con la carpeta limpia |

## Versión estable
Cuando develop está probado en los dos equipos, se abre un PR de `develop` a `main`. `main` exige que pasen las pruebas de Linux y Windows, la compilación y el arranque de los juegos exportados.

## Cambios grandes
Para un cambio experimental o que afecta a la vez a sistemas importantes, crea una rama temporal: `git switch -c exp/nombre`. SINCRONIZAR publica en esa rama. Cuando esté lista, intégrala en develop (`git switch develop`, `git merge exp/nombre`, pruebas y SINCRONIZAR).

## Varias sesiones a la vez
Cada asistente necesita su propia carpeta: `git worktree add ../circuitrally-NOMBRE develop`. Solo una copia del juego puede usar el puerto local 8650 del puente Hermes; las demás muestran un error de puerto.

## Pruebas
`node tools/hub/rally.mjs pruebas [suite…]`, o `scripts/dev/test.sh` (Linux) y `scripts/dev/test.ps1` (Windows). Suites: `validate`, `presentation`, `gameplay`, `integration`. Las del propio Hub: `node --test "tools/hub/test/*.test.mjs"`.

Para demostrar que una refactorización no cambia el juego, genera la huella antes y después y compárala:

    godot --headless --fixed-fps 60 --path . --script tools/dev/regression_fingerprint.gd -- sim antes.txt

GitHub Actions repite las pruebas en ambos sistemas en cada publicación en develop, compila y arranca los juegos exportados y publica los artefactos durante 14 días.

## Tareas
Las tareas son los Issues de GitHub, que el Hub muestra en cuatro estados (Pendiente, En desarrollo, En pruebas, Completada) con etiquetas `estado: …` y `prioridad: …`. Los issues anteriores se conservan como historial. El [tablero](https://github.com/users/yecos/projects/2) es opcional.
