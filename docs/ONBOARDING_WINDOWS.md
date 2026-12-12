# Incorporación en Windows

1. Acepta la invitación al repositorio y al [tablero](https://github.com/users/yecos/projects/2).
2. Instala las herramientas en PowerShell:

       winget install Git.Git GitHub.cli Python.Python.3.13

   Git incluye Git Bash, necesario para los comandos de trabajo.
3. Descarga [Godot 4.7.2 para Windows](https://github.com/godotengine/godot-builds/releases/tag/4.7.2-stable) (`win64.exe.zip`) y descomprímelo. Indica dónde está el ejecutable **de consola**:

       setx GODOT_BIN "C:\Godot\Godot_v4.7.2-stable_win64_console.exe"

   Abre una ventana nueva de PowerShell para que tenga efecto.
4. Autentica tu cuenta: `gh auth login` y `gh auth refresh -s project`. Comprueba que `gh api user --jq .login` devuelve tu usuario.
5. Clona y prueba:

       git clone https://github.com/yecos/circuitrally.git
       cd circuitrally
       scripts/dev/test.ps1

6. Juega: `& $env:GODOT_BIN --path .`
7. Empieza a trabajar: `scripts/dev/rally.ps1 iniciar`

## Problemas habituales
- **«La ejecución de scripts está deshabilitada»**: `Set-ExecutionPolicy -Scope CurrentUser RemoteSigned`.
- **Las pruebas no muestran texto**: estás usando el Godot sin `_console`.
- **Funciona en Windows y falla en CI**: suele ser una diferencia de mayúsculas en una ruta. Linux las distingue.

## Controles
W/S acelerar y frenar, A/D girar, Espacio turbo, E boxes, R repetición, T hora del día, Y lluvia.
