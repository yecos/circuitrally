# Estado del proyecto

Actualizado: 2026-12-12.

## Ramas
- `develop`: integra todos los avances hasta hoy (coches GT, garaje, LOD, arquitectura modular, cierre limpio del audio, ruta de 25 km de Valle Andino). Es la rama de trabajo diario.
- `main`: versión estable protegida. Todavía no ha recibido nada de lo anterior: el próximo paso es un PR de develop a main cuando ambos lo hayáis probado.
- Las ramas antiguas (`art/…`, `integration/…`, `backup/…`) y las etiquetas `respaldo/2026-12-12/…` se conservan como historial; su contenido ya está en develop salvo el trabajo en curso indicado abajo.

## En curso
- Valle Andino Rally: fase 2 hecha (ruta de 25 km recorrible). Siguiente: terreno adaptado a la carretera (#41). Hay trabajo de terreno sin publicar en la carpeta `circuitrally-valle-andino` de Mateo (`core/track_data/rally/rally_terrain*.gd`).
- Física en pendientes y rutas abiertas (#50, Niyes112) para conducir la ruta con desniveles reales.
- Circuit Rally Studio Hub, V1 (Studio Core) hecha: panel del proyecto, Game Design Bible (`studio/gdd/`), galería, catálogo de assets y búsqueda. Muchas secciones del GDD están «Pendiente de definir» a propósito: completarlas es trabajo de diseño, no del Hub. Siguiente versión prevista: V2 Creative (dirección de arte, moodboards, visor GLB, Vehicle Studio, AI Studio).

## Pruebas (develop, 2026-12-12, Linux)
23 de 23 correctas con `scripts/dev/test.sh`; el juego arranca sin errores. La CI de GitHub valida Linux y Windows en cada publicación en develop.

## Pendiente de validar
- Circuit Rally Studio Hub (incluido Studio Core) y los comandos INICIAR, SINCRONIZAR y FINALIZAR en el equipo Windows de Niyes112.
