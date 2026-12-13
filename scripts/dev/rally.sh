#!/usr/bin/env bash
# Comandos de trabajo de Circuit Rally para personas y agentes de IA.
# Linux: scripts/dev/rally.sh COMANDO     Windows: scripts/dev/rally.ps1 COMANDO
set -euo pipefail
cd "$(dirname "$0")/../.."
REPO=yecos/circuitrally
PROJECT_OWNER=yecos
PROJECT_NUMBER=2
BASE="${RALLY_BASE:-origin/main}"
ENGINE="${GODOT_BIN:-godot}"

usage() {
  cat <<'EOF'
Uso: rally COMANDO
  iniciar                          Identidad, estado local, tareas propias y archivos en uso por otros PR
  desarrollar ISSUE RAMA [--worktree]
                                   Comprueba la tarea y crea la rama (o un worktree) desde origin/main
  revisar                          Propiedad, recursos, arquitectura y pruebas del departamento
  finalizar ISSUE CUERPO.md        Publica la rama y abre el PR (avisa al otro desarrollador)
  estado                           Avance de ambos departamentos
  integrar PR [PR...]              Fusiona los PR en una copia temporal y ejecuta todas las pruebas
  art-studio | gameplay-lab        Abre la escena de desarrollo
  track-studio                     Abre Rally Track Studio (rutas de rally)
Variables: GODOT_BIN (ejecutable de Godot), RALLY_BASE (rama base, por defecto origin/main)
EOF
}
die() { echo "ERROR: $*" >&2; exit 1; }

identify() {
  user=$(gh api user --jq .login) || die "autentícate con: gh auth login"
  case "$user" in
    yecos) dept=arte; suites=(validate presentation); other=niyes112; prefixes='art|audio|visual' ;;
    niyes112) dept=jugabilidad; suites=(validate gameplay); other=yecos; prefixes='gameplay|physics|ai' ;;
    *) die "la cuenta $user no tiene departamento asignado en docs/OWNERSHIP.md" ;;
  esac
}

# Mueve la tarea en el tablero. Es informativo: nunca detiene el trabajo.
set_status() {
  local project field item option
  project=$(gh project view $PROJECT_NUMBER --owner $PROJECT_OWNER --format json --jq .id 2>/dev/null) &&
  item=$(gh project item-list $PROJECT_NUMBER --owner $PROJECT_OWNER --limit 500 --format json --jq ".items[]|select(.content.number==$1)|.id" 2>/dev/null) &&
  field=$(gh project field-list $PROJECT_NUMBER --owner $PROJECT_OWNER --limit 50 --format json --jq '.fields[]|select(.name=="Status")|.id' 2>/dev/null) &&
  option=$(gh project field-list $PROJECT_NUMBER --owner $PROJECT_OWNER --limit 50 --format json --jq ".fields[]|select(.name==\"Status\")|.options[]|select(.name==\"$2\")|.id" 2>/dev/null) &&
  gh project item-edit --id "$item" --project-id "$project" --field-id "$field" --single-select-option-id "$option" >/dev/null 2>&1 &&
  echo "Tablero: #$1 -> $2" ||
  echo "AVISO: no se pudo mover #$1 a '$2' en el tablero (¿falta 'gh auth refresh -s project'?)"
}

run_python() {
  local candidate
  for candidate in python3 python py; do
    if "$candidate" -c 'import sys; sys.exit(sys.version_info < (3, 8))' >/dev/null 2>&1; then "$candidate" "$@"; return; fi
  done
  echo "AVISO: Python 3 no disponible; $1 se comprobará en GitHub Actions"
}

iniciar() {
  identify
  git fetch --quiet origin
  echo "Cuenta: $user · departamento: $dept"
  echo "Rama: $(git branch --show-current) · respecto a $BASE (detrás / delante): $(git rev-list --left-right --count "$BASE...HEAD" | tr '\t' '/')"
  if [ -n "$(git status --porcelain)" ]; then
    echo "AVISO: hay trabajo local sin guardar; no cambies de rama"
    git status --short
  fi
  echo; echo "Tus tareas:"
  gh issue list -R $REPO --assignee "$user" --limit 50
  echo; echo "Archivos en uso por PR abiertos:"
  gh pr list -R $REPO --json number,title,author,headRefName,files --jq '.[]|"#\(.number) \(.title) [\(.author.login), \(.headRefName)]", ([.files[].path|split("/")[0:2]|join("/")]|group_by(.)|map("    \(.[0]) (\(length))")|.[])'
}

