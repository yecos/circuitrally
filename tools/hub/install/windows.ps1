# Instala Circuit Rally Hub en Windows: comprueba las herramientas, clona el proyecto si falta
# y crea accesos directos en el escritorio y en el menú Inicio. No necesita permisos de administrador.
# Uso (desde la carpeta del proyecto):  powershell -ExecutionPolicy Bypass -File tools\hub\install\windows.ps1
#      Con otra carpeta de destino:    ... windows.ps1 -Proyecto "D:\Juegos\circuitrally"
#      Desinstalar:                     ... windows.ps1 -Quitar
param(
    [string]$Proyecto = "",
    [switch]$Quitar
)
$ErrorActionPreference = "Stop"
$appData = Join-Path $env:LOCALAPPDATA "circuitrally-hub"
$desktop = [Environment]::GetFolderPath("Desktop")
$startMenu = Join-Path ([Environment]::GetFolderPath("Programs")) "Circuit Rally Hub.lnk"
$desktopLink = Join-Path $desktop "Circuit Rally Hub.lnk"

if ($Quitar) {
    Remove-Item -ErrorAction SilentlyContinue $desktopLink, $startMenu, (Join-Path $appData "launch.vbs")
    Write-Host "Circuit Rally Hub desinstalado. La configuración sigue en $env:APPDATA\circuitrally-hub."
    exit 0
}

function Need([string]$cmd, [string]$winget) {
    $c = Get-Command $cmd -ErrorAction SilentlyContinue
    if (-not $c) { Write-Warning "Falta $cmd. Instálalo con:  winget install $winget  (y abre una ventana nueva)"; return $null }
    return $c.Source
}
$git = Need "git" "Git.Git"
$gh = Need "gh" "GitHub.cli"
$node = Need "node" "OpenJS.NodeJS.LTS"
if (-not $git -or -not $node) { throw "Instala las herramientas que faltan y vuelve a ejecutar este script." }
$major = [int](& $node -p "process.versions.node.split('.')[0]")
if ($major -lt 20) { throw "Node.js $major es demasiado antiguo; hace falta 20 o posterior (winget upgrade OpenJS.NodeJS.LTS)." }

# Carpeta del proyecto: la indicada, la que contiene este script o una nueva en Documentos.
$repoFromScript = Resolve-Path (Join-Path $PSScriptRoot "..\..\..") -ErrorAction SilentlyContinue
if (-not $Proyecto) {
    if ($repoFromScript -and (Test-Path (Join-Path $repoFromScript "project.godot"))) { $Proyecto = $repoFromScript.Path }
    else { $Proyecto = Join-Path ([Environment]::GetFolderPath("MyDocuments")) "circuitrally" }
}
if (-not (Test-Path (Join-Path $Proyecto "project.godot"))) {
    if ((Test-Path $Proyecto) -and (Get-ChildItem $Proyecto -Force | Select-Object -First 1)) { throw "$Proyecto existe y no es el proyecto Circuit Rally." }
    Write-Host "Clonando Circuit Rally en $Proyecto ..."
    if ($gh) { & $gh repo clone yecos/circuitrally $Proyecto -- --branch develop }
    else { & $git clone --branch develop https://github.com/yecos/circuitrally.git $Proyecto }
    if ($LASTEXITCODE -ne 0) { throw "No se pudo clonar el repositorio. Comprueba 'gh auth login'." }
}
$hub = Join-Path $Proyecto "tools\hub\hub.mjs"
if (-not (Test-Path $hub)) { throw "El proyecto no contiene tools\hub (¿estás en la rama develop?)." }

# Lanzador sin ventana de consola.
New-Item -ItemType Directory -Force $appData | Out-Null
$vbs = Join-Path $appData "launch.vbs"
@"
' Lanzador de Circuit Rally Hub (generado por tools\hub\install\windows.ps1)
CreateObject("WScript.Shell").Run """$node"" ""$hub""", 0, False
"@ | Set-Content -Encoding ASCII $vbs

$icon = Join-Path $Proyecto "tools\hub\install\icon.ico"
$shell = New-Object -ComObject WScript.Shell
foreach ($path in @($desktopLink, $startMenu)) {
    $lnk = $shell.CreateShortcut($path)
    $lnk.TargetPath = Join-Path $env:WINDIR "System32\wscript.exe"
    $lnk.Arguments = "`"$vbs`""
    $lnk.WorkingDirectory = $Proyecto
    $lnk.IconLocation = $icon
    $lnk.Description = "Abrir, sincronizar y publicar Circuit Rally"
    $lnk.Save()
}

# Guarda la carpeta del proyecto en la configuración personal.
$env:CIRCUITRALLY_ROOT = $Proyecto
$configModule = "file:///" + ((Join-Path $Proyecto "tools\hub\lib\config.mjs") -replace '\\', '/')
& $node --input-type=module -e "import { saveConfig, loadConfig } from '$configModule'; if (!loadConfig().projectPath) saveConfig({ projectPath: process.env.CIRCUITRALLY_ROOT });"

if (-not $gh) { Write-Warning "Sin GitHub CLI no se podrán consultar tareas ni la CI." }
elseif ((& $gh auth status 2>&1 | Out-String) -notmatch "Logged in") { Write-Warning "Inicia sesión en GitHub: gh auth login  y después  gh auth setup-git" }
Write-Host "Circuit Rally Hub instalado. Accesos directos en el escritorio y en el menú Inicio."
Write-Host "Proyecto: $Proyecto"
