#!/usr/bin/env node
// Circuit Rally Hub: servidor local (solo 127.0.0.1) y ventana de aplicación.
// Uso: node tools/hub/hub.mjs [--server] [--port N] [--no-window]
import http from "node:http";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import crypto from "node:crypto";
import { spawn } from "node:child_process";
import { HUB_DIR, REPO_FROM_HUB, configDir, loadConfig, saveConfig, loadTeam } from "./lib/config.mjs";
import { Repo } from "./lib/git.mjs";
import { iniciar, actualizar, sincronizar, publicar, finalizar } from "./lib/workflows.mjs";
import { dashboard, activity, resetGodotCache } from "./lib/status.mjs";
import { listTasks, createTask, setTaskState, setTaskFields, resetIdentity, TASK_STATES } from "./lib/github.mjs";
import { detectGodot, launchGodot, listScenes, readLog, logsDir, runTests, detectBlender } from "./lib/godot.mjs";
import { readContext } from "./lib/context.mjs";
import { aiTools, openTerminal, startAssistant, START_INSTRUCTIONS } from "./lib/launchers.mjs";
import { run, which, isWindows, launchDetached } from "./lib/proc.mjs";

const APP_ID = "circuitrally-hub";
const args = process.argv.slice(2);
const config = loadConfig();
const PORT = Number(args[args.indexOf("--port") + 1]) || config.port || 47820;
const TOKEN = crypto.randomBytes(24).toString("hex");
const UI_DIR = path.join(HUB_DIR, "ui");

// ---------- Proyecto ----------
export function isProject(dir) {
  return Boolean(dir) && fs.existsSync(path.join(dir, "project.godot")) && fs.existsSync(path.join(dir, ".git"));
}
function projectRoot() {
  const c = loadConfig();
  if (isProject(c.projectPath)) return path.resolve(c.projectPath);
  if (isProject(REPO_FROM_HUB)) return REPO_FROM_HUB;
  return null;
}
function suggestProjects() {
  const home = os.homedir();
  const bases = [home, path.join(home, "Projects"), path.join(home, "Documents"), path.join(home, "Desktop"), path.join(home, "code"), path.join(home, "dev"), path.join(home, "source", "repos"), path.join(home, "Documents", "GitHub")];
  const found = new Set();
  for (const b of bases) {
    let entries = [];
    try { entries = fs.readdirSync(b, { withFileTypes: true }); } catch { continue; }
    for (const e of entries) if (e.isDirectory() && /circuit/i.test(e.name) && isProject(path.join(b, e.name))) found.add(path.join(b, e.name));
  }
  return [...found];
}

// ---------- Operaciones largas ----------
let current = null; // { id, name, report, running }
let last = null;
function startOp(name, fn) {
  if (current?.running) throw httpError(409, `Ya hay una operación en curso: ${current.name}`);
  const op = { id: crypto.randomUUID(), name, running: true, steps: [], started: new Date().toISOString(), result: null };
  const onStep = (s) => { if (!op.steps.includes(s)) op.steps.push(s); };
  current = op;
  Promise.resolve().then(() => fn(onStep)).then((report) => {
    op.result = { ok: report.ok, message: report.message, steps: report.steps };
  }).catch((e) => {
    op.result = { ok: false, message: e.message, steps: op.steps };
  }).finally(() => {
    op.running = false;
    op.finished = new Date().toISOString();
    last = op;
  });
  return op;
}

