// Studio Core: proyecto, Game Design Bible, galería, assets y búsqueda global.
// Todos los datos vienen de archivos del repositorio a través del servidor local.
import { $, $$, esc, api, toast, ago, media, fmtBytes, fmtNum } from "./core.js";

let ctx = null; // { show, launch, runOp, state }
const S = { gdd: null, gddId: null, gallery: null, assets: null, assetId: null };

// ---------- Markdown seguro ----------
// Se escapa todo el texto y solo se generan etiquetas conocidas. Las rutas relativas se resuelven
// respecto al documento: imágenes por /media y documentos .md en el visor del Hub.
function resolvePath(base, rel) {
  if (/^[a-z]+:/i.test(rel) || rel.startsWith("#")) return rel;
  const parts = (rel.startsWith("/") ? [] : (base || "").split("/").filter(Boolean));
  for (const p of rel.replace(/^\/+/, "").split("/")) {
    if (p === "..") parts.pop();
    else if (p && p !== ".") parts.push(p);
  }
  return parts.join("/");
}

function inline(text, base) {
  const codes = [];
  let s = String(text).replace(/`([^`]+)`/g, (_, c) => { codes.push(c); return `\u0000${codes.length - 1}\u0000`; });
  s = esc(s);
  s = s.replace(/!\[([^\]]*)\]\(([^)\s]+)\)/g, (_, alt, src) => {
    const raw = src.replace(/&amp;/g, "&");
    if (/^https?:/i.test(raw)) return `<span class="muted">[imagen externa: ${alt}]</span>`;
    return `<img class="md-img" alt="${alt}" src="${esc(media(resolvePath(base, raw)))}" loading="lazy">`;
  });
  s = s.replace(/\[([^\]]+)\]\(([^)\s]+)\)/g, (_, label, href) => {
    const raw = href.replace(/&amp;/g, "&");
    if (/^https?:/i.test(raw)) return `<a href="${esc(raw)}" target="_blank" rel="noopener noreferrer">${label}</a>`;
    if (raw.startsWith("#")) return label;
    const target = resolvePath(base, raw.split("#")[0]);
    return /\.md$/i.test(target) ? `<a href="#" data-doc="${esc(target)}">${label}</a>` : `<a href="#" data-reveal="${esc(target)}">${label}</a>`;
  });
  s = s.replace(/\*\*([^*]+)\*\*/g, "<b>$1</b>").replace(/(^|[\s(])\*([^*\s][^*]*)\*/g, "$1<i>$2</i>").replace(/(^|[\s(])_([^_\s][^_]*)_(?=[\s.,;:)]|$)/g, "$1<i>$2</i>");
  s = s.replace(/(^|[\s(])#(\d{1,4})\b/g, "$1<span class=\"issue\">#$2</span>");
  return s.replace(/\u0000(\d+)\u0000/g, (_, i) => `<code>${esc(codes[Number(i)])}</code>`);
}

export function md(text, base = "") {
  const lines = String(text || "").replace(/\r/g, "").split("\n");
  const out = [];
  let i = 0;
  const isTableSep = (l) => /^\s*\|?\s*:?-{2,}:?\s*(\|\s*:?-{2,}:?\s*)*\|?\s*$/.test(l);
  const cells = (l) => l.trim().replace(/^\||\|$/g, "").split("|").map((c) => c.trim());
  while (i < lines.length) {
    const l = lines[i];
    if (/^```/.test(l)) {
      const buf = [];
      i++;
      while (i < lines.length && !/^```/.test(lines[i])) buf.push(lines[i++]);
      i++;
      out.push(`<pre class="code">${esc(buf.join("\n"))}</pre>`);
      continue;
    }
    const h = /^(#{1,6})\s+(.*)$/.exec(l);
    if (h) { const n = Math.min(6, h[1].length + 1); out.push(`<h${n}>${inline(h[2], base)}</h${n}>`); i++; continue; }
    if (/^\s*(-{3,}|\*{3,})\s*$/.test(l)) { out.push("<hr>"); i++; continue; }
    if (l.includes("|") && i + 1 < lines.length && isTableSep(lines[i + 1])) {
      const head = cells(l);
      i += 2;
      const rows = [];
      while (i < lines.length && lines[i].includes("|") && lines[i].trim()) rows.push(cells(lines[i++]));
      out.push(`<div class="table-wrap"><table><thead><tr>${head.map((c) => `<th>${inline(c, base)}</th>`).join("")}</tr></thead><tbody>${rows.map((r) => `<tr>${r.map((c) => `<td>${inline(c, base)}</td>`).join("")}</tr>`).join("")}</tbody></table></div>`);
      continue;
    }
    if (/^\s*>/.test(l)) {
      const buf = [];
      while (i < lines.length && /^\s*>/.test(lines[i])) buf.push(lines[i++].replace(/^\s*>\s?/, ""));
      out.push(`<blockquote>${md(buf.join("\n"), base)}</blockquote>`);
      continue;
    }
    if (/^\s*([-*+]|\d+\.)\s+/.test(l)) {
      const ordered = /^\s*\d+\./.test(l);
      const items = [];
      while (i < lines.length && (/^\s*([-*+]|\d+\.)\s+/.test(lines[i]) || (/^\s{2,}\S/.test(lines[i]) && items.length))) {
        if (/^\s*([-*+]|\d+\.)\s+/.test(lines[i])) items.push(lines[i].replace(/^\s*([-*+]|\d+\.)\s+/, ""));
        else items[items.length - 1] += " " + lines[i].trim();
        i++;
      }
      const tag = ordered ? "ol" : "ul";
      out.push(`<${tag}>${items.map((it) => { const cb = /^\[( |x)\]\s+/i.exec(it); return `<li${cb ? ' class="task-item"' : ""}>${cb ? (cb[1] === " " ? "☐ " : "☑ ") : ""}${inline(cb ? it.slice(cb[0].length) : it, base)}</li>`; }).join("")}</${tag}>`);
      continue;
    }
    if (!l.trim()) { i++; continue; }
    const buf = [];
    while (i < lines.length && lines[i].trim() && !/^(#{1,6}\s|```|\s*>|\s*([-*+]|\d+\.)\s+)/.test(lines[i]) && !(lines[i].includes("|") && i + 1 < lines.length && isTableSep(lines[i + 1]))) buf.push(lines[i++]);
    out.push(`<p>${inline(buf.join(" "), base)}</p>`);
  }
  return out.join("\n");
}

