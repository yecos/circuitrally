# Comandos de trabajo de Circuit Rally. La lógica está en tools/hub (Node.js), igual que en el Hub.
# Uso: scripts/dev/rally.ps1 iniciar | sincronizar "mensaje" | finalizar --resumen "texto" | ayuda
if (-not (Get-Command node -ErrorAction SilentlyContinue)) { throw "Instala Node.js: winget install OpenJS.NodeJS.LTS" }
& node (Join-Path $PSScriptRoot "../../tools/hub/rally.mjs") @args
exit $LASTEXITCODE
