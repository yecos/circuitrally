// GitHub a través de la CLI «gh»: identidad, tareas (Issues) y estado de la CI.
// El Hub no guarda tokens: usa la sesión que ya tiene gh en el equipo.
import { run, which } from "./proc.mjs";

export const TASK_STATES = ["Pendiente", "En desarrollo", "En pruebas", "Completada"];
const STATE_LABELS = { "En desarrollo": "estado: en desarrollo", "En pruebas": "estado: en pruebas" };
const PRIORITIES = ["alta", "media", "baja"];
const LABEL_COLORS = { "estado: en desarrollo": "fbca04", "estado: en pruebas": "1d76db", "prioridad: alta": "b60205", "prioridad: media": "d93f0b", "prioridad: baja": "c5def5" };

export function ghAvailable() { return Boolean(which("gh")); }

async function gh(args, opts = {}) {
  if (!ghAvailable()) return { code: 127, stdout: "", stderr: "La CLI de GitHub (gh) no está instalada" };
  return run("gh", args, { timeout: opts.timeout ?? 60000, cwd: opts.cwd, input: opts.input });
}

async function ghJson(args, opts) {
  const r = await gh(args, opts);
  if (r.code !== 0) throw new Error(explainGh(r.stderr));
  return JSON.parse(r.stdout || "null");
}

function explainGh(stderr = "") {
  if (/not logged|auth login|authentication/i.test(stderr)) return "gh no tiene sesión iniciada. Ejecuta «gh auth login».";
  if (/could not resolve|connect|network/i.test(stderr)) return "Sin conexión con GitHub.";
  if (/not installed/i.test(stderr)) return stderr.trim();
  return stderr.trim().split("\n").pop() || "Error de gh";
}

let identityCache = null;
export async function identity() {
  if (identityCache) return identityCache;
  // Solo para pruebas automáticas: fija la cuenta sin consultar GitHub.
  if (process.env.CIRCUITRALLY_HUB_LOGIN) return { login: process.env.CIRCUITRALLY_HUB_LOGIN, error: null };
  const r = await gh(["api", "user", "--jq", ".login"], { timeout: 20000 });
  if (r.code !== 0) return { login: null, error: explainGh(r.stderr) };
  identityCache = { login: r.stdout.trim(), error: null };
  return identityCache;
}

export function resetIdentity() { identityCache = null; }

export async function authStatus() {
  if (!ghAvailable()) return { ok: false, message: "gh no está instalado" };
  const r = await gh(["auth", "status", "--hostname", "github.com"], { timeout: 20000 });
  return { ok: r.code === 0, message: r.code === 0 ? "Conectado" : explainGh(r.stderr + r.stdout) };
}

function taskFromIssue(i) {
  const labels = (i.labels || []).map((l) => l.name);
  let state = "Pendiente";
  if (i.state === "CLOSED") state = "Completada";
  else if (labels.includes(STATE_LABELS["En pruebas"])) state = "En pruebas";
  else if (labels.includes(STATE_LABELS["En desarrollo"])) state = "En desarrollo";
  const pr = labels.find((l) => l.startsWith("prioridad: "));
  return {
    number: i.number,
    name: i.title,
    description: i.body || "",
    owners: (i.assignees || []).map((a) => a.login),
    priority: pr ? pr.slice("prioridad: ".length) : "",
    state,
    updated: i.updatedAt,
    url: i.url,
    labels: labels.filter((l) => !l.startsWith("estado: ") && !l.startsWith("prioridad: ")),
  };
}

export async function listTasks(repo, { includeClosed = true } = {}) {
  const fields = "number,title,body,assignees,labels,state,updatedAt,url";
  const open = await ghJson(["issue", "list", "-R", repo, "--state", "open", "--limit", "200", "--json", fields]);
  const closed = includeClosed ? await ghJson(["issue", "list", "-R", repo, "--state", "closed", "--limit", "30", "--json", fields]) : [];
  return [...open, ...closed].map(taskFromIssue);
}

async function ensureLabel(repo, name) {
  await gh(["label", "create", name, "-R", repo, "--color", LABEL_COLORS[name] || "ededed", "--force"]);
}

export async function createTask(repo, { name, description = "", owner = "", priority = "" }) {
  if (!name || !String(name).trim()) throw new Error("La tarea necesita un nombre");
  const args = ["issue", "create", "-R", repo, "--title", String(name).trim(), "--body", description || " "];
  if (owner) args.push("--assignee", owner);
  if (PRIORITIES.includes(priority)) { await ensureLabel(repo, `prioridad: ${priority}`); args.push("--label", `prioridad: ${priority}`); }
  const r = await gh(args);
  if (r.code !== 0) throw new Error(explainGh(r.stderr));
  return r.stdout.trim();
}

// Cambia el estado de una tarea: etiquetas para los intermedios, cerrar/reabrir para Completada.
export async function setTaskState(repo, number, state) {
  if (!TASK_STATES.includes(state)) throw new Error(`Estado desconocido: ${state}`);
  const n = String(Number(number));
  const view = await ghJson(["issue", "view", n, "-R", repo, "--json", "state,labels"]);
  const labels = view.labels.map((l) => l.name);
  const remove = Object.values(STATE_LABELS).filter((l) => labels.includes(l) && l !== STATE_LABELS[state]);
  const add = STATE_LABELS[state] && !labels.includes(STATE_LABELS[state]) ? [STATE_LABELS[state]] : [];
  for (const l of add) await ensureLabel(repo, l);
  if (add.length || remove.length) {
    const args = ["issue", "edit", n, "-R", repo];
    for (const l of add) args.push("--add-label", l);
    for (const l of remove) args.push("--remove-label", l);
    const r = await gh(args);
    if (r.code !== 0) throw new Error(explainGh(r.stderr));
  }
  if (state === "Completada" && view.state === "OPEN") {
    const r = await gh(["issue", "close", n, "-R", repo]);
    if (r.code !== 0) throw new Error(explainGh(r.stderr));
  } else if (state !== "Completada" && view.state === "CLOSED") {
    const r = await gh(["issue", "reopen", n, "-R", repo]);
    if (r.code !== 0) throw new Error(explainGh(r.stderr));
  }
  return { number: Number(n), state };
}

export async function setTaskFields(repo, number, { owner, priority }) {
  const n = String(Number(number));
  const view = await ghJson(["issue", "view", n, "-R", repo, "--json", "labels,assignees"]);
  const args = ["issue", "edit", n, "-R", repo];
  if (owner !== undefined) {
    for (const a of view.assignees) if (a.login !== owner) args.push("--remove-assignee", a.login);
    if (owner) args.push("--add-assignee", owner);
  }
  if (priority !== undefined) {
    for (const l of view.labels) if (l.name.startsWith("prioridad: ") && l.name !== `prioridad: ${priority}`) args.push("--remove-label", l.name);
    if (PRIORITIES.includes(priority)) { await ensureLabel(repo, `prioridad: ${priority}`); args.push("--add-label", `prioridad: ${priority}`); }
  }
  if (args.length === 5) return { number: Number(n) };
  const r = await gh(args);
  if (r.code !== 0) throw new Error(explainGh(r.stderr));
  return { number: Number(n) };
}

// Última ejecución de la CI en una rama.
export async function ciStatus(repo, branch) {
  try {
    const runs = await ghJson(["run", "list", "-R", repo, "--branch", branch, "--workflow", "godot.yml", "--limit", "1", "--json", "status,conclusion,headSha,createdAt,url,displayTitle"]);
    return runs[0] || null;
  } catch (e) {
    return { error: e.message };
  }
}
