// Pruebas de sincronización y conflictos con dos copias de un repositorio temporal.
// Ejecutar: node --test tools/hub/test/
import { test, before, after } from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { execFileSync } from "node:child_process";
import { fileURLToPath } from "node:url";

const tmp = fs.mkdtempSync(path.join(os.tmpdir(), "crhub-test-"));
process.env.CIRCUITRALLY_HUB_CONFIG = path.join(tmp, "config");
process.env.CIRCUITRALLY_HUB_LOGIN = "yecos";
process.env.GIT_CONFIG_NOSYSTEM = "1";
// Finales de línea idénticos en Windows y Linux para comparar contenidos.
process.env.GIT_CONFIG_COUNT = "1";
process.env.GIT_CONFIG_KEY_0 = "core.autocrlf";
process.env.GIT_CONFIG_VALUE_0 = "false";

const { actualizar, sincronizar, publicar } = await import("../lib/workflows.mjs");
const { Repo } = await import("../lib/git.mjs");

const hubDir = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const remote = path.join(tmp, "remote.git");
const A = path.join(tmp, "mateo");
const B = path.join(tmp, "niyes");

function git(cwd, ...args) {
  return execFileSync("git", args, { cwd, encoding: "utf8", stdio: ["ignore", "pipe", "pipe"] }).trim();
}
function write(dir, file, text) {
  fs.mkdirSync(path.dirname(path.join(dir, file)), { recursive: true });
  fs.writeFileSync(path.join(dir, file), text);
}
function read(dir, file) { return fs.readFileSync(path.join(dir, file), "utf8"); }
function identityFor(dir, name) {
  git(dir, "config", "user.name", name);
  git(dir, "config", "user.email", `${name.toLowerCase()}@example.com`);
}
const opts = { skipChecks: true };

before(() => {
  execFileSync("git", ["init", "--bare", "-b", "develop", remote]);
  execFileSync("git", ["clone", "-q", remote, A]);
  identityFor(A, "Mateo");
  git(A, "switch", "-q", "-c", "develop");
  write(A, "tools/hub/team.json", fs.readFileSync(path.join(hubDir, "team.json"), "utf8"));
  write(A, "README.md", "Circuit Rally\nlínea 2\nlínea 3\n");
  write(A, "assets/coche.glb", Buffer.from([0, 1, 2, 3]).toString("latin1"));
  git(A, "add", "-A");
  git(A, "commit", "-qm", "Inicio");
  git(A, "push", "-q", "-u", "origin", "develop");
  execFileSync("git", ["clone", "-q", "-b", "develop", remote, B]);
  identityFor(B, "Niyes");
});

after(() => fs.rmSync(tmp, { recursive: true, force: true }));

test("publicar y actualizar entre los dos equipos", async () => {
  write(A, "presentation/luz.gd", "extends Node\n");
  const r = await sincronizar(A, { ...opts, message: "Añadir luz" });
  assert.equal(r.ok, true, r.message);
  assert.equal(git(remote, "log", "-1", "--format=%s", "develop"), "Añadir luz");
  const u = await actualizar(B);
  assert.equal(u.ok, true, u.message);
  assert.ok(fs.existsSync(path.join(B, "presentation/luz.gd")));
});

test("cambios en archivos distintos se integran sin intervención", async () => {
  write(A, "presentation/cielo.gd", "extends Node\n");
  assert.equal((await sincronizar(A, opts)).ok, true);
  write(B, "gameplay/motor.gd", "extends Node\n");
  const r = await sincronizar(B, { ...opts, message: "Motor" });
  assert.equal(r.ok, true, r.message);
  assert.ok(fs.existsSync(path.join(B, "presentation/cielo.gd")));
  assert.equal(git(B, "status", "--porcelain"), "");
  assert.equal(git(B, "rev-parse", "HEAD"), git(remote, "rev-parse", "develop"));
});

