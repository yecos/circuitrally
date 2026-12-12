# Circuit Rally — reglas compartidas

Videojuego de carreras 3D. Godot 4.7.2, GDScript tipado, Forward+. Dos desarrolladores, cada uno con asistentes de IA, trabajan a la vez sobre la rama `develop`.

## Quién eres
Identifica al desarrollador por su cuenta de GitHub, nunca por el sistema operativo: `gh api user --jq .login`.

| Cuenta | Persona | Se ocupa sobre todo de | Carpetas propias |
| --- | --- | --- | --- |
| yecos | Mateo | Diseño, arquitectura, vehículos, escenarios, materiales, luz y ambientación | `presentation/`, `assets/` |
| niyes112 | Niyes112 | Mecánicas, físicas, controles, IA y programación del juego | `gameplay/` |
| ambos | — | Sistemas compartidos | `core/`, `scenes/`, `project.godot`, `tests/integration/`, `tools/`, `docs/`, `studio/` |

Si la cuenta no es ninguna de las dos, pregunta antes de modificar nada.

## Tres instrucciones
Cuando el desarrollador escriba una de estas palabras, ejecuta el comando y resume el resultado. Funcionan igual en Linux y Windows (requieren Node.js) y son las mismas operaciones que los botones de Circuit Rally Hub.

| Palabra | Comando | Qué hace |
| --- | --- | --- |
| **INICIAR** | `node tools/hub/rally.mjs iniciar` | Identifica al desarrollador, respalda lo no guardado, descarga las novedades de develop, resume lo que hizo el otro, comprueba Godot y muestra sus tareas |
| **SINCRONIZAR** | `node tools/hub/rally.mjs sincronizar "mensaje"` | Revisa secretos, temporales y tamaños; guarda un commit; integra lo remoto; hace comprobaciones rápidas y publica en develop |
| **FINALIZAR** | `node tools/hub/rally.mjs finalizar --resumen "qué se hizo" --siguiente "qué falta"` | Pruebas del departamento e integración, resumen en `studio/sesiones/CUENTA.md` y publicación. Si las pruebas fallan, respalda en `respaldo/…` y no toca develop |

Antes de INICIAR, lee también `studio/estado.md`, `studio/coordinacion.md` y la última entrada del registro del otro desarrollador en `studio/sesiones/`. Al FINALIZAR, el resumen debe servir al otro asistente: qué cambió, qué quedó pendiente y qué archivos compartidos se tocaron.

Otros comandos: `estado`, `actividad`, `actualizar`, `pruebas [suite…]`, `juego`, `editor`, `art-studio`, `gameplay-lab`, `respaldo`. Lista completa: `node tools/hub/rally.mjs ayuda`.

### Si algo sale mal
- **Conflicto**: el comando lo detiene sin perder nada y deja tu trabajo también en una rama `rescate/…`. Resuélvelo con el desarrollador: `git merge origin/develop`, decide cada archivo (en binarios hay que elegir una versión), ejecuta las pruebas, haz commit y vuelve a SINCRONIZAR.
- **Pruebas fallidas**: no publiques en develop. Corrige o FINALIZA para dejarlo respaldado.
- **Operación de Git a medias** (merge, rebase): termínala o cancélala; los comandos no actúan mientras exista.

## Ramas
- `develop`: trabajo diario de ambos. Se publica directamente, sin pull requests.
- `main`: versión estable, protegida. Solo recibe versiones comprobadas mediante un PR desde develop cuando los dos lo acuerdan.
- Ramas temporales (`exp/…`, `integration/…`) solo para cambios grandes, experimentales o que afecten a la vez a sistemas importantes. Sincronízalas igual: el comando publica en la rama en la que estés.
- Nunca uses force push, `reset --hard`, `clean -f` ni comandos que descarten trabajo de otro.

## Arquitectura (no negociable)
- `presentation/` y `gameplay/` no se llaman entre sí: se comunican con los contratos de `core/contracts/` (`docs/CONTRACTS.md`). La CI lo comprueba.
- Los cambios visuales no alteran la física; los de jugabilidad no rompen la presentación.
- Aplica también el `AGENTS.md` de la carpeta en la que trabajes (`core/`, `gameplay/`, `presentation/`).
- Conserva los `.uid` y `.import`. Al mover un script, mueve también su `.uid`. Respeta mayúsculas y minúsculas: Linux las distingue.

## Coordinación
- Evita editar las carpetas propias del otro. Si hace falta, o si cambias un contrato o un archivo compartido que el otro está usando, añade una línea en `studio/coordinacion.md` (fecha, quién, qué y por qué). No hace falta issue ni PR.
- Las tareas son los Issues de GitHub. El Hub las muestra en cuatro estados: Pendiente, En desarrollo, En pruebas y Completada.

## Siempre
- No subas `.godot/`, compilaciones, secretos ni recursos sin licencia. Anota el origen y la licencia de los recursos externos en `docs/ART_DIRECTION.md`. Archivos de más de 20 MB: piénsalo dos veces (ver `docs/RECURSOS.md`).
- No añadas servicios ni dependencias de pago sin permiso.
- No desactives comprobaciones ni afirmes que una prueba pasó sin haberla ejecutado.
- Registra avances y decisiones en `docs/CHANGELOG.md`, `studio/` y `docs/`, no solo en un chat.