const dirOf = (p) => (p.includes("/") ? p.slice(0, p.lastIndexOf("/")) : "");

// ---------- Hoja lateral y formularios ----------
function openSheet(html, onReady) {
  const dlg = $("#sheet");
  $("#sheetBody").innerHTML = `<button class="ghost small sheet-close" data-close-sheet>Cerrar</button>${html}`;
  if (!dlg.open) dlg.showModal();
  onReady?.($("#sheetBody"));
}
function closeSheet() { const d = $("#sheet"); if (d.open) d.close(); }

function fieldHtml(f, v) {
  const val = Array.isArray(v) ? v.join(", ") : v ?? "";
  const attrs = `name="${f.name}" ${f.required ? "required" : ""} ${f.placeholder ? `placeholder="${esc(f.placeholder)}"` : ""}`;
  let input;
  if (f.type === "textarea") input = `<textarea ${attrs} rows="${f.rows || 4}">${esc(val)}</textarea>`;
  else if (f.type === "select") input = `<select ${attrs}>${f.blank ? '<option value="">—</option>' : ""}${f.options.map((o) => `<option ${String(o) === String(val) ? "selected" : ""}>${esc(o)}</option>`).join("")}</select>`;
  else input = `<input ${attrs} type="${f.type || "text"}" value="${esc(val)}">`;
  return `<label class="${f.wide ? "wide" : ""}">${esc(f.label)}${input}${f.help ? `<small>${esc(f.help)}</small>` : ""}</label>`;
}
const formValues = (form) => Object.fromEntries(new FormData(form).entries());

// Lee archivos soltados como base64 (el servidor valida tipo, tamaño y duplicados).
function readAsBase64(file) {
  return new Promise((resolve, reject) => {
    const r = new FileReader();
    r.onload = () => resolve(String(r.result).split(",")[1] || "");
    r.onerror = () => reject(new Error(`No se pudo leer ${file.name}`));
    r.readAsDataURL(file);
  });
}
function setupDrop(zone, view, onFiles) {
  const area = $(`#view-${view}`);
  let depth = 0;
  area.addEventListener("dragenter", (e) => { if (!e.dataTransfer.types.includes("Files")) return; depth++; zone.classList.add("active"); });
  area.addEventListener("dragleave", () => { if (--depth <= 0) { depth = 0; zone.classList.remove("active"); } });
  area.addEventListener("dragover", (e) => { if (e.dataTransfer.types.includes("Files")) e.preventDefault(); });
  area.addEventListener("drop", (e) => {
    if (!e.dataTransfer.files.length) return;
    e.preventDefault();
    depth = 0;
    zone.classList.remove("active");
    onFiles([...e.dataTransfer.files]);
  });
}

// ---------- Proyecto (panel del estudio) ----------
async function loadEstudio() {
  let o;
  try { o = await api("/api/studio/overview"); } catch (e) { $("#cover").innerHTML = `<div class="cover-text"><h1>CIRCUIT RALLY</h1><p class="muted">${esc(e.message)}</p></div>`; return; }
  S.overview = o;
  const p = o.project || {};
  const cover = p.portada ? `style="--cover:url('${media(p.portada)}')"` : "";
  $("#cover").outerHTML = `<div class="cover ${p.portada ? "has-image" : ""}" id="cover" ${cover}>
    <div class="cover-text">
      <span class="eyebrow">${esc([p.genero, p.motor].filter(Boolean).join(" · ") || "Proyecto")}</span>
      <h1>${esc(p.nombre || "Circuit Rally")}</h1>
      ${p.subtitulo ? `<p>${esc(p.subtitulo)}</p>` : ""}
      ${p.estado ? `<p class="muted">${esc(p.estado)}</p>` : ""}
      <div class="row"><button class="small" id="editProject">Editar ficha</button>${p.identidad?.paleta?.length ? `<span class="palette">${p.identidad.paleta.map((c) => `<i title="${esc(c.nombre || c.color)}" style="background:${esc(c.color)}"></i>`).join("")}</span>` : ""}</div>
    </div>
    ${p.portada ? `<span class="cover-note">${esc(p.portadaNota || p.portada)}</span>` : ""}
  </div>`;
  $("#editProject").addEventListener("click", () => editProject(p));
  $("#qGdd").textContent = `${o.gdd.total} secciones · ${o.gdd.byState.pendiente || 0} pendientes`;
  $("#qGallery").textContent = `${o.gallery.total} imágenes`;
  $("#qAssets").textContent = `${o.assets.total} modelos`;
  const states = ["aprobado", "en revisión", "borrador", "pendiente"];
  $("#studioGdd").innerHTML = `<div class="bars">${states.map((s) => { const n = o.gdd.byState[s] || 0; return `<div><span>${esc(s)}</span><b>${n}</b><i style="width:${o.gdd.total ? (n / o.gdd.total) * 100 : 0}%" class="st-${s.replace(/\s/g, "-")}"></i></div>`; }).join("")}</div>`;
  $("#studioImages").innerHTML = o.gallery.latest.length ? o.gallery.latest.map((i) => thumb(i)).join("") : '<p class="muted">La galería está vacía. Arrastra imágenes en la vista Galería o registra las que ya están en el proyecto.</p>';
  $("#studioModels").innerHTML = o.assets.latest.map((a) => `<li><a href="#" data-asset="${esc(a.id)}"><b>${esc(a.nombre)}</b></a> <span class="muted">· ${esc(a.categoria)} · ${fmtNum(a.triangulos)} triángulos · ${esc(a.author || "")} ${ago(a.date)}</span></li>`).join("") || '<li class="muted">Sin modelos en assets/</li>';
  const v = o.versions;
  $("#studioVersions").innerHTML = [...v.tags.map((t) => `<li><code>${esc(t.name)}</code> ${esc(t.subject || "")} <span class="muted">${ago(t.date)}</span></li>`), ...v.changelog.slice(0, 6).map((c) => `<li><a href="#" data-doc="docs/CHANGELOG.md">${esc(c.title)}</a> <span class="muted">· ${c.items} entradas</span></li>`)].join("") || '<li class="muted">Sin versiones registradas</li>';
  renderRepoStatus();
  api("/api/studio/validate").then(renderValidation, (e) => { $("#studioValidation").textContent = e.message; });
  api("/api/tasks").then((t) => {
    const pri = { alta: 0, media: 1, baja: 2 };
    const open = t.tasks.filter((x) => x.state !== "Completada").sort((a, b) => (pri[a.priority] ?? 3) - (pri[b.priority] ?? 3)).slice(0, 7);
    $("#studioTasks").innerHTML = open.map((x) => `<li><span class="tag p-${esc(x.priority || "none")}">${esc(x.priority || "—")}</span> <b>#${x.number}</b> ${esc(x.name)} <span class="muted">· ${esc(x.state)}</span></li>`).join("") || '<li class="muted">No hay tareas abiertas</li>';
  }, (e) => { $("#studioTasks").innerHTML = `<li class="muted">${esc(e.message)}</li>`; });
  api("/api/activity").then((a) => {
    const items = (a.history || []).slice(0, 8);
    $("#studioActivity").innerHTML = items.map((c) => `<li><code>${esc(c.short)}</code> ${esc(c.subject)} <span class="muted">· ${esc(c.author)} · ${ago(c.date)}</span></li>`).join("") || '<li class="muted">Sin actividad</li>';
  }, (e) => { $("#studioActivity").innerHTML = `<li class="muted">${esc(e.message)}</li>`; });
}

