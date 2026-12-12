// Registro de sesiones y títulos de commit.
import { test } from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { appendSession, parseSessions, sessionsFile } from "../lib/context.mjs";
import { commitTitle } from "../lib/workflows.mjs";

test("las sesiones se añaden arriba y se pueden leer", () => {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), "crhub-ctx-"));
  const member = { login: "niyes112", name: "Niyes112" };
  appendSession(root, member, { summary: "Primera sesión", files: [{ path: "gameplay/vehicles/a.gd" }, { path: "gameplay/b.gd" }], date: new Date(2026, 11, 10, 9, 5) });
  appendSession(root, member, { summary: "Segunda sesión", next: "Probar frenos", tests: { ok: true, passed: 5, failedCount: 0, suites: ["gameplay"] }, date: new Date(2026, 11, 11, 18, 30) });
  const entries = parseSessions(fs.readFileSync(sessionsFile(root, "niyes112"), "utf8"));
  assert.equal(entries.length, 2);
  assert.match(entries[0].title, /^2026-12-11 18:30 \(UTC[+-]\d\d/);
  assert.match(entries[0].body, /Segunda sesión[\s\S]*Pruebas: correctas[\s\S]*Siguiente: Probar frenos/);
  assert.match(entries[1].body, /Áreas: gameplay\/vehicles \(1\), gameplay \(1\)/);
  assert.throws(() => appendSession(root, member, { summary: "  " }));
  assert.throws(() => sessionsFile(root, "../fuera"));
  fs.rmSync(root, { recursive: true, force: true });
});

test("el título del commit es la primera frase, sin cortar palabras", () => {
  assert.equal(commitTitle("Arreglar frenos. Además, ajustes."), "Arreglar frenos");
  const long = commitTitle("palabra ".repeat(20));
  assert.ok(long.length <= 73 && long.endsWith("…") && !long.includes("palab…"));
});
