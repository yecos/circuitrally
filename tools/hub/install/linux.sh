#!/usr/bin/env bash
# Instala Circuit Rally Hub en el lanzador de aplicaciones (Omarchy, GNOME, KDE…).
# Uso: tools/hub/install/linux.sh            Desinstalar: tools/hub/install/linux.sh --quitar
# No necesita sudo: todo va a ~/.local. El Hub se ejecuta desde el repositorio, así que se
# actualiza solo cada vez que sincronizas.
set -euo pipefail
hub_dir="$(cd "$(dirname "$0")/.." && pwd)"
repo="$(cd "$hub_dir/../.." && pwd)"
apps="${XDG_DATA_HOME:-$HOME/.local/share}/applications"
icons="${XDG_DATA_HOME:-$HOME/.local/share}/icons/hicolor"
bin="$HOME/.local/bin"

if [ "${1:-}" = --quitar ]; then
  rm -f "$apps/circuitrally-hub.desktop" "$icons/scalable/apps/circuitrally-hub.svg" "$icons/256x256/apps/circuitrally-hub.png" "$bin/circuitrally-hub"
  echo "Circuit Rally Hub desinstalado. Tu configuración sigue en ~/.config/circuitrally-hub."
  exit 0
fi

node_bin="$(command -v node || true)"
[ -n "$node_bin" ] || { echo "Falta Node.js 20 o posterior: sudo pacman -S nodejs" >&2; exit 1; }
major="$("$node_bin" -p 'process.versions.node.split(".")[0]')"
[ "$major" -ge 20 ] || { echo "Node.js $major es demasiado antiguo; hace falta 20 o posterior" >&2; exit 1; }
[ -f "$repo/project.godot" ] || { echo "No encuentro project.godot en $repo" >&2; exit 1; }

for tool in git gh godot; do
  command -v "$tool" >/dev/null || echo "AVISO: no se encontró '$tool'. Instálalo (sudo pacman -S git github-cli godot) o indica la ruta en Configuración."
done
browser=""
for b in chromium google-chrome-stable google-chrome brave brave-browser microsoft-edge-stable vivaldi-stable; do
  if command -v "$b" >/dev/null; then browser=$b; break; fi
done
[ -n "$browser" ] || echo "AVISO: sin Chromium/Chrome/Brave el Hub se abrirá como pestaña del navegador predeterminado."

mkdir -p "$apps" "$icons/scalable/apps" "$icons/256x256/apps" "$bin"
cp "$hub_dir/ui/logo.svg" "$icons/scalable/apps/circuitrally-hub.svg"
cp "$hub_dir/install/icon.png" "$icons/256x256/apps/circuitrally-hub.png"

cat > "$bin/circuitrally-hub" <<EOF
#!/usr/bin/env bash
# Lanzador de Circuit Rally Hub (generado por tools/hub/install/linux.sh)
# Usa el Node del PATH si existe (sobrevive a actualizaciones de mise/nvm); si no, el de la instalación.
node_bin="\$(command -v node || echo "$node_bin")"
exec "\$node_bin" "$hub_dir/hub.mjs" "\$@"
EOF
chmod +x "$bin/circuitrally-hub"

cat > "$apps/circuitrally-hub.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Circuit Rally Hub
GenericName=Launcher de desarrollo
Comment=Abrir, sincronizar y publicar Circuit Rally
Exec=$bin/circuitrally-hub
Icon=circuitrally-hub
Terminal=false
Categories=Development;Game;
Keywords=circuit;rally;godot;git;
StartupWMClass=chrome-127.0.0.1__-Default
EOF
command -v update-desktop-database >/dev/null && update-desktop-database "$apps" >/dev/null 2>&1 || true
command -v gtk-update-icon-cache >/dev/null && gtk-update-icon-cache -q "$icons" >/dev/null 2>&1 || true

# Recuerda la carpeta del proyecto en la configuración personal (no versionada).
CIRCUITRALLY_ROOT="$repo" "$node_bin" --input-type=module -e "
import { saveConfig, loadConfig } from '$hub_dir/lib/config.mjs';
if (!loadConfig().projectPath) saveConfig({ projectPath: process.env.CIRCUITRALLY_ROOT });
"

echo "Circuit Rally Hub instalado:"
echo "  Lanzador: busca «Circuit Rally Hub» en el menú de aplicaciones"
echo "  Terminal: $bin/circuitrally-hub"
echo "  Proyecto: $repo"
