// Circuit Rally Hub — interfaz. Todo dato viene del servidor local; nada es decorativo.
const TOKEN = document.querySelector('meta[name="hub-token"]').content;
const $ = (s, el = document) => el.querySelector(s);
const $$ = (s, el = document) => [...el.querySelectorAll(s)];
const esc = (v) => String(v ?? "").replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));
const state = { dash: null, view: "panel", lastBehind: 0, polling: null, tasks: null };

async function api(path, body) {
  const res = await fetch(path, {
    method: body === undefined ? "GET" : "POST",
    headers: { "X-Hub-Token": TOKEN, ...(body === undefined ? {} : { "Content-Type": "application/json" }) },
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  const data = await res.json().catch(() => ({}));
  if (!res.ok) { const e = new Error(data.error || `Error ${res.status}`); e.status = res.status; throw e; }
  return data;
}

function toast(msg) {
  const t = $("#toast");
  t.textContent = msg;
  t.classList.add("show");
  clearTimeout(t._h);
  t._h = setTimeout(() => t.classList.remove("show"), 2600);
}

function ago(iso) {
  if (!iso) return "nunca";
  const s = (Date.now() - new Date(iso)) / 1000;
  if (s < 60) return "hace un momento";
  if (s < 3600) return `hace ${Math.round(s / 60)} min`;
  if (s < 86400) return `hace ${Math.round(s / 3600)} h`;
  return new Date(iso).toLocaleString("es", { dateStyle: "medium", timeStyle: "short" });
}
const fmtDate = (iso) => (iso ? new Date(iso).toLocaleDateString("es", { day: "2-digit", month: "short" }) : "");

// ---------- Navegación ----------
function show(view) {
  state.view = view;
  $$("#nav a").forEach((a) => a.classList.toggle("active", a.dataset.view === view));
  $$(".view").forEach((v) => v.classList.toggle("active", v.id === `view-${view}`));
  if (location.hash !== `#${view}`) history.replaceState(null, "", `#${view}`);
  ({ panel: loadDashboard, actividad: loadActivity, tareas: loadTasks, asistentes: loadContext, godot: loadGodot, config: loadConfig }[view] || (() => {}))();
}
$$("#nav a").forEach((a) => a.addEventListener("click", (e) => { e.preventDefault(); show(a.dataset.view); }));
document.addEventListener("keydown", (e) => {
  if (e.target.closest("input, textarea, select, dialog")) return;
  const views = ["panel", "actividad", "tareas", "asistentes", "godot", "config"];
  if (/^[1-6]$/.test(e.key) && !e.ctrlKey && !e.metaKey && !e.altKey) show(views[Number(e.key) - 1]);
  if (e.key === "r" && !e.ctrlKey && !e.metaKey) { loadDashboard(); toast("Estado actualizado"); }
  if (e.key === "g" && !e.ctrlKey && !e.metaKey) launch({ target: "game" });
});

// ---------- Panel ----------
function setChip(el, text, cls) { el.textContent = text; el.className = `chip ${cls || ""}`; }

async function loadDashboard() {
  let d;
  try { d = await api("/api/dashboard"); } catch (e) {
    if (e.status === 428) { show("config"); renderAlerts([{ cls: "warn", text: "Elige la carpeta de Circuit Rally o clona el repositorio para empezar." }]); return; }
    renderAlerts([{ cls: "bad", text: e.message }]);
    return;
  }
  state.dash = d;
  $("#devName").textContent = d.developer.name;
  $("#devDept").textContent = d.developer.department;
  setChip($("#chipGithub"), d.github?.ok ? "GitHub conectado" : "GitHub sin conexión", d.github?.ok ? "ok" : "bad");
  setChip($("#chipBranch"), `Rama ${d.branch || "—"}`, d.branch === d.developBranch ? "ok" : "warn");
  const ci = d.ci;
  const ciText = !ci ? "CI sin ejecuciones" : ci.error ? "CI no disponible" : ci.status !== "completed" ? "CI en curso" : ci.conclusion === "success" ? "CI correcta" : `CI ${ci.conclusion}`;
  setChip($("#chipCi"), ciText, ci?.conclusion === "success" ? "ok" : ci?.conclusion && ci.conclusion !== "success" ? "bad" : "warn");

  const parts = [];
  if (d.behind) parts.push(`${d.behind} novedades por descargar`);
  if (d.ahead) parts.push(`${d.ahead} commits por publicar`);
  if (d.files.length) parts.push(`${d.files.length} archivos sin guardar`);
  $("#heroLine").textContent = parts.length ? parts.join(" · ") : "Todo al día con GitHub.";

  const num = (n) => `<span class="num ${n ? "up" : "zero"}">${n}</span>`;
  const testsTxt = d.lastTests ? `${d.lastTests.ok ? '<span class="tests-ok">correctas</span>' : '<span class="tests-bad">con fallos</span>'} · ${ago(d.lastTests.date)}` : '<span class="muted">sin pruebas desde este equipo</span>';
  $("#telemetry").innerHTML = `
    <dt>Rama</dt><dd>${esc(d.branch || "(sin rama)")}</dd>
    <dt>Último commit local</dt><dd><code>${esc(d.local?.short)}</code> ${esc(d.local?.subject)} <span class="muted">· ${esc(d.local?.author)} · ${ago(d.local?.date)}</span></dd>
    <dt>Último commit remoto</dt><dd>${d.remote ? `<code>${esc(d.remote.short)}</code> ${esc(d.remote.subject)} <span class="muted">· ${esc(d.remote.author)} · ${ago(d.remote.date)}</span>` : '<span class="muted">la rama no existe en GitHub</span>'}</dd>
    <dt>Por descargar</dt><dd>${num(d.behind)}</dd>
    <dt>Por publicar</dt><dd>${num(d.ahead)}</dd>
    <dt>Última sincronización</dt><dd>${ago(d.lastSync)}</dd>
    <dt>Última consulta</dt><dd>${ago(d.news?.checked || d.lastFetch)}</dd>
    <dt>Pruebas</dt><dd>${testsTxt}</dd>
    <dt>Godot</dt><dd>${d.godot.version ? esc(d.godot.version) + (d.godot.matches ? "" : ' <span class="tests-bad">(el proyecto usa 4.7.2)</span>') : '<span class="tests-bad">no encontrado</span>'}</dd>
    <dt>Proyecto</dt><dd><code>${esc(d.project.root)}</code></dd>`;
  $("#filesCount").textContent = d.files.length || "";
  $("#filesList").innerHTML = d.files.length
    ? d.files.slice(0, 200).map((f) => `<li class="${f.conflict ? "conflict" : ""}"><i>${esc(f.code.trim() || "M")}</i>${esc(f.path)}</li>`).join("")
    : '<li class="muted" style="font-family:var(--font)">Sin cambios sin guardar</li>';
  $("#testsBox").innerHTML = d.lastTests
    ? `<p>${d.lastTests.ok ? '<span class="tests-ok">✓ Correctas</span>' : '<span class="tests-bad">✕ Con fallos</span>'} — ${d.lastTests.passed} correctas, ${d.lastTests.failedCount} fallidas <span class="muted">(${esc(d.lastTests.suites.join(", "))}, ${ago(d.lastTests.date)})</span></p>${d.lastTests.failed?.length ? `<ul class="plain">${d.lastTests.failed.map((f) => `<li class="errorline">${esc(f)}</li>`).join("")}</ul>` : ""}`
    : '<p class="muted">Todavía no se han ejecutado pruebas desde este equipo.</p>';

  const alerts = [];
  if (d.incomplete) alerts.push({ cls: "bad", text: `Hay ${d.incomplete} sin terminar en la carpeta. Termínala o cancélala con Git; el Hub no sincroniza hasta entonces.` });
  if (d.files.some((f) => f.conflict)) alerts.push({ cls: "bad", text: "Hay archivos en conflicto. Resuélvelos (o pide a un asistente SINCRONIZAR) antes de continuar." });
  if (!d.developer.known) alerts.push({ cls: "warn", text: d.developer.error || `La cuenta ${d.developer.login} no está en tools/hub/team.json.` });
  if (d.branch === "main") alerts.push({ cls: "bad", text: "Estás en main (rama estable). Cambia a develop para trabajar." });
  else if (d.branch && d.branch !== d.developBranch) alerts.push({ cls: "info", text: `Estás en la rama temporal ${d.branch}. El trabajo diario va en ${d.developBranch}.` });
  if (d.freeBytes !== null && d.freeBytes < 2 * 1024 ** 3) alerts.push({ cls: "warn", text: `Quedan ${(d.freeBytes / 1024 ** 3).toFixed(1)} GB libres en el disco.` });
  if (!d.github?.ok) alerts.push({ cls: "warn", text: `${d.github?.message || "Sin conexión con GitHub"}` });
  if (d.news?.error) alerts.push({ cls: "warn", text: `No se pudieron consultar las novedades: ${d.news.error}` });
  renderAlerts(alerts);
  renderNews(d);
  $("#claudeState").textContent = d.tools.claude ? "Abre con INICIAR" : "No instalado";
  $("#codexState").textContent = d.tools.codex ? "Abre con INICIAR" : "No instalado";
  $$('[data-tool="claude"]').forEach((b) => (b.disabled = !d.tools.claude));
  $$('[data-tool="codex"]').forEach((b) => (b.disabled = !d.tools.codex));
  const busy = Boolean(d.op);
  $$("[data-op]").forEach((b) => (b.disabled = busy));
}

function renderAlerts(list) {
  $("#alerts").innerHTML = list.map((a) => `<div class="alert ${a.cls}"><span>${esc(a.text)}</span></div>`).join("");
}

function renderNews(d) {
  const behind = Math.max(d.behind || 0, d.news?.behind || 0);
  const badge = $("#newsBadge");
  badge.classList.toggle("hidden", !behind);
  badge.textContent = `${behind} novedades en GitHub`;
  if (behind > state.lastBehind && state.lastBehind !== null) notify(`${behind} novedades disponibles`, "El otro desarrollador publicó avances. Pulsa Actualizar proyecto.");
  state.lastBehind = behind;
}
$("#newsBadge").addEventListener("click", () => runOp("actualizar"));

function notify(title, body) {
  if (!("Notification" in window)) return;
  if (Notification.permission === "granted") new Notification(title, { body, icon: "logo.svg" });
  else if (Notification.permission === "default") Notification.requestPermission();
}

// ---------- Operaciones ----------
async function runOp(name, extra = {}) {
  if (name === "publicar" || name === "sincronizar") {
    const msg = await ask(name === "publicar" ? "Publicar mis avances" : "Sincronizar", [
      { name: "message", label: "Descripción de los cambios (opcional; si la dejas vacía se genera una)", type: "text" },
    ]);
    if (msg === null) return;
    extra.message = msg.message;
  }
  if (name === "finalizar") {
    const r = await ask("Finalizar sesión", [
      { name: "summary", label: "¿Qué hiciste en esta sesión? (lo leerá el otro desarrollador y su asistente)", type: "textarea", required: true },
      { name: "next", label: "¿Qué queda para la próxima sesión?", type: "text" },
    ], "Se ejecutarán las pruebas de tu departamento e integración. Si fallan, el trabajo queda respaldado y no se publica en develop.");
    if (r === null) return;
    Object.assign(extra, r);
  }
  try {
    await api("/api/op", { name, ...extra });
  } catch (e) { toast(e.message); return; }
  openDrawer(name);
}

const OP_TITLES = { iniciar: "Iniciar sesión", actualizar: "Actualizar proyecto", publicar: "Publicar mis avances", sincronizar: "Sincronizar", finalizar: "Finalizar sesión", pruebas: "Pruebas", respaldo: "Respaldo local" };
function openDrawer(name) {
  $("#drawer").classList.remove("hidden");
  $("#opTitle").textContent = OP_TITLES[name] || name;
  $("#opSteps").innerHTML = "";
  $("#opResult").textContent = "";
  $("#opResult").className = "result";
  $$("[data-op]").forEach((b) => (b.disabled = true));
  const started = Date.now();
  clearInterval(state.polling);
  state.polling = setInterval(async () => {
    $("#opTimer").textContent = `${Math.round((Date.now() - started) / 1000)} s`;
    let r;
    try { r = await api("/api/op"); } catch { return; }
    const op = r.current;
    if (!op) return;
    const steps = op.result?.steps?.length ? op.result.steps : op.steps;
    $("#opSteps").innerHTML = steps.map((s) => `<li class="${s.status}">${esc(s.title)}${s.detail ? `<pre>${esc(s.detail)}</pre>` : ""}</li>`).join("") + (op.running ? '<li class="running">Trabajando…</li>' : "");
    $("#opSteps").scrollTop = 1e9;
    if (!op.running) {
      clearInterval(state.polling);
      $("#opResult").textContent = op.result?.message || "";
      $("#opResult").className = `result ${op.result?.ok ? "ok" : "bad"}`;
      loadDashboard();
      if (state.view !== "panel") show(state.view);
    }
  }, 700);
}
$("#drawerClose").addEventListener("click", () => $("#drawer").classList.add("hidden"));
document.addEventListener("click", (e) => {
  const op = e.target.closest("[data-op]");
  if (op && !op.disabled) runOp(op.dataset.op);
  const l = e.target.closest("[data-launch]");
  if (l) launch({ target: l.dataset.launch });
  const t = e.target.closest("[data-tests]");
  if (t) {
    const v = t.dataset.tests;
    const suites = v === "mine" ? (state.dash?.developer.login === "niyes112" ? ["validate", "gameplay", "integration"] : ["validate", "presentation", "integration"]) : v ? [v] : [];
    api("/api/op", { name: "pruebas", suites }).then(() => openDrawer("pruebas"), (err) => toast(err.message));
  }
  const tool = e.target.closest("[data-tool]");
  if (tool && !tool.disabled) api("/api/tool", { tool: tool.dataset.tool, prompt: true }).then((r) => toast(`Abierto: ${r.opened}`), (err) => toast(err.message));
});

async function launch(body) {
  try {
    const r = await api("/api/launch", body);
    toast(`Abriendo ${r.name || "Godot"}…`);
  } catch (e) { toast(e.message); }
}

// Diálogo genérico. Devuelve los valores o null si se cancela.
function ask(title, fields, note = "") {
  return new Promise((resolve) => {
    const dlg = $("#dialog");
    const form = $("#dialogForm");
    form.innerHTML = `<h3>${esc(title)}</h3>${note ? `<p class="muted">${esc(note)}</p>` : ""}` +
      fields.map((f) => `<label class="muted">${esc(f.label)}${f.type === "textarea" ? `<textarea name="${f.name}" ${f.required ? "required" : ""}></textarea>` : f.type === "select" ? `<select name="${f.name}">${f.options.map((o) => `<option value="${esc(o.value)}">${esc(o.label)}</option>`).join("")}</select>` : `<input name="${f.name}" ${f.required ? "required" : ""}>`}</label>`).join("") +
      `<div class="row"><button class="primary" value="ok">Continuar</button><button value="cancel" formnovalidate>Cancelar</button></div>`;
    dlg.onclose = () => {
      if (dlg.returnValue !== "ok") return resolve(null);
      resolve(Object.fromEntries(new FormData(form).entries()));
    };
    dlg.returnValue = "";
    dlg.showModal();
    form.querySelector("input, textarea")?.focus();
  });
}

// ---------- Actividad ----------
async function loadActivity() {
  let a;
  try { a = await api("/api/activity"); } catch (e) { $("#membersBox").innerHTML = `<div class="card">${esc(e.message)}</div>`; return; }
  $("#membersBox").innerHTML = a.members.map((m) => `
    <div class="card member">
      <h4>${esc(m.name)}</h4><div class="dept">${esc(m.department)}</div>
      <ul class="plain">${m.commits.length ? m.commits.map((c) => `<li><small>${fmtDate(c.date)} ${esc(c.short)}</small>${esc(c.subject)}</li>`).join("") : '<li class="muted">Sin avances publicados en los últimos 30 días.</li>'}</ul>
      ${m.recentFiles.length ? `<h3 class="section">Archivos modificados recientemente</h3><ul class="files">${m.recentFiles.slice(0, 12).map((f) => `<li><i>·</i>${esc(f.file)}</li>`).join("")}</ul>` : ""}
    </div>`).join("");
  $("#featuresList").innerHTML = a.features.length ? a.features.map((f) => `<li>${esc(f)}</li>`).join("") : '<li class="muted">docs/CHANGELOG.md no tiene entradas.</li>';
  $("#coordList").innerHTML = a.coordination.length
    ? a.coordination.map((c) => `<li><code>${esc(c.short)}</code> ${esc(c.subject)}<br><span class="muted">${esc(c.by)} tocó archivos de ${esc(c.owner)}: ${esc(c.files.join(", "))}</span></li>`).join("")
    : '<li class="muted">Ningún commit reciente toca carpetas del otro departamento.</li>';
  $("#historyList").innerHTML = a.history.map((c) => `<li><span class="muted">${fmtDate(c.date)}</span><code>${esc(c.short)}</code><span>${esc(c.login || c.author)}</span><span>${esc(c.subject)}</span></li>`).join("") +
    (a.unattributed ? `<li class="muted" style="display:block">${a.unattributed} commits sin atribuir: añade el correo de Git del autor en tools/hub/team.json.</li>` : "");
}

// ---------- Tareas ----------
async function loadTasks() {
  $("#board").innerHTML = '<div class="muted">Cargando tareas de GitHub…</div>';
  try { state.tasks = await api("/api/tasks"); } catch (e) { $("#board").innerHTML = `<div class="card">${esc(e.message)}</div>`; return; }
  const sel = $("#taskFilter");
  if (sel.options.length === 1) {
    for (const m of state.tasks.team) sel.add(new Option(m.name, m.login));
    if (state.dash?.developer.login) sel.value = state.dash.developer.login;
  }
  renderBoard();
}
$("#taskFilter").addEventListener("change", renderBoard);

function renderBoard() {
  const { states, tasks, team } = state.tasks;
  const who = $("#taskFilter").value;
  const list = tasks.filter((t) => !who || t.owners.includes(who));
  $("#board").innerHTML = states.map((s) => {
    const items = list.filter((t) => t.state === s).sort((a, b) => ({ alta: 0, media: 1, baja: 2 }[a.priority] ?? 3) - ({ alta: 0, media: 1, baja: 2 }[b.priority] ?? 3) || b.updated.localeCompare(a.updated));
    return `<div class="column" data-state="${esc(s)}"><h3>${esc(s)}<span class="count">${items.length}</span></h3>${items.map((t) => `
      <div class="task" draggable="true" data-number="${t.number}">
        <div class="t">#${t.number} ${esc(t.name)}</div>
        <div class="meta">${t.priority ? `<span class="p-${esc(t.priority)}">${esc(t.priority)}</span>` : ""}${t.owners.map((o) => `<span>${esc(team.find((m) => m.login === o)?.name || o)}</span>`).join("")}<span>${fmtDate(t.updated)}</span></div>
        <select data-move="${t.number}" aria-label="Estado">${states.map((x) => `<option ${x === s ? "selected" : ""}>${esc(x)}</option>`).join("")}</select>
      </div>`).join("")}</div>`;
  }).join("");
  $$(".task").forEach((el) => {
    el.addEventListener("dragstart", (e) => e.dataTransfer.setData("text/plain", el.dataset.number));
    el.addEventListener("dblclick", () => { const t = tasks.find((x) => x.number === Number(el.dataset.number)); if (t) window.open(t.url, "_blank"); });
  });
  $$(".column").forEach((col) => {
    col.addEventListener("dragover", (e) => { e.preventDefault(); col.classList.add("drop"); });
    col.addEventListener("dragleave", () => col.classList.remove("drop"));
    col.addEventListener("drop", (e) => { e.preventDefault(); col.classList.remove("drop"); moveTask(Number(e.dataTransfer.getData("text/plain")), col.dataset.state); });
  });
  $$("[data-move]").forEach((s) => s.addEventListener("change", () => moveTask(Number(s.dataset.move), s.value)));
}

async function moveTask(number, newState) {
  const t = state.tasks.tasks.find((x) => x.number === number);
  if (!t || t.state === newState) return;
  const old = t.state;
  t.state = newState;
  renderBoard();
  try { await api("/api/tasks/state", { number, state: newState }); toast(`#${number} → ${newState}`); } catch (e) { t.state = old; renderBoard(); toast(e.message); }
}

$("#newTaskBtn").addEventListener("click", async () => {
  const team = state.tasks?.team || [];
  const r = await ask("Nueva tarea", [
    { name: "name", label: "Nombre", type: "text", required: true },
    { name: "description", label: "Descripción", type: "textarea" },
    { name: "owner", label: "Responsable", type: "select", options: [{ value: "", label: "Sin asignar" }, ...team.map((m) => ({ value: m.login, label: m.name }))] },
    { name: "priority", label: "Prioridad", type: "select", options: [{ value: "", label: "Sin prioridad" }, { value: "alta", label: "Alta" }, { value: "media", label: "Media" }, { value: "baja", label: "Baja" }] },
  ]);
  if (!r) return;
  try { await api("/api/tasks", r); toast("Tarea creada"); loadTasks(); } catch (e) { toast(e.message); }
});

// ---------- Asistentes ----------
async function loadContext() {
  let c;
  try { c = await api("/api/context"); } catch (e) { $("#contextBox").innerHTML = esc(e.message); return; }
  const block = (title, text) => `<div class="card ctx"><h3>${esc(title)}</h3><pre>${esc(text.trim() || "Vacío")}</pre></div>`;
  $("#contextBox").innerHTML = block("Estado del proyecto · studio/estado.md", c.estado) + block("Coordinación · studio/coordinacion.md", c.coordinacion) +
    Object.entries(c.sesiones).map(([login, s]) => `<div class="card ctx"><h3>Sesiones de ${esc(s.name)} · studio/sesiones/${esc(login)}.md</h3>${s.entries.length ? s.entries.map((e) => `<div class="entry"><b>${esc(e.title)}</b><pre>${esc(e.body)}</pre></div>`).join("") : '<p class="muted">Todavía no hay sesiones registradas.</p>'}</div>`).join("");
}
$("#copyInstructions").addEventListener("click", async () => {
  const { text } = await api("/api/instructions");
  try { await navigator.clipboard.writeText(text); toast("Instrucciones copiadas"); } catch { await ask("Copia estas instrucciones", [{ name: "x", label: text, type: "text" }]); }
});

// ---------- Godot ----------
async function loadGodot() {
  try {
    const { scenes } = await api("/api/scenes");
    $("#scenesBox").innerHTML = scenes.map((s) => `<button data-scene="${esc(s.id)}"><b>${esc(s.label)}</b><small>${esc(s.path || "res://scenes/main.tscn")}</small></button>`).join("") +
      '<button data-launch="editor"><b>Editor de Godot</b><small>Proyecto completo</small></button><button data-launch="blender"><b>Blender</b><small>Modelos y materiales</small></button>';
    $$("[data-scene]").forEach((b) => b.addEventListener("click", () => launch(b.dataset.scene === "main" ? { target: "game" } : { target: "scene", scene: b.dataset.scene })));
  } catch (e) { $("#scenesBox").textContent = e.message; }
  loadLog();
}
async function loadLog(name) {
  const r = await api(`/api/logs${name ? `?name=${encodeURIComponent(name)}` : ""}`).catch((e) => ({ error: e.message }));
  const sel = $("#logSelect");
  sel.innerHTML = (r.files || []).map((f) => `<option value="${esc(f.name)}">${esc(f.name)} · ${ago(f.modified)}</option>`).join("");
  if (r.log) sel.value = r.log.file.split(/[\\/]/).pop().replace(/\.log$/, "");
  if (!r.log) { $("#logBox").textContent = "Abre el juego o una escena desde el Hub para ver aquí su registro."; $("#logErrors").innerHTML = ""; return; }
  $("#logErrors").innerHTML = r.log.errorCount ? `<p class="tests-bad">${r.log.errorCount} errores detectados</p>${r.log.errors.slice(-8).map((l) => `<div class="errorline">${esc(l)}</div>`).join("")}` : '<p class="tests-ok">Sin errores en el registro</p>';
  $("#logBox").textContent = r.log.lines.join("\n");
  $("#logBox").scrollTop = 1e9;
}
$("#logSelect").addEventListener("change", (e) => loadLog(e.target.value));

// ---------- Configuración ----------
async function loadConfig() {
  const [c, s] = await Promise.all([api("/api/config"), api("/api/setup")]);
  const f = $("#configForm");
  for (const [k, v] of Object.entries(c)) { const el = f.elements[k]; if (!el) continue; if (el.type === "checkbox") el.checked = Boolean(v); else el.value = v ?? ""; }
  if (!c.projectPath && s.root) f.elements.projectPath.placeholder = `${s.root} (detectada)`;
  $("#cfgDir").textContent = c.configDir;
  $("#suggestions").innerHTML = s.suggestions.length ? `Encontradas: ${s.suggestions.map((p) => `<button type="button" class="small" data-path="${esc(p)}">${esc(p)}</button>`).join("")}` : "";
  $$("[data-path]").forEach((b) => b.addEventListener("click", () => (f.elements.projectPath.value = b.dataset.path)));
  const snaps = state.dash?.snapshots || [];
  $("#snapshotsList").innerHTML = snaps.length ? snaps.map((x) => `<li><code>${esc(x.commit)}</code> ${esc(x.subject)}<br><span class="muted">Recuperar un archivo: git checkout ${esc(x.commit)} -- RUTA</span></li>`).join("") : '<li class="muted">Sin respaldos locales.</li>';
}
$("#configForm").addEventListener("submit", async (e) => {
  e.preventDefault();
  const f = e.target;
  const body = { projectPath: f.elements.projectPath.value, godotPath: f.elements.godotPath.value, blenderPath: f.elements.blenderPath.value, terminal: f.elements.terminal.value, fetchMinutes: Number(f.elements.fetchMinutes.value), autoUpdateWhenClean: f.elements.autoUpdateWhenClean.checked };
  try { await api("/api/config", body); toast("Configuración guardada"); loadDashboard(); } catch (err) { toast(err.message); }
});
$("#cloneForm").addEventListener("submit", async (e) => {
  e.preventDefault();
  const dest = e.target.elements.dest.value;
  toast("Clonando… puede tardar varios minutos");
  try { const r = await api("/api/clone", { dest }); toast(`Proyecto clonado en ${r.root}`); loadConfig(); loadDashboard(); } catch (err) { toast(err.message); }
});
$("#quitBtn").addEventListener("click", async () => { await api("/api/quit", {}).catch(() => {}); window.close(); });

// ---------- Arranque ----------
show(location.hash.slice(1) || "panel");
api("/api/op").then((r) => { if (r.current?.running) openDrawer(r.current.name); }).catch(() => {});
setInterval(() => { if (state.view === "panel" && !document.hidden) loadDashboard(); }, 30000);
