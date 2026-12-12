---
name: finalizar
description: Publicar una tarea terminada de Circuit Rally y abrir su Pull Request.
---

Ejecuta `scripts/dev/rally.sh finalizar ISSUE CUERPO.md` en Linux o `scripts/dev/rally.ps1 finalizar ISSUE CUERPO.md` en Windows.

Antes ejecuta el flujo revisar. Actualiza docs/CHANGELOG.md y la documentación afectada, y confirma los cambios. Redacta CUERPO.md fuera del repositorio siguiendo .github/pull_request_template.md, con pruebas ejecutadas, limitaciones y `Closes #ISSUE`. Fusiona el PR solo si el usuario lo pide y la CI ha pasado; si toca archivos del otro departamento, espera antes su revisión.
