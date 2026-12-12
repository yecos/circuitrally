// Acceso a Git con cola de operaciones y bloqueo entre procesos.
// Ninguna función de este archivo descarta trabajo: no hay reset --hard, clean, checkout -- ni force push.
import fs from "node:fs";
import path from "node:path";
import { run } from "./proc.mjs";

export class GitError extends Error {
  constructor(message, { kind = "git", detail = "", files = [] } = {}) {
    super(message);
    this.kind = kind;
    this.detail = detail;
    this.files = files;
  }
}

// Traduce los errores de Git a explicaciones comprensibles.
export function classifyGitError(stderr = "") {
  const s = stderr.toLowerCase();
  if (/authentication failed|could not read username|permission denied \(publickey\)|403|invalid username or password|terminal prompts disabled/.test(s))
    return { kind: "auth", message: "GitHub rechazó la autenticación. Ejecuta «gh auth login» y después «gh auth setup-git»." };
  if (/could not resolve host|failed to connect|network is unreachable|timed out|connection reset|unable to access/.test(s))
    return { kind: "network", message: "No hay conexión con GitHub. Tus cambios siguen guardados en este equipo." };
  if (/no space left|disk quota/.test(s)) return { kind: "disk", message: "No queda espacio en el disco." };
  if (/non-fast-forward|fetch first|rejected/.test(s))
    return { kind: "rejected", message: "El otro desarrollador publicó cambios mientras tanto. Hay que integrarlos antes de publicar." };
  if (/index\.lock/.test(s)) return { kind: "busy", message: "Otro programa de Git está trabajando en esta carpeta (existe .git/index.lock)." };
  if (/would be overwritten/.test(s)) return { kind: "overwrite", message: "Las novedades modifican archivos que tienes cambiados sin guardar. No se tocó nada." };
  return { kind: "git", message: "Git devolvió un error." };
}

let queue = Promise.resolve();

export class Repo {
  constructor(root) {
    this.root = root;
    this._gitDir = null;
  }

  async git(args, opts = {}) {
    return run("git", args, { cwd: this.root, timeout: opts.timeout ?? 180000, env: { GIT_TERMINAL_PROMPT: "0", LC_ALL: "C", ...opts.env }, input: opts.input });
  }

  // Igual que git(), pero lanza GitError explicado si falla.
  async must(args, opts = {}) {
    const r = await this.git(args, opts);
    if (r.code !== 0) {
      const c = classifyGitError(r.stderr + r.stdout);
      throw new GitError(opts.message || c.message, { kind: c.kind, detail: (r.stderr || r.stdout).trim() });
    }
    return r.stdout;
  }

  async gitDir() {
    if (!this._gitDir) this._gitDir = (await this.must(["rev-parse", "--absolute-git-dir"])).trim();
    return this._gitDir;
  }

  // Carpeta local no versionada para estado, registros y caché del Hub (una por worktree).
  async stateDir() {
    const dir = path.join(await this.gitDir(), "circuitrally-hub");
    fs.mkdirSync(dir, { recursive: true });
    return dir;
  }

  async readState() {
    try { return JSON.parse(fs.readFileSync(path.join(await this.stateDir(), "state.json"), "utf8")); } catch { return {}; }
  }

  async writeState(patch) {
    const state = { ...(await this.readState()), ...patch };
    fs.writeFileSync(path.join(await this.stateDir(), "state.json"), JSON.stringify(state, null, 2));
    return state;
  }

  // Ejecuta fn en exclusiva: una cola dentro del proceso y un archivo de bloqueo entre procesos
  // (el Hub y los comandos de terminal no pueden actuar a la vez sobre la misma copia).
  exclusive(label, fn) {
    const task = queue.then(async () => {
      const lock = path.join(await this.gitDir(), "circuitrally-hub.lock");
      acquireLock(lock, label);
      try { return await fn(); } finally { try { fs.unlinkSync(lock); } catch { /* ya liberado */ } }
    });
    queue = task.catch(() => {});
    return task;
  }

  // Operaciones de Git a medio terminar (fusión, rebase, cherry-pick…).
  async incompleteOperation() {
    const dir = await this.gitDir();
    const checks = [
      ["MERGE_HEAD", "una fusión (merge)"],
      ["rebase-merge", "un rebase"],
      ["rebase-apply", "un rebase o am"],
      ["CHERRY_PICK_HEAD", "un cherry-pick"],
      ["REVERT_HEAD", "un revert"],
      ["BISECT_LOG", "un bisect"],
    ];
    for (const [f, what] of checks) if (fs.existsSync(path.join(dir, f))) return what;
    const common = (await this.must(["rev-parse", "--git-common-dir"])).trim();
    const commonAbs = path.resolve(this.root, common);
    if (fs.existsSync(path.join(dir, "index.lock")) || fs.existsSync(path.join(commonAbs, "index.lock"))) return "otra operación de Git (index.lock)";
    return null;
  }

