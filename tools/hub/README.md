# Circuit Rally Hub

Launcher del proyecto para Linux y Windows: abrir el juego y Godot, actualizar, publicar y sincronizar con una acción, ver la actividad de los dos desarrolladores, las tareas y el contexto compartido de los asistentes.

## Instalar
- Linux (Omarchy): `tools/hub/install/linux.sh` → aparece «Circuit Rally Hub» en el lanzador.
- Windows: `powershell -ExecutionPolicy Bypass -File tools\hub\install\windows.ps1` → accesos directos en el escritorio y el menú Inicio. Si el proyecto no está descargado, lo clona.
- Sin instalar: `node tools/hub/hub.mjs`.

Requisitos: Node.js 20+, Git, GitHub CLI con sesión iniciada (`gh auth login`, `gh auth setup-git`), Godot 4.7.2 y Chromium, Chrome, Brave o Edge para la ventana.

## Por qué Node.js y no Tauri ni Electron
- **Tauri** exige Rust y compilar un binario por sistema; el equipo Linux no lo tiene instalado y cada cambio del Hub pasaría por una compilación.
- **Electron** incluye su propio Chromium (~150 MB por equipo y bastante RAM).
- **Node + la ventana `--app` del navegador ya instalado**: sin compilar, sin dependencias de npm; el servidor ocupa unos 80 MB de RAM (medido en Linux) y la ventana reutiliza el navegador del sistema. El Hub vive en el repositorio, así que se actualiza solo con cada sincronización y los dos equipos ejecutan siempre la misma versión.

## Arquitectura
```
tools/hub/
  hub.mjs            servidor local (127.0.0.1) + ventana de aplicación
  rally.mjs          los mismos comandos para la terminal y los asistentes
  team.json          desarrolladores, departamentos, carpetas y correos de Git
  lib/workflows.mjs  INICIAR, ACTUALIZAR, SINCRONIZAR, PUBLICAR, FINALIZAR
  lib/git.mjs        Git con cola de operaciones, bloqueo entre procesos y respaldos
  lib/safety.mjs     secretos, temporales y tamaños antes de publicar
  lib/github.mjs     identidad, tareas (Issues) y CI mediante gh
  lib/godot.mjs      detección de Godot y Blender, escenas, pruebas y registros
  lib/status.mjs     datos del panel y actividad desde el historial de Git
  lib/context.mjs    studio/: estado, coordinación y sesiones
  lib/launchers.mjs  terminal, Claude Code y Codex
  ui/                interfaz (HTML, CSS y JS sin dependencias)
  test/              pruebas: node --test "tools/hub/test/*.test.mjs"
```

Datos fuera del repositorio:
- Configuración personal: `~/.config/circuitrally-hub/config.json` o `%APPDATA%\circuitrally-hub\config.json` (carpeta del proyecto, Godot, Blender, frecuencia de comprobación).
- Estado, registros del juego y respaldos de esta copia: `.git/circuitrally-hub/` y `refs/respaldos/…`.

## Seguridad
- Solo escucha en 127.0.0.1. Exige el Host exacto (contra DNS rebinding), un token aleatorio por sesión y peticiones JSON, así que ninguna web puede ordenar operaciones.
- No guarda tokens ni contraseñas: Git y gh usan la sesión del sistema.
- Nunca ejecuta force push, `reset --hard`, `clean` ni `checkout --` sobre trabajo existente. Las pruebas de `test/sync.test.mjs` simulan dos desarrolladores con conflictos de texto y binarios, publicaciones simultáneas, operaciones a medias y bloqueos.

## Atajos
`1`–`6` cambian de sección, `r` refresca el estado y `g` abre el juego.
