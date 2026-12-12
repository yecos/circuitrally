// INICIAR, ACTUALIZAR, SINCRONIZAR, PUBLICAR y FINALIZAR: la misma lógica para el Hub y la terminal.
// Principios: nunca se descarta trabajo, nunca se fuerza un push y nada se publica sin comprobarlo.
import fs from "node:fs";
import path from "node:path";
import { Repo, GitError, classifyGitError } from "./git.mjs";
import { scanFiles, freeSpace, isBinaryPath } from "./safety.mjs";
import { loadTeam, loadConfig, memberForAuthor } from "./config.mjs";
import { identity, listTasks } from "./github.mjs";
import { detectGodot, runTests } from "./godot.mjs";
import { appendSession, readContext, summarizeAreas } from "./context.mjs";
import { run, which } from "./proc.mjs";

const MIN_FREE = 300 * 1024 * 1024;

// Registro de pasos de una operación; el Hub lo consulta mientras se ejecuta.
export class Report {
  constructor(name, onStep) {
    this.name = name;
    this.steps = [];
    this.ok = true;
    this.message = "";
    this.started = new Date().toISOString();
    this.finished = null;
    this.onStep = onStep;
  }
  step(title, status = "ok", detail = "") {
    const s = { title, status, detail: String(detail || "").trim(), at: new Date().toISOString() };
    this.steps.push(s);
    if (status === "error") this.ok = false;
    this.onStep?.(s, this);
    return s;
  }
  done(message, ok = this.ok) {
    this.ok = ok;
    this.message = message;
    this.finished = new Date().toISOString();
    return this;
  }
}

export async function memberOf(team) {
  const id = await identity();
  const member = team.members.find((m) => m.login === id.login) || null;
  return { login: id.login, member, error: id.error };
}

function stamp() {
  return new Date().toISOString().replace(/[-:]/g, "").replace(/\..*/, "").replace("T", "-");
}

async function preflight(repo, report, { requireBranch = true } = {}) {
  const op = await repo.incompleteOperation();
  if (op) {
    throw new GitError(`Hay ${op} sin terminar en esta carpeta. Termínala o cancélala antes de sincronizar (el Hub no la toca).`, { kind: "incomplete" });
  }
  const branch = await repo.branch();
  if (requireBranch && !branch) throw new GitError("La carpeta no está en ninguna rama (HEAD separado). Cambia a develop.", { kind: "detached" });
  if (branch === "main") throw new GitError("Estás en main, que es la rama estable protegida. Cambia a develop para trabajar.", { kind: "main" });
  const free = freeSpace(repo.root);
  if (free !== null && free < MIN_FREE) throw new GitError(`Quedan ${(free / 1024 / 1024).toFixed(0)} MB libres en el disco. Libera espacio antes de sincronizar.`, { kind: "disk" });
  const conflicts = (await repo.status()).filter((f) => f.conflict);
  if (conflicts.length) throw new GitError("Hay archivos en conflicto sin resolver.", { kind: "conflict", files: conflicts.map((f) => f.path) });
  report.step("Carpeta lista", "ok", `Rama ${branch}`);
  return branch;
}

// Fusiona origin/<rama>. Solo se llama con la carpeta limpia, así que abortar es seguro.
async function integrateRemote(repo, report, branch, login) {
  const upstream = `origin/${branch}`;
  const { behind, ahead, missing } = await repo.aheadBehind(upstream);
  if (missing) return { behind: 0, ahead, missing };
  if (!behind) { report.step("Sin novedades remotas", "ok"); return { behind, ahead }; }
  const r = await repo.git(["merge", "--no-edit", "--no-ff", upstream]);
  if (r.code === 0) {
    report.step(`Integradas ${behind} novedades de GitHub`, "ok", r.stdout.split("\n").slice(-3).join("\n"));
    return { behind, ahead };
  }
  const conflicted = (await repo.git(["diff", "--name-only", "--diff-filter=U"])).stdout.trim().split("\n").filter(Boolean);
  await repo.git(["merge", "--abort"]);
  const rescue = `rescate/${login || "local"}/${stamp()}`;
  await repo.git(["branch", rescue, "HEAD"]);
  const pushed = await repo.git(["push", "-u", "origin", `${rescue}:${rescue}`], { timeout: 300000 });
  const binaries = conflicted.filter(isBinaryPath);
  report.step("Conflicto al integrar", "error",
    `Los dos habéis cambiado: ${conflicted.join(", ") || "(archivos sin detalle)"}.` +
    (binaries.length ? `\nArchivos binarios (no se pueden mezclar línea a línea; hay que elegir una versión): ${binaries.join(", ")}.` : "") +
    `\nNo se perdió nada: tus commits siguen en esta carpeta y en la rama ${rescue}${pushed.code === 0 ? " (también en GitHub)" : " (solo local: no se pudo subir)"}.` +
    `\nPara resolverlo: git merge ${upstream}, decide cada archivo, prueba y vuelve a sincronizar. Un asistente puede hacerlo con la instrucción SINCRONIZAR.`);
  throw new GitError("Conflicto con los cambios del otro desarrollador", { kind: "conflict", files: conflicted });
}

