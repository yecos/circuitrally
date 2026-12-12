#!/usr/bin/env bash
# Pruebas de Circuit Rally en Linux.
# Uso: scripts/dev/test.sh [validate] [presentation] [gameplay] [integration]
# Sin argumentos ejecuta todo. GODOT_BIN permite elegir el ejecutable de Godot.
set -uo pipefail
cd "$(dirname "$0")/../.."
engine="${GODOT_BIN:-godot}"
suites=("$@")
[ ${#suites[@]} -eq 0 ] && suites=(validate presentation gameplay integration)
failed=()
passed=0

# run NOMBRE MARCADOR argumentos...  (MARCADOR vacío = no se exige)
run() {
  local name=$1 marker=$2 log code reason=""
  shift 2
  log=$(mktemp)
  timeout 180 "$engine" "$@" >"$log" 2>&1
  code=$?
  if [ $code -eq 124 ]; then reason="tiempo agotado (180 s)"
  elif [ $code -ne 0 ]; then reason="código de salida $code"
  elif grep -Eq 'SCRIPT ERROR|^ERROR:' "$log"; then reason="errores de Godot en el log"
  elif [ -n "$marker" ] && ! grep -Eq "$marker" "$log"; then reason="la prueba no confirmó su resultado"
  fi
  if [ -n "$reason" ]; then
    echo "FALLO  $name: $reason"
    sed 's/^/    /' "$log"
    failed+=("$name")
  else
    echo "OK     $name"
    grep -E '^HGE_[A-Z0-9_]+_OK' "$log" | sed 's/^/    /'
    passed=$((passed + 1))
  fi
  rm -f "$log"
}

run "importación" "" --headless --path . --editor --import --quit
for suite in "${suites[@]}"; do
  echo "== $suite"
  if [ "$suite" = validate ]; then
    run "validación de GDScript y escenas" "HGE_VALIDATE_OK" --headless --path . --script tools/ci/validate_scripts.gd
    continue
  fi
  if ! compgen -G "tests/$suite/*_smoke.gd" >/dev/null; then
    echo "FALLO  no existe la suite '$suite'"
    failed+=("$suite")
    continue
  fi
  for test in "tests/$suite"/*_smoke.gd; do
    run "$suite/$(basename "$test" .gd)" "^HGE_[A-Z0-9_]+_OK" --headless --path . --script "$test"
  done
done

echo "Resultado: $passed correctas, ${#failed[@]} fallidas"
[ ${#failed[@]} -eq 0 ] || { printf '  - %s\n' "${failed[@]}"; exit 1; }