function renderRepoStatus() {
  const d = ctx?.state.dash;
  if (!d || !$("#studioRepo")) return;
  const ci = d.ci;
  const ciTxt = !ci ? "sin ejecuciones" : ci.error ? "no disponible" : ci.status !== "completed" ? "en curso" : ci.conclusion === "success" ? '<span class="tests-ok">correcta</span>' : `<span class="tests-bad">${esc(ci.conclusion)}</span>`;
  $("#studioRepo").innerHTML = `
    <dt>Rama</dt><dd>${esc(d.branch || "—")}</dd>
    <dt>Sincronización</dt><dd>${d.behind ? `<span class="num up">${d.behind}</span> por descargar` : "al día"}${d.ahead ? ` · <span class="num up">${d.ahead}</span> por publicar` : ""} <span class="muted">· ${ago(d.lastSync)}</span></dd>
    <dt>Sin guardar</dt><dd>${d.files.length ? `<span class="num up">${d.files.length}</span> archivos` : "nada"}</dd>
    <dt>Pruebas</dt><dd>${d.lastTests ? `${d.lastTests.ok ? '<span class="tests-ok">correctas</span>' : '<span class="tests-bad">con fallos</span>'} · ${ago(d.lastTests.date)}` : '<span class="muted">sin pruebas en este equipo</span>'}</dd>
    <dt>CI</dt><dd>${ciTxt}</dd>
    <dt>Último commit</dt><dd><code>${esc(d.remote?.short || d.local?.short)}</code> ${esc(d.remote?.subject || d.local?.subject)} <span class="muted">· ${esc(d.remote?.author || d.local?.author)}</span></dd>`;
}

function renderValidation(v) {
  const errors = v.issues.filter((i) => i.level === "error");
  const warns = v.issues.filter((i) => i.level === "warn");
  const infos = v.issues.filter((i) => i.level === "info");
  const list = (arr, cls) => arr.map((i) => `<li class="${cls}"><code>${esc(i.where)}</code> ${esc(i.message)}</li>`).join("");
  $("#studioValidation").innerHTML = `
    <p>${errors.length ? `<span class="tests-bad">${errors.length} errores</span>` : '<span class="tests-ok">Sin errores</span>'} · ${warns.length} avisos · ${infos.length} notas</p>
    <p class="muted">${v.counts.sections} secciones, ${v.counts.gallery} imágenes y ${v.counts.assets} modelos comprobados.${v.unpublished ? ` <b>${v.unpublished} archivos de studio/ sin publicar.</b>` : ""}</p>
    ${v.issues.length ? `<details><summary>Ver detalle</summary><ul class="plain issues">${list(errors, "errorline")}${list(warns, "warnline")}${list(infos, "muted")}</ul></details>` : ""}
    ${v.unpublished ? '<div class="row"><button class="small accent" data-op="sincronizar">Publicar cambios de studio/</button></div>' : ""}`;
}

async function editProject(p) {
  openSheet(`<h2>Ficha del proyecto</h2><p class="muted">Se guarda en <code>studio/project.json</code>.</p>
    <form class="form sheet-form" id="projectForm">
      ${fieldHtml({ name: "nombre", label: "Nombre", required: true }, p.nombre)}
      ${fieldHtml({ name: "subtitulo", label: "Subtítulo o lema", placeholder: "Pendiente de definir" }, p.subtitulo)}
      ${fieldHtml({ name: "genero", label: "Género" }, p.genero)}
      ${fieldHtml({ name: "motor", label: "Motor" }, p.motor)}
      ${fieldHtml({ name: "estado", label: "Estado actual", wide: true }, p.estado)}
      ${fieldHtml({ name: "portada", label: "Imagen de portada (ruta en el proyecto)", placeholder: "assets/…/imagen.png" }, p.portada)}
      ${fieldHtml({ name: "portadaNota", label: "Nota de la portada", help: "Indica si es un concepto, una referencia o una captura real" }, p.portadaNota)}
      <div class="row wide"><button class="primary">Guardar</button></div>
    </form>`, (el) => {
    $("#projectForm", el).addEventListener("submit", async (e) => {
      e.preventDefault();
      try { await api("/api/studio/project", formValues(e.target)); toast("Ficha guardada"); closeSheet(); loadEstudio(); } catch (err) { toast(err.message); }
    });
  });
}

// ---------- Game Design Bible ----------
async function loadGdd(id) {
  try { S.gdd = await api("/api/studio/gdd"); } catch (e) { $("#gddToc").textContent = e.message; return; }
  renderToc();
  const target = id || S.gddId || S.gdd.sections[0]?.id;
  if (target) openSection(target);
  else $("#gddDoc").innerHTML = '<p class="muted">Todavía no hay secciones. Crea la primera con «Nueva sección».</p>';
}

