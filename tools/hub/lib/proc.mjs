// Ejecución de procesos externos sin shell, igual en Linux y Windows.
import { spawn } from "node:child_process";
import fs from "node:fs";
import path from "node:path";

export const isWindows = process.platform === "win32";

// Busca un ejecutable en el PATH. En Windows prueba también .exe, .cmd y .bat.
export function which(name) {
  if (!name) return null;
  if (name.includes("/") || name.includes("\\")) return fs.existsSync(name) ? name : null;
  const exts = isWindows ? (process.env.PATHEXT || ".EXE;.CMD;.BAT").split(";").map((e) => e.toLowerCase()) : [""];
  const dirs = (process.env.PATH || "").split(path.delimiter).filter(Boolean);
  for (const dir of dirs) {
    for (const ext of isWindows ? ["", ...exts] : exts) {
      const full = path.join(dir, name + ext);
      try {
        const st = fs.statSync(full);
        if (st.isFile()) return full;
      } catch { /* no existe */ }
    }
  }
  return null;
}

// Los .cmd y .bat de Windows (npm, claude, codex) solo arrancan a través de cmd.exe.
function needsShell(file) {
  return isWindows && /\.(cmd|bat)$/i.test(file);
}

function quoteForCmd(arg) {
  return /[\s"&|<>^]/.test(arg) ? `"${String(arg).replace(/"/g, '""')}"` : arg;
}

// Ejecuta y espera. Nunca lanza: devuelve { code, stdout, stderr }.
export function run(cmd, args = [], { cwd, env, timeout = 120000, input } = {}) {
  return new Promise((resolve) => {
    const file = which(cmd) || cmd;
    const shell = needsShell(file);
    let child;
    try {
      child = shell
        ? spawn([quoteForCmd(file), ...args.map(quoteForCmd)].join(" "), { cwd, env: { ...process.env, ...env }, shell: true, windowsHide: true })
        : spawn(file, args, { cwd, env: { ...process.env, ...env }, windowsHide: true });
    } catch (err) {
      resolve({ code: 127, stdout: "", stderr: String(err.message || err) });
      return;
    }
    let stdout = "";
    let stderr = "";
    let done = false;
    const timer = timeout ? setTimeout(() => { if (!done) { stderr += `\nTiempo agotado (${Math.round(timeout / 1000)} s)`; child.kill(); } }, timeout) : null;
    child.stdout?.on("data", (d) => { stdout += d; });
    child.stderr?.on("data", (d) => { stderr += d; });
    child.on("error", (err) => {
      if (done) return;
      done = true;
      if (timer) clearTimeout(timer);
      resolve({ code: 127, stdout, stderr: stderr + String(err.message || err) });
    });
    child.on("close", (code) => {
      if (done) return;
      done = true;
      if (timer) clearTimeout(timer);
      resolve({ code: code ?? 1, stdout, stderr });
    });
    if (input !== undefined) child.stdin?.end(input);
    else child.stdin?.end();
  });
}

// Arranca un programa que sigue vivo cuando el Hub se cierra (Godot, terminales, Blender).
export function launchDetached(cmd, args = [], { cwd, env, logFile } = {}) {
  const file = which(cmd) || cmd;
  let out = "ignore";
  if (logFile) {
    fs.mkdirSync(path.dirname(logFile), { recursive: true });
    out = fs.openSync(logFile, "w");
  }
  const shell = needsShell(file);
  const child = shell
    ? spawn([quoteForCmd(file), ...args.map(quoteForCmd)].join(" "), { cwd, env: { ...process.env, ...env }, detached: true, stdio: ["ignore", out, out], shell: true })
    : spawn(file, args, { cwd, env: { ...process.env, ...env }, detached: true, stdio: ["ignore", out, out] });
  child.on("error", () => {});
  child.unref();
  return child;
}
