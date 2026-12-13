# Coordinación

Una línea por aviso: fecha, quién, qué archivo o contrato y por qué. Borra los avisos que ya no sean relevantes.

- 2026-12-12 · yecos · Nuevo flujo: se trabaja directamente en `develop` con INICIAR, SINCRONIZAR y FINALIZAR (ver `AGENTS.md`). Las reglas de `gameplay/AGENTS.md` y `core/AGENTS.md` cambiaron solo para quitar la obligación de issues y PR.
- 2026-12-12 · yecos · En el historial hay commits de yecos que tocaron `gameplay/` durante la refactorización modular (benchmark, controles, barreras, rival). Niyes112: revísalos cuando retomes la jugabilidad.
- 2026-12-12 · niyes112 · Para quitar los tirones del coche: `project.godot` activa `physics/common/physics_interpolation`, y `presentation/cameras/race_camera.gd` usa `get_global_transform_interpolated()` del objetivo y desactiva su propia interpolación. También cambié el texto de controles de `presentation/ui/race_hud.gd` a «SPACE BRAKE / SHIFT BOOST» porque Espacio ahora frena y el turbo está en Shift. Mateo: revísalo y ajusta el estilo del texto si quieres. Cualquier nodo nuevo que se mueva en `_process` siguiendo un coche debe leer la posición interpolada.
- 2026-12-12 · niyes112 · En Windows, `develop` sin cambios (d33e53e) hace que Godot se cierre con un fallo de acceso a memoria (código -1073741819) al terminar `presentation/art_studio_smoke` y `presentation/trackside_environment_smoke` (5 de 5 veces) y a veces `gameplay/gameplay_lab_smoke` (1 de 5). Con los cambios de controles, cámara y conducción el resultado es el mismo. Mateo: revísalo cuando puedas.

- 2026-12-12 · yecos · Rama experimental `exp/valle-andino-camera-playtest`: integra la ruta y mallas de e38e5c2 para conducción libre en escena separada; cámara B por defecto y selector A/B. No modifica el controlador, contratos de carrera ni barreras de Niyes112; #43 y #45 siguen pendientes. No fusionar en main sin revisión.
- 2026-12-12 · yecos · Playtest con el arte de Valle Andino: paquete privado `yecos/circuitrally-playtest-assets` (invitación enviada a niyes112), instalar con `node tools/dev/install_valle_art.mjs` en rama experimental. Colocación y LOD del prototipo, sin cambiar físicas.