desarrollar() {
  [ $# -ge 2 ] || die "uso: rally desarrollar ISSUE RAMA [--worktree]"
  local issue=$1 branch=$2 blockers
  identify
  [[ "$issue" =~ ^[0-9]+$ ]] || die "el issue debe ser un número"
  [[ "$branch" =~ ^($prefixes)/$user/[a-z0-9-]+$ || "$branch" =~ ^integration/[a-z0-9-]+$ ]] ||
    die "rama no válida para $user. Usa ($prefixes)/$user/nombre-tarea o integration/nombre-tarea"
  gh issue view "$issue" -R $REPO --json assignees --jq '.assignees[].login' | grep -qx "$user" ||
    die "#$issue no está asignado a $user"
  blockers=$(gh api "repos/$REPO/issues/$issue/dependencies/blocked_by" --jq '.[]|select(.state=="open")|"  #\(.number) \(.title)"')
  [ -z "$blockers" ] || die $'la tarea depende de otras sin terminar:\n'"$blockers"
  git fetch --quiet origin
  if [ "${3:-}" = --worktree ]; then
    local path="../circuitrally-${branch##*/}"
    git worktree add --no-track -b "$branch" "$path" "$BASE"
    echo "Trabaja en: $(cd "$path" && pwd)"
  else
    [ -z "$(git status --porcelain)" ] || die "hay cambios sin guardar; confírmalos o usa --worktree"
    git switch --no-track -c "$branch" "$BASE"
  fi
  set_status "$issue" "In Progress"
  gh issue view "$issue" -R $REPO
}

revisar() {
  identify
  git fetch --quiet origin
  local code=0 script
  [ -z "$(git status --porcelain)" ] || echo "AVISO: hay cambios sin confirmar; la propiedad solo revisa commits"
  git diff --stat "$BASE...HEAD"
  run_python tools/ci/check_ownership.py --base "$BASE" --actor "$user" || code=1
  for script in tools/ci/check_resources.py tools/ci/check_architecture.py; do
    [ ! -f "$script" ] || run_python "$script" || code=1
  done
  scripts/dev/test.sh "${suites[@]}" integration || code=1
  [ $code -eq 0 ] && echo "Revisión correcta" || echo "Revisión con problemas: corrígelos o documéntalos en el PR"
  return $code
}

finalizar() {
  [ $# -eq 2 ] || die "uso: rally finalizar ISSUE CUERPO.md"
  local issue=$1 body=$2 branch
  identify
  branch=$(git branch --show-current)
  [ -n "$branch" ] && [ "$branch" != main ] || die "no se publica desde main"
  [ -z "$(git status --porcelain)" ] || die "hay cambios sin confirmar"
  [ -s "$body" ] || die "no existe la descripción $body (sigue .github/pull_request_template.md)"
  git push -u origin "$branch"
  if gh pr view "$branch" -R $REPO --json state --jq .state 2>/dev/null | grep -qx OPEN; then
    gh pr edit "$branch" -R $REPO --body-file "$body"
  else
    gh pr create -R $REPO --base "${BASE#origin/}" --head "$branch" --reviewer "$other" --body-file "$body" \
      --title "$(gh issue view "$issue" -R $REPO --json title --jq .title)"
  fi
  set_status "$issue" "Review"
  echo "Fusiónalo cuando la CI pase. Si toca archivos de $other, espera antes su revisión."
}

estado() {
  local name
  for name in arte jugabilidad integración; do
    echo "== $name"
    gh issue list -R $REPO --label "dept: $name" --state all --limit 100 --json number,title,state,assignees \
      --jq '"  \([.[]|select(.state=="CLOSED")]|length) de \(length) terminadas", (sort_by(.number)[]|select(.state=="OPEN")|"  #\(.number) \(.title) [\([.assignees[].login]|join(", "))]")'
  done
  echo "== Pull Requests"
  gh pr list -R $REPO --json number,title,author,reviewDecision,isDraft,statusCheckRollup \
    --jq '.[]|"  #\(.number) \(.title) [\(.author.login)] revisión: \(.reviewDecision // "-") · CI: \(if any(.statusCheckRollup[]?; .conclusion=="FAILURE") then "fallida" elif any(.statusCheckRollup[]?; .status!="COMPLETED") then "en curso" else "correcta" end)"'
}

integrar() {
  [ $# -ge 1 ] || die "uso: rally integrar PR [PR...]"
  local copy pr code=0
  git fetch --quiet origin
  copy=$(mktemp -d)/integracion
  git worktree add --quiet --detach "$copy" "$BASE"
  trap "git worktree remove --force '$copy'" EXIT
  for pr in "$@"; do
    [[ "$pr" =~ ^[0-9]+$ ]] || die "número de PR no válido: $pr"
    # Se descarga desde la copia: cada worktree tiene su propio FETCH_HEAD.
    git -C "$copy" fetch --quiet origin "pull/$pr/head" || die "no se pudo descargar el PR #$pr"
    if ! git -C "$copy" merge --quiet --no-edit FETCH_HEAD; then
      git -C "$copy" diff --name-only --diff-filter=U
      die "el PR #$pr no se puede combinar con la integración"
    fi
    echo "Integrado #$pr"
  done
  (cd "$copy" && scripts/dev/test.sh) || code=1
  [ $code -eq 0 ] && echo "Los PR $* son compatibles" || echo "La integración de $* tiene fallos"
  return $code
}

open_scene() {
  [ -f "$1" ] || die "no existe $1 en esta rama"
  "$ENGINE" --path . "$1"
}

command=${1:-}
[ $# -eq 0 ] || shift
case "$command" in
  iniciar|desarrollar|revisar|finalizar|estado|integrar) "$command" "$@" ;;
  art-studio) open_scene scenes/development/art_studio.tscn ;;
  gameplay-lab) open_scene scenes/development/gameplay_lab.tscn ;;
  track-studio) open_scene scenes/development/rally_track_studio.tscn ;;
  *) usage; [ -z "$command" ] || exit 2 ;;
esac