// Comprobaciones rápidas antes de publicar: recursos, arquitectura y validación de scripts de Godot.
export async function quickChecks(repo, report, { godot } = {}) {
  const py = ["python3", "python", "py"].find((p) => which(p));
  let ok = true;
  for (const script of ["tools/ci/check_resources.py", "tools/ci/check_architecture.py"]) {
    if (!fs.existsSync(path.join(repo.root, script))) continue;
    if (!py) { report.step(`${path.basename(script)} omitido`, "warn", "Python no está instalado; lo comprobará GitHub Actions"); continue; }
    const r = await run(py, [script], { cwd: repo.root, timeout: 120000 });
    const last = (r.stdout + r.stderr).trim().split("\n").slice(-6).join("\n");
    report.step(path.basename(script), r.code === 0 ? "ok" : "error", last);
    if (r.code !== 0) ok = false;
  }
  if (godot?.path) {
    const t = await runTests(repo.root, godot.path, ["validate"]);
    report.step("Validación de scripts y escenas en Godot", t.ok ? "ok" : "error", t.ok ? `${t.passed} correctas` : t.output.slice(-3000));
    if (!t.ok) ok = false;
  } else {
    report.step("Validación de Godot omitida", "warn", "No se encontró Godot en este equipo");
  }
  return ok;
}

// Primera frase del resumen, sin cortar palabras, para el título del commit.
export function commitTitle(summary, max = 72) {
  const first = String(summary).trim().split("\n")[0];
  const sentence = first.split(/(?<=[.!?])\s/)[0].replace(/[.]$/, "");
  if (sentence.length <= max) return sentence;
  return sentence.slice(0, max).replace(/\s+\S*$/, "") + "…";
}

function autoMessage(member, files) {
  const who = member?.name || "desarrollador";
  const areas = summarizeAreas(files).map((a) => a.replace(/ \(\d+\)$/, ""));
  return `Avances de ${who}: ${areas.slice(0, 3).join(", ") || "varios archivos"}`;
}

// Guarda en un commit los cambios de la carpeta, tras revisar secretos, temporales y tamaños.
async function commitWork(repo, report, { message, member }) {
  const files = await repo.status();
  if (!files.length) { report.step("No hay cambios locales que guardar", "ok"); return null; }
  const scan = scanFiles(repo.root, files);
  for (const w of scan.warnings) report.step(`Aviso: ${w.file}`, "warn", w.message);
  if (scan.problems.length) {
    report.step("Archivos que no se deben publicar", "error", scan.problems.map((p) => `${p.file}: ${p.message}`).join("\n") +
      "\nAñádelos a .gitignore o retíralos de la carpeta del proyecto. No se guardó ni publicó nada.");
    throw new GitError("Hay archivos que no se deben publicar", { kind: "unsafe", files: scan.problems.map((p) => p.file) });
  }
  const msg = (message && String(message).trim()) || autoMessage(member, files);
  await repo.must(["add", "-A", "--", "."]);
  await repo.must(["commit", "-q", "-m", msg + "\n"]);
  const c = await repo.lastCommit();
  report.step(`Guardado: ${msg}`, "ok", `${files.length} archivos · ${c.short}`);
  return { files, commit: c };
}

async function pushBranch(repo, report, branch) {
  const r = await repo.git(["push", "origin", `HEAD:refs/heads/${branch}`], { timeout: 300000 });
  if (r.code === 0) { report.step(`Publicado en ${branch}`, "ok", (r.stderr || r.stdout).trim().split("\n").slice(-2).join("\n")); return true; }
  const c = classifyGitError(r.stderr);
  if (c.kind === "rejected") return false;
  report.step("No se pudo publicar", "error", `${c.message}\n${r.stderr.trim()}`);
  throw new GitError(c.message, { kind: c.kind, detail: r.stderr });
}

function ctx(root) {
  const repo = new Repo(root);
  const team = loadTeam(root);
  const config = loadConfig();
  return { repo, team, config };
}

