# Sesiones de Mateo (yecos)

Registro breve para el otro desarrollador y los asistentes. Lo más reciente, arriba.

## 2026-12-13 · Coches, velocidad y trabajo pendiente unido

Publicado en develop. Niyes112: coches GT satinados con franjas laterales, desenfoque y líneas de viento desde 70 km/h, arreglo del audio sin ventana (cierre en Windows), Rally Track Studio con minimapa y perfil, catálogo de recursos (apagado en la carrera) y notas de copiloto (solo en Track Studio). Para probar: INICIAR y luego juego; Track Studio con godot res://scenes/development/rally_track_studio.tscn. Compartidos tocados: core/contracts/pacenote.gd, core/track_data/rally, scenes/development. Pendiente: confirmar en la CI que el juego Windows exportado ya cierra bien, escala del GT y cerrar los PR #63 y #64.

## 2026-12-13 · Arte del paisaje, efectos y carga

Publicado en develop. Niyes112: taludes y bordes nuevos, frailejones, cielo y asfalto, huellas, humo, sonidos y pantalla de carga. Nada cambia la física ni añade colisiones (piedras y plantas se atraviesan). Para probar: INICIAR y luego juego. Pendiente: probar la mezcla de sonido al volante, medir de nuevo el rendimiento hacia los 8.500 m (hubo picos sueltos) y la escala del GT.

## 2026-12-13 · Efectos V17
- Segunda pasada de humo y sonido. Captura de derrape con Vulkan y mezcla de prueba de 10 s sin cortes del generador. El clima sonoro se activa en escenas con WeatherEffects3D.

- Presentación local sin cambios de física. Prueba en tests/presentation/vehicle_feedback_smoke.gd. Las chispas estiman el contacto por velocidad porque la señal solo transmite velocidad de impacto e impulso. Pendiente valorar la mezcla al volante.

## 2026-12-13 17:12 (UTC-05)

Valle Andino V17 publicado en develop: une el arte, la cámara (Cerca/Seguimiento/Alta) e instrumentos V12–V16 con tu conducción, daño, rivales y carga. La decoración de cada tramo se prepara en el mismo hilo que sus mallas. H alterna HUD de carrera, instrumentos de Valle y ninguno. Para probar: INICIAR; si no tienes los modelos, node tools/dev/install_valle_art.mjs; luego juego.

- Áreas: presentation/tracks (18), tests/presentation (13), tools/dev (12), docs (2), presentation/ui (2), presentation/cameras (1)
- Pruebas: correctas (27 correctas, 0 fallidas; validate, presentation, integration)
- Siguiente: Niyes112: probarlo y comentar cámara Cerca al derrapar, fluidez y daño. Pendiente la escala del GT (propuesta 4,46 m frente a caja física de 3,00 m).

## 2026-12-12 16:16 (UTC-05)

Nuevo flujo de trabajo y Circuit Rally Hub. develop integra todas las ramas (GT, garaje, LOD, arquitectura modular, cierre de audio, Valle Andino fase 2) y es la rama diaria. INICIAR, SINCRONIZAR y FINALIZAR viven en tools/hub/rally.mjs y el Hub (tools/hub) los ofrece como botones, con actividad, tareas, contexto compartido en studio/, escenas de Godot y registros. AGENTS.md, WORKFLOW.md, OWNERSHIP.md y onboarding reescritos.

- Áreas: tools/hub (24), .claude/skills (9), docs (7), studio (3), scripts/dev (2), studio/sesiones (2)
- Pruebas: correctas (16 correctas, 0 fallidas; validate, presentation, integration)
- Siguiente: Niyes112: instalar Node y el Hub en Windows (tools/hub/install/windows.ps1), INICIAR y probar una sincronización. Mateo: revisar el trabajo de terreno sin publicar en circuitrally-valle-andino y abrir el PR develop → main cuando ambos lo hayáis probado.

