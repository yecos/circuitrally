---
name: finalizar
description: FINALIZAR una sesión de trabajo en Circuit Rally: pruebas, resumen para el otro desarrollador y publicación en develop.
---

1. Revisa el trabajo de la sesión (`git status`, `git diff --stat origin/develop`).
2. Si cambió algo visible o jugable, añade una línea en `docs/CHANGELOG.md`. Si tocaste archivos compartidos o del otro departamento, anótalo en `studio/coordinacion.md`.
3. Ejecuta `node tools/hub/rally.mjs finalizar --resumen "qué se hizo, en 2-4 frases" --siguiente "qué queda"`.

El comando ejecuta las pruebas del departamento e integración, escribe el resumen en `studio/sesiones/CUENTA.md` y publica. Si las pruebas fallan, deja el trabajo en una rama `respaldo/…` sin tocar develop: informa de los fallos reales. Actualiza el estado de las tareas afectadas en el Hub o con `gh issue`.