function fail(report, err) {
  if (!(err instanceof GitError)) {
    report.step("Error inesperado", "error", err.stack || String(err));
    return report.done(String(err.message || err), false);
  }
  if (!report.steps.some((s) => s.status === "error")) report.step(err.message, "error", [err.detail, err.files?.length ? `Archivos: ${err.files.join(", ")}` : ""].filter(Boolean).join("\n"));
  return report.done(err.message, false);
}

// ACTUALIZAR PROYECTO: descarga las novedades sin publicar nada.
export async function actualizar(root, { onStep, auto = false } = {}) {
  const { repo, team } = ctx(root);
  const report = new Report("actualizar", onStep);
  return repo.exclusive("actualizar", async () => {
    try {
      const branch = await preflight(repo, report);
      await repo.fetch();
      report.step("Novedades consultadas en GitHub", "ok");
      const upstream = `origin/${branch}`;
      const { behind, ahead, missing } = await repo.aheadBehind(upstream);
      if (missing) return report.done(`La rama ${branch} no existe en GitHub todavía.`);
      if (!behind) return report.done("El proyecto ya está al día.");
      const dirty = (await repo.status()).length > 0;
      if (auto && dirty) { report.step("Actualización automática pospuesta", "warn", "Hay cambios sin guardar; no se actualiza mientras se trabaja."); return report.done("Hay novedades; se actualizará cuando la carpeta esté limpia o con SINCRONIZAR.", true); }
      if (dirty) {
        const snap = await repo.snapshot("antes-de-actualizar");
        if (snap) report.step("Respaldo local de tus cambios sin guardar", "ok", `${snap.files} archivos en ${snap.ref}`);
      }
      if (ahead === 0) {
        const r = await repo.git(["merge", "--ff-only", upstream]);
        if (r.code !== 0) {
          report.step("No se pudo actualizar", "error", "Las novedades modifican archivos que tienes cambiados sin guardar. Usa SINCRONIZAR para guardarlos e integrarlos.\n" + r.stderr.trim());
          return report.done("Actualización detenida: no se tocó ningún archivo.", false);
        }
        report.step(`Descargadas ${behind} novedades`, "ok");
      } else {
        if (dirty) {
          report.step("Ramas divergentes", "error", `Tienes ${ahead} commits sin publicar, ${behind} novedades remotas y cambios sin guardar. Usa SINCRONIZAR: guarda tus cambios e integra ambos lados.`);
          return report.done("Actualización detenida: no se tocó ningún archivo.", false);
        }
        await integrateRemote(repo, report, branch, (await identity()).login);
      }
      await repo.writeState({ lastUpdate: new Date().toISOString() });
      return report.done("Proyecto actualizado.");
    } catch (e) { return fail(report, e); }
  }).catch((e) => fail(report, e));
}

// SINCRONIZAR (y PUBLICAR): guarda, integra, comprueba y publica en develop.
export async function sincronizar(root, { message = "", onStep, requireChanges = false, skipChecks = false } = {}) {
  const { repo, team, config } = ctx(root);
  const report = new Report(requireChanges ? "publicar" : "sincronizar", onStep);
  return repo.exclusive("sincronizar", async () => {
    try {
      const who = await memberOf(team);
      const branch = await preflight(repo, report);
      const files = await repo.status();
      const { ahead: aheadBefore } = await repo.aheadBehind(`origin/${branch}`);
      if (requireChanges && !files.length && !aheadBefore) return report.done("No tienes avances nuevos que publicar.");
      await commitWork(repo, report, { message, member: who.member });
      let godot = null;
      for (let attempt = 1; attempt <= 3; attempt++) {
        await repo.fetch();
        report.step(attempt === 1 ? "Novedades consultadas en GitHub" : `Nuevo intento ${attempt}: el remoto cambió durante la publicación`, "ok");
        const state = await integrateRemote(repo, report, branch, who.login);
        const { ahead } = await repo.aheadBehind(`origin/${branch}`);
        if (!state.missing && !ahead) { await repo.writeState({ lastSync: new Date().toISOString() }); return report.done("Sincronizado: tu carpeta y GitHub tienen lo mismo."); }
        if (!skipChecks && attempt === 1) {
          godot = godot || await detectGodot(config.godotPath);
          const ok = await quickChecks(repo, report, { godot });
          if (!ok) return report.done("Las comprobaciones fallaron: tus cambios están guardados en esta carpeta, pero no se publicaron. Corrige el problema y vuelve a sincronizar.", false);
        }
        if (await pushBranch(repo, report, branch)) {
          if (state.missing) await repo.git(["branch", "--set-upstream-to", `origin/${branch}`]);
          await repo.writeState({ lastSync: new Date().toISOString() });
          return report.done("Sincronizado y publicado.");
        }
      }
      report.step("El remoto sigue cambiando", "error", "Tres intentos seguidos encontraron novedades nuevas. Espera un momento y vuelve a sincronizar.");
      return report.done("No se publicó: el otro desarrollador está publicando ahora mismo.", false);
    } catch (e) { return fail(report, e); }
  }).catch((e) => fail(report, e));
}

