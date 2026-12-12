# Incorporación en Linux

1. Instala las herramientas. En Arch u Omarchy: `sudo pacman -S git github-cli godot python`. Comprueba que `godot --version` empieza por `4.7.2`.
2. Autentica tu cuenta: `gh auth login` y `gh auth refresh -s project`. Comprueba la identidad con `gh api user --jq .login`.
3. Clona y prueba:

       git clone https://github.com/yecos/circuitrally.git
       cd circuitrally
       scripts/dev/test.sh

4. Juega: `godot --path .`
5. Empieza a trabajar: `scripts/dev/rally.sh iniciar`

Si usas otro ejecutable de Godot: `export GODOT_BIN=/ruta/a/godot`.

## Controles
W/S acelerar y frenar, A/D girar, Espacio turbo, E boxes, R repetición, T hora del día, Y lluvia.
