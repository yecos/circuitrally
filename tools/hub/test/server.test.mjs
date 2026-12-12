// El servidor del Hub solo atiende a su propia ventana: Host exacto, token por sesión y JSON.
import { test, before, after } from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import http from "node:http";
import { spawn } from "node:child_process";
import { fileURLToPath } from "node:url";

const hub = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..", "hub.mjs");
const port = 47000 + Math.floor(Math.random() * 900);
const config = fs.mkdtempSync(path.join(os.tmpdir(), "crhub-server-"));
let child;
let token;

function request(pathname, { method = "GET", headers = {}, body } = {}) {
  return new Promise((resolve, reject) => {
    const req = http.request({ host: "127.0.0.1", port, path: pathname, method, headers: { Host: `127.0.0.1:${port}`, ...headers } }, (res) => {
      let data = "";
      res.on("data", (c) => { data += c; });
      res.on("end", () => resolve({ status: res.statusCode, body: data, headers: res.headers }));
    });
    req.on("error", reject);
    if (body) req.end(body); else req.end();
  });
}

before(async () => {
  child = spawn(process.execPath, [hub, "--server", "--port", String(port)], { env: { ...process.env, CIRCUITRALLY_HUB_CONFIG: config, CIRCUITRALLY_HUB_LOGIN: "yecos" }, stdio: ["ignore", "pipe", "pipe"] });
  await new Promise((resolve, reject) => {
    const t = setTimeout(() => reject(new Error("El Hub no arrancó")), 15000);
    child.stdout.on("data", (d) => { if (String(d).includes("Circuit Rally Hub en")) { clearTimeout(t); resolve(); } });
  });
  const index = await request("/");
  token = index.body.match(/name="hub-token" content="([0-9a-f]+)"/)[1];
});

after(() => { child?.kill(); fs.rmSync(config, { recursive: true, force: true }); });

test("la página incluye un token de sesión y cabeceras de seguridad", async () => {
  assert.match(token, /^[0-9a-f]{48}$/);
  const index = await request("/");
  assert.match(index.headers["content-security-policy"], /default-src 'self'/);
  assert.equal(index.headers["x-frame-options"], "DENY");
});

test("sin token la API no responde", async () => {
  assert.equal((await request("/api/setup")).status, 401);
  assert.equal((await request("/api/ping")).status, 200);
});

test("otro Host (DNS rebinding) se rechaza aunque lleve token", async () => {
  const r = await request("/api/setup", { headers: { Host: "evil.example:80", "X-Hub-Token": token } });
  assert.equal(r.status, 403);
});

test("POST exige JSON: un formulario de otra web no puede lanzar operaciones", async () => {
  const r = await request("/api/op", { method: "POST", headers: { "X-Hub-Token": token, "Content-Type": "application/x-www-form-urlencoded" }, body: "name=sincronizar" });
  assert.equal(r.status, 415);
});

test("con token responde y no permite salir de la carpeta de la interfaz", async () => {
  const r = await request("/api/setup", { headers: { "X-Hub-Token": token } });
  assert.equal(r.status, 200);
  assert.equal(typeof JSON.parse(r.body).node, "string");
  assert.equal((await request("/../../hub.mjs")).status, 404);
  assert.equal((await request("/%2e%2e/lib/config.mjs")).status, 404);
});

test("la configuración valida las rutas", async () => {
  const r = await request("/api/config", { method: "POST", headers: { "X-Hub-Token": token, "Content-Type": "application/json" }, body: JSON.stringify({ projectPath: "/no/existe" }) });
  assert.equal(r.status, 400);
  const ok = await request("/api/config", { method: "POST", headers: { "X-Hub-Token": token, "Content-Type": "application/json" }, body: JSON.stringify({ fetchMinutes: 10 }) });
  assert.equal(JSON.parse(ok.body).fetchMinutes, 10);
});

test("/media exige el token y solo sirve imágenes y modelos del proyecto", async () => {
  const img = "assets/vehicles/gt_r1/reference.png";
  assert.equal((await request(`/media?path=${encodeURIComponent(img)}`)).status, 401);
  const ok = await request(`/media?path=${encodeURIComponent(img)}&t=${token}`);
  assert.equal(ok.status, 200);
  assert.equal(ok.headers["content-type"], "image/png");
  assert.match(ok.headers["content-security-policy"], /sandbox/);
  assert.equal((await request(`/media?path=project.godot&t=${token}`)).status, 404);
  assert.equal((await request(`/media?path=${encodeURIComponent("../../etc/passwd")}&t=${token}`)).status, 400);
  assert.equal((await request(`/media?path=${encodeURIComponent(".git/config")}&t=${token}`)).status, 400);
});

test("la API del estudio no sirve documentos fuera del proyecto", async () => {
  const h = { "X-Hub-Token": token };
  assert.equal((await request(`/api/studio/doc?path=${encodeURIComponent("../README.md")}`, { headers: h })).status, 400);
  assert.equal((await request(`/api/studio/doc?path=project.godot`, { headers: h })).status, 404);
  const doc = await request(`/api/studio/doc?path=README.md`, { headers: h });
  assert.equal(doc.status, 200);
  assert.match(JSON.parse(doc.body).text, /Circuit Rally/i);
});
