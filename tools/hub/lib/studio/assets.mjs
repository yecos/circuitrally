// Catálogo de assets: se genera leyendo el repositorio (los archivos son la fuente de verdad).
// studio/assets/<id>.json solo guarda lo que no se puede deducir: descripción, estado, licencia…
// El índice calculado vive en .git/circuitrally-hub/cache y se regenera cuando cambian los archivos.
import fs from "node:fs";
import path from "node:path";
import { SCHEMA, MODEL_EXT, IMAGE_EXT, safeRel, slugify, readJson, writeJson, imageSize } from "./common.mjs";

export const ASSETS_META_DIR = "studio/assets";
export const ASSET_STATES = ["Idea", "Referencias", "Concept art", "Aprobación", "Modelado", "Segmentación", "Optimización", "Materiales", "LOD", "Importación", "Pruebas", "Integrado", "Descartado"];
export const ASSET_CATEGORIES = ["Vehículos", "Arquitectura", "Carreteras", "Puentes", "Túneles", "Vegetación", "Rocas", "Terreno", "Materiales", "Texturas", "Audio", "Interfaces", "Animaciones", "Efectos visuales", "Señalización", "Concept art", "Otros"];
const META_FIELDS = ["nombre", "descripcion", "categoria", "portada", "galeria", "archivoFuente", "autor", "procedencia", "licencia", "estado", "dependencias", "observaciones", "etiquetas"];

// Categoría deducida de la ruta y el nombre; se puede corregir en la ficha.
const NAME_RULES = [
  [/vehicles?\/|car|van|truck/i, "Vehículos"],
  [/tree|bush|grass|plant|palm|fern/i, "Vegetación"],
  [/rock|stone|cliff/i, "Rocas"],
  [/bridge|puente/i, "Puentes"],
  [/tunnel|tunel/i, "Túneles"],
  [/road|asphalt|kerb|curb/i, "Carreteras"],
  [/cone|sign|tire_stack|barrier|flag/i, "Señalización"],
  [/stand|tent|mast|building|house|garage|pit/i, "Arquitectura"],
  [/terrain/i, "Terreno"],
];
function guessCategory(rel) {
  for (const [re, cat] of NAME_RULES) if (re.test(rel)) return cat;
  return "Otros";
}

// Lee la cabecera JSON de un GLB (o un .gltf) y calcula estadísticas geométricas.
export function glbStats(full) {
  let json;
  if (/\.gltf$/i.test(full)) json = JSON.parse(fs.readFileSync(full, "utf8"));
  else {
    const fd = fs.openSync(full, "r");
    try {
      const head = Buffer.alloc(20);
      fs.readSync(fd, head, 0, 20, 0);
      if (head.readUInt32LE(0) !== 0x46546c67) throw new Error("No es un GLB válido");
      const len = head.readUInt32LE(12);
      if (head.readUInt32LE(16) !== 0x4e4f534a) throw new Error("GLB sin bloque JSON");
      const buf = Buffer.alloc(len);
      fs.readSync(fd, buf, 0, len, 20);
      json = JSON.parse(buf.toString("utf8"));
    } finally { fs.closeSync(fd); }
  }
  const acc = json.accessors || [];
  let triangles = 0;
  let vertices = 0;
  let primitives = 0;
  for (const mesh of json.meshes || []) {
    for (const p of mesh.primitives || []) {
      primitives++;
      const mode = p.mode ?? 4;
      const pos = acc[p.attributes?.POSITION];
      vertices += pos?.count || 0;
      const count = p.indices !== undefined ? acc[p.indices]?.count || 0 : pos?.count || 0;
      if (mode === 4) triangles += Math.floor(count / 3);
      else if (mode === 5 || mode === 6) triangles += Math.max(0, count - 2);
    }
  }
  const bufferViews = json.bufferViews || [];
  const embeddedImageBytes = (json.images || []).reduce((s, im) => s + (im.bufferView !== undefined ? bufferViews[im.bufferView]?.byteLength || 0 : 0), 0);
  const nodes = (json.nodes || []).map((n) => n.name).filter(Boolean);
  return {
    triangles,
    vertices,
    primitives,
    meshes: (json.meshes || []).length,
    materials: (json.materials || []).map((m) => m.name || "(sin nombre)"),
    textures: (json.textures || []).length,
    images: (json.images || []).length,
    embeddedImageBytes,
    externalImages: (json.images || []).filter((im) => im.uri && !im.uri.startsWith("data:")).map((im) => im.uri),
    wheelPivots: nodes.filter((n) => /^Wheel_(FL|FR|RL|RR)$/.test(n)),
    nodes: nodes.length,
    generator: json.asset?.generator || "",
  };
}

