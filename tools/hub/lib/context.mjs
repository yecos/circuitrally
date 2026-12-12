// Contexto compartido entre desarrolladores y asistentes, dentro del repositorio (studio/).
// Cada desarrollador escribe solo en su propio registro de sesiones para evitar conflictos.
import fs from "node:fs";
import path from "node:path";

export function sessionsFile(root, login) {
  if (!/^[A-Za-z0-9-]+$/.test(login || "")) throw new Error("Cuenta de GitHub no válida");
  return path.join(root, "studio", "sesiones", `${login}.md`);
}

function read(file) {
  try { return fs.readFileSync(file, "utf8"); } catch { return ""; }
}

// Entradas de un registro de sesiones: bloques que empiezan con «## AAAA-MM-DD».
export function parseSessions(text) {
  const entries = [];
  const blocks = text.split(/^## /m).slice(1);
  for (const b of blocks) {
    const [title, ...rest] = b.split("\n");
    entries.push({ title: title.trim(), body: rest.join("\n").trim() });
  }
  return entries;
}

export function readContext(root, team) {
  const out = {
    estado: read(path.join(root, "studio", "estado.md")),
    coordinacion: read(path.join(root, "studio", "coordinacion.md")),
    sesiones: {},
  };
  for (const m of team.members) {
    const entries = parseSessions(read(sessionsFile(root, m.login)));
    out.sesiones[m.login] = { name: m.name, entries: entries.slice(0, 10) };
  }
  return out;
}

// Añade una entrada al principio del registro del desarrollador (lo más reciente arriba).
export function appendSession(root, member, { summary, next = "", files = [], tests = null, date = new Date() }) {
  if (!summary || !String(summary).trim()) throw new Error("Escribe un resumen breve de la sesión");
  const file = sessionsFile(root, member.login);
  fs.mkdirSync(path.dirname(file), { recursive: true });
  let text = read(file);
  const header = `# Sesiones de ${member.name} (${member.login})\n\nRegistro breve para el otro desarrollador y los asistentes. Lo más reciente, arriba.\n`;
  if (!text.trim()) text = header;
  const firstEntry = text.search(/^## /m);
  const head = firstEntry === -1 ? text.trimEnd() + "\n" : text.slice(0, firstEntry);
  const tail = firstEntry === -1 ? "" : text.slice(firstEntry);
  // Hora local del equipo, con su desfase, para que se entienda en ambos lados.
  const pad = (n) => String(n).padStart(2, "0");
  const off = -date.getTimezoneOffset();
  const stamp = `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())} ${pad(date.getHours())}:${pad(date.getMinutes())} (UTC${off >= 0 ? "+" : "-"}${pad(Math.floor(Math.abs(off) / 60))}${off % 60 ? ":" + pad(Math.abs(off) % 60) : ""})`;
  const areas = summarizeAreas(files);
  let entry = `## ${stamp}\n\n${String(summary).trim()}\n`;
  if (areas.length) entry += `\n- Áreas: ${areas.join(", ")}\n`;
  if (tests) entry += `${areas.length ? "" : "\n"}- Pruebas: ${tests.ok ? "correctas" : "con fallos"} (${tests.passed} correctas, ${tests.failedCount} fallidas; ${tests.suites.join(", ")})\n`;
  if (next && String(next).trim()) entry += `- Siguiente: ${String(next).trim()}\n`;
  fs.writeFileSync(file, `${head.trimEnd()}\n\n${entry}\n${tail}`.replace(/\n{3,}/g, "\n\n"));
  return path.relative(root, file).replace(/\\/g, "/");
}

// Agrupa rutas en áreas legibles: presentation/vehicles, docs, studio…
export function summarizeAreas(files) {
  const counts = new Map();
  for (const f of files) {
    const p = (f.path || f).replace(/\\/g, "/");
    const parts = p.split("/");
    const key = parts.length > 2 ? parts.slice(0, 2).join("/") : parts[0];
    counts.set(key, (counts.get(key) || 0) + 1);
  }
  return [...counts.entries()].sort((a, b) => b[1] - a[1]).slice(0, 6).map(([k, n]) => `${k} (${n})`);
}
