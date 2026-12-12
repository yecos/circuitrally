// Configuración personal del Hub (no versionada) y datos compartidos del equipo (versionados).
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";

const here = path.dirname(fileURLToPath(import.meta.url));
export const HUB_DIR = path.resolve(here, "..");
export const REPO_FROM_HUB = path.resolve(HUB_DIR, "..", "..");

// Linux: ~/.config/circuitrally-hub   Windows: %APPDATA%\circuitrally-hub
export function configDir() {
  if (process.env.CIRCUITRALLY_HUB_CONFIG) return process.env.CIRCUITRALLY_HUB_CONFIG;
  if (process.platform === "win32") return path.join(process.env.APPDATA || path.join(os.homedir(), "AppData", "Roaming"), "circuitrally-hub");
  return path.join(process.env.XDG_CONFIG_HOME || path.join(os.homedir(), ".config"), "circuitrally-hub");
}

export const DEFAULTS = {
  projectPath: "",
  godotPath: "",
  blenderPath: "",
  terminal: "",
  fetchMinutes: 5,
  autoUpdateWhenClean: false,
  port: 47820,
};

export function loadConfig() {
  const file = path.join(configDir(), "config.json");
  let data = {};
  try { data = JSON.parse(fs.readFileSync(file, "utf8")); } catch { /* primer inicio */ }
  return { ...DEFAULTS, ...data };
}

export function saveConfig(patch) {
  const allowed = Object.keys(DEFAULTS);
  const current = loadConfig();
  for (const [k, v] of Object.entries(patch || {})) {
    if (!allowed.includes(k)) continue;
    if (k === "fetchMinutes") {
      const n = Number(v);
      if (!Number.isFinite(n) || n < 0 || n > 240) throw new Error("La frecuencia debe estar entre 0 (desactivada) y 240 minutos");
      current[k] = n;
    } else if (k === "autoUpdateWhenClean") current[k] = Boolean(v);
    else if (k === "port") current[k] = Number(v) || DEFAULTS.port;
    else current[k] = String(v ?? "").trim();
  }
  fs.mkdirSync(configDir(), { recursive: true });
  fs.writeFileSync(path.join(configDir(), "config.json"), JSON.stringify(current, null, 2));
  return current;
}

// Equipo: tools/hub/team.json dentro del repositorio.
export function loadTeam(root) {
  const file = path.join(root || REPO_FROM_HUB, "tools", "hub", "team.json");
  const fallback = path.join(HUB_DIR, "team.json");
  return JSON.parse(fs.readFileSync(fs.existsSync(file) ? file : fallback, "utf8"));
}

// Atribuye un commit a un miembro del equipo por correo o nombre.
export function memberForAuthor(team, name = "", email = "") {
  const n = name.toLowerCase();
  const e = email.toLowerCase();
  for (const m of team.members) {
    if ((m.emails || []).some((x) => x.toLowerCase() === e)) return m;
    if ((m.match || []).some((x) => n.includes(x.toLowerCase()) || e.includes(x.toLowerCase()))) return m;
  }
  return null;
}
