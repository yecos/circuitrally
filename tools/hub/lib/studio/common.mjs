// Utilidades compartidas por los módulos del estudio: rutas seguras, front matter, hashes e imágenes.
import fs from "node:fs";
import path from "node:path";
import crypto from "node:crypto";

export const SCHEMA = 1;
export const IMAGE_EXT = /\.(png|jpe?g|webp|gif)$/i;
export const MODEL_EXT = /\.(glb|gltf)$/i;
export const MEDIA_EXT = /\.(png|jpe?g|webp|gif|glb|gltf|bin|mp4|webm|svg)$/i;

// Ruta relativa al repositorio con barras normales. Rechaza salir del repo y carpetas internas.
export function safeRel(root, rel) {
  const clean = String(rel || "").replace(/\\/g, "/").replace(/^\/+/, "");
  if (!clean || clean.split("/").some((p) => p === ".." || p === ".git" || p === ".godot")) throw Object.assign(new Error(`Ruta no permitida: ${rel}`), { status: 400 });
  const full = path.resolve(root, clean);
  if (!full.startsWith(path.resolve(root) + path.sep)) throw Object.assign(new Error(`Ruta fuera del proyecto: ${rel}`), { status: 400 });
  return { rel: clean, full };
}

export function slugify(text, max = 48) {
  return String(text || "").normalize("NFD").replace(/[̀-ͯ]/g, "").toLowerCase()
    .replace(/[^a-z0-9]+/g, "-").replace(/^-+|-+$/g, "").slice(0, max) || "sin-nombre";
}

export function newId(prefix) {
  const d = new Date();
  const stamp = `${d.getFullYear()}${String(d.getMonth() + 1).padStart(2, "0")}${String(d.getDate()).padStart(2, "0")}`;
  return `${prefix}-${stamp}-${crypto.randomBytes(3).toString("hex")}`;
}

export function sha256File(full) {
  return crypto.createHash("sha256").update(fs.readFileSync(full)).digest("hex");
}

export function readJson(full) {
  return JSON.parse(fs.readFileSync(full, "utf8"));
}

// Escritura atómica: nunca deja un archivo a medias si el proceso se corta.
export function writeAtomic(full, content) {
  fs.mkdirSync(path.dirname(full), { recursive: true });
  const tmp = `${full}.${process.pid}.tmp`;
  fs.writeFileSync(tmp, content);
  fs.renameSync(tmp, full);
}

export function writeJson(full, data) {
  writeAtomic(full, JSON.stringify(data, null, 2) + "\n");
}

// Front matter mínimo: clave: valor, listas [a, b] y números. Suficiente y legible a mano.
export function parseFrontMatter(text) {
  const m = /^---\r?\n([\s\S]*?)\r?\n---\r?\n?/.exec(text);
  if (!m) return { data: {}, body: text };
  const data = {};
  for (const line of m[1].split(/\r?\n/)) {
    const kv = /^([A-Za-z_][\w-]*):\s*(.*)$/.exec(line);
    if (!kv) continue;
    let v = kv[2].trim();
    if (v.startsWith("[") && v.endsWith("]")) v = v.slice(1, -1).split(",").map((s) => unquote(s.trim())).filter(Boolean);
    else if (/^-?\d+(\.\d+)?$/.test(v)) v = Number(v);
    else v = unquote(v);
    data[kv[1]] = v;
  }
  return { data, body: text.slice(m[0].length) };
}

function unquote(s) {
  return /^(".*"|'.*')$/.test(s) ? s.slice(1, -1) : s;
}

export function serializeFrontMatter(data, body) {
  const fmt = (v) => Array.isArray(v) ? `[${v.map((x) => (/[,\[\]]/.test(x) ? `"${x}"` : x)).join(", ")}]` : typeof v === "string" && /^[\s"'[]|: |#/.test(v) ? `"${v.replace(/"/g, "'")}"` : String(v);
  const lines = Object.entries(data).filter(([, v]) => v !== undefined && v !== null && v !== "").map(([k, v]) => `${k}: ${fmt(v)}`);
  return `---\n${lines.join("\n")}\n---\n\n${String(body || "").trim()}\n`;
}

// Dimensiones de PNG, JPEG, WebP y GIF leyendo solo la cabecera.
export function imageSize(full) {
  let fd;
  try {
    fd = fs.openSync(full, "r");
    const buf = Buffer.alloc(65536);
    const n = fs.readSync(fd, buf, 0, buf.length, 0);
    const b = buf.subarray(0, n);
    if (b.readUInt32BE(0) === 0x89504e47) return { width: b.readUInt32BE(16), height: b.readUInt32BE(20) };
    if (b.toString("ascii", 0, 3) === "GIF") return { width: b.readUInt16LE(6), height: b.readUInt16LE(8) };
    if (b.toString("ascii", 0, 4) === "RIFF" && b.toString("ascii", 8, 12) === "WEBP") {
      const kind = b.toString("ascii", 12, 16);
      if (kind === "VP8X") return { width: 1 + b.readUIntLE(24, 3), height: 1 + b.readUIntLE(27, 3) };
      if (kind === "VP8L") { const v = b.readUInt32LE(21); return { width: 1 + (v & 0x3fff), height: 1 + ((v >> 14) & 0x3fff) }; }
      if (kind === "VP8 ") return { width: b.readUInt16LE(26) & 0x3fff, height: b.readUInt16LE(28) & 0x3fff };
    }
    if (b[0] === 0xff && b[1] === 0xd8) {
      let i = 2;
      while (i < b.length - 9) {
        if (b[i] !== 0xff) { i++; continue; }
        const marker = b[i + 1];
        const len = b.readUInt16BE(i + 2);
        if (marker >= 0xc0 && marker <= 0xcf && ![0xc4, 0xc8, 0xcc].includes(marker)) return { width: b.readUInt16BE(i + 7), height: b.readUInt16BE(i + 5) };
        i += 2 + len;
      }
    }
  } catch { /* archivo ilegible */ } finally {
    if (fd !== undefined) fs.closeSync(fd);
  }
  return null;
}

// Última modificación y autor según Git (null si el archivo aún no está en el historial).
export async function gitInfo(repo, rel) {
  const r = await repo.git(["log", "--follow", "--format=%h%x1f%an%x1f%aI%x1f%s", "--", rel]);
  const lines = r.stdout.trim().split("\n").filter(Boolean).map((l) => {
    const [short, author, date, subject] = l.split("\x1f");
    return { short, author, date, subject };
  });
  return { history: lines, created: lines[lines.length - 1] || null, updated: lines[0] || null, versions: lines.length };
}
