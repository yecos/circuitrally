// Studio Core: datos compartidos en studio/, validación, galería, assets y búsqueda.
import { test, before, after } from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { execFileSync } from "node:child_process";
import { Repo } from "../lib/git.mjs";
import { parseFrontMatter, serializeFrontMatter, safeRel, imageSize } from "../lib/studio/common.mjs";
import { listSections, saveSection, getSection, sectionAt } from "../lib/studio/gdd.mjs";
import { saveItem, listItems, importImage } from "../lib/studio/gallery.mjs";
import { glbStats, scanAssets, saveAssetMeta, importModel } from "../lib/studio/assets.mjs";
import { search, validate, saveProject, overview } from "../lib/studio/index.mjs";

let root;
let repo;
const git = (...a) => execFileSync("git", a, { cwd: root, env: { ...process.env, GIT_CONFIG_NOSYSTEM: "1" } }).toString();

// PNG mínimo válido de 3 × 2 píxeles.
function png(w, h, seed = 0) {
  const b = Buffer.alloc(33 + seed);
  Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]).copy(b, 0);
  b.writeUInt32BE(13, 8);
  b.write("IHDR", 12);
  b.writeUInt32BE(w, 16);
  b.writeUInt32BE(h, 20);
  return b;
}

// GLB con un triángulo indexado, dos materiales, una imagen incrustada y pivotes de rueda.
function glb() {
  const json = {
    asset: { version: "2.0", generator: "prueba" },
    meshes: [{ primitives: [{ attributes: { POSITION: 0 }, indices: 1 }, { attributes: { POSITION: 0 }, mode: 5 }] }],
    accessors: [{ count: 4 }, { count: 6 }],
    materials: [{ name: "Pintura" }, { name: "Cristal" }],
    images: [{ bufferView: 0, mimeType: "image/png" }],
    bufferViews: [{ byteLength: 1234 }],
    textures: [{ source: 0 }],
    nodes: [{ name: "Body" }, { name: "Wheel_FL" }, { name: "Wheel_FR" }, { name: "Wheel_RL" }, { name: "Wheel_RR" }],
  };
  let text = JSON.stringify(json);
  while (text.length % 4) text += " ";
  const chunk = Buffer.from(text);
  const head = Buffer.alloc(20);
  head.writeUInt32LE(0x46546c67, 0);
  head.writeUInt32LE(2, 4);
  head.writeUInt32LE(20 + chunk.length, 8);
  head.writeUInt32LE(chunk.length, 12);
  head.writeUInt32LE(0x4e4f534a, 16);
  return Buffer.concat([head, chunk]);
}

before(() => {
  root = fs.mkdtempSync(path.join(os.tmpdir(), "crhub-studio-"));
  git("init", "-q", "-b", "develop");
  git("config", "user.name", "Prueba");
  git("config", "user.email", "prueba@example.com");
  git("config", "core.autocrlf", "false");
  fs.writeFileSync(path.join(root, "project.godot"), "");
  fs.mkdirSync(path.join(root, "docs"));
  fs.writeFileSync(path.join(root, "docs/FISICA.md"), "# Física\n\nEl coche pesa 1160 kg.\n");
  fs.mkdirSync(path.join(root, "assets/vehicles/gt_r9"), { recursive: true });
  fs.writeFileSync(path.join(root, "assets/vehicles/gt_r9/gt_r9_lod0.glb"), glb());
  fs.writeFileSync(path.join(root, "assets/vehicles/gt_r9/gt_r9_lod1.glb"), glb());
  fs.writeFileSync(path.join(root, "assets/vehicles/gt_r9/reference.png"), png(3, 2));
  fs.mkdirSync(path.join(root, "presentation"));
  fs.writeFileSync(path.join(root, "presentation/car.gd"), 'var path := "res://assets/vehicles/gt_r%d/gt_r%d_lod%d.glb" % [a, a, l]\n');
  git("add", "-A");
  git("commit", "-qm", "base");
  repo = new Repo(root);
});

after(() => fs.rmSync(root, { recursive: true, force: true }));

test("el front matter se lee y se escribe sin perder datos", () => {
  const text = serializeFrontMatter({ id: "x", titulo: "Título: con dos puntos", orden: 3, etiquetas: ["a", "b"] }, "Cuerpo");
  const { data, body } = parseFrontMatter(text);
  assert.equal(data.titulo, "Título: con dos puntos");
  assert.equal(data.orden, 3);
  assert.deepEqual(data.etiquetas, ["a", "b"]);
  assert.equal(body.trim(), "Cuerpo");
});

test("las rutas no pueden salir del proyecto ni entrar en .git", () => {
  assert.throws(() => safeRel(root, "../fuera.md"));
  assert.throws(() => safeRel(root, ".git/config"));
  assert.throws(() => safeRel(root, "a/../../b"));
  assert.equal(safeRel(root, "docs\\FISICA.md").rel, "docs/FISICA.md");
});

test("las dimensiones de una imagen se leen de la cabecera", () => {
  assert.deepEqual(imageSize(path.join(root, "assets/vehicles/gt_r9/reference.png")), { width: 3, height: 2 });
});