function renderToc() {
  const f = ($("#gddFilter").value || "").toLowerCase();
  const groups = {};
  for (const s of S.gdd.sections) {
    if (f && !`${s.titulo} ${s.excerpt} ${s.etiquetas.join(" ")}`.toLowerCase().includes(f)) continue;
    (groups[s.categoria] ||= []).push(s);
  }
  const order = [...S.gdd.categories, ...Object.keys(groups).filter((c) => !S.gdd.categories.includes(c))];
  $("#gddToc").innerHTML = order.filter((c) => groups[c]).map((c) => `<div class="toc-group"><span>${esc(c)}</span>${groups[c].map((s) => `<a href="#" data-section="${esc(s.id)}" class="${s.id === S.gddId ? "active" : ""}"><i class="dot st-${s.estado.replace(/\s/g, "-")}" title="${esc(s.estado)}"></i>${esc(s.titulo)}</a>`).join("")}</div>`).join("") || '<p class="muted">Sin resultados</p>';
}

async function openSection(id) {
  S.gddId = id;
  renderToc();
  let s;
  try { s = await api(`/api/studio/gdd/section?id=${encodeURIComponent(id)}`); } catch (e) { $("#gddDoc").innerHTML = `<p class="errorline">${esc(e.message)}</p>`; return; }
  S.section = s;
  $("#gddDoc").innerHTML = `
    <header class="doc-head">
      <div><span class="eyebrow">${esc(s.categoria)}</span><h2>${esc(s.titulo)}</h2>
      <div class="meta"><span class="badge st-${s.estado.replace(/\s/g, "-")}">${esc(s.estado)}</span>${s.etiquetas.map((t) => `<span class="tag">${esc(t)}</span>`).join("")}
      <span class="muted">${s.updated ? `Modificada ${ago(s.updated.date)} por ${esc(s.updated.author)} · ${s.history.length} versiones` : "Aún no publicada"}</span>${s.dirty ? ' <span class="badge warn">Cambios sin publicar</span>' : ""}</div></div>
      <div class="row"><button class="small" id="gddEdit">Editar</button><button class="small ghost" id="gddHistory" ${s.history.length ? "" : "disabled"}>Historial</button>${s.dirty ? '<button class="small accent" data-op="sincronizar">Publicar</button>' : ""}</div>
    </header>
    <div class="md">${md(s.body, "studio/gdd")}</div>
    ${s.sources.length ? `<h3 class="section">Documentación enlazada</h3>${s.sources.map((src) => `<details class="source"><summary><code>${esc(src.path)}</code>${src.exists ? "" : ' <span class="errorline">no existe</span>'}</summary>${src.exists ? `<div class="md">${md(src.text, dirOf(src.path))}</div>` : ""}</details>`).join("")}` : ""}
    <p class="muted small-print">Archivo: <code>${esc(s.file)}</code></p>`;
  $("#gddEdit").addEventListener("click", () => editSection(s));
  $("#gddHistory").addEventListener("click", () => showHistory(s));
}

function editSection(s) {
  const isNew = !s;
  s ||= { titulo: "", categoria: S.gdd.categories[0], estado: "borrador", etiquetas: [], fuentes: [], body: "" };
  $("#gddDoc").innerHTML = `<form class="form sheet-form" id="gddForm">
    <h2 class="wide">${isNew ? "Nueva sección" : `Editar: ${esc(s.titulo)}`}</h2>
    ${fieldHtml({ name: "titulo", label: "Título", required: true }, s.titulo)}
    ${fieldHtml({ name: "categoria", label: "Categoría", type: "select", options: S.gdd.categories }, s.categoria)}
    ${fieldHtml({ name: "estado", label: "Estado", type: "select", options: S.gdd.states }, s.estado)}
    ${fieldHtml({ name: "etiquetas", label: "Etiquetas (separadas por comas)" }, s.etiquetas)}
    ${fieldHtml({ name: "fuentes", label: "Documentos enlazados (rutas separadas por comas)", wide: true, placeholder: "docs/GAME_DESIGN.md, V7_DRIVING_PHYSICS.md" }, s.fuentes)}
    ${fieldHtml({ name: "body", label: "Contenido (Markdown)", type: "textarea", rows: 22, wide: true, help: "Escribe solo lo decidido o implementado; marca lo demás como «Pendiente de definir». Imágenes: ![texto](../../ruta/imagen.png)" }, s.body)}
    <div class="row wide"><button class="primary">Guardar</button><button type="button" class="ghost" id="gddCancel">Cancelar</button><span class="muted">Se guarda en el archivo; se publica al sincronizar.</span></div>
  </form>`;
  $("#gddCancel").addEventListener("click", () => (isNew ? loadGdd() : openSection(s.id)));
  $("#gddForm").addEventListener("submit", async (e) => {
    e.preventDefault();
    const v = formValues(e.target);
    const body = { ...v, id: isNew ? null : s.id, etiquetas: v.etiquetas.split(","), fuentes: v.fuentes.split(",") };
    try { const r = await api("/api/studio/gdd/section", body); toast("Sección guardada"); S.gddId = r.id; loadGdd(r.id); } catch (err) { toast(err.message); }
  });
}

function showHistory(s) {
  openSheet(`<h2>Historial: ${esc(s.titulo)}</h2><p class="muted">Versiones publicadas de <code>${esc(s.file)}</code> según Git.</p>
    <ul class="history-list">${s.history.map((h) => `<li><a href="#" data-version="${esc(h.short)}"><code>${esc(h.short)}</code></a> ${esc(h.subject)} <span class="muted">· ${esc(h.author)} · ${ago(h.date)}</span></li>`).join("")}</ul><div id="versionBox"></div>`, (el) => {
    el.addEventListener("click", async (e) => {
      const a = e.target.closest("[data-version]");
      if (!a) return;
      e.preventDefault();
      try {
        const v = await api(`/api/studio/gdd/version?id=${encodeURIComponent(s.id)}&commit=${a.dataset.version}`);
        $("#versionBox", el).innerHTML = `<h3 class="section">Cambios en ${esc(v.commit)}</h3><pre class="diff">${v.diff.split("\n").map((l) => `<span class="${l.startsWith("+") ? "add" : l.startsWith("-") ? "del" : ""}">${esc(l)}</span>`).join("\n")}</pre><h3 class="section">Texto en esa versión</h3><div class="md">${md(v.body, "studio/gdd")}</div>`;
      } catch (err) { toast(err.message); }
    });
  });
}