test("un conflicto no pierde trabajo y deja una rama de rescate", async () => {
  await actualizar(A);
  write(A, "README.md", "Circuit Rally\nversión de Mateo\nlínea 3\n");
  assert.equal((await sincronizar(A, opts)).ok, true);
  write(B, "README.md", "Circuit Rally\nversión de Niyes\nlínea 3\n");
  const r = await sincronizar(B, { ...opts, message: "Cambio de Niyes" });
  assert.equal(r.ok, false);
  assert.match(r.steps.map((s) => s.detail).join("\n"), /README\.md/);
  // El trabajo de B sigue en su carpeta y en su último commit; no hay fusión a medias.
  assert.equal(read(B, "README.md"), "Circuit Rally\nversión de Niyes\nlínea 3\n");
  assert.equal(git(B, "log", "-1", "--format=%s"), "Cambio de Niyes");
  assert.equal(fs.existsSync(path.join(B, ".git", "MERGE_HEAD")), false);
  const rescue = git(remote, "for-each-ref", "--format=%(refname:short)", "refs/heads/rescate/");
  assert.match(rescue, /^rescate\/yecos\//);
  assert.equal(git(remote, "log", "-1", "--format=%s", rescue.split("\n")[0]), "Cambio de Niyes");
  // develop en GitHub conserva la versión de Mateo: nada se sobrescribió.
  assert.match(git(remote, "show", "develop:README.md"), /versión de Mateo/);
  // Resolución manual y nueva sincronización.
  try { git(B, "merge", "origin/develop"); } catch { /* conflicto esperado */ }
  write(B, "README.md", "Circuit Rally\nversión de Mateo y Niyes\nlínea 3\n");
  git(B, "add", "README.md");
  git(B, "commit", "-qm", "Resolver conflicto del README");
  const again = await sincronizar(B, opts);
  assert.equal(again.ok, true, again.message);
  assert.match(git(remote, "show", "develop:README.md"), /Mateo y Niyes/);
});

test("los conflictos en binarios se señalan como tales", async () => {
  await actualizar(A);
  await actualizar(B);
  write(A, "assets/coche.glb", "binario A\0");
  assert.equal((await sincronizar(A, opts)).ok, true);
  write(B, "assets/coche.glb", "binario B\0");
  const r = await sincronizar(B, opts);
  assert.equal(r.ok, false);
  assert.match(r.steps.map((s) => s.detail).join("\n"), /binarios[^\n]*coche\.glb/);
  assert.equal(read(B, "assets/coche.glb"), "binario B\0");
  // Se resuelve quedándose con la versión publicada de Mateo, con el commit de B guardado en rescate.
  try { git(B, "merge", "origin/develop"); } catch { /* conflicto esperado */ }
  git(B, "checkout", "--theirs", "assets/coche.glb");
  git(B, "add", "assets/coche.glb");
  git(B, "commit", "-qm", "Elegir el modelo de Mateo");
  assert.equal((await sincronizar(B, opts)).ok, true);
});

test("no se publican secretos ni temporales, y no se guarda nada", async () => {
  const head = git(B, "rev-parse", "HEAD");
  write(B, ".env", "CLAVE=1\n");
  let r = await sincronizar(B, opts);
  assert.equal(r.ok, false);
  assert.match(r.message, /no se deben publicar/);
  assert.equal(git(B, "rev-parse", "HEAD"), head);
  fs.rmSync(path.join(B, ".env"));
  write(B, "core/config.gd", `var t = "ghp_${"a".repeat(36)}"\n`);
  r = await sincronizar(B, opts);
  assert.equal(r.ok, false);
  assert.match(r.steps.map((s) => s.detail).join("\n"), /token de GitHub/);
  fs.rmSync(path.join(B, "core/config.gd"));
  write(B, "presentation/escena.tmp", "x");
  r = await sincronizar(B, opts);
  assert.equal(r.ok, false);
  fs.rmSync(path.join(B, "presentation/escena.tmp"));
  assert.equal(git(B, "rev-parse", "HEAD"), head);
});

test("actualizar con cambios locales en los mismos archivos se detiene sin tocar nada", async () => {
  await actualizar(A);
  await actualizar(B);
  write(A, "presentation/luz.gd", "extends Node3D\n");
  assert.equal((await sincronizar(A, opts)).ok, true);
  write(B, "presentation/luz.gd", "extends Node # trabajo sin guardar\n");
  const r = await actualizar(B);
  assert.equal(r.ok, false);
  assert.equal(read(B, "presentation/luz.gd"), "extends Node # trabajo sin guardar\n");
  const snaps = await new Repo(B).listSnapshots();
  assert.ok(snaps.length >= 1, "debe existir un respaldo local");
  assert.equal(git(B, "show", `${snaps[0].ref}:presentation/luz.gd`), "extends Node # trabajo sin guardar");
  // SINCRONIZAR lo guarda y detecta el conflicto con la versión de A sin perderlo.
  const s = await sincronizar(B, opts);
  assert.equal(s.ok, false);
  assert.equal(read(B, "presentation/luz.gd"), "extends Node # trabajo sin guardar\n");
  try { git(B, "merge", "origin/develop"); } catch { /* conflicto esperado */ }
  write(B, "presentation/luz.gd", "extends Node3D\n");
  git(B, "add", "-A");
  git(B, "commit", "-qm", "Resolver luz");
  assert.equal((await sincronizar(B, opts)).ok, true);
});

test("operaciones de Git a medio terminar bloquean la sincronización", async () => {
  fs.writeFileSync(path.join(B, ".git", "MERGE_HEAD"), git(B, "rev-parse", "HEAD") + "\n");
  const r = await sincronizar(B, opts);
  assert.equal(r.ok, false);
  assert.match(r.message, /fusión/);
  fs.rmSync(path.join(B, ".git", "MERGE_HEAD"));
});

test("dos operaciones a la vez: la segunda espera o se rechaza, nunca se mezclan", async () => {
  const lock = path.join(B, ".git", "circuitrally-hub.lock");
  fs.writeFileSync(lock, JSON.stringify({ pid: process.ppid, label: "otra copia del Hub", since: "ahora" }));
  const r = await sincronizar(B, opts);
  assert.equal(r.ok, false);
  assert.match(r.message, /Otra operación del Hub/);
  fs.rmSync(lock);
  // Un bloqueo de un proceso que ya no existe se considera abandonado.
  fs.writeFileSync(lock, JSON.stringify({ pid: 999999, label: "proceso cerrado" }));
  assert.equal((await sincronizar(B, opts)).ok, true);
  // En el mismo proceso, las operaciones se encolan.
  const [x, y] = await Promise.all([actualizar(B), actualizar(B)]);
  assert.equal(x.ok && y.ok, true);
});

test("si el otro publica durante la sincronización, se reintenta sin sobrescribir", async () => {
  await actualizar(A);
  await actualizar(B);
  // Un hook pre-push en B hace que A publique justo antes del primer intento de B.
  const hook = path.join(B, ".git", "hooks", "pre-push");
  const flag = path.join(tmp, "hook-done");
  fs.writeFileSync(hook, `#!/bin/sh\nif [ ! -f "${flag}" ]; then touch "${flag}"; cd "${A}" && echo carrera > carrera.txt && git add carrera.txt && git commit -qm "Carrera de Mateo" && git push -q origin develop; fi\nexit 0\n`);
  fs.chmodSync(hook, 0o755);
  write(B, "gameplay/frenos.gd", "extends Node\n");
  const r = await sincronizar(B, { ...opts, message: "Frenos" });
  fs.rmSync(hook);
  if (process.platform === "win32") return; // los hooks sh dependen de Git Bash
  assert.equal(r.ok, true, r.message);
  const log = git(remote, "log", "--format=%s", "develop", "-n", "5");
  assert.match(log, /Carrera de Mateo/);
  assert.match(log, /Frenos/);
});

test("publicar sin avances no hace nada y main está vetada", async () => {
  await actualizar(B);
  const r = await publicar(B, opts);
  assert.equal(r.ok, true);
  assert.match(r.message, /No tienes avances/);
  git(B, "switch", "-q", "-c", "main");
  const m = await sincronizar(B, opts);
  assert.equal(m.ok, false);
  assert.match(m.message, /main/);
  git(B, "switch", "-q", "develop");
});