// ---------- Comprobación periódica de novedades ----------
let news = { behind: 0, checked: null, error: null, autoUpdated: null };
let fetchTimer = null;
async function periodicCheck() {
  const root = projectRoot();
  if (!root || current?.running) return;
  const repo = new Repo(root);
  try {
    if (await repo.incompleteOperation()) return;
    await repo.exclusive("comprobación periódica", () => repo.fetch());
    const branch = await repo.branch();
    const { behind } = await repo.aheadBehind(`origin/${branch}`);
    news = { ...news, behind, checked: new Date().toISOString(), error: null };
    const c = loadConfig();
    // Solo se actualiza sola si la carpeta está limpia: nunca mientras alguien (o un asistente) edita archivos.
    if (behind && c.autoUpdateWhenClean && !(await repo.status()).length && !current?.running) {
      startOp("actualizar (automática)", (onStep) => actualizar(root, { onStep, auto: true }));
      news.autoUpdated = new Date().toISOString();
    }
  } catch (e) {
    news = { ...news, checked: new Date().toISOString(), error: e.message };
  }
}
function schedule() {
  if (fetchTimer) clearInterval(fetchTimer);
  const minutes = loadConfig().fetchMinutes;
  if (minutes > 0) fetchTimer = setInterval(periodicCheck, minutes * 60000);
}

// ---------- HTTP ----------
function httpError(status, message) { const e = new Error(message); e.status = status; return e; }
function send(res, status, body, type = "application/json; charset=utf-8") {
  res.writeHead(status, { "Content-Type": type, "Cache-Control": "no-store", "X-Content-Type-Options": "nosniff" });
  res.end(type.startsWith("application/json") ? JSON.stringify(body) : body);
}
async function readBody(req) {
  let data = "";
  for await (const chunk of req) { data += chunk; if (data.length > 1e6) throw httpError(413, "Petición demasiado grande"); }
  if (!data) return {};
  try { return JSON.parse(data); } catch { throw httpError(400, "JSON no válido"); }
}
const MIME = { ".html": "text/html; charset=utf-8", ".js": "text/javascript; charset=utf-8", ".css": "text/css; charset=utf-8", ".svg": "image/svg+xml", ".png": "image/png", ".woff2": "font/woff2" };

function needRoot() {
  const r = projectRoot();
  if (!r) throw httpError(428, "Elige primero la carpeta del proyecto en Configuración");
  return r;
}

