# Incorporación en Linux (Omarchy / Arch)

1. Herramientas: `sudo pacman -S git github-cli godot nodejs python`. Comprueba que `godot --version` empieza por `4.7.2` y `node --version` es 20 o posterior.
2. Cuenta de GitHub: `gh auth login` y después `gh auth setup-git` (Git usará la sesión de gh; no se guardan contraseñas). Comprueba la identidad con `gh api user --jq .login`.
3. Proyecto:

       git clone --branch develop https://github.com/yecos/circuitrally.git ~/Projects/circuitrally
       cd ~/Projects/circuitrally

4. Instala Circuit Rally Hub en el lanzador de aplicaciones: `tools/hub/install/linux.sh`. Búscalo como «Circuit Rally Hub».
5. Pulsa *Iniciar sesión* en el Hub (o di INICIAR a tu asistente).

Si Godot está en otra ruta, indícala en *Configuración* del Hub o con `export GODOT_BIN=/ruta/a/godot`.

## Controles del juego
W/S acelerar y frenar, A/D girar, Espacio frenar (sin marcha atrás), Shift turbo, X volver a la pista, E boxes, R repetición, T hora del día, Y lluvia.