// ---------- Galería ----------
const KIND_LABEL = { concepto: "Concepto", referencia: "Referencia", render: "Render", captura: "Captura del juego", video: "Vídeo", comparacion: "Comparación" };
function thumb(i) {
  return `<a href="#" class="thumb ${i.estado === "Descartado" ? "discarded" : ""}" data-image="${esc(i.id)}">
    ${i.missing ? '<div class="missing">Archivo no encontrado</div>' : `<img src="${esc(media(i.archivo))}" alt="" loading="lazy">`}
    <span class="kind k-${esc(i.tipo)}">${esc(KIND_LABEL[i.tipo] || i.tipo)}${i.ia ? " · IA" : ""}</span>
    <b>${esc(i.titulo)}</b><small>${esc(i.estado)}${i.categoria ? ` · ${esc(i.categoria)}` : ""}</small></a>`;
}

async function loadGaleria() {
  try { S.gallery = await api("/api/studio/gallery"); } catch (e) { $("#galGrid").textContent = e.message; return; }
  const fill = (sel, list, label) => { const cur = sel.value; sel.innerHTML = `<option value="">${label}</option>` + list.map((x) => `<option value="${esc(x)}">${esc(KIND_LABEL[x] || x)}</option>`).join(""); sel.value = cur; };
  fill($("#galKind"), S.gallery.kinds, "Todos los tipos");
  fill($("#galState"), S.gallery.states, "Todos los estados");
  fill($("#galCat"), S.gallery.categories, "Todas las categorías");
  renderGallery();
}

function renderGallery() {
  const k = $("#galKind").value, st = $("#galState").value, c = $("#galCat").value, t = $("#galText").value.toLowerCase();
  const items = S.gallery.items.filter((i) => (!k || i.tipo === k) && (!st || i.estado === st) && (!c || i.categoria === c) && (!t || JSON.stringify(i).toLowerCase().includes(t)));
  $("#galGrid").innerHTML = items.map(thumb).join("") || `<p class="muted">${S.gallery.items.length ? "Ninguna imagen coincide con los filtros." : "La galería está vacía. Arrastra imágenes aquí o registra una imagen que ya esté en el proyecto."}</p>`;
}

const galleryFields = () => [
  { name: "titulo", label: "Título", required: true },
  { name: "tipo", label: "Tipo", type: "select", options: S.gallery.kinds, help: "«captura» solo para imágenes tomadas del juego en ejecución" },
  { name: "estado", label: "Estado", type: "select", options: S.gallery.states },
  { name: "categoria", label: "Categoría", type: "select", options: S.gallery.categories, blank: true },
  { name: "descripcion", label: "Descripción", type: "textarea", wide: true, rows: 3 },
  { name: "fecha", label: "Fecha", type: "date" },
  { name: "autor", label: "Autor" },
  { name: "herramienta", label: "Herramienta", placeholder: "Higgsfield, ChatGPT, Blender, Godot…" },
  { name: "procedencia", label: "Procedencia", placeholder: "Propia, URL de la fuente…" },
  { name: "licencia", label: "Licencia" },
  { name: "prompt", label: "Prompt utilizado", type: "textarea", wide: true, rows: 3 },
  { name: "referencia", label: "Imagen de referencia (ruta)" },
  { name: "etiquetas", label: "Etiquetas (separadas por comas)" },
  { name: "sector", label: "Sector o escenario" },
  { name: "vehiculo", label: "Vehículo" },
  { name: "escena", label: "Escena de Godot" },
  { name: "commit", label: "Commit (capturas)" },
  { name: "version", label: "Versión del juego" },
  { name: "relacionados", label: "Imágenes relacionadas (ids)" },
  { name: "observaciones", label: "Observaciones", type: "textarea", wide: true, rows: 3 },
];

async function openImage(id) {
  if (!S.gallery) S.gallery = await api("/api/studio/gallery");
  let i;
  try { i = await api(`/api/studio/gallery/item?id=${encodeURIComponent(id)}`); } catch (e) { toast(e.message); return; }
  openSheet(`<div class="image-sheet">
      <figure>${i.missing ? '<div class="missing">Archivo no encontrado</div>' : `<img src="${esc(media(i.archivo))}" alt="">`}
        <figcaption><span class="kind k-${esc(i.tipo)}">${esc(KIND_LABEL[i.tipo] || i.tipo)}${i.ia ? " · generada con IA" : ""}</span>
        <code>${esc(i.archivo)}</code> · ${i.dimensiones ? `${i.dimensiones.width} × ${i.dimensiones.height}` : "—"} · ${fmtBytes(i.bytes)}
        <button class="small ghost" data-reveal="${esc(i.archivo)}">Mostrar en carpeta</button></figcaption>
        ${i.tipo !== "captura" ? '<p class="muted">Esta imagen no es una captura del juego implementado.</p>' : ""}
      </figure>
      <form class="form sheet-form" id="imageForm">${galleryFields().map((f) => fieldHtml(f, i[f.name])).join("")}
        <div class="row wide"><button class="primary">Guardar ficha</button>${i.estado !== "Descartado" ? '<button type="button" class="ghost" id="discardBtn">Descartar</button>' : ""}<span class="muted">studio/galeria/${esc(i.id)}.json</span></div>
      </form></div>`, (el) => {
    const save = async (extra = {}) => {
      try {
        const r = await api("/api/studio/gallery/item", { ...formValues($("#imageForm", el)), ...extra, id: i.id });
        toast(r.warnings?.length ? `Guardado. Aviso: ${r.warnings[0]}` : "Ficha guardada");
        closeSheet();
        if (ctx.state.view === "galeria") loadGaleria(); else if (ctx.state.view === "estudio") loadEstudio();
      } catch (err) { toast(err.message); }
    };
    $("#imageForm", el).addEventListener("submit", (e) => { e.preventDefault(); save(); });
    $("#discardBtn", el)?.addEventListener("click", () => save({ estado: "Descartado" }));
  });
}

