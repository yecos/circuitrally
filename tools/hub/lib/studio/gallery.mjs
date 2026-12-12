// Galería: una ficha JSON por imagen en studio/galeria/. La imagen puede estar en cualquier
// carpeta del repositorio (no se duplica); las importadas se guardan en studio/galeria/media/.
import fs from "node:fs";
import path from "node:path";
import { SCHEMA, IMAGE_EXT, safeRel, slugify, newId, sha256File, readJson, writeJson, imageSize } from "./common.mjs";

export const GALLERY_DIR = "studio/galeria";
export const MEDIA_DIR = "studio/galeria/media";
export const ART_STATES = ["Referencia", "Concepto", "En revisión", "Aprobado", "En producción", "Integrado", "Descartado"];
// Tipo distingue lo imaginado de lo implementado: solo «captura» es una imagen real del juego.
export const KINDS = ["concepto", "referencia", "render", "captura", "video", "comparacion"];
export const CATEGORIES = ["Concept art", "Moodboard", "Videojuegos", "Arquitectura", "Vehículos", "Paleta", "Materiales", "Iluminación", "Paisaje", "Vegetación", "Interfaz", "Tipografía", "Identidad gráfica", "Jugabilidad", "Captura"];
const AI_TOOLS = /higgsfield|tripo|chatgpt|dall|midjourney|stable ?diffusion|firefly|imagen|flux|sora|runway|leonardo|ideogram|gpt/i;
const FIELDS = ["titulo", "descripcion", "fecha", "autor", "herramienta", "prompt", "archivo", "referencia", "tipo", "categoria", "etiquetas", "proyecto", "sector", "vehiculo", "escena", "commit", "version", "estado", "observaciones", "relacionados", "procedencia", "licencia"];
export const LIMITS = { warnBytes: 8 * 1024 * 1024, maxBytes: 25 * 1024 * 1024 };

function dir(root) { return path.join(root, GALLERY_DIR); }

export function validateItem(root, item) {
  const errors = [];
  const warnings = [];
  if (!String(item.titulo || "").trim()) errors.push("Falta el título");
  if (!item.archivo) errors.push("Falta el archivo de imagen");
  else {
    try {
      const { full } = safeRel(root, item.archivo);
      if (!fs.existsSync(full)) errors.push(`No existe el archivo ${item.archivo}`);
    } catch (e) { errors.push(e.message); }
  }
  if (item.estado && !ART_STATES.includes(item.estado)) errors.push(`Estado no válido: ${item.estado}`);
  if (item.tipo && !KINDS.includes(item.tipo)) errors.push(`Tipo no válido: ${item.tipo}`);
  if (item.tipo === "captura" && AI_TOOLS.test(item.herramienta || "")) errors.push("Una imagen generada con IA no puede registrarse como captura del juego");
  if (item.tipo === "captura" && !item.commit && !item.version) warnings.push("Las capturas deberían indicar el commit o la versión del juego");
  if (item.fecha && Number.isNaN(Date.parse(item.fecha))) errors.push("Fecha no válida");
  if (!item.licencia && item.tipo === "referencia") warnings.push("Las referencias externas deben indicar procedencia y licencia antes de publicarse");
  return { errors, warnings };
}

function enrich(root, item) {
  let size = null;
  let bytes = null;
  let missing = false;
  try {
    const { full } = safeRel(root, item.archivo);
    size = imageSize(full);
    bytes = fs.statSync(full).size;
  } catch { missing = true; }
  return { ...item, dimensiones: size, bytes, missing, ia: AI_TOOLS.test(item.herramienta || "") };
}

export function listItems(root) {
  let files = [];
  try { files = fs.readdirSync(dir(root)).filter((f) => f.endsWith(".json")); } catch { return []; }
  const items = [];
  for (const f of files) {
    try {
      const item = readJson(path.join(dir(root), f));
      items.push(enrich(root, { ...item, id: item.id || f.replace(/\.json$/, "") }));
    } catch (e) {
      items.push({ id: f.replace(/\.json$/, ""), titulo: f, invalid: e.message, missing: true });
    }
  }
  return items.sort((a, b) => String(b.fecha || "").localeCompare(String(a.fecha || "")));
}

export function getItem(root, id) {
  if (!/^[\w-]+$/.test(id || "")) throw new Error("Identificador no válido");
  const full = path.join(dir(root), `${id}.json`);
  if (!fs.existsSync(full)) throw Object.assign(new Error("Ficha no encontrada"), { status: 404 });
  return enrich(root, { ...readJson(full), id });
}

