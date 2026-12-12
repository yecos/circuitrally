#!/usr/bin/env bash
# Comandos de trabajo de Circuit Rally. La lógica está en tools/hub (Node.js), igual que en el Hub.
# Uso: scripts/dev/rally.sh iniciar | sincronizar "mensaje" | finalizar --resumen "texto" | ayuda
set -euo pipefail
cd "$(dirname "$0")/../.."
command -v node >/dev/null || { echo "ERROR: instala Node.js 20 o posterior (Omarchy: sudo pacman -S nodejs)" >&2; exit 1; }
exec node tools/hub/rally.mjs "$@"