async function registerImage() {
  openSheet(`<h2>Registrar imagen del proyecto</h2><p class="muted">Crea una ficha para una imagen que ya está en el repositorio, sin copiarla.</p>
    <form class="form sheet-form" id="regForm">
      ${fieldHtml({ name: "archivo", label: "Ruta de la imagen", required: true, wide: true, placeholder: "assets/vehicles/gt_r1/reference.png" })}
      ${galleryFields().slice(0, 8).map((f) => fieldHtml(f, f.name === "fecha" ? new Date().toISOString().slice(0, 10) : "")).join("")}
      <div class="row wide"><button class="primary">Crear ficha</button></div></form>`, (el) => {
    $("#regForm", el).addEventListener("submit", async (e) => {
      e.preventDefault();
      try { const r = await api("/api/studio/gallery/item", formValues(e.target)); toast("Imagen registrada"); await loadGaleria(); openImage(r.id); } catch (err) { toast(err.message); }
    });
  });
}

async function importImages(files) {
  if (!S.gallery) await loadGaleria();
  const imgs = files.filter((f) => /\.(png|jpe?g|webp|gif)$/i.test(f.name));
  if (!imgs.length) { toast("Solo se importan imágenes PNG, JPEG, WebP o GIF"); return; }
  openSheet(`<h2>Importar ${imgs.length} ${imgs.length === 1 ? "imagen" : "imágenes"}</h2><p class="muted">Estos datos se aplican a todas; luego puedes completar cada ficha. Las imágenes idénticas a otras del proyecto se enlazan sin copiarlas.</p>
    <ul class="plain">${imgs.map((f) => `<li>${esc(f.name)} <span class="muted">· ${fmtBytes(f.size)}</span></li>`).join("")}</ul>
    <form class="form sheet-form" id="impForm">${galleryFields().filter((f) => ["tipo", "estado", "categoria", "herramienta", "procedencia", "licencia", "autor", "etiquetas"].includes(f.name)).map((f) => fieldHtml(f, f.name === "estado" ? "Referencia" : f.name === "tipo" ? "referencia" : "")).join("")}
    <div class="row wide"><button class="primary">Importar</button><span class="muted" id="impProgress"></span></div></form>`, (el) => {
    $("#impForm", el).addEventListener("submit", async (e) => {
      e.preventDefault();
      const meta = formValues(e.target);
      const results = [];
      for (const [n, f] of imgs.entries()) {
        $("#impProgress", el).textContent = `Importando ${n + 1} de ${imgs.length}…`;
        try {
          const data = await readAsBase64(f);
          results.push({ name: f.name, ...(await api("/api/studio/gallery/import", { name: f.name, data, meta })) });
        } catch (err) { results.push({ name: f.name, error: err.message }); }
      }
      await loadGaleria();
      openSheet(`<h2>Importación terminada</h2><ul class="plain">${results.map((r) => `<li>${r.error ? `<span class="errorline">✕ ${esc(r.name)}: ${esc(r.error)}</span>` : `✓ <a href="#" data-image="${esc(r.id)}">${esc(r.name)}</a> → <code>${esc(r.archivo)}</code>${(r.warnings || []).map((w) => `<br><small class="warnline">${esc(w)}</small>`).join("")}`}</li>`).join("")}</ul><p class="muted">Las imágenes nuevas se publican al sincronizar.</p>`);
    });
  });
}

// ---------- Assets ----------
async function loadAssets(id) {
  try { S.assets = await api("/api/studio/assets"); } catch (e) { $("#assetList").textContent = e.message; return; }
  const sel = $("#assetCat");
  const cur = sel.value;
  const used = [...new Set(S.assets.assets.map((a) => a.categoria))];
  sel.innerHTML = '<option value="">Todas las categorías</option>' + used.map((c) => `<option>${esc(c)}</option>`).join("");
  sel.value = cur;
  renderAssetList();
  const target = id || S.assetId || S.assets.assets[0]?.id;
  if (target) openAsset(target);
  else $("#assetDoc").innerHTML = '<p class="muted">No hay modelos en assets/. Arrastra un .glb para añadir el primero.</p>';
}

function renderAssetList() {
  const c = $("#assetCat").value, t = $("#assetText").value.toLowerCase();
  const list = S.assets.assets.filter((a) => (!c || a.categoria === c) && (!t || `${a.nombre} ${a.archivo} ${a.etiquetas.join(" ")} ${a.descripcion}`.toLowerCase().includes(t)));
  let last = "";
  $("#assetList").innerHTML = list.map((a) => {
    const head = a.categoria !== last ? `<span class="toc-group-title">${esc((last = a.categoria))}</span>` : "";
    return `${head}<a href="#" class="asset-item ${a.id === S.assetId ? "active" : ""}" data-asset="${esc(a.id)}">
      ${a.portada ? `<img src="${esc(media(a.portada))}" alt="" loading="lazy">` : `<span class="glyph">${esc(a.formato)}</span>`}
      <span><b>${esc(a.nombre)}</b><small>${fmtNum(a.triangulos)} tri · ${a.lods.length} LOD · ${fmtBytes(a.bytes)}${a.estado ? ` · ${esc(a.estado)}` : ""}</small></span></a>`;
  }).join("") || '<p class="muted">Sin resultados</p>';
}

