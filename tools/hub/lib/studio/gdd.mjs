// Game Design Bible: una sección por archivo Markdown en studio/gdd/.
// Las secciones enlazan la documentación que ya existe (fuentes) en lugar de copiarla.
import fs from "node:fs";
import path from "node:path";
import { parseFrontMatter, serializeFrontMatter, safeRel, slugify, writeAtomic, gitInfo } from "./common.mjs";

export const GDD_DIR = "studio/gdd";
export const GDD_STATES = ["pendiente", "borrador", "en revisión", "aprobado"];
export const GDD_CATEGORIES = ["Concepto", "Jugabilidad", "Mundo", "Arte y sonido", "Técnica", "Producción"];

function dir(root) { return path.join(root, GDD_DIR); }

function readSectionFile(root, file) {
  const full = path.join(dir(root), file);
  const text = fs.readFileSync(full, "utf8");
  const { data, body } = parseFrontMatter(text);
  const id = data.id || file.replace(/^\d+-/, "").replace(/\.md$/, "");
  return {
    id,
    file: `${GDD_DIR}/${file}`,
    titulo: data.titulo || id,
    categoria: data.categoria || "Concepto",
    orden: Number(data.orden) || 999,
    estado: data.estado || "borrador",
    etiquetas: Array.isArray(data.etiquetas) ? data.etiquetas : data.etiquetas ? [data.etiquetas] : [],
    fuentes: Array.isArray(data.fuentes) ? data.fuentes : data.fuentes ? [data.fuentes] : [],
    body,
    words: body.split(/\s+/).filter(Boolean).length,
    pending: /pendiente de definir/i.test(body) && body.split(/\s+/).length < 60,
  };
}

export function listSections(root) {
  let files = [];
  try { files = fs.readdirSync(dir(root)).filter((f) => f.endsWith(".md") && f !== "README.md"); } catch { return []; }
  return files.map((f) => readSectionFile(root, f)).sort((a, b) => a.orden - b.orden || a.titulo.localeCompare(b.titulo))
    .map(({ body, ...s }) => ({ ...s, excerpt: body.replace(/[#>*_`|\[\]()!-]/g, " ").replace(/\s+/g, " ").trim().slice(0, 180) }));
}

function findFile(root, id) {
  if (!/^[a-z0-9-]+$/.test(id || "")) throw new Error("Identificador de sección no válido");
  const files = fs.existsSync(dir(root)) ? fs.readdirSync(dir(root)).filter((f) => f.endsWith(".md")) : [];
  for (const f of files) if (readSectionFile(root, f).id === id) return f;
  return null;
}

// Sección completa con el texto de sus fuentes (documentos existentes del repositorio).
export async function getSection(root, repo, id) {
  const file = findFile(root, id);
  if (!file) throw Object.assign(new Error("Sección no encontrada"), { status: 404 });
  const s = readSectionFile(root, file);
  const sources = s.fuentes.map((rel) => {
    try {
      const { full, rel: clean } = safeRel(root, rel);
      return { path: clean, exists: fs.existsSync(full), text: fs.existsSync(full) ? fs.readFileSync(full, "utf8") : "" };
    } catch (e) { return { path: rel, exists: false, error: e.message, text: "" }; }
  });
  const info = await gitInfo(repo, s.file);
  return { ...s, sources, history: info.history.slice(0, 50), updated: info.updated, created: info.created, dirty: (await repo.git(["status", "--porcelain", "--", s.file])).stdout.trim() !== "" };
}

export function validateSection(input) {
  const errors = [];
  if (!String(input.titulo || "").trim()) errors.push("La sección necesita un título");
  if (input.estado && !GDD_STATES.includes(input.estado)) errors.push(`Estado no válido: ${input.estado}`);
  if (input.categoria && !GDD_CATEGORIES.includes(input.categoria)) errors.push(`Categoría no válida: ${input.categoria}`);
  if (String(input.body || "").length > 500000) errors.push("La sección es demasiado larga");
  return errors;
}

// Guarda (o crea) una sección. No hace commit: se publica con SINCRONIZAR.
export function saveSection(root, id, input) {
  const errors = validateSection(input);
  if (errors.length) throw Object.assign(new Error(errors.join(". ")), { status: 400 });
  let file = id ? findFile(root, id) : null;
  const existing = file ? readSectionFile(root, file) : null;
  const newIdValue = existing?.id || slugify(input.titulo);
  if (!file) {
    if (findFile(root, newIdValue)) throw Object.assign(new Error("Ya existe una sección con ese nombre"), { status: 409 });
    const maxOrder = Math.max(0, ...listSections(root).map((s) => (s.orden < 999 ? s.orden : 0)));
    file = `${String(maxOrder + 1).padStart(2, "0")}-${newIdValue}.md`;
  }
  const data = {
    id: newIdValue,
    titulo: String(input.titulo).trim(),
    categoria: input.categoria || existing?.categoria || "Concepto",
    orden: existing?.orden ?? Number(file.slice(0, 2)),
    estado: input.estado || existing?.estado || "borrador",
    etiquetas: (input.etiquetas ?? existing?.etiquetas ?? []).map((t) => String(t).trim()).filter(Boolean),
    fuentes: (input.fuentes ?? existing?.fuentes ?? []).map((t) => String(t).trim()).filter(Boolean),
  };
  for (const f of data.fuentes) safeRel(root, f);
  writeAtomic(path.join(dir(root), file), serializeFrontMatter(data, input.body ?? ""));
  return { id: data.id, file: `${GDD_DIR}/${file}` };
}

// Versión de una sección en un commit concreto (historial de modificaciones).
export async function sectionAt(root, repo, id, commit) {
  if (!/^[0-9a-f]{4,40}$/.test(commit || "")) throw new Error("Commit no válido");
  const file = findFile(root, id);
  if (!file) throw Object.assign(new Error("Sección no encontrada"), { status: 404 });
  const rel = `${GDD_DIR}/${file}`;
  const r = await repo.git(["show", `${commit}:${rel}`]);
  if (r.code !== 0) throw new Error("Esa versión no contiene la sección");
  const diff = await repo.git(["diff", `${commit}^!`, "--", rel]);
  return { commit, ...parseFrontMatter(r.stdout), diff: diff.stdout.slice(0, 60000) };
}