test("una sección del GDD se crea, enlaza documentos y guarda historial", async () => {
  assert.throws(() => saveSection(root, null, { titulo: "" }), /título/);
  assert.throws(() => saveSection(root, null, { titulo: "X", estado: "inventado" }), /Estado/);
  assert.throws(() => saveSection(root, null, { titulo: "X", fuentes: ["../secreto.md"] }), /Ruta/);
  const r = saveSection(root, null, { titulo: "Físicas", categoria: "Jugabilidad", body: "Pendiente de definir.", fuentes: ["docs/FISICA.md"] });
  assert.equal(r.id, "fisicas");
  assert.throws(() => saveSection(root, null, { titulo: "Físicas" }), /Ya existe/);
  git("add", "-A");
  git("commit", "-qm", "GDD: físicas");
  saveSection(root, "fisicas", { titulo: "Físicas", body: "Masa de 1160 kg." });
  git("commit", "-qam", "GDD: masa");
  const s = await getSection(root, repo, "fisicas");
  assert.equal(s.categoria, "Jugabilidad");
  assert.equal(s.sources[0].exists, true);
  assert.match(s.sources[0].text, /1160/);
  assert.equal(s.history.length, 2);
  const old = await sectionAt(root, repo, "fisicas", s.history[1].short);
  assert.match(old.body, /Pendiente/);
  assert.equal(listSections(root)[0].id, "fisicas");
});

test("la galería impide presentar una imagen de IA como captura del juego", () => {
  assert.throws(() => saveItem(root, null, { titulo: "Falsa", tipo: "captura", herramienta: "Higgsfield", archivo: "assets/vehicles/gt_r9/reference.png" }), /IA/);
  assert.throws(() => saveItem(root, null, { titulo: "Sin archivo", archivo: "no/existe.png" }), /No existe/);
  const r = saveItem(root, null, { titulo: "Referencia GT-R9", tipo: "concepto", herramienta: "Higgsfield", archivo: "assets/vehicles/gt_r9/reference.png" });
  const item = listItems(root).find((i) => i.id === r.id);
  assert.equal(item.ia, true);
  assert.deepEqual(item.dimensiones, { width: 3, height: 2 });
  assert.equal(item.estado, "Referencia");
});

test("importar una imagen que ya está en el proyecto no la duplica", async () => {
  const same = fs.readFileSync(path.join(root, "assets/vehicles/gt_r9/reference.png")).toString("base64");
  const r1 = await importImage(root, repo, { name: "copia.png", data: same });
  assert.equal(r1.archivo, "assets/vehicles/gt_r9/reference.png");
  assert.equal(r1.duplicate, true);
  const r2 = await importImage(root, repo, { name: "Nueva Imagen.png", data: png(5, 4, 7).toString("base64"), meta: { tipo: "referencia" } });
  assert.match(r2.archivo, /^studio\/galeria\/media\/\d{4}\/nueva-imagen-[0-9a-f]{8}\.png$/);
  assert.equal(r2.duplicate, false);
  await assert.rejects(importImage(root, repo, { name: "x.exe", data: "AAAA" }), /Solo se admiten/);
});

test("el catálogo lee la geometría del GLB y agrupa los LOD", async () => {
  const st = glbStats(path.join(root, "assets/vehicles/gt_r9/gt_r9_lod0.glb"));
  assert.equal(st.triangles, 2 + 2); // 6 índices = 2 triángulos; tira de 4 vértices = 2
  assert.equal(st.vertices, 8);
  assert.deepEqual(st.materials, ["Pintura", "Cristal"]);
  assert.equal(st.embeddedImageBytes, 1234);
  assert.equal(st.wheelPivots.length, 4);
  const assets = await scanAssets(root, repo);
  assert.equal(assets.length, 1);
  const a = assets[0];
  assert.equal(a.lods.length, 2);
  assert.equal(a.categoria, "Vehículos");
  assert.equal(a.portada, "assets/vehicles/gt_r9/reference.png");
  assert.equal(a.usos[0].file, "presentation/car.gd");
  assert.equal(a.licencia, "");
  saveAssetMeta(root, a.id, { estado: "Pruebas", licencia: "CC0" });
  assert.throws(() => saveAssetMeta(root, a.id, { estado: "Inventado" }), /Estado/);
  const again = (await scanAssets(root, repo))[0];
  assert.equal(again.estado, "Pruebas");
  assert.equal(again.licencia, "CC0");
});

test("importar un modelo valida el formato y evita duplicados", async () => {
  await assert.rejects(importModel(root, repo, { name: "malo.glb", data: Buffer.from("no es un glb, no es un glb").toString("base64") }), /GLB válido/);
  const dup = await importModel(root, repo, { name: "otro.glb", data: glb().toString("base64") });
  assert.equal(dup.duplicate, true);
});

test("búsqueda global y validación usan los datos reales", async () => {
  saveProject(root, { nombre: "Prueba", portada: "assets/vehicles/gt_r9/reference.png" });
  assert.throws(() => saveProject(root, { portada: "no/existe.png" }), /No existe/);
  const res = await search(root, repo, "1160");
  assert.ok(res.some((r) => r.type === "gdd" && r.id === "fisicas"));
  assert.ok(res.some((r) => r.type === "doc" && r.id === "docs/FISICA.md"));
  assert.ok(!res.some((r) => /^id:|fuentes:/.test(r.snippet)), "el fragmento no incluye el encabezado");
  assert.equal((await search(root, repo, "x")).length, 0);
  fs.writeFileSync(path.join(root, "studio/galeria/roto.json"), "{");
  const v = await validate(root, repo);
  assert.ok(v.issues.some((i) => i.level === "error" && /roto/.test(i.where)));
  assert.ok(v.unpublished > 0);
  fs.rmSync(path.join(root, "studio/galeria/roto.json"));
  const o = await overview(root, repo);
  assert.equal(o.project.nombre, "Prueba");
  assert.equal(o.assets.total, 1);
  assert.equal(o.gdd.total, 1);
});
