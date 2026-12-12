# Flujo colaborativo
1. Aceptar invitación GitHub con la cuenta propia. Autenticar gh y comprobar identidad.
2. Clonar https://github.com/yecos/circuitrally.git. Abrir project.godot con Godot 4.7.2.
3. Antes de trabajar: git status; git fetch origin; gh issue list; gh pr list.
4. Con árbol limpio: git switch main; git pull --ff-only; git switch -c feat/USUARIO/TAREA.
5. Asignar issue y declarar los archivos o módulos a tocar. Coordinar si hay solapamientos.
6. Ejecutar scripts/dev/test.sh (Linux) o scripts/dev/test.ps1 (Windows). Revisar también visualmente en Godot.
7. git add solo archivos de la tarea; git commit; git push -u origin HEAD; gh pr create.
8. El otro miembro revisa; integrar solo cuando pruebas y revisión estén conformes.
Nunca compartir tokens. GitHub Issues y PR son la memoria operativa; el proyecto compartido de ChatGPT es opcional.