export async function publicar(root, opts = {}) {
  return sincronizar(root, { ...opts, requireChanges: true });
}

// Cambios recientes de los demás desde una fecha, según la rama remota de desarrollo.
export async function othersActivity(repo, team, login, since) {
  const ref = `origin/${team.developBranch}`;
  const args = ["log", ref, "--no-merges", "--format=%h%x1f%an%x1f%ae%x1f%aI%x1f%s", "-n", "40"];
  if (since) args.push(`--since=${since}`);
  const r = await repo.git(args);
  return r.stdout.trim().split("\n").filter(Boolean).map((l) => {
    const [short, author, email, date, subject] = l.split("\x1f");
    const m = memberForAuthor(team, author, email);
    return { short, author, date, subject, login: m?.login || null };
  }).filter((c) => c.login !== login);
}

// INICIAR SESIÓN DE DESARROLLO.
export async function iniciar(root, { onStep } = {}) {
  const { repo, team, config } = ctx(root);
  const report = new Report("iniciar", onStep);
  const result = { report };
  try {
    report.step("Proyecto", "ok", root);
    const who = await memberOf(team);
    if (!who.login) report.step("Desarrollador sin identificar", "warn", who.error);
    else if (!who.member) report.step(`La cuenta ${who.login} no está en tools/hub/team.json`, "warn", "Pregunta antes de modificar archivos.");
    else report.step(`Desarrollador: ${who.member.name} (${who.login})`, "ok", who.member.department);
    const files = await repo.status();
    if (files.length) {
      report.step(`${files.length} archivos con cambios sin guardar`, "warn", files.slice(0, 20).map((f) => `${f.code} ${f.path}`).join("\n"));
      const snap = await repo.exclusive("respaldo", () => repo.snapshot("iniciar"));
      if (snap) report.step("Trabajo sin guardar protegido", "ok", `Respaldo local: ${snap.ref} (git show ${snap.commit.slice(0, 10)})`);
    } else report.step("Sin cambios locales pendientes", "ok");
    const state = await repo.readState();
    const branch = await repo.branch();
    if (branch === team.developBranch) {
      const upd = await actualizar(root, { onStep });
      for (const s of upd.steps) if (!report.steps.includes(s)) report.steps.push(s);
      if (!upd.ok) report.ok = false;
    } else {
      await repo.exclusive("fetch", () => repo.fetch());
      // Avanza la rama develop local si no está en uso en otra carpeta y no ha divergido.
      await repo.git(["fetch", "origin", `${team.developBranch}:${team.developBranch}`]);
      report.step(`Estás en la rama ${branch || "(ninguna)"}`, "warn", `El trabajo diario se hace en ${team.developBranch}. Las ramas temporales son para cambios grandes o experimentales.`);
    }
    const others = await othersActivity(repo, team, who.login, state.lastIniciar || "7 days ago");
    result.others = others;
    report.step(others.length ? `${others.length} cambios recientes del otro desarrollador` : "Sin cambios nuevos del otro desarrollador", "ok",
      others.slice(0, 15).map((c) => `${c.date.slice(0, 10)} ${c.short} ${c.subject}`).join("\n"));
    const context = readContext(root, team);
    for (const [login, s] of Object.entries(context.sesiones)) {
      if (login !== who.login && s.entries[0]) report.step(`Última sesión de ${s.name}: ${s.entries[0].title}`, "ok", s.entries[0].body.slice(0, 1500));
    }
    if (context.coordinacion.trim()) report.step("Notas de coordinación", "ok", context.coordinacion.trim().slice(0, 1500));
    const godot = await detectGodot(config.godotPath);
    result.godot = godot;
    if (!godot.path) report.step("Godot no encontrado", "error", "Instálalo o indica su ruta en Configuración del Hub (o GODOT_BIN).");
    else report.step(`Godot ${godot.version}`, godot.matches ? "ok" : "warn", godot.matches ? godot.path : `El proyecto usa Godot 4.7.2; este es ${godot.version}`);
    try {
      const tasks = await listTasks(team.repo, { includeClosed: false });
      const mine = tasks.filter((t) => who.login && t.owners.includes(who.login));
      const active = mine.filter((t) => t.state !== "Pendiente");
      result.tasks = mine;
      report.step(`${mine.length} tareas abiertas asignadas`, "ok", [...active, ...mine.filter((t) => t.state === "Pendiente")].slice(0, 12).map((t) => `#${t.number} [${t.state}] ${t.name}`).join("\n"));
    } catch (e) { report.step("Tareas no disponibles", "warn", e.message); }
    await repo.writeState({ lastIniciar: new Date().toISOString() });
    return report.done(report.ok ? "Entorno listo para trabajar." : "Entorno preparado con avisos: revisa los pasos marcados.");
  } catch (e) { return fail(report, e); }
}