async function openAsset(id) {
  S.assetId = id;
  if (ctx.state.view !== "assets") { ctx.show("assets", id); return; }
  renderAssetList();
  const a = S.assets?.assets.find((x) => x.id === id);
  if (!a) { $("#assetDoc").innerHTML = '<p class="muted">Asset no encontrado.</p>'; return; }
  const dupTextures = a.lods.length > 1 && a.lods.every((l) => l.embeddedImageBytes > 0);
  const garage = /^assets\/vehicles\/gt_r\d/.test(a.archivo);
  $("#assetDoc").innerHTML = `
    <header class="doc-head">
      <div><span class="eyebrow">${esc(a.categoria)}</span><h2>${esc(a.nombre)}</h2>
      <div class="meta">${a.estado ? `<span class="badge">${esc(a.estado)}</span>` : '<span class="badge muted">Sin estado</span>'}${a.etiquetas.map((t) => `<span class="tag">${esc(t)}</span>`).join("")}<span class="muted" id="assetDates"></span></div></div>
      <div class="row"><button class="small" id="assetEdit">Editar ficha</button><button class="small ghost" data-reveal="${esc(a.archivo)}">Abrir carpeta</button>${garage ? '<button class="small ghost" data-scene-launch="art_studio_gt_r1">Ver en el garaje</button>' : ""}</div>
    </header>
    ${a.portada ? `<figure class="asset-cover"><img src="${esc(media(a.portada))}" alt=""><figcaption class="muted">Portada: <code>${esc(a.portada)}</code>. Imagen de referencia, no una captura del juego.</figcaption></figure>` : ""}
    ${a.descripcion ? `<div class="md">${md(a.descripcion)}</div>` : ""}
    <dl class="facts">
      <dt>Archivo</dt><dd><code>${esc(a.archivo)}</code> · ${esc(a.formato)}</dd>
      <dt>Peso total</dt><dd>${fmtBytes(a.bytes)} <span class="muted">(modelos y texturas de la carpeta)</span></dd>
      <dt>Triángulos</dt><dd>${fmtNum(a.triangulos)} <span class="muted">en el nivel principal</span></dd>
      <dt>Materiales</dt><dd>${a.materiales.length} <span class="muted">${esc(a.materiales.slice(0, 12).join(", "))}${a.materiales.length > 12 ? "…" : ""}</span></dd>
      <dt>Texturas</dt><dd>${a.texturas.incrustadas} incrustadas (${fmtBytes(a.texturas.bytesIncrustados)}) · ${a.texturas.archivos} archivos extraídos por Godot</dd>
      ${a.pivotesRueda.length ? `<dt>Pivotes de rueda</dt><dd>${esc(a.pivotesRueda.join(", "))}</dd>` : ""}
      <dt>Procedencia</dt><dd>${a.procedencia ? esc(a.procedencia) : '<span class="muted">Sin documentar</span>'}${a.fuenteProcedencia ? ` <a href="#" data-doc="${esc(a.fuenteProcedencia)}">fuente</a>` : ""}</dd>
      <dt>Licencia</dt><dd>${a.licencia ? esc(a.licencia) : '<span class="warnline">Sin documentar</span>'}</dd>
      ${a.autor ? `<dt>Autor</dt><dd>${esc(a.autor)}</dd>` : ""}
      ${a.archivoFuente ? `<dt>Archivo fuente</dt><dd><code>${esc(a.archivoFuente)}</code></dd>` : ""}
      ${a.documentacion ? `<dt>Documentación</dt><dd><a href="#" data-doc="${esc(a.documentacion)}">${esc(a.documentacion)}</a></dd>` : ""}
    </dl>
    ${dupTextures ? `<p class="warnline">Cada nivel de detalle incluye su propia copia de las texturas (${fmtBytes(a.lods[0].embeddedImageBytes)} por archivo). Ver docs/RECURSOS.md.</p>` : ""}
    <h3 class="section">Niveles de detalle</h3>
    <div class="table-wrap"><table><thead><tr><th>LOD</th><th>Archivo</th><th>Triángulos</th><th>Vértices</th><th>Materiales</th><th>Imágenes</th><th>Peso</th></tr></thead><tbody>
      ${a.lods.map((l) => `<tr><td>${l.level}</td><td><code>${esc(l.file.split("/").pop())}</code></td><td>${fmtNum(l.triangles)}</td><td>${fmtNum(l.vertices)}</td><td>${l.materials?.length ?? "—"}</td><td>${l.images ?? "—"}</td><td>${fmtBytes(l.bytes)}</td></tr>`).join("")}
    </tbody></table></div>
    <h3 class="section">Dónde se usa</h3>
    <ul class="plain">${a.usos.map((u) => `<li><code>${esc(u.file)}</code> <span class="muted">· ${esc(u.kind)}</span></li>`).join("") || '<li class="muted">No se encontraron referencias en el código ni en las escenas.</li>'}</ul>
    ${a.observaciones ? `<h3 class="section">Observaciones</h3><div class="md">${md(a.observaciones)}</div>` : ""}
    <h3 class="section">Historial</h3><ul class="plain" id="assetHistory"><li class="muted">Cargando…</li></ul>`;
  $("#assetEdit").addEventListener("click", () => editAsset(a));
  api(`/api/studio/assets/history?id=${encodeURIComponent(id)}`).then((h) => {
    if (S.assetId !== id) return;
    $("#assetDates").textContent = h.created ? `Añadido ${ago(h.created.date)} por ${h.created.author} · ${h.version} versiones` : "Sin publicar";
    $("#assetHistory").innerHTML = h.history.slice(0, 15).map((c) => `<li><code>${esc(c.short)}</code> ${esc(c.subject)} <span class="muted">· ${esc(c.author)} · ${ago(c.date)}</span></li>`).join("") || '<li class="muted">Aún no está en el historial de Git</li>';
  }, () => {});
}

function editAsset(a) {
  openSheet(`<h2>Ficha de ${esc(a.nombre)}</h2><p class="muted">Se guarda en <code>studio/assets/${esc(a.id)}.json</code>. Los datos geométricos se leen del archivo y no se editan aquí.</p>
    <form class="form sheet-form" id="assetForm">
      ${fieldHtml({ name: "nombre", label: "Nombre" }, a.nombre)}
      ${fieldHtml({ name: "categoria", label: "Categoría", type: "select", options: S.assets.categories }, a.categoria)}
      ${fieldHtml({ name: "estado", label: "Estado de producción", type: "select", options: S.assets.states, blank: true }, a.estado)}
      ${fieldHtml({ name: "autor", label: "Autor" }, a.autor)}
      ${fieldHtml({ name: "descripcion", label: "Descripción", type: "textarea", wide: true, rows: 3 }, a.descripcion)}
      ${fieldHtml({ name: "procedencia", label: "Procedencia", wide: true }, a.procedencia)}
      ${fieldHtml({ name: "licencia", label: "Licencia" }, a.licencia)}
      ${fieldHtml({ name: "archivoFuente", label: "Archivo fuente (ruta en el proyecto)", placeholder: "Vacío si está fuera del repositorio" }, a.archivoFuente)}
      ${fieldHtml({ name: "portada", label: "Imagen de portada (ruta)" }, a.portada)}
      ${fieldHtml({ name: "etiquetas", label: "Etiquetas (separadas por comas)" }, a.etiquetas)}
      ${fieldHtml({ name: "observaciones", label: "Observaciones", type: "textarea", wide: true, rows: 3 }, a.observaciones)}
      <div class="row wide"><button class="primary">Guardar</button></div></form>`, (el) => {
    $("#assetForm", el).addEventListener("submit", async (e) => {
      e.preventDefault();
      try { await api("/api/studio/assets/meta", { ...formValues(e.target), id: a.id }); toast("Ficha guardada"); closeSheet(); loadAssets(a.id); } catch (err) { toast(err.message); }
    });
  });
}

