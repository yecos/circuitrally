# Incorporación en Windows

1. Herramientas, en PowerShell:

       winget install Git.Git GitHub.cli OpenJS.NodeJS.LTS Python.Python.3.13

2. Godot: descarga [Godot 4.7.2 para Windows](https://github.com/godotengine/godot-builds/releases/tag/4.7.2-stable) (`win64.exe.zip`) y descomprímelo, por ejemplo en `C:\Godot`. El Hub lo busca en el escritorio, Descargas, `C:\Godot` y Archivos de programa; si no lo encuentra, indica la ruta en *Configuración*.
3. Cuenta de GitHub, en una ventana nueva de PowerShell: `gh auth login` y después `gh auth setup-git`.
4. Instala el Hub. Si todavía no tienes el proyecto, el instalador lo clona:

       powershell -ExecutionPolicy Bypass -File tools\hub\install\windows.ps1

   Sin el proyecto descargado, primero `git clone --branch develop https://github.com/yecos/circuitrally.git` y luego el comando anterior desde esa carpeta. Crea accesos directos en el escritorio y en el menú Inicio.
5. Abre «Circuit Rally Hub» y pulsa *Iniciar sesión* (o di INICIAR a tu asistente).

## Problemas habituales
- **«La ejecución de scripts está deshabilitada»**: `Set-ExecutionPolicy -Scope CurrentUser RemoteSigned`.
- **Las pruebas no muestran texto**: el Hub usa el Godot `_console.exe` si está junto al normal; mantén los dos archivos del zip juntos.
- **Funciona en Windows y falla en CI**: suele ser una diferencia de mayúsculas en una ruta. Linux las distingue.
- **El Hub no abre ventana**: necesita Microsoft Edge o Chrome (Edge viene con Windows). Si no, abre `http://127.0.0.1:47820` en cualquier navegador.

## Controles del juego
W/S acelerar y frenar, A/D girar, Espacio frenar (sin marcha atrás), Shift turbo, X volver a la pista, E boxes, R repetición, T hora del día, Y lluvia.