function clean(input) {
  const out = {};
  for (const k of FIELDS) {
    if (input[k] === undefined) continue;
    if (k === "etiquetas" || k === "relacionados") out[k] = (Array.isArray(input[k]) ? input[k] : String(input[k]).split(",")).map((s) => String(s).trim()).filter(Boolean);
    else out[k] = String(input[k] ?? "").trim();
  }
  return out;
}

// Crea o actualiza una ficha. Los descartados no se eliminan: cambian de estado.
export function saveItem(root, id, input) {
  const existing = id ? getItem(root, id) : null;
  const item = { schema: SCHEMA, ...(existing ? stripDerived(existing) : {}), ...clean(input) };
  item.id = existing?.id || newId("img");
  item.estado = item.estado || "Referencia";
  item.tipo = item.tipo || "concepto";
  item.fecha = item.fecha || new Date().toISOString().slice(0, 10);
  const { errors, warnings } = validateItem(root, item);
  if (errors.length) throw Object.assign(new Error(errors.join(". ")), { status: 400 });
  writeJson(path.join(dir(root), `${item.id}.json`), item);
  return { id: item.id, warnings };
}

function stripDerived(item) {
  const { dimensiones, bytes, missing, ia, invalid, ...rest } = item;
  return rest;
}

// Busca una imagen idéntica ya presente en el repositorio para no duplicarla.
export function findDuplicate(root, hash, trackedImages) {
  for (const rel of trackedImages) {
    try {
      const full = path.join(root, rel);
      if (fs.statSync(full).size && sha256File(full) === hash) return rel;
    } catch { /* ignorar */ }
  }
  return null;
}

// Importa una imagen subida desde la interfaz (arrastrar y soltar).
export async function importImage(root, repo, { name, data, meta = {} }) {
  if (!IMAGE_EXT.test(name || "")) throw Object.assign(new Error("Solo se admiten imágenes PNG, JPEG, WebP o GIF"), { status: 400 });
  const buf = Buffer.from(String(data || ""), "base64");
  if (!buf.length) throw Object.assign(new Error("El archivo está vacío"), { status: 400 });
  if (buf.length > LIMITS.maxBytes) throw Object.assign(new Error(`La imagen pesa ${(buf.length / 1048576).toFixed(1)} MB; el máximo es ${LIMITS.maxBytes / 1048576} MB. Redúcela antes de importarla`), { status: 413 });
  const hash = (await import("node:crypto")).createHash("sha256").update(buf).digest("hex");
  // Candidatas a duplicado: imágenes del mismo tamaño en el repositorio (rápido: no se leen las demás).
  const tracked = (await repo.git(["ls-files", "--cached", "--others", "--exclude-standard"])).stdout.split("\n").filter((f) => IMAGE_EXT.test(f));
  const sameSize = tracked.filter((rel) => { try { return fs.statSync(path.join(root, rel)).size === buf.length; } catch { return false; } });
  let archivo = findDuplicate(root, hash, sameSize);
  const duplicate = Boolean(archivo);
  if (!archivo) {
    const ext = path.extname(name).toLowerCase().replace(".jpeg", ".jpg");
    const year = new Date().getFullYear();
    archivo = `${MEDIA_DIR}/${year}/${slugify(path.basename(name, path.extname(name)))}-${hash.slice(0, 8)}${ext}`;
    const { full } = safeRel(root, archivo);
    fs.mkdirSync(path.dirname(full), { recursive: true });
    fs.writeFileSync(full, buf);
  }
  const existingItem = listItems(root).find((i) => i.archivo === archivo);
  if (existingItem) return { id: existingItem.id, archivo, duplicate: true, existingItem: true, warnings: ["Esta imagen ya tenía una ficha en la galería"] };
  const saved = saveItem(root, null, { titulo: meta.titulo || path.basename(name, path.extname(name)), ...meta, archivo });
  const warnings = [...saved.warnings];
  if (duplicate) warnings.unshift(`La imagen ya estaba en el proyecto (${archivo}); se ha enlazado sin copiarla`);
  if (buf.length > LIMITS.warnBytes) warnings.push(`Pesa ${(buf.length / 1048576).toFixed(1)} MB: cada versión queda en el historial de Git`);
  return { id: saved.id, archivo, duplicate, warnings };
}
