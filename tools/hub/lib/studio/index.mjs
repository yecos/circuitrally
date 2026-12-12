// Studio Core: proyecto, buscador global, validación y resumen para el panel del estudio.
import fs from "node:fs";
import path from "node:path";
import { SCHEMA, readJson, writeJson, safeRel, sha256File, parseFrontMatter } from "./common.mjs";
import { listSections, GDD_DIR } from "./gdd.mjs";
import { listItems, validateItem, GALLERY_DIR } from "./gallery.mjs";
import { scanAssets, ASSETS_META_DIR } from "./assets.mjs";

export const PROJECT_FILE = "studio/project.json";
const PROJECT_FIELDS = ["nombre", "subtitulo", "genero", "motor", "version", "estado", "portada", "portadaNota", "identidad"];

export function readProject(root) {
  try { return readJson(path.join(root, PROJECT_FILE)); } catch { return null; }
}

export function saveProject(root, input) {
  const current = readProject(root) || { schema: SCHEMA };
  const next = { ...current };
  for (const k of PROJECT_FIELDS) if (input[k] !== undefined) next[k] = input[k];
  if (next.portada) { const { full } = safeRel(root, next.portada); if (!fs.existsSync(full)) throw Object.assign(new Error(`No existe ${next.portada}`), { status: 400 }); }
  if (next.identidad?.paleta && !next.identidad.paleta.every((c) => /^#[0-9a-f]{6}$/i.test(c.color || ""))) throw Object.assign(new Error("Los colores de la paleta deben ser #RRGGBB"), { status: 400 });
  writeJson(path.join(root, PROJECT_FILE), { schema: SCHEMA, ...next });
  return next;
}

// Versiones: etiquetas de Git y secciones de docs/CHANGELOG.md.
export async function versions(root, repo) {
  const tags = (await repo.git(["for-each-ref", "--sort=-creatordate", "--count=10", "--format=%(refname:short)%1f%(creatordate:iso8601)%1f%(subject)", "refs/tags/v*"])).stdout.trim().split("\n").filter(Boolean).map((l) => { const [name, date, subject] = l.split("\x1f"); return { name, date, subject }; });
  let changelog = [];
  try {
    const text = fs.readFileSync(path.join(root, "docs/CHANGELOG.md"), "utf8");
    changelog = text.split(/^## /m).slice(1).map((b) => {
      const [title, ...rest] = b.split("\n");
      return { title: title.trim(), items: rest.filter((l) => /^- /.test(l)).length };
    });
  } catch { /* sin changelog */ }
  return { tags, changelog };
}

// Documentos Markdown del repositorio que entran en el buscador (sin duplicarlos en studio/).
function docFiles(root) {
  const out = [];
  const add = (rel) => { if (fs.existsSync(path.join(root, rel))) out.push(rel); };
  for (const f of fs.readdirSync(root)) if (f.endsWith(".md")) add(f);
  for (const d of ["docs", "docs/history", "studio", "studio/sesiones", "assets/vehicles", "core", "gameplay", "presentation"]) {
    try { for (const f of fs.readdirSync(path.join(root, d))) if (f.endsWith(".md")) add(`${d}/${f}`); } catch { /* sin carpeta */ }
  }
  try { for (const d of fs.readdirSync(path.join(root, "assets/vehicles"))) add(`assets/vehicles/${d}/README.md`); } catch { /* nada */ }
  return [...new Set(out)];
}

function norm(s) { return String(s || "").normalize("NFD").replace(/[̀-ͯ]/g, "").toLowerCase(); }

function snippet(text, terms) {
  const t = String(text || "").replace(/\s+/g, " ");
  const n = norm(t);
  const i = Math.max(0, ...terms.map((x) => n.indexOf(x)).filter((x) => x >= 0).slice(0, 1));
  return (i > 60 ? "…" : "") + t.slice(Math.max(0, i - 60), i + 140) + (t.length > i + 140 ? "…" : "");
}

// Buscador global: secciones del GDD, galería, assets y documentación.
export async function search(root, repo, query, { cacheDir } = {}) {
  const terms = norm(query).split(/\s+/).filter((t) => t.length >= 2);
  if (!terms.length) return [];
  const results = [];
  const score = (title, body) => {
    const nt = norm(title);
    const nb = norm(body);
    if (!terms.every((t) => nt.includes(t) || nb.includes(t))) return 0;
    return terms.reduce((s, t) => s + (nt.includes(t) ? 10 : 0) + Math.min(5, nb.split(t).length - 1), 0);
  };
  for (const s of listSections(root)) {
    const { body } = parseFrontMatter(fs.readFileSync(path.join(root, s.file), "utf8"));
    const sc = score(`${s.titulo} ${s.etiquetas.join(" ")} ${s.categoria}`, body);
    if (sc) results.push({ type: "gdd", id: s.id, title: s.titulo, subtitle: `Game Design Bible · ${s.categoria}`, snippet: snippet(body, terms), score: sc + 5 });
  }
  for (const i of listItems(root)) {
    const body = [i.descripcion, i.prompt, i.observaciones, i.categoria, i.sector, i.vehiculo, (i.etiquetas || []).join(" "), i.herramienta].join(" ");
    const sc = score(i.titulo, body);
    if (sc) results.push({ type: "galeria", id: i.id, title: i.titulo, subtitle: `Galería · ${i.tipo} · ${i.estado}`, snippet: snippet(body, terms), image: i.archivo, score: sc + 3 });
  }
  for (const a of await scanAssets(root, repo, { cacheDir })) {
    const body = [a.descripcion, a.categoria, a.archivo, a.procedencia, a.observaciones, a.materiales.join(" "), a.etiquetas.join(" ")].join(" ");
    const sc = score(a.nombre, body);
    if (sc) results.push({ type: "asset", id: a.id, title: a.nombre, subtitle: `Asset · ${a.categoria} · ${a.archivo}`, snippet: snippet(body, terms), image: a.portada, score: sc + 3 });
  }
  for (const rel of docFiles(root)) {
    const text = fs.readFileSync(path.join(root, rel), "utf8");
    const title = (/^#\s+(.+)$/m.exec(text) || [, rel])[1];
    const sc = score(`${title} ${rel}`, text);
    if (sc) results.push({ type: "doc", id: rel, title, subtitle: rel, snippet: snippet(text, terms), score: sc });
  }
  return results.sort((a, b) => b.score - a.score).slice(0, 60);
}

// Validación de los datos compartidos: metadatos, archivos faltantes y duplicados.
export async function validate(root, repo) {
  const issues = [];
  const add = (level, where, message) => issues.push({ level, where, message });
  const project = readProject(root);
  if (!project) add("warn", PROJECT_FILE, "Falta la ficha del proyecto");
  else if (project.schema !== SCHEMA) add("error", PROJECT_FILE, `Esquema ${project.schema}; el Hub entiende el ${SCHEMA}`);
  for (const s of listSections(root)) {
    for (const f of s.fuentes) {
      try { if (!fs.existsSync(safeRel(root, f).full)) add("error", s.file, `La fuente ${f} no existe`); } catch (e) { add("error", s.file, e.message); }
    }
  }
  const items = listItems(root);
  const hashes = new Map();
  for (const i of items) {
    const where = `${GALLERY_DIR}/${i.id}.json`;
    if (i.invalid) { add("error", where, `JSON no válido: ${i.invalid}`); continue; }
    const { errors, warnings } = validateItem(root, i);
    for (const e of errors) add("error", where, e);
    for (const w of warnings) add("warn", where, w);
    if (!i.missing) {
      const h = sha256File(path.join(root, i.archivo));
      if (hashes.has(h) && hashes.get(h) !== i.archivo) add("warn", where, `Imagen idéntica a ${hashes.get(h)}`);
      hashes.set(h, i.archivo);
    }
  }
  const assets = await scanAssets(root, repo);
  const ids = new Set(assets.map((a) => a.id));
  try {
    for (const f of fs.readdirSync(path.join(root, ASSETS_META_DIR))) {
      if (f.endsWith(".json") && !ids.has(f.replace(/\.json$/, ""))) add("warn", `${ASSETS_META_DIR}/${f}`, "Ficha de un asset que ya no existe en assets/");
    }
  } catch { /* sin fichas */ }
  for (const a of assets) {
    if (!a.licencia) add("warn", a.archivo, "Sin licencia documentada");
    if (a.usos.length === 0) add("info", a.archivo, "No se encontró dónde se usa (puede cargarse de forma dinámica)");
  }
  // Archivos de studio/ sin publicar (para avisar antes de cerrar).
  const dirty = (await repo.git(["status", "--porcelain", "--", "studio"])).stdout.trim().split("\n").filter(Boolean).length;
  return { issues, counts: { sections: listSections(root).length, gallery: items.length, assets: assets.length }, unpublished: dirty, gddDir: GDD_DIR };
}

// Resumen para el panel del estudio. Todo sale de archivos reales.
export async function overview(root, repo, { cacheDir } = {}) {
  const sections = listSections(root);
  const items = listItems(root);
  const assets = await scanAssets(root, repo, { cacheDir });
  const stateCount = (list, key) => list.reduce((m, x) => ((m[x[key] || "—"] = (m[x[key] || "—"] || 0) + 1), m), {});
  // Últimos modelos incorporados: fecha del primer commit de cada asset.
  const created = await Promise.all(assets.map(async (a) => {
    const r = await repo.git(["log", "--diff-filter=A", "--format=%aI%x1f%an", "-1", "--", a.archivo]);
    const [date, author] = r.stdout.trim().split("\x1f");
    return { id: a.id, nombre: a.nombre, categoria: a.categoria, portada: a.portada, triangulos: a.triangulos, date: date || null, author: author || null };
  }));
  return {
    project: readProject(root),
    gdd: { total: sections.length, byState: stateCount(sections, "estado"), pending: sections.filter((s) => s.pending).length, sections: sections.map(({ id, titulo, estado, categoria }) => ({ id, titulo, estado, categoria })) },
    gallery: { total: items.length, byKind: stateCount(items, "tipo"), byState: stateCount(items, "estado"), latest: items.slice(0, 8) },
    assets: { total: assets.length, byCategory: stateCount(assets, "categoria"), latest: created.filter((c) => c.date).sort((a, b) => b.date.localeCompare(a.date)).slice(0, 6) },
    versions: await versions(root, repo),
  };
}
