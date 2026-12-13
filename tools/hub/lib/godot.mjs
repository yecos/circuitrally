// Detección y uso de Godot y Blender en Linux y Windows.
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { run, which, launchDetached, isWindows } from "./proc.mjs";

export const GODOT_VERSION = "4.7.2";

function globExe(dir, re, depth = 2) {
  const found = [];
  const walk = (d, level) => {
    let entries = [];
    try { entries = fs.readdirSync(d, { withFileTypes: true }); } catch { return; }
    for (const e of entries) {
      const full = path.join(d, e.name);
      if (e.isFile() && re.test(e.name)) found.push(full);
      else if (e.isDirectory() && level < depth && /godot|blender|programs|apps/i.test(e.name)) walk(full, level + 1);
    }
  };
  walk(dir, 0);
  return found;
}

export function godotCandidates(configured) {
  const list = [];
  if (configured) list.push(configured);
  if (process.env.GODOT_BIN) list.push(process.env.GODOT_BIN);
  for (const n of ["godot", "godot4", "Godot", `Godot_v${GODOT_VERSION}-stable_linux.x86_64`, `Godot_v${GODOT_VERSION}-stable_win64.exe`]) {
    const w = which(n);
    if (w) list.push(w);
  }
  const home = os.homedir();
  const dirs = isWindows
    ? [path.join(home, "Desktop"), path.join(home, "Downloads"), path.join(home, "Godot"), "C:\\Godot", path.join(process.env.LOCALAPPDATA || "", "Programs"), path.join(process.env.ProgramFiles || "C:\\Program Files", "Godot"),
       path.join(process.env.LOCALAPPDATA || "", "Microsoft", "WinGet", "Packages")]
    : [path.join(home, "Applications"), path.join(home, ".local", "bin"), path.join(home, "Downloads"), "/opt/godot"];
  const re = isWindows ? /^Godot_v4.*win64(_console)?\.exe$/i : /^Godot_v4.*\.x86_64$/;
  for (const d of dirs) list.push(...globExe(d, re, 3));
  return [...new Set(list)].filter((p) => p && fs.existsSync(p));
}

export async function godotVersion(bin) {
  if (!bin) return null;
  const r = await run(bin, ["--version"], { timeout: 20000 });
  if (r.code !== 0) return null;
  const line = r.stdout.trim().split("\n").pop();
  return line || null;
}

// Primer ejecutable que responde, preferentemente de la versión del proyecto.
export async function detectGodot(configured) {
  let fallback = null;
  for (const c of godotCandidates(configured)) {
    const v = await godotVersion(c);
    if (!v) continue;
    if (v.startsWith(GODOT_VERSION)) return { path: c, version: v, matches: true };
    fallback = fallback || { path: c, version: v, matches: false };
  }
  return fallback || { path: null, version: null, matches: false };
}

export function detectBlender(configured) {
  const list = [configured, which("blender")];
  if (isWindows) {
    const base = path.join(process.env.ProgramFiles || "C:\\Program Files", "Blender Foundation");
    try { for (const d of fs.readdirSync(base)) list.push(path.join(base, d, "blender.exe")); } catch { /* sin Blender */ }
  }
  return list.find((p) => p && fs.existsSync(p)) || null;
}

// Escenas abribles: la principal y las de scenes/development (las .tscn).
export function listScenes(root) {
  const scenes = [
    { id: "main", label: "Juego · Valle Andino (escena principal)", path: null },
    { id: "circuito", label: "Circuito de entrenamiento (2,8 km)", path: "res://scenes/main.tscn" },
  ];
  const dir = path.join(root, "scenes", "development");
  let files = [];
  try { files = fs.readdirSync(dir).filter((f) => f.endsWith(".tscn")).sort(); } catch { /* sin escenas */ }
  const labels = { "art_studio.tscn": "Art Studio", "gameplay_lab.tscn": "Gameplay Lab", "art_studio_gt_r1.tscn": "Art Studio · GT-R1", "rally_track_studio.tscn": "Rally Track Studio", "valle_andino_playtest.tscn": "Valle Andino · 25 km" };
  for (const f of files) scenes.push({ id: f.replace(/\.tscn$/, ""), label: labels[f] || f.replace(/\.tscn$/, "").replace(/_/g, " "), path: `res://scenes/development/${f}` });
  return scenes;
}

export function logsDir(stateDir) {
  const d = path.join(stateDir, "logs");
  fs.mkdirSync(d, { recursive: true });
  return d;
}

// Abre el juego, una escena o el editor. El registro queda en .git/circuitrally-hub/logs.
export function launchGodot(bin, root, stateDir, { scene = null, editor = false } = {}) {
  if (!bin) throw new Error("No se encontró Godot. Indica su ruta en Configuración.");
  const args = ["--path", root];
  if (editor) args.push("-e");
  if (scene) args.push(scene);
  const name = editor ? "editor" : scene ? path.basename(scene, ".tscn") : "juego";
  const logFile = path.join(logsDir(stateDir), `${name}.log`);
  launchDetached(bin, args, { cwd: root, logFile });
  return { logFile, name };
}

// Resume un registro de Godot: errores de script y errores del motor.
export function readLog(file, maxLines = 400) {
  let text = "";
  try { text = fs.readFileSync(file, "utf8"); } catch { return null; }
  const lines = text.split(/\r?\n/);
  const errors = lines.filter((l) => /SCRIPT ERROR|^ERROR:|^USER ERROR|Parse Error/.test(l));
  const st = fs.statSync(file);
  return { file, modified: st.mtime.toISOString(), lines: lines.slice(-maxLines), errors: errors.slice(-50), errorCount: errors.length };
}

// Ejecuta las pruebas automáticas con los scripts del proyecto.
export async function runTests(root, godotBin, suites = []) {
  let bin = godotBin;
  // En Windows las pruebas necesitan el ejecutable de consola para leer la salida.
  if (isWindows && bin && !/_console\.exe$/i.test(bin)) {
    const consoleBin = bin.replace(/\.exe$/i, "_console.exe");
    if (fs.existsSync(consoleBin)) bin = consoleBin;
  }
  const env = bin ? { GODOT_BIN: bin } : {};
  const ps1 = path.join(root, "scripts", "dev", "test.ps1").replace(/'/g, "''");
  const suiteArg = suites.length ? ` -Suites ${suites.filter((s) => /^[a-z]+$/.test(s)).join(",")}` : "";
  const r = isWindows
    ? await run("powershell", ["-NoProfile", "-ExecutionPolicy", "Bypass", "-Command", `& '${ps1}'${suiteArg}; exit $LASTEXITCODE`], { cwd: root, env, timeout: 1800000 })
    : await run("bash", [path.join(root, "scripts", "dev", "test.sh"), ...suites], { cwd: root, env, timeout: 1800000 });
  const out = r.stdout + r.stderr;
  const m = out.match(/Resultado: (\d+) correctas, (\d+) fallidas/);
  const failed = [...out.matchAll(/^FALLO\s+(.+)$/gm)].map((x) => x[1].trim());
  return {
    ok: r.code === 0,
    passed: m ? Number(m[1]) : 0,
    failedCount: m ? Number(m[2]) : failed.length || (r.code === 0 ? 0 : 1),
    failed,
    suites: suites.length ? suites : ["todas"],
    output: out.slice(-20000),
    date: new Date().toISOString(),
  };
}