function walk(dirFull, rel, out) {
  let entries = [];
  try { entries = fs.readdirSync(dirFull, { withFileTypes: true }); } catch { return; }
  for (const e of entries) {
    if (e.name.startsWith(".")) continue;
    const r = rel ? `${rel}/${e.name}` : e.name;
    if (e.isDirectory()) walk(path.join(dirFull, e.name), r, out);
    else out.push(r);
  }
}

// Archivos de código y escenas donde podría usarse un asset (para buscar referencias).
function codeFiles(root) {
  const out = [];
  for (const d of ["core", "gameplay", "presentation", "scenes", "tests", "tools"]) {
    const files = [];
    walk(path.join(root, d), d, files);
    for (const f of files) if (/\.(gd|tscn|tres|json)$/.test(f) && !f.startsWith("tools/hub/")) out.push(f);
  }
  return out.map((f) => ({ file: f, text: fs.readFileSync(path.join(root, f), "utf8") }));
}

function findUsage(rel, code) {
  const res = `res://${rel}`;
  const dirRes = `res://${path.posix.dirname(rel)}/`;
  const template = res.replace(/\d+/g, "%d");
  const stem = path.posix.basename(rel).replace(/\.[^.]+$/, "");
  const uses = [];
  for (const { file, text } of code) {
    if (text.includes(res)) uses.push({ file, kind: "ruta directa" });
    else if (template !== res && text.includes(template)) uses.push({ file, kind: "plantilla de ruta" });
    else if (/generated\//.test(rel) && text.includes(`"${stem}"`) && !file.startsWith("tests/")) uses.push({ file, kind: "por nombre (AssetLibrary3D)" });
    else if (text.includes(dirRes) && /lod\d/.test(rel) && text.includes("lod%d")) uses.push({ file, kind: "plantilla de LOD" });
  }
  return uses;
}

function meta(root, id) {
  const full = path.join(root, ASSETS_META_DIR, `${id}.json`);
  try { return readJson(full); } catch { return null; }
}

// Procedencia documentada en el repositorio (nunca inventada).
function documentedProvenance(root, rel) {
  if (rel.startsWith("assets/vehicles/")) {
    const doc = path.join(root, "assets/vehicles/GT_COLLECTION.md");
    if (fs.existsSync(doc)) {
      const m = /## Provenance\s+([\s\S]*?)(\n## |$)/.exec(fs.readFileSync(doc, "utf8"));
      if (m) return { procedencia: m[1].trim(), fuente: "assets/vehicles/GT_COLLECTION.md", licencia: "Pendiente de revisión (ver GT_COLLECTION.md)" };
    }
  }
  if (rel.startsWith("assets/generated/")) return { procedencia: "Propio, generado con tools/generate_assets_blender.py", fuente: "docs/ART_DIRECTION.md", licencia: "Del proyecto" };
  return null;
}

// Nombres de los coches GT declarados en el código del garaje.
function vehicleNames(root) {
  try {
    const t = fs.readFileSync(path.join(root, "scenes/development/art_studio_gt_r1.gd"), "utf8");
    const m = /const NAMES\s*=\s*\[([^\]]*)\]/.exec(t);
    if (!m) return {};
    const names = [...m[1].matchAll(/"([^"]*)"/g)].map((x) => x[1]);
    const out = {};
    names.forEach((n, i) => { if (n) out[`gt_r${i}`] = n.replace(/\s*\|\s*/, " · "); });
    return out;
  } catch { return {}; }
}