  async branch() {
    return (await this.git(["branch", "--show-current"])).stdout.trim();
  }

  // Estado de archivos: modificados, nuevos, eliminados y en conflicto.
  async status() {
    const out = await this.must(["status", "--porcelain=v1", "-z", "--untracked-files=all"]);
    const parts = out.split("\0").filter(Boolean);
    const files = [];
    for (let i = 0; i < parts.length; i++) {
      const entry = parts[i];
      const xy = entry.slice(0, 2);
      const file = entry.slice(3);
      if (xy[0] === "R" || xy[0] === "C") i++; // el nombre original viene a continuación
      const conflict = ["DD", "AU", "UD", "UA", "DU", "AA", "UU"].includes(xy);
      files.push({ path: file, code: xy, conflict, untracked: xy === "??" });
    }
    return files;
  }

  async aheadBehind(upstream) {
    const r = await this.git(["rev-list", "--left-right", "--count", `${upstream}...HEAD`]);
    if (r.code !== 0) return { behind: 0, ahead: 0, missing: true };
    const [behind, ahead] = r.stdout.trim().split(/\s+/).map(Number);
    return { behind, ahead, missing: false };
  }

  async lastCommit(ref = "HEAD") {
    const r = await this.git(["log", "-1", "--format=%H%x1f%h%x1f%an%x1f%ae%x1f%aI%x1f%s", ref]);
    if (r.code !== 0 || !r.stdout.trim()) return null;
    const [hash, short, author, email, date, subject] = r.stdout.trim().split("\x1f");
    return { hash, short, author, email, date, subject };
  }

  async fetch() {
    await this.must(["fetch", "--prune", "origin"], { timeout: 300000 });
    await this.writeState({ lastFetch: new Date().toISOString() });
  }

  // Copia de seguridad de TODO lo que hay en la carpeta (incluidos archivos nuevos) sin tocar
  // la carpeta ni el índice: se usa un índice temporal y se guarda como referencia local.
  async snapshot(label) {
    const files = await this.status();
    if (!files.length) return null;
    const dir = await this.stateDir();
    const index = path.join(dir, `snapshot-index-${process.pid}`);
    const env = { GIT_INDEX_FILE: index };
    try {
      await this.must(["read-tree", "HEAD"], { env });
      await this.must(["add", "-A", "--", "."], { env });
      const tree = (await this.must(["write-tree"], { env })).trim();
      const msg = `Respaldo automático (${label}) ${new Date().toISOString()}`;
      const commit = (await this.must(["commit-tree", tree, "-p", "HEAD", "-m", msg])).trim();
      const stamp = new Date().toISOString().replace(/[-:]/g, "").replace(/\..*/, "");
      const ref = `refs/respaldos/${stamp}-${label}`;
      await this.must(["update-ref", ref, commit]);
      return { ref, commit, files: files.length };
    } finally {
      try { fs.unlinkSync(index); } catch { /* nada */ }
    }
  }

  async listSnapshots() {
    const r = await this.git(["for-each-ref", "--sort=-creatordate", "--format=%(refname)%1f%(objectname:short)%1f%(creatordate:iso8601)%1f%(subject)", "refs/respaldos/"]);
    return r.stdout.trim().split("\n").filter(Boolean).map((l) => {
      const [ref, commit, date, subject] = l.split("\x1f");
      return { ref, commit, date, subject };
    });
  }
}

function acquireLock(lock, label) {
  try {
    const fd = fs.openSync(lock, "wx");
    fs.writeSync(fd, JSON.stringify({ pid: process.pid, label, since: new Date().toISOString() }));
    fs.closeSync(fd);
    return;
  } catch (err) {
    if (err.code !== "EEXIST") throw err;
  }
  let info = {};
  try { info = JSON.parse(fs.readFileSync(lock, "utf8")); } catch { /* bloqueo ilegible */ }
  if (!pidAlive(info.pid)) {
    // El proceso que bloqueó ya no existe: el bloqueo está abandonado.
    fs.unlinkSync(lock);
    return acquireLock(lock, label);
  }
  throw new GitError(`Otra operación del Hub está en curso (${info.label || "desconocida"}, desde ${info.since || "?"}). Espera a que termine.`, { kind: "busy" });
}

function pidAlive(pid) {
  if (!pid) return false;
  if (pid === process.pid) return true;
  try { process.kill(pid, 0); return true; } catch (e) { return e.code === "EPERM"; }
}