const routes = {
  "GET /api/ping": () => ({ app: APP_ID }),
  "GET /api/setup": () => ({ root: projectRoot(), configured: loadConfig().projectPath, suggestions: suggestProjects(), git: Boolean(which("git")), gh: Boolean(which("gh")), node: process.version, platform: process.platform }),
  "GET /api/dashboard": async (q) => {
    const d = await dashboard(needRoot(), { network: q.get("network") !== "0" });
    return { ...d, news, op: current?.running ? { name: current.name } : null, tools: aiTools(), blender: detectBlender(loadConfig().blenderPath) };
  },
  "GET /api/activity": async () => activity(needRoot()),
  "GET /api/tasks": async () => ({ states: TASK_STATES, team: loadTeam(needRoot()).members.map((m) => ({ login: m.login, name: m.name })), tasks: await listTasks(loadTeam(needRoot()).repo) }),
  "POST /api/tasks": async (_q, body) => ({ url: await createTask(loadTeam(needRoot()).repo, body) }),
  "POST /api/tasks/state": async (_q, body) => setTaskState(loadTeam(needRoot()).repo, body.number, body.state),
  "POST /api/tasks/fields": async (_q, body) => setTaskFields(loadTeam(needRoot()).repo, body.number, body),
  "GET /api/context": async () => readContext(needRoot(), loadTeam(needRoot())),
  "GET /api/instructions": () => ({ text: START_INSTRUCTIONS }),
  "GET /api/scenes": async () => ({ scenes: listScenes(needRoot()) }),
  "GET /api/logs": async (q) => {
    const root = needRoot();
    const dir = logsDir(await new Repo(root).stateDir());
    const files = fs.readdirSync(dir).filter((f) => f.endsWith(".log")).map((f) => ({ name: f.replace(/\.log$/, ""), modified: fs.statSync(path.join(dir, f)).mtime.toISOString() })).sort((a, b) => b.modified.localeCompare(a.modified));
    const name = q.get("name") || files[0]?.name;
    if (name && !/^[\w.-]+$/.test(name)) throw httpError(400, "Nombre de registro no válido");
    return { files, log: name ? readLog(path.join(dir, `${name}.log`)) : null };
  },
  "GET /api/op": () => ({ current, last }),
  "POST /api/op": async (_q, body) => {
    const root = needRoot();
    const name = body.name;
    const fns = {
      iniciar: (onStep) => iniciar(root, { onStep }),
      actualizar: (onStep) => actualizar(root, { onStep }),
      sincronizar: (onStep) => sincronizar(root, { onStep, message: body.message || "" }),
      publicar: (onStep) => publicar(root, { onStep, message: body.message || "" }),
      finalizar: (onStep) => finalizar(root, { onStep, summary: body.summary, next: body.next || "" }),
      pruebas: async (onStep) => {
        const g = await detectGodot(loadConfig().godotPath);
        const suites = (body.suites || []).filter((s) => ["validate", "presentation", "gameplay", "integration"].includes(s));
        onStep({ title: `Ejecutando pruebas: ${suites.join(", ") || "todas"}`, status: "ok", detail: "Puede tardar unos minutos" });
        const t = await runTests(root, g.path, suites);
        await new Repo(root).writeState({ lastTests: { ok: t.ok, passed: t.passed, failedCount: t.failedCount, failed: t.failed, suites: t.suites, date: t.date } });
        const step = { title: t.ok ? `Pruebas correctas (${t.passed})` : `Pruebas con fallos (${t.failedCount})`, status: t.ok ? "ok" : "error", detail: t.output.slice(-6000) };
        onStep(step);
        return { ok: t.ok, message: t.ok ? "Todas las pruebas pasaron." : `Fallaron: ${t.failed.join(", ")}`, steps: [step] };
      },
      respaldo: async (onStep) => {
        const repo = new Repo(root);
        const s = await repo.exclusive("respaldo", () => repo.snapshot("manual"));
        const step = { title: s ? "Respaldo local creado" : "No hay cambios sin guardar", status: "ok", detail: s ? `${s.files} archivos en ${s.ref}\nRecuperar un archivo: git checkout ${s.commit.slice(0, 10)} -- RUTA` : "" };
        onStep(step);
        return { ok: true, message: step.title, steps: [step] };
      },
    };
    if (!fns[name]) throw httpError(400, "Operación desconocida");
    if (name === "finalizar" && !String(body.summary || "").trim()) throw httpError(400, "Escribe un resumen breve de la sesión");
    const op = startOp(name, fns[name]);
    return { id: op.id };
  },
  "POST /api/fetch": async () => { await periodicCheck(); return news; },
  "POST /api/launch": async (_q, body) => {
    const root = needRoot();
    const g = await detectGodot(loadConfig().godotPath);
    const stateDir = await new Repo(root).stateDir();
    if (body.target === "editor") return launchGodot(g.path, root, stateDir, { editor: true });
    if (body.target === "scene") {
      const s = listScenes(root).find((x) => x.id === body.scene);
      if (!s) throw httpError(404, "Escena no encontrada");
      return launchGodot(g.path, root, stateDir, { scene: s.path });
    }
    if (body.target === "blender") {
      const b = detectBlender(loadConfig().blenderPath);
      if (!b) throw httpError(404, "Blender no está instalado o no se encontró. Indica su ruta en Configuración.");
      launchDetached(b, [], { cwd: root });
      return { name: "Blender" };
    }
    return launchGodot(g.path, root, stateDir, {});
  },
  "POST /api/tool": async (_q, body) => {
    const root = needRoot();
    const term = loadConfig().terminal;
    if (body.tool === "terminal") return { opened: openTerminal(root, null, term) };
    if (body.tool === "claude" || body.tool === "codex") return { opened: startAssistant(root, body.tool, body.prompt ? "INICIAR" : "", term) };
    if (body.tool === "folder") {
      const opener = isWindows ? "explorer.exe" : process.platform === "darwin" ? "open" : "xdg-open";
      launchDetached(opener, [root]);
      return { opened: "carpeta" };
    }
    throw httpError(400, "Herramienta desconocida");
  },
  "GET /api/config": () => ({ ...loadConfig(), configDir: configDir() }),
  "POST /api/config": async (_q, body) => {
    if (body.projectPath && !isProject(body.projectPath)) throw httpError(400, "Esa carpeta no contiene un proyecto de Godot con Git (falta project.godot o .git)");
    if (body.godotPath && !fs.existsSync(body.godotPath)) throw httpError(400, "No existe ese ejecutable de Godot");
    const c = saveConfig(body);
    resetGodotCache();
    resetIdentity();
    schedule();
    return c;
  },
  "POST /api/clone": async (_q, body) => {
    const dest = String(body.dest || "").trim();
    if (!dest || !path.isAbsolute(dest)) throw httpError(400, "Indica una ruta absoluta de destino");
    if (fs.existsSync(dest) && fs.readdirSync(dest).length) throw httpError(400, "La carpeta de destino ya existe y no está vacía");
    const team = loadTeam(REPO_FROM_HUB);
    const r = which("gh") ? await run("gh", ["repo", "clone", team.repo, dest, "--", "--branch", team.developBranch], { timeout: 1800000 }) : await run("git", ["clone", "--branch", team.developBranch, `https://github.com/${team.repo}.git`, dest], { timeout: 1800000 });
    if (r.code !== 0) throw httpError(500, `No se pudo clonar: ${(r.stderr || r.stdout).trim()}`);
    saveConfig({ projectPath: dest });
    return { root: dest };
  },
  "POST /api/quit": () => { setTimeout(() => process.exit(0), 200); return { bye: true }; },
};

