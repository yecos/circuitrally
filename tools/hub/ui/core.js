// Utilidades compartidas por las vistas del Hub.
export const TOKEN = document.querySelector('meta[name="hub-token"]').content;
export const $ = (s, el = document) => el.querySelector(s);
export const $$ = (s, el = document) => [...el.querySelectorAll(s)];
export const esc = (v) => String(v ?? "").replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));

export async function api(path, body) {
  const res = await fetch(path, {
    method: body === undefined ? "GET" : "POST",
    headers: { "X-Hub-Token": TOKEN, ...(body === undefined ? {} : { "Content-Type": "application/json" }) },
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  const data = await res.json().catch(() => ({}));
  if (!res.ok) { const e = new Error(data.error || `Error ${res.status}`); e.status = res.status; throw e; }
  return data;
}

export function toast(msg) {
  const t = $("#toast");
  t.textContent = msg;
  t.classList.add("show");
  clearTimeout(t._h);
  t._h = setTimeout(() => t.classList.remove("show"), 2600);
}

export function ago(iso) {
  if (!iso) return "nunca";
  const s = (Date.now() - new Date(iso)) / 1000;
  if (s < 60) return "hace un momento";
  if (s < 3600) return `hace ${Math.round(s / 60)} min`;
  if (s < 86400) return `hace ${Math.round(s / 3600)} h`;
  return new Date(iso).toLocaleString("es", { dateStyle: "medium", timeStyle: "short" });
}
export const fmtDate = (iso) => (iso ? new Date(iso).toLocaleDateString("es", { day: "2-digit", month: "short" }) : "");


// Diálogo genérico. Devuelve los valores o null si se cancela.
export function ask(title, fields, note = "") {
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


// URL de un archivo del proyecto (imagen o modelo). <img> no envía cabeceras: el token va en la URL.
export const media = (rel) => `/media?path=${encodeURIComponent(rel)}&t=${TOKEN}`;
export const fmtBytes = (n) => (n == null ? "—" : n >= 1048576 ? `${(n / 1048576).toFixed(1)} MB` : n >= 1024 ? `${Math.round(n / 1024)} KB` : `${n} B`);
export const fmtNum = (n) => (n == null ? "—" : Number(n).toLocaleString("es"));