// FINALIZAR SESIÓN: pruebas, registro de la sesión y publicación (o respaldo si fallan).
export async function finalizar(root, { summary, next = "", onStep, suites } = {}) {
  const { repo, team, config } = ctx(root);
  const report = new Report("finalizar", onStep);
  try {
    if (!summary || !String(summary).trim()) throw new GitError("Escribe un resumen breve de lo que hiciste en la sesión.", { kind: "input" });
    const who = await memberOf(team);
    if (!who.member) throw new GitError(`No se pudo identificar al desarrollador (${who.login || who.error}).`, { kind: "identity" });
    const branch = await repo.branch();
    const files = await repo.status();
    const { ahead } = await repo.aheadBehind(`origin/${branch}`);
    const diff = (await repo.git(["diff", "--stat", `origin/${branch}`])).stdout.trim().split("\n").slice(-1)[0] || "";
    report.step("Trabajo de la sesión", "ok", `${files.length} archivos sin guardar · ${ahead} commits sin publicar\n${diff}`);
    const godot = await detectGodot(config.godotPath);
    const runSuites = suites || [...new Set([...(who.member.suites || ["validate"]), "integration"])];
    let tests = null;
    if (godot.path) {
      report.step(`Ejecutando pruebas: ${runSuites.join(", ")}`, "ok", "Puede tardar unos minutos");
      tests = await runTests(root, godot.path, runSuites);
      await repo.writeState({ lastTests: { ok: tests.ok, passed: tests.passed, failedCount: tests.failedCount, failed: tests.failed, suites: tests.suites, date: tests.date } });
      report.step(tests.ok ? `Pruebas correctas (${tests.passed})` : `Pruebas con fallos (${tests.failedCount})`, tests.ok ? "ok" : "error", tests.ok ? "" : tests.failed.join("\n") + "\n" + tests.output.slice(-2500));
    } else report.step("Pruebas omitidas", "warn", "Godot no está disponible en este equipo");
    const allFiles = [...files, ...(await repo.git(["diff", "--name-only", `origin/${branch}...HEAD`])).stdout.trim().split("\n").filter(Boolean)];
    const rel = appendSession(root, who.member, { summary, next, files: allFiles, tests });
    report.step("Resumen registrado", "ok", rel);
    const firstLine = commitTitle(summary);
    if (tests && !tests.ok) {
      // No se rompe develop: el trabajo queda en un commit local y en una rama de respaldo en GitHub.
      return await repo.exclusive("finalizar", async () => {
        await commitWork(repo, report, { message: `Sesión de ${who.member.name} (pruebas con fallos): ${firstLine}`, member: who.member });
        const backup = `respaldo/${who.login}/${stamp()}`;
        const r = await repo.git(["push", "origin", `HEAD:refs/heads/${backup}`], { timeout: 300000 });
        report.step(r.code === 0 ? `Respaldo publicado en la rama ${backup}` : "Respaldo solo local", r.code === 0 ? "ok" : "warn", r.code === 0 ? "develop no se modificó." : r.stderr.trim());
        return report.done("Las pruebas fallaron: tu trabajo está guardado y respaldado, pero no se publicó en develop.", false);
      });
    }
    const sync = await sincronizar(root, { message: `Sesión de ${who.member.name}: ${firstLine}`, onStep, skipChecks: Boolean(tests?.ok) });
    for (const s of sync.steps) report.steps.push(s);
    if (!sync.ok) return report.done(sync.message, false);
    return report.done("Sesión finalizada y publicada. El otro desarrollador verá tu resumen al INICIAR.");
  } catch (e) { return fail(report, e); }
}