function checkHost(req) {
  const host = (req.headers.host || "").toLowerCase();
  return host === `127.0.0.1:${PORT}` || host === `localhost:${PORT}`;
}

const server = http.createServer(async (req, res) => {
  try {
    // Defensa contra DNS rebinding y peticiones de otras páginas web: Host exacto y token por sesión.
    if (!checkHost(req)) return send(res, 403, { error: "Host no permitido" });
    const url = new URL(req.url, `http://127.0.0.1:${PORT}`);
    if (url.pathname.startsWith("/api/")) {
      const key = `${req.method} ${url.pathname}`;
      if (key !== "GET /api/ping" && req.headers["x-hub-token"] !== TOKEN) return send(res, 401, { error: "Token no válido: recarga la ventana del Hub" });
      if (req.method === "POST" && !(req.headers["content-type"] || "").startsWith("application/json")) return send(res, 415, { error: "Se esperaba JSON" });
      const handler = routes[key];
      if (!handler) return send(res, 404, { error: "Ruta desconocida" });
      const body = req.method === "POST" ? await readBody(req) : {};
      return send(res, 200, await handler(url.searchParams, body));
    }
    let file = url.pathname === "/" ? "index.html" : url.pathname.slice(1);
    file = path.normalize(file).replace(/^(\.\.[/\\])+/, "");
    const full = path.join(UI_DIR, file);
    if (!full.startsWith(UI_DIR) || !fs.existsSync(full) || fs.statSync(full).isDirectory()) return send(res, 404, "No encontrado", "text/plain; charset=utf-8");
    let content = fs.readFileSync(full);
    if (file === "index.html") content = content.toString("utf8").replace("__HUB_TOKEN__", TOKEN);
    res.writeHead(200, { "Content-Type": MIME[path.extname(full)] || "application/octet-stream", "Cache-Control": "no-store", "Content-Security-Policy": "default-src 'self'; img-src 'self' data:; style-src 'self' 'unsafe-inline'; connect-src 'self'; frame-ancestors 'none'", "X-Frame-Options": "DENY" });
    res.end(content);
  } catch (e) {
    send(res, e.status || 500, { error: e.message || String(e), kind: e.kind });
  }
});

