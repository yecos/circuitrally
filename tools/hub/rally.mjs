#!/usr/bin/env node
// Comandos de trabajo de Circuit Rally para personas y asistentes de IA (Linux y Windows).
// Uso: node tools/hub/rally.mjs COMANDO [opciones]
import path from "node:path";
import { REPO_FROM_HUB, loadConfig } from "./lib/config.mjs";
import { iniciar, actualizar, sincronizar, publicar, finalizar } from "./lib/workflows.mjs";
import { dashboard, activity } from "./lib/status.mjs";
import { detectGodot, launchGodot, listScenes, runTests } from "./lib/godot.mjs";
import { Repo } from "./lib/git.mjs";

const USAGE = `Circuit Rally — comandos de trabajo
  iniciar                         Identidad, respaldo de lo no guardado, novedades, Godot y tareas
  actualizar                      Descarga las novedades de develop sin publicar nada
  sincronizar ["mensaje"]         Guarda, integra, comprueba y publica en develop
  publicar ["mensaje"]            Igual que sincronizar, solo si tienes avances nuevos
  finalizar --resumen "texto" [--siguiente "texto"]
                                  Pruebas, resumen en studio/sesiones y publicación
  estado                          Rama, cambios, novedades y última sincronización
  actividad                       Últimos avances de ambos desarrolladores
  pruebas [suite...]              validate, presentation, gameplay, integration (sin nada: todas)
  juego | editor | art-studio | gameplay-lab | escena NOMBRE
  respaldo                        Guarda una copia local de lo no guardado sin tocar la carpeta
  hub                             Abre Circuit Rally Hub`;

const root = process.env.CIRCUITRALLY_ROOT ? path.resolve(process.env.CIRCUITRALLY_ROOT) : REPO_FROM_HUB;
const icons = { ok: "OK   ", warn: "AVISO", error: "ERROR" };

function printStep(s) {
  console.log(`${icons[s.status] || "     "} ${s.title}`);
  if (s.detail) console.log(s.detail.split("\n").map((l) => `      ${l}`).join("\n"));
}

function option(args, name) {
  const i = args.indexOf(name);
  return i === -1 ? undefined : args[i + 1];
}

async function main() {
  const [command, ...args] = process.argv.slice(2);
  const onStep = (s) => printStep(s);
  const finish = (r) => { console.log(`\n${r.ok ? "✔" : "✖"} ${r.message}`); process.exitCode = r.ok ? 0 : 1; };
  switch (command) {
    case "iniciar": return finish(await iniciar(root, { onStep }));
    case "actualizar": return finish(await actualizar(root, { onStep }));
    case "sincronizar": return finish(await sincronizar(root, { message: args.join(" "), onStep }));
    case "publicar": return finish(await publicar(root, { message: args.join(" "), onStep }));
    case "finalizar": {
      const summary = option(args, "--resumen");
      if (!summary) { console.error('Falta --resumen "qué hiciste en la sesión"'); process.exitCode = 2; return; }
      return finish(await finalizar(root, { summary, next: option(args, "--siguiente") || "", onStep }));
    }
    case "estado": {
      const d = await dashboard(root);
      console.log(`Desarrollador: ${d.developer.name} (${d.developer.login || "?"}) · ${d.developer.department}`);
      console.log(`GitHub: ${d.github?.message}`);
      console.log(`Rama: ${d.branch} · por descargar: ${d.behind} · por publicar: ${d.ahead}`);
      console.log(`Local: ${d.local?.short} ${d.local?.subject}`);
      console.log(`Remoto: ${d.remote?.short || "-"} ${d.remote?.subject || ""}`);
      console.log(`Archivos modificados: ${d.files.length}${d.files.length ? "\n" + d.files.slice(0, 30).map((f) => `  ${f.code} ${f.path}`).join("\n") : ""}`);
      console.log(`Última sincronización: ${d.lastSync || "nunca desde este equipo"}`);
      console.log(`Últimas pruebas: ${d.lastTests ? `${d.lastTests.ok ? "correctas" : "con fallos"} (${d.lastTests.date})` : "sin datos"}`);
      console.log(`CI de ${d.branch}: ${d.ci?.conclusion || d.ci?.status || d.ci?.error || "sin ejecuciones"}`);
      console.log(`Godot: ${d.godot.version || "no encontrado"}`);
      if (d.incomplete) console.log(`AVISO: hay ${d.incomplete} sin terminar`);
      return;
    }
    case "actividad": {
      const a = await activity(root);
      for (const m of a.members) {
        console.log(`== ${m.name} (${m.login}) — ${m.department}`);
        if (!m.commits.length) console.log("  Sin commits en los últimos 30 días");
        for (const c of m.commits) console.log(`  ${c.date.slice(0, 10)} ${c.short} ${c.subject}`);
      }
      if (a.coordination.length) {
        console.log("== Cambios que tocan carpetas del otro departamento");
        for (const c of a.coordination.slice(0, 10)) console.log(`  ${c.short} ${c.by} → ${c.owner}: ${c.files.join(", ")}`);
      }
      return;
    }
    case "pruebas": {
      const g = await detectGodot(loadConfig().godotPath);
      const t = await runTests(root, g.path, args);
      console.log(t.output);
      await new Repo(root).writeState({ lastTests: { ok: t.ok, passed: t.passed, failedCount: t.failedCount, failed: t.failed, suites: t.suites, date: t.date } });
      process.exitCode = t.ok ? 0 : 1;
      return;
    }
    case "juego": case "editor": case "art-studio": case "gameplay-lab": case "escena": {
      const g = await detectGodot(loadConfig().godotPath);
      const repo = new Repo(root);
      let scene = null;
      if (command === "art-studio") scene = "res://scenes/development/art_studio.tscn";
      if (command === "gameplay-lab") scene = "res://scenes/development/gameplay_lab.tscn";
      if (command === "escena") {
        const s = listScenes(root).find((x) => x.id === args[0]);
        if (!s) { console.error(`Escenas: ${listScenes(root).map((x) => x.id).join(", ")}`); process.exitCode = 2; return; }
        scene = s.path;
      }
      const r = launchGodot(g.path, root, await repo.stateDir(), { scene, editor: command === "editor" });
      console.log(`Abierto con ${g.path}. Registro: ${r.logFile}`);
      return;
    }
    case "respaldo": {
      const repo = new Repo(root);
      const s = await repo.exclusive("respaldo", () => repo.snapshot("manual"));
      console.log(s ? `Respaldo local ${s.ref} (${s.files} archivos). Recuperar: git checkout ${s.commit.slice(0, 10)} -- RUTA` : "No hay cambios sin guardar.");
      return;
    }
    case "hub": {
      await import("./hub.mjs");
      return;
    }
    default:
      console.log(USAGE);
      if (command && command !== "ayuda" && command !== "--help") process.exitCode = 2;
  }
}

main().catch((e) => { console.error(`ERROR: ${e.message}`); process.exitCode = 1; });
