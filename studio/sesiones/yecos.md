# Sesiones de Mateo (yecos)

Registro breve para el otro desarrollador y los asistentes. Lo más reciente, arriba.

## 2026-12-12 16:16 (UTC-05)

Nuevo flujo de trabajo y Circuit Rally Hub. develop integra todas las ramas (GT, garaje, LOD, arquitectura modular, cierre de audio, Valle Andino fase 2) y es la rama diaria. INICIAR, SINCRONIZAR y FINALIZAR viven en tools/hub/rally.mjs y el Hub (tools/hub) los ofrece como botones, con actividad, tareas, contexto compartido en studio/, escenas de Godot y registros. AGENTS.md, WORKFLOW.md, OWNERSHIP.md y onboarding reescritos.

- Áreas: tools/hub (24), .claude/skills (9), docs (7), studio (3), scripts/dev (2), studio/sesiones (2)
- Pruebas: correctas (16 correctas, 0 fallidas; validate, presentation, integration)
- Siguiente: Niyes112: instalar Node y el Hub en Windows (tools/hub/install/windows.ps1), INICIAR y probar una sincronización. Mateo: revisar el trabajo de terreno sin publicar en circuitrally-valle-andino y abrir el PR develop → main cuando ambos lo hayáis probado.

