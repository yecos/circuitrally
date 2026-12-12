// Datos del panel principal y de actividad, obtenidos del repositorio real.
import fs from "node:fs";
import path from "node:path";
import { Repo } from "./git.mjs";
import { loadTeam, loadConfig, memberForAuthor } from "./config.mjs";
import { identity, authStatus, ciStatus } from "./github.mjs";
import { detectGodot } from "./godot.mjs";
import { freeSpace } from "./safety.mjs";

let godotCache = { key: null, value: null };
async function cachedGodot(configured) {
  if (godotCache.key !== configured || !godotCache.value) godotCache = { key: configured, value: await detectGodot(configured) };
  return godotCache.value;
}
export function resetGodotCache() { godotCache = { key: null, value: null }; }

export async function dashboard(root, { network = true } = {}) {
  const repo = new Repo(root);
  const team = loadTeam(root);
  const config = loadConfig();
  const id = await identity();
  const member = team.members.find((m) => m.login === id.login) || null;
  const branch = await repo.branch();
  const upstream = `origin/${branch || team.developBranch}`;
  const files = await repo.status();
  const ab = await repo.aheadBehind(upstream);
  const state = await repo.readState();
  const godot = await cachedGodot(config.godotPath);
  const op = await repo.incompleteOperation();
  const out = {
    project: { root, name: "Circuit Rally" },
    developer: { login: id.login, name: member?.name || id.login || "Sin identificar", department: member?.department || "", known: Boolean(member), error: id.error },
    branch,
    developBranch: team.developBranch,
    local: await repo.lastCommit("HEAD"),
    remote: await repo.lastCommit(upstream),
    files: files.map((f) => ({ path: f.path, code: f.code, conflict: f.conflict })),
    behind: ab.behind,
    ahead: ab.ahead,
    remoteMissing: ab.missing,
    lastFetch: state.lastFetch || null,
    lastSync: state.lastSync || null,
    lastTests: state.lastTests || null,
    godot,
    incomplete: op,
    freeBytes: freeSpace(root),
    snapshots: (await repo.listSnapshots()).slice(0, 5),
    config: { fetchMinutes: config.fetchMinutes, autoUpdateWhenClean: config.autoUpdateWhenClean },
  };
  if (network) {
    const [auth, ci] = await Promise.all([authStatus(), ciStatus(team.repo, branch || team.developBranch)]);
    out.github = auth;
    out.ci = ci;
  }
  return out;
}

// Actividad de ambos desarrolladores a partir del historial de Git.
export async function activity(root, { days = 30 } = {}) {
  const repo = new Repo(root);
  const team = loadTeam(root);
  const ref = (await repo.git(["rev-parse", "--verify", `origin/${team.developBranch}`])).code === 0 ? `origin/${team.developBranch}` : "HEAD";
  const r = await repo.git(["log", ref, "--no-merges", `--since=${days} days ago`, "-n", "300", "--name-only", "--format=\x1e%h\x1f%an\x1f%ae\x1f%aI\x1f%s"]);
  const commits = r.stdout.split("\x1e").filter((b) => b.trim()).map((block) => {
    const [head, ...rest] = block.split("\n");
    const [short, author, email, date, subject] = head.split("\x1f");
    const m = memberForAuthor(team, author, email);
    return { short, author, date, subject, login: m?.login || null, files: rest.map((s) => s.trim()).filter(Boolean) };
  });
  const byMember = {};
  for (const m of team.members) byMember[m.login] = { name: m.name, department: m.department, commits: [], files: new Map() };
  for (const c of commits) {
    const slot = c.login && byMember[c.login];
    if (!slot) continue;
    if (slot.commits.length < 15) slot.commits.push({ short: c.short, date: c.date, subject: c.subject, count: c.files.length });
    for (const f of c.files) if (!slot.files.has(f)) slot.files.set(f, c.date);
  }
  // Cambios que requieren coordinación: commits que tocan carpetas del otro departamento.
  const coordination = [];
  for (const c of commits) {
    if (!c.login) continue;
    for (const other of team.members.filter((m) => m.login !== c.login)) {
      const touched = c.files.filter((f) => other.folders.some((d) => f.startsWith(d)));
      if (touched.length) coordination.push({ short: c.short, date: c.date, subject: c.subject, by: c.login, owner: other.login, files: touched.slice(0, 8) });
    }
  }
  const members = Object.entries(byMember).map(([login, v]) => ({
    login, name: v.name, department: v.department, commits: v.commits,
    recentFiles: [...v.files.entries()].slice(0, 25).map(([file, date]) => ({ file, date })),
  }));
  return {
    ref,
    members,
    history: commits.slice(0, 60).map(({ files, ...c }) => ({ ...c, count: files.length })),
    coordination: coordination.slice(0, 30),
    features: changelogHighlights(root),
    unattributed: commits.filter((c) => !c.login).length,
  };
}

// Funcionalidades incorporadas: la sección más reciente de docs/CHANGELOG.md.
export function changelogHighlights(root, max = 20) {
  let text = "";
  try { text = fs.readFileSync(path.join(root, "docs", "CHANGELOG.md"), "utf8"); } catch { return []; }
  return text.split("\n").filter((l) => /^\s*[-*] /.test(l)).slice(0, max).map((l) => l.replace(/^\s*[-*] /, "").trim());
}