// Construye el catálogo. Agrupa los LOD de un mismo modelo en un asset.
export async function scanAssets(root, repo, { cacheDir } = {}) {
  const files = [];
  walk(path.join(root, "assets"), "assets", files);
  const models = files.filter((f) => MODEL_EXT.test(f));
  const cacheFile = cacheDir ? path.join(cacheDir, "assets-cache.json") : null;
  let cache = {};
  try { cache = cacheFile ? readJson(cacheFile) : {}; } catch { cache = {}; }
  const code = codeFiles(root);
  const names = vehicleNames(root);
  const groups = new Map();
  for (const rel of models) {
    const base = rel.replace(/_lod\d+(?=\.[^.]+$)/i, "");
    const id = slugify(base.replace(/^assets\//, "").replace(/\.[^.]+$/, "").replace(/\//g, "-"), 80);
    if (!groups.has(id)) groups.set(id, { id, files: [] });
    groups.get(id).files.push(rel);
  }
  const newCache = {};
  const assets = [];
  for (const g of groups.values()) {
    g.files.sort();
    const lods = [];
    for (const rel of g.files) {
      const full = path.join(root, rel);
      const st = fs.statSync(full);
      const key = `${rel}:${st.size}:${st.mtimeMs}`;
      let stats = cache[key];
      if (!stats) {
        try { stats = glbStats(full); } catch (e) { stats = { error: e.message }; }
      }
      newCache[key] = stats;
      const lod = /_lod(\d+)\./i.exec(rel);
      lods.push({ file: rel, level: lod ? Number(lod[1]) : 0, bytes: st.size, format: path.extname(rel).slice(1).toUpperCase(), ...stats });
    }
    const main = lods[0];
    const folder = path.posix.dirname(main.file);
    const textureFiles = files.filter((f) => IMAGE_EXT.test(f) && path.posix.dirname(f) === folder && g.files.some((m) => path.posix.basename(f).startsWith(path.posix.basename(m).replace(/\.[^.]+$/, ""))));
    const reference = files.find((f) => f === `${folder}/reference.png`) || null;
    const m = meta(root, g.id) || {};
    const doc = documentedProvenance(root, main.file);
    const stemKey = path.posix.basename(main.file).replace(/_lod\d+/, "").replace(/\.[^.]+$/, "");
    const usage = [...new Map(g.files.flatMap((f) => findUsage(f, code)).map((u) => [u.file, u])).values()];
    const readme = fs.existsSync(path.join(root, folder, "README.md")) && folder !== "assets/generated" ? `${folder}/README.md` : null;
    assets.push({
      id: g.id,
      nombre: m.nombre || names[stemKey] || stemKey.replace(/_/g, " "),
      descripcion: m.descripcion || "",
      categoria: m.categoria || guessCategory(main.file),
      portada: m.portada || (reference && IMAGE_EXT.test(reference) ? reference : null),
      galeria: m.galeria || [],
      archivoFuente: m.archivoFuente || "",
      archivo: main.file,
      ruta: folder,
      formato: main.format,
      lods,
      triangulos: main.triangles ?? null,
      materiales: main.materials || [],
      texturas: { incrustadas: main.images || 0, bytesIncrustados: main.embeddedImageBytes || 0, archivos: textureFiles.length },
      pivotesRueda: main.wheelPivots || [],
      bytes: lods.reduce((s, l) => s + l.bytes, 0) + textureFiles.reduce((s, f) => s + fs.statSync(path.join(root, f)).size, 0),
      autor: m.autor || "",
      procedencia: m.procedencia || doc?.procedencia || "",
      fuenteProcedencia: doc?.fuente || null,
      licencia: m.licencia || doc?.licencia || "",
      estado: m.estado || "",
      dependencias: m.dependencias || [],
      usos: usage,
      documentacion: readme,
      observaciones: m.observaciones || "",
      etiquetas: m.etiquetas || [],
      tieneFicha: Boolean(Object.keys(m).length),
    });
  }
  if (cacheFile) { try { writeJson(cacheFile, newCache); } catch { /* caché opcional */ } }
  return assets.sort((a, b) => a.categoria.localeCompare(b.categoria) || a.nombre.localeCompare(b.nombre));
}

// Historial y fechas desde Git (por separado: es más lento y solo hace falta en la ficha).
export async function assetHistory(repo, asset) {
  const r = await repo.git(["log", "--format=%h%x1f%an%x1f%aI%x1f%s", "--", ...asset.lods.map((l) => l.file)]);
  const history = r.stdout.trim().split("\n").filter(Boolean).map((l) => { const [short, author, date, subject] = l.split("\x1f"); return { short, author, date, subject }; });
  return { history, created: history[history.length - 1] || null, updated: history[0] || null, version: history.length };
}

export function saveAssetMeta(root, id, input) {
  if (!/^[a-z0-9-]+$/.test(id || "")) throw new Error("Identificador no válido");
  const errors = [];
  if (input.categoria && !ASSET_CATEGORIES.includes(input.categoria)) errors.push(`Categoría no válida: ${input.categoria}`);
  if (input.estado && !ASSET_STATES.includes(input.estado)) errors.push(`Estado no válido: ${input.estado}`);
  for (const k of ["portada", "archivoFuente"]) {
    if (input[k] && !/^https?:/.test(input[k])) {
      try { if (!fs.existsSync(safeRel(root, input[k]).full)) errors.push(`No existe ${input[k]}`); } catch (e) { errors.push(e.message); }
    }
  }
  if (errors.length) throw Object.assign(new Error(errors.join(". ")), { status: 400 });
  const full = path.join(root, ASSETS_META_DIR, `${id}.json`);
  let current = {};
  try { current = readJson(full); } catch { /* nueva ficha */ }
  const next = { schema: SCHEMA, id, ...current };
  for (const k of META_FIELDS) {
    if (input[k] === undefined) continue;
    next[k] = ["galeria", "dependencias", "etiquetas"].includes(k) ? (Array.isArray(input[k]) ? input[k] : String(input[k]).split(",")).map((s) => String(s).trim()).filter(Boolean) : String(input[k]).trim();
  }
  writeJson(full, next);
  return next;
}

// Importa un modelo arrastrado a la carpeta de su categoría dentro de assets/ (sin duplicar).
export async function importModel(root, repo, { name, data, categoria = "Otros" }) {
  if (!MODEL_EXT.test(name || "") || /\.gltf$/i.test(name)) throw Object.assign(new Error("Arrastra un archivo .glb (un .gltf necesita sus archivos externos)"), { status: 400 });
  const buf = Buffer.from(String(data || ""), "base64");
  if (buf.length < 20 || buf.readUInt32LE(0) !== 0x46546c67) throw Object.assign(new Error("El archivo no es un GLB válido"), { status: 400 });
  if (buf.length > 50 * 1024 * 1024) throw Object.assign(new Error("El modelo pesa más de 50 MB: optimízalo antes de añadirlo al repositorio"), { status: 413 });
  const crypto = await import("node:crypto");
  const hash = crypto.createHash("sha256").update(buf).digest("hex");
  const files = [];
  walk(path.join(root, "assets"), "assets", files);
  for (const rel of files.filter((f) => MODEL_EXT.test(f))) {
    const full = path.join(root, rel);
    if (fs.statSync(full).size === buf.length && crypto.createHash("sha256").update(fs.readFileSync(full)).digest("hex") === hash) return { archivo: rel, duplicate: true };
  }
  const folder = `assets/importados/${slugify(categoria)}`;
  const rel = `${folder}/${slugify(path.basename(name, ".glb"), 60).replace(/-/g, "_")}.glb`;
  const { full } = safeRel(root, rel);
  if (fs.existsSync(full)) throw Object.assign(new Error(`Ya existe ${rel} con otro contenido`), { status: 409 });
  fs.mkdirSync(path.dirname(full), { recursive: true });
  fs.writeFileSync(full, buf);
  return { archivo: rel, duplicate: false, warnings: ["Abre Godot una vez para que genere el archivo .import del modelo antes de publicarlo"] };
}
