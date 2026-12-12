---
name: revisar
description: Revisar los cambios de una tarea de Circuit Rally antes de publicarla.
---

Ejecuta `scripts/dev/rally.sh revisar` en Linux o `scripts/dev/rally.ps1 revisar` en Windows.

Lee el diff completo contra la base y contrástalo con los criterios del issue. Informa del resultado real de cada comprobación, incluidos los fallos. Si el cambio no debía alterar el juego, compara las huellas de tools/dev/regression_fingerprint.gd.