async function importModels(files) {
  if (!S.assets) await loadAssets();
  const glbs = files.filter((f) => /\.glb$/i.test(f.name));
  if (!glbs.length) { toast("Solo se importan modelos .glb"); return; }
  openSheet(`<h2>Importar ${glbs.length} ${glbs.length === 1 ? "modelo" : "modelos"}</h2><p class="muted">Se copian a <code>assets/importados/&lt;categoría&gt;/</code>. Si el mismo archivo ya está en assets/, no se duplica.</p>
    <form class="form sheet-form" id="glbForm">${fieldHtml({ name: "categoria", label: "Categoría", type: "select", options: S.assets.categories })}<div class="row wide"><button class="primary">Importar</button><span class="muted" id="glbProgress"></span></div></form>`, (el) => {
    $("#glbForm", el).addEventListener("submit", async (e) => {
      e.preventDefault();
      const { categoria } = formValues(e.target);
      const results = [];
      for (const f of glbs) {
        $("#glbProgress", el).textContent = `Importando ${f.name}…`;
        try { results.push({ name: f.name, ...(await api("/api/studio/assets/import", { name: f.name, data: await readAsBase64(f), categoria })) }); } catch (err) { results.push({ name: f.name, error: err.message }); }
      }
      await loadAssets();
      openSheet(`<h2>Importación terminada</h2><ul class="plain">${results.map((r) => `<li>${r.error ? `<span class="errorline">✕ ${esc(r.name)}: ${esc(r.error)}</span>` : `✓ ${esc(r.name)} → <code>${esc(r.archivo)}</code>${r.duplicate ? " (ya existía; no se ha copiado)" : ""}${(r.warnings || []).map((w) => `<br><small class="warnline">${esc(w)}</small>`).join("")}`}</li>`).join("")}</ul>`);
    });
  });
}

// ---------- Documentos y búsqueda ----------
async function openDoc(rel) {
  try {
    const d = await api(`/api/studio/doc?path=${encodeURIComponent(rel)}`);
    openSheet(`<p class="muted"><code>${esc(d.path)}</code> <button class="small ghost" data-reveal="${esc(d.path)}">Mostrar en carpeta</button></p><div class="md">${md(d.text, dirOf(d.path))}</div>`);
  } catch (e) { toast(e.message); }
}

async function loadSearch(q) {
  q = q ?? $("#globalSearch").value;
  $("#globalSearch").value = q || "";
  if (!q || q.trim().length < 2) { $("#searchInfo").textContent = "Escribe al menos dos letras en el buscador."; $("#searchResults").innerHTML = ""; return; }
  $("#searchInfo").textContent = "Buscando…";
  try {
    const { results } = await api(`/api/studio/search?q=${encodeURIComponent(q)}`);
    const label = { gdd: "Game Design", galeria: "Galería", asset: "Asset", doc: "Documento" };
    $("#searchInfo").textContent = `${results.length} resultados para «${q}» en el Game Design Bible, la galería, los assets y la documentación.`;
    $("#searchResults").innerHTML = results.map((r) => `<a href="#" class="result-item" data-result-type="${r.type}" data-result-id="${esc(r.id)}">
      ${r.image ? `<img src="${esc(media(r.image))}" alt="" loading="lazy">` : `<span class="glyph">${esc(label[r.type].slice(0, 3).toUpperCase())}</span>`}
      <span><small>${esc(label[r.type])} · ${esc(r.subtitle)}</small><b>${esc(r.title)}</b><p>${esc(r.snippet)}</p></span></a>`).join("") || '<p class="muted">Sin resultados.</p>';
  } catch (e) { $("#searchInfo").textContent = e.message; }
}

// ---------- Registro ----------
export const STUDIO_VIEWS = { estudio: loadEstudio, gdd: loadGdd, galeria: loadGaleria, assets: loadAssets, buscar: loadSearch };

export function initStudio(c) {
  ctx = c;
  window.addEventListener("hub:dashboard", renderRepoStatus);
  $("#searchForm").addEventListener("submit", (e) => { e.preventDefault(); ctx.show("buscar", $("#globalSearch").value); });
  $("#gddFilter").addEventListener("input", () => S.gdd && renderToc());
  $("#gddNew").addEventListener("click", () => editSection(null));
  ["#galKind", "#galState", "#galCat", "#galText"].forEach((s) => $(s).addEventListener("input", () => S.gallery && renderGallery()));
  $("#galRegister").addEventListener("click", async () => { if (!S.gallery) await loadGaleria(); registerImage(); });
  ["#assetCat", "#assetText"].forEach((s) => $(s).addEventListener("input", () => S.assets && renderAssetList()));
  setupDrop($("#galDrop"), "galeria", importImages);
  setupDrop($("#assetDrop"), "assets", importModels);
  // Evita que soltar un archivo fuera de las zonas abra el archivo en la ventana.
  window.addEventListener("dragover", (e) => e.preventDefault());
  window.addEventListener("drop", (e) => e.preventDefault());
  document.addEventListener("click", (e) => {
    const el = e.target.closest("[data-section],[data-image],[data-asset],[data-doc],[data-reveal],[data-go],[data-close-sheet],[data-result-type],[data-scene-launch]");
    if (!el) return;
    e.preventDefault();
    const d = el.dataset;
    if (d.closeSheet !== undefined) return closeSheet();
    if (d.section) return openSection(d.section);
    if (d.image) return openImage(d.image);
    if (d.asset) { closeSheet(); return openAsset(d.asset); }
    if (d.doc) return openDoc(d.doc);
    if (d.go) return ctx.show(d.go);
    if (d.sceneLaunch) return ctx.launch({ target: "scene", scene: d.sceneLaunch });
    if (d.reveal) return api("/api/studio/open", { path: d.reveal, reveal: true }).then((r) => toast(`Abierto: ${r.opened}`), (err) => toast(err.message));
    if (d.resultType) {
      const id = d.resultId;
      if (d.resultType === "gdd") { S.gddId = id; return ctx.show("gdd", id); }
      if (d.resultType === "galeria") return openImage(id);
      if (d.resultType === "asset") { S.assetId = id; return ctx.show("assets", id); }
      if (d.resultType === "doc") return openDoc(id);
    }
  });
}
