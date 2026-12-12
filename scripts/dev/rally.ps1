# Comandos de trabajo en Windows. Ejecuta rally.sh con el Bash incluido en Git para Windows.
# Uso: scripts/dev/rally.ps1 iniciar
$git = (Get-Command git -ErrorAction Stop).Source
$bash = Join-Path (Split-Path (Split-Path $git)) "bin/bash.exe"
if (-not (Test-Path $bash)) { $bash = Join-Path $env:ProgramFiles "Git/bin/bash.exe" }
if (-not (Test-Path $bash)) { throw "No se encontró Git Bash. Instala Git para Windows." }
& $bash "$PSScriptRoot/rally.sh" @args
exit $LASTEXITCODE
