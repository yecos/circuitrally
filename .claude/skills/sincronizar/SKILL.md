---
name: sincronizar
description: SINCRONIZAR Circuit Rally: guardar los avances, integrar lo publicado por el otro desarrollador, comprobar y publicar en develop.
---

Revisa antes `git status` y `git diff --stat`: confirma que solo hay cambios de esta tarea. Redacta un mensaje de commit descriptivo en español y ejecuta `node tools/hub/rally.mjs sincronizar "mensaje"`.

Informa del resultado real. Si hay conflicto, el comando no pierde nada y deja el trabajo en `rescate/…`: resuélvelo con el desarrollador (`git merge origin/develop`, decide cada archivo, pruebas, commit) y vuelve a sincronizar. Nunca uses force push ni descartes cambios. Si se bloquea un archivo por secreto, temporal o tamaño, no lo publiques: propón añadirlo a .gitignore o retirarlo.
