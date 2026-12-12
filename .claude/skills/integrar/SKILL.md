---
name: integrar
description: Comprobar que varios Pull Requests de Circuit Rally funcionan juntos.
---

Ejecuta `scripts/dev/rally.sh integrar PR [PR...]` en Linux o `scripts/dev/rally.ps1 integrar PR [PR...]` en Windows.

Trabaja en una copia temporal y no publica nada. Informa de conflictos y pruebas fallidas indicando el PR responsable. Prepara un resumen para la revisión conjunta; no fusiones los PR.