// ---------- Ventana ----------
function browserCandidates() {
  if (isWindows) {
    const pf = [process.env["ProgramFiles(x86)"], process.env.ProgramFiles, process.env.LOCALAPPDATA].filter(Boolean);
    return [
      ...pf.map((p) => path.join(p, "Microsoft", "Edge", "Application", "msedge.exe")),
      ...pf.map((p) => path.join(p, "Google", "Chrome", "Application", "chrome.exe")),
      ...pf.map((p) => path.join(p, "BraveSoftware", "Brave-Browser", "Application", "brave.exe")),
    ].filter((p) => fs.existsSync(p));
  }
  return ["chromium", "chromium-browser", "google-chrome-stable", "google-chrome", "brave", "brave-browser", "microsoft-edge-stable", "vivaldi-stable"].map(which).filter(Boolean);
}

function openWindow(url) {
  const [browser] = browserCandidates();
  if (browser) {
    const profile = path.join(configDir(), "window");
    const flags = [`--app=${url}`, `--user-data-dir=${profile}`, "--class=CircuitRallyHub", "--no-first-run", "--no-default-browser-check", "--disable-extensions", "--disable-sync", "--disable-features=SigninInterceptBubble,ChromeWhatsNewUI", "--window-size=1440,920"];
    if (!isWindows) flags.push("--ozone-platform-hint=auto");
    const child = spawn(browser, flags, { stdio: "ignore", detached: false });
    child.on("error", () => fallbackOpen(url));
    return child;
  }
  fallbackOpen(url);
  return null;
}
function fallbackOpen(url) {
  if (isWindows) launchDetached("cmd.exe", ["/c", "start", "", url]);
  else launchDetached(process.platform === "darwin" ? "open" : "xdg-open", [url]);
  console.log(`Abre ${url} en el navegador. Cierra el Hub con el botón Salir o Ctrl+C.`);
}

async function alreadyRunning() {
  return new Promise((resolve) => {
    const req = http.get({ host: "127.0.0.1", port: PORT, path: "/api/ping", timeout: 1500 }, (res) => {
      let d = "";
      res.on("data", (c) => { d += c; });
      res.on("end", () => { try { resolve(JSON.parse(d).app === APP_ID); } catch { resolve(false); } });
    });
    req.on("error", () => resolve(false));
    req.on("timeout", () => { req.destroy(); resolve(false); });
  });
}

const url = `http://127.0.0.1:${PORT}/`;
if (await alreadyRunning()) {
  // Una sola instancia: si el Hub ya está abierto, solo se abre otra ventana.
  if (!args.includes("--no-window")) openWindow(url);
  console.log(`Circuit Rally Hub ya estaba abierto en ${url}`);
} else {
  server.on("error", (e) => {
    console.error(e.code === "EADDRINUSE" ? `El puerto ${PORT} está ocupado por otro programa. Cambia "port" en ${path.join(configDir(), "config.json")}.` : e.message);
    process.exit(1);
  });
  server.listen(PORT, "127.0.0.1", () => {
    console.log(`Circuit Rally Hub en ${url}`);
    schedule();
    setTimeout(periodicCheck, 3000);
    if (!args.includes("--server") && !args.includes("--no-window")) {
      const opened = Date.now();
      const win = openWindow(url);
      // Al cerrar la ventana se cierra el Hub (salvo que haya una operación de Git en curso).
      // Si el navegador termina enseguida es que delegó la ventana en otro proceso: el Hub sigue abierto.
      win?.on("exit", function waitAndExit() {
        if (Date.now() - opened < 5000) { console.log("El navegador delegó la ventana; cierra el Hub con el botón Salir."); return; }
        if (current?.running) return setTimeout(waitAndExit, 1000);
        process.exit(0);
      });
    }
  });
}
