#!/usr/bin/env bash
# Arranca un juego exportado sin ventana y comprueba que la escena principal queda lista.
# Uso: tools/ci/check_build.sh ruta/al/ejecutable   (en Windows, con Git Bash)
set -uo pipefail
game=$1
[ -s "$game" ] || { echo "No existe el ejecutable: $game"; exit 1; }
[ -s "${game%.*}.pck" ] || { echo "Falta el paquete de datos: ${game%.*}.pck"; exit 1; }
log="$(pwd)/build-check.log"
rm -f "$log"
command -v cygpath >/dev/null && log_arg=$(cygpath -w "$log") || log_arg=$log
timeout 120 "$game" --headless --log-file "$log_arg" --quit-after 240
code=$?
cat "$log"
[ $code -eq 0 ] || { echo "El juego terminó con código $code"; exit 1; }
grep -q HGE_GODOT_RUNTIME_READY "$log" || { echo "La escena principal no llegó a estar lista"; exit 1; }
if grep -Eq 'SCRIPT ERROR|^ERROR:' "$log"; then echo "Hay errores en el log"; exit 1; fi
echo "Compilación comprobada: $game"
