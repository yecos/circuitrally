// Revisa los archivos que se van a publicar: secretos, temporales y archivos demasiado grandes.
import fs from "node:fs";
import path from "node:path";

export const LIMITS = { warnBytes: 20 * 1024 * 1024, blockBytes: 50 * 1024 * 1024 };

const SECRET_NAMES = [
  /(^|\/)\.env(\..+)?$/i, /\.pem$/i, /\.key$/i, /\.p12$/i, /\.pfx$/i, /(^|\/)id_(rsa|ed25519|ecdsa)(\.pub)?$/i,
  /(^|\/)credentials(\.json)?$/i, /(^|\/)\.netrc$/i, /(^|\/)\.npmrc$/i, /\.keystore$/i, /\.jks$/i,
];
const SECRET_CONTENT = [
  [/gh[pousr]_[A-Za-z0-9]{36,}/, "token de GitHub"],
  [/github_pat_[A-Za-z0-9_]{40,}/, "token de GitHub"],
  [/sk-ant-[A-Za-z0-9_-]{20,}/, "clave de Anthropic"],
  [/sk-(proj-)?[A-Za-z0-9_-]{32,}/, "clave de OpenAI"],
  [/AKIA[0-9A-Z]{16}/, "clave de AWS"],
  [/xox[baprs]-[A-Za-z0-9-]{10,}/, "token de Slack"],
  [/-----BEGIN (RSA |OPENSSH |EC |DSA |PGP )?PRIVATE KEY-----/, "clave privada"],
];
const TEMP_PATTERNS = [
  /(^|\/)\.godot\//, /(^|\/)builds?\//, /(^|\/)exports\//, /\.tmp$/i, /\.bak$/i, /~$/, /\.swp$/i,
  /(^|\/)\.DS_Store$/, /(^|\/)Thumbs\.db$/i, /\.blend[0-9]+$/i, /(^|\/)node_modules\//, /\.log$/i,
  /(^|\/)__pycache__\//, /\.pyc$/i, /(^|\/)\.import\/$/, /(^|\/)mono_crash\./,
];
const BINARY_EXT = /\.(glb|gltf|bin|png|jpe?g|webp|exr|hdr|tga|psd|blend|fbx|obj|wav|ogg|mp3|mp4|webm|ttf|otf|zip|exe|pck|ktx2?|dds)$/i;
// Los .log del propio juego que sí se versionan por diseño (ninguno hoy) se añadirían aquí.
const TEMP_ALLOW = [];

export function isBinaryPath(p) { return BINARY_EXT.test(p); }

// files: [{ path, untracked, code }] relativo a root. Solo se revisan los que existen (no los borrados).
export function scanFiles(root, files) {
  const problems = [];
  const warnings = [];
  for (const f of files) {
    const rel = f.path.replace(/\\/g, "/");
    const full = path.join(root, rel);
    let st;
    try { st = fs.statSync(full); } catch { continue; } // borrado
    if (st.isDirectory()) continue;
    if (SECRET_NAMES.some((re) => re.test(rel)) && !/\.example$/i.test(rel)) {
      problems.push({ file: rel, kind: "secreto", message: "Parece un archivo de credenciales" });
      continue;
    }
    if (TEMP_PATTERNS.some((re) => re.test(rel)) && !TEMP_ALLOW.includes(rel)) {
      problems.push({ file: rel, kind: "temporal", message: "Archivo temporal, de caché o compilación" });
      continue;
    }
    if (st.size >= LIMITS.blockBytes) {
      problems.push({ file: rel, kind: "grande", message: `Pesa ${mb(st.size)}; el límite del Hub es ${mb(LIMITS.blockBytes)} (GitHub rechaza más de 100 MB)` });
      continue;
    }
    if (st.size >= LIMITS.warnBytes) warnings.push({ file: rel, kind: "grande", message: `Pesa ${mb(st.size)}: cada versión queda para siempre en el historial` });
    if (!BINARY_EXT.test(rel) && st.size < 2 * 1024 * 1024) {
      let text = "";
      try { text = fs.readFileSync(full, "utf8"); } catch { continue; }
      if (text.includes("\0")) continue;
      for (const [re, what] of SECRET_CONTENT) {
        if (re.test(text)) { problems.push({ file: rel, kind: "secreto", message: `Contiene lo que parece un ${what}` }); break; }
      }
    }
  }
  return { problems, warnings };
}

function mb(n) { return `${(n / 1024 / 1024).toFixed(1)} MB`; }

// Espacio libre en el disco del proyecto (null si el sistema no lo informa).
export function freeSpace(dir) {
  try {
    const s = fs.statfsSync(dir);
    return s.bavail * s.bsize;
  } catch { return null; }
}
