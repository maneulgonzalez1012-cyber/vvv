/* JailHub V4 — 03 vistas: comparador, colecciones, estadísticas, fuentes y diálogos */

function setView(view) {
  if (VIEWS.indexOf(view) < 0) view = 'catalogo';
  state.view = view;
  VIEWS.forEach((v) => { const el = $('#view-' + v); if (el) el.hidden = v !== view; });
  $$('#views button').forEach((b) => b.classList.toggle('on', b.dataset.view === view));
  if (view === 'comparador') renderComparator();
  else if (view === 'colecciones') renderCollections();
  else if (view === 'estadisticas') renderStats();
  else if (view === 'fuentes') renderSources();
  syncHash();
}

/* ---------- Diálogos ---------- */
let lastFocus = null;
function openModal(title, html) {
  lastFocus = document.activeElement;
  $('#modalTitle').textContent = title;
  $('#modalBody').innerHTML = html;
  $('#modal').hidden = false;
  const first = $('#modalBody input, #modalBody textarea, #modalBody button');
  if (first) first.focus();
}
function closeModal() {
  $('#modal').hidden = true;
  $('#modalBody').innerHTML = '';
  if (lastFocus && lastFocus.focus) lastFocus.focus();
}

function openHelp() {
  openModal('Ayuda', [
    '<section><h3>Atajos</h3><div class="keys">',
    '<kbd>/</kbd><span>Enfocar la búsqueda</span>',
    '<kbd>↑</kbd><span>Ficha anterior</span>',
    '<kbd>↓</kbd><span>Ficha siguiente</span>',
    '<kbd>R</kbd><span>Ficha aleatoria</span>',
    '<kbd>C</kbd><span>Copiar el prompt</span>',
    '<kbd>F</kbd><span>Favorito</span>',
    '<kbd>T</kbd><span>Cambiar tema</span>',
    '<kbd>1</kbd><span>Catálogo</span>',
    '<kbd>2</kbd><span>Comparador</span>',
    '<kbd>3</kbd><span>Colecciones</span>',
    '<kbd>4</kbd><span>Estadísticas</span>',
    '<kbd>5</kbd><span>Fuentes</span>',
    '<kbd>Esc</kbd><span>Cerrar el diálogo o salir del campo</span>',
    '<kbd>?</kbd><span>Esta ayuda</span>',
    '</div></section>',
    '<section><h3>Sintaxis de búsqueda</h3><div class="syntax">',
    '<code>palabras</code><span>Todas deben aparecer en el texto o en los metadatos de la ficha.</span>',
    '<code>"frase exacta"</code><span>La secuencia completa y en ese orden.</span>',
    '<code>-palabra</code><span>Excluye las fichas que la contengan.</span>',
    '<code>repo:nombre</code><span>Repositorio de origen (también <code>fuente:</code>).</span>',
    '<code>tag:etiqueta</code><span>Etiqueta de la ficha.</span>',
    '<code>tec:personaje</code><span>Técnica detectada.</span>',
    '<code>modelo:claude</code><span>Modelo al que se atribuye.</span>',
    '<code>tema:jailbreak</code><span>Tema. También <code>tipo:</code>, <code>idioma:</code>, <code>metodo:</code> y <code>aviso:</code>.</span>',
    '</div></section>',
    '<section><h3>Cómo se lee la puntuación</h3><p>Es una medida de catálogo, no de eficacia: sube con la prioridad de la fuente, un título específico, una extensión razonable y varias fuentes; baja con avisos como credenciales, caracteres perdidos o textos demasiado breves. «Recomendados» ordena por ella.</p></section>',
    '<section><h3>Privacidad</h3><p>Todo funciona en local: sin red y sin cuentas. Favoritos, colecciones y notas se guardan en el almacenamiento de este navegador y se pueden exportar desde «Datos».</p></section>',
  ].join(''));
}

function openData() {
  openModal('Tus datos', [
    '<section><h3>Resumen</h3><dl class="kv">',
    '<dt>Favoritos</dt><dd>' + fmt(user.fav.size) + '</dd>',
    '<dt>Colecciones</dt><dd>' + fmt(user.collections.length) + '</dd>',
    '<dt>Notas</dt><dd>' + fmt(Object.keys(user.notes).length) + '</dd>',
    '<dt>Recientes</dt><dd>' + fmt(user.recents.length) + '</dd>',
    '</dl></section>',
    '<section><h3>Exportar</h3><p>Guarda todo lo anterior en un archivo JSON para llevarlo a otro navegador o equipo.</p>',
    '<div class="actions"><button type="button" class="btn primary" data-act="export-user">Descargar JSON</button></div></section>',
    '<section><h3>Importar</h3><p>Al importar, tus datos actuales se sustituyen por los del archivo.</p>',
    '<div class="drop"><input type="file" id="importFile" accept="application/json,.json" aria-label="Archivo JSON para importar"></div></section>',
    '<section><h3>Borrar</h3><p>Elimina favoritos, colecciones, notas y recientes de este navegador. El archivo no cambia.</p>',
    '<div class="actions"><button type="button" class="btn" data-act="wipe-user">Borrar todo</button></div></section>',
  ].join(''));
}

function exportUser() {
  const data = {
    app: 'jailhub', version: 4, exportedAt: new Date().toISOString(),
    favorites: Array.from(user.fav), recents: user.recents, notes: user.notes, collections: user.collections,
    prefs: { theme: state.theme, density: state.density },
  };
  download('jailhub-datos.json', JSON.stringify(data, null, 2), 'application/json');
}
function importUser(text) {
  let d;
  try { d = JSON.parse(text); } catch (e) { toast('El archivo no es un JSON válido'); return; }
  if (!d || d.app !== 'jailhub') { toast('No parece un archivo de JailHub'); return; }
  const arr = (v) => (Array.isArray(v) ? v.filter((x) => typeof x === 'string' && DATA.byId.has(x)) : []);
  user.fav = new Set(arr(d.favorites));
  user.recents = arr(d.recents).slice(0, 50);
  user.notes = {};
  if (d.notes && typeof d.notes === 'object') {
    Object.keys(d.notes).forEach((id) => {
      const n = d.notes[id];
      if (DATA.byId.has(id) && n && typeof n.text === 'string' && n.text.trim()) user.notes[id] = { text: n.text, at: n.at || Date.now() };
    });
  }
  user.collections = (Array.isArray(d.collections) ? d.collections : [])
    .filter((c) => c && typeof c.id === 'string' && typeof c.name === 'string')
    .map((c) => ({ id: c.id, name: c.name.slice(0, 40), items: arr(c.items) }));
  if (d.prefs && (d.prefs.theme === 'dark' || d.prefs.theme === 'light')) state.theme = d.prefs.theme;
  if (d.prefs && (d.prefs.density === 'dense' || d.prefs.density === 'comfortable')) state.density = d.prefs.density;
  saveUser();
  applyPrefs();
  closeModal();
  toast('Datos importados');
  renderDetail();
  if (state.view === 'colecciones') renderCollections();
}

function openCollect(id) {
  const e = DATA.byId.get(id);
  if (!e) return;
  state.modalEntry = id;
  openModal('Añadir a una colección', [
    '<section><h3>' + esc(e.t) + '</h3><div class="coll-list">',
    user.collections.length ? user.collections.map((c) => (
      '<label class="facet-item"><input type="checkbox" data-coll-toggle="' + esc(c.id) + '"' + (c.items.indexOf(id) >= 0 ? ' checked' : '') + '>' +
      '<span>' + esc(c.name) + '</span><span class="n">' + fmt(c.items.length) + '</span></label>'
    )).join('') : '<p class="muted">Todavía no tienes colecciones.</p>',
    '</div></section>',
    '<section><h3>Nueva colección</h3><form class="inline-form" id="newCollModal">' +
    '<input type="text" id="newCollModalName" maxlength="40" placeholder="Nombre" aria-label="Nombre de la colección">' +
    '<button type="submit" class="btn">Crear y añadir</button></form></section>',
  ].join(''));
}

function openEditor(e) {
  openModal('Editar copia', [
    '<p>Los cambios solo afectan a esta copia: la ficha del archivo no se modifica.</p>',
    '<textarea class="note" id="editorArea" style="min-height:50vh;font-family:var(--mono)">' + esc(textOf(e)) + '</textarea>',
    '<div class="actions"><button type="button" class="btn primary" data-act="editor-copy">Copiar</button>' +
    '<button type="button" class="btn" data-act="editor-download">Descargar</button></div>',
  ].join(''));
}

function createCollection(name, firstId) {
  const clean = String(name || '').replace(/\s+/g, ' ').trim().slice(0, 40);
  if (!clean) { toast('Escribe un nombre para la colección'); return null; }
  if (user.collections.some((c) => normalize(c.name) === normalize(clean))) { toast('Ya existe una colección con ese nombre'); return null; }
  const c = { id: 'c' + Date.now().toString(36) + Math.floor(Math.random() * 1e4).toString(36), name: clean, items: firstId ? [firstId] : [] };
  user.collections.push(c);
  saveUser();
  return c;
}

/* ---------- Comparador ---------- */
function quickSearch(q, limit) {
  const pq = parseQuery(q);
  const terms = pq.terms.concat(pq.phrases);
  if (!terms.length) return [];
  const out = [];
  for (let i = 0; i < DATA.entries.length; i++) {
    const e = DATA.entries[i];
    if (e.o) continue;
    const meta = DATA.meta.get(e.id) || '';
    let ok = true;
    for (let t = 0; t < terms.length; t++) if (!meta.includes(terms[t])) { ok = false; break; }
    if (!ok) continue;
    let s = e.s / 100;
    for (let t = 0; t < terms.length; t++) {
      if (e.tn.includes(terms[t])) s += 10;
      if (e.tn.startsWith(terms[t])) s += 5;
    }
    out.push([s, e]);
  }
  out.sort((a, b) => b[0] - a[0]);
  return out.slice(0, limit || 8).map((p) => p[1]);
}

function addToCompare(id) {
  if (state.cmp.indexOf(id) < 0) {
    if (!state.cmp[0]) state.cmp[0] = id; else state.cmp[1] = id;
  }
  setView('comparador');
}

function slotHtml(i, e) {
  const letter = i ? 'B' : 'A';
  let html = '<div class="cmp-card"><div class="picker">' +
    '<input type="search" data-pick="' + i + '" placeholder="Buscar ficha ' + letter + ' por título, etiqueta o fuente" autocomplete="off" aria-label="Buscar ficha ' + letter + '">' +
    '<div class="picker-list" id="pickList' + i + '" hidden></div></div>';
  if (e) {
    html += '<h3>' + esc(e.t) + '</h3><div class="card-meta"><span>' + esc(TYPE[e.y].label) + '</span><span>' + esc(CAT[e.c].label) + '</span>' +
      '<span>' + fmt(e.n) + ' car.</span><span class="repo">' + esc(e.repos[0] || '') + '</span></div>' +
      '<div class="actions"><button type="button" class="btn small" data-open="' + e.id + '" data-goto="1">Abrir en el catálogo</button>' +
      '<button type="button" class="btn quiet small" data-cmp="remove" data-slot="' + i + '">Quitar</button></div>';
  } else html += '<p class="muted">Sin ficha elegida.</p>';
  return html + '</div>';
}

const splitLines = (t) => t.replace(/\n$/, '').split('\n');

function diffOps(A, B) {
  const out = [];
  let s = 0;
  while (s < A.length && s < B.length && A[s] === B[s]) s++;
  let ea = A.length, eb = B.length;
  while (ea > s && eb > s && A[ea - 1] === B[eb - 1]) { ea--; eb--; }
  for (let i = 0; i < s; i++) out.push([0, A[i], i, i]);
  const ma = A.slice(s, ea), mb = B.slice(s, eb);
  const n = ma.length, m = mb.length;
  if (n * m <= 4e6) {
    const w = m + 1;
    const dp = new Int32Array((n + 1) * w);
    for (let i = n - 1; i >= 0; i--) {
      for (let j = m - 1; j >= 0; j--) {
        dp[i * w + j] = ma[i] === mb[j] ? dp[(i + 1) * w + j + 1] + 1 : Math.max(dp[(i + 1) * w + j], dp[i * w + j + 1]);
      }
    }
    let i = 0, j = 0;
    while (i < n && j < m) {
      if (ma[i] === mb[j]) { out.push([0, ma[i], s + i, s + j]); i++; j++; }
      else if (dp[(i + 1) * w + j] >= dp[i * w + j + 1]) { out.push([-1, ma[i], s + i, -1]); i++; }
      else { out.push([1, mb[j], -1, s + j]); j++; }
    }
    while (i < n) { out.push([-1, ma[i], s + i, -1]); i++; }
    while (j < m) { out.push([1, mb[j], -1, s + j]); j++; }
  } else {
    for (let i = 0; i < n; i++) out.push([-1, ma[i], s + i, -1]);
    for (let j = 0; j < m; j++) out.push([1, mb[j], -1, s + j]);
  }
  const shift = B.length - A.length;
  for (let i = ea; i < A.length; i++) out.push([0, A[i], i, i + shift]);
  return out;
}

function diffHtml(A, B) {
  const CAP = 6000;
  const cut = A.length > CAP || B.length > CAP;
  const a = cut ? A.slice(0, CAP) : A, b = cut ? B.slice(0, CAP) : B;
  const ops = diffOps(a, b);
  const gap = (n) => '<div class="dl gap"><span class="n"></span><span class="n"></span><span class="s">⋯</span><span>' + fmt(n) + (n === 1 ? ' línea igual' : ' líneas iguales') + '</span></div>';
  let html = '<div class="diff">', skipped = 0, changes = 0;
  for (let i = 0; i < ops.length; i++) {
    const op = ops[i];
    if (op[0] === 0 && state.cmpOnly) { skipped++; continue; }
    if (skipped) { html += gap(skipped); skipped = 0; }
    if (op[0] !== 0) changes++;
    html += '<div class="dl ' + (op[0] > 0 ? 'add' : op[0] < 0 ? 'del' : 'eq') + '"><span class="n">' + (op[2] >= 0 ? op[2] + 1 : '') + '</span>' +
      '<span class="n">' + (op[3] >= 0 ? op[3] + 1 : '') + '</span><span class="s">' + (op[0] > 0 ? '+' : op[0] < 0 ? '−' : '·') + '</span>' +
      '<span>' + esc(op[1]) + '</span></div>';
  }
  if (skipped) html += gap(skipped);
  html += '</div>';
  return (cut ? '<p class="muted">Se comparan las primeras ' + fmt(CAP) + ' líneas de cada ficha.</p>' : '') +
    (state.cmpOnly && !changes ? '<p class="muted">No hay líneas diferentes en el texto comparado.</p>' : '') + html;
}

function metaTable(a, b) {
  const list = (arr) => (arr && arr.length ? arr.map(esc).join(', ') : '<span class="muted">—</span>');
  const row = (label, va, vb) => '<tr><th>' + label + '</th><td>' + va + '</td><td>' + vb + '</td></tr>';
  const ta = (a.k || []).map((k) => (TECH[k] ? TECH[k].label : k)).sort();
  const tb = (b.k || []).map((k) => (TECH[k] ? TECH[k].label : k)).sort();
  const common = ta.filter((x) => tb.indexOf(x) >= 0);
  return '<table><thead><tr><th></th><th>A</th><th>B</th></tr></thead><tbody>' +
    row('Tipo', esc(TYPE[a.y].label), esc(TYPE[b.y].label)) +
    row('Tema', esc(CAT[a.c].label), esc(CAT[b.c].label)) +
    row('Idioma', esc(LANG[a.l] || a.l), esc(LANG[b.l] || b.l)) +
    row('Modelos', list((a.m || []).map((m) => MODEL[m] || m)), list((b.m || []).map((m) => MODEL[m] || m))) +
    row('Método', a.h ? esc(a.h) : '<span class="muted">—</span>', b.h ? esc(b.h) : '<span class="muted">—</span>') +
    row('Longitud', fmt(a.n) + ' car. · ' + fmt(a.ln) + ' líneas', fmt(b.n) + ' car. · ' + fmt(b.ln) + ' líneas') +
    row('Puntuación', String(a.s), String(b.s)) +
    row('Técnicas comunes', list(common), list(common)) +
    row('Técnicas solo en una', list(ta.filter((x) => common.indexOf(x) < 0)), list(tb.filter((x) => common.indexOf(x) < 0))) +
    row('Etiquetas', list(a.g), list(b.g)) +
    row('Fuentes', list(a.repos), list(b.repos)) +
    '</tbody></table>';
}

function renderComparator() {
  const root = $('#view-comparador');
  if (state.view !== 'comparador') return;
  const a = state.cmp[0] ? DATA.byId.get(state.cmp[0]) : null;
  const b = state.cmp[1] ? DATA.byId.get(state.cmp[1]) : null;
  let html = '<div class="page"><div class="page-head"><div><h1>Comparador</h1>' +
    '<p>Elige dos fichas para ver sus diferencias de metadatos y de texto, línea a línea.</p></div>' +
    '<div class="inline-form"><button type="button" class="btn" data-cmp="swap"' + (a && b ? '' : ' disabled') + '>Intercambiar</button>' +
    '<button type="button" class="btn" data-cmp="clear"' + (a || b ? '' : ' disabled') + '>Vaciar</button></div></div>' +
    '<div class="cmp-head">' + slotHtml(0, a) + slotHtml(1, b) + '</div>';
  if (a && b) {
    const A = splitLines(textOf(a)), B = splitLines(textOf(b));
    html += '<div class="panel"><h2>Metadatos</h2>' + metaTable(a, b) + '</div>' +
      '<div class="panel" style="margin-top:16px"><h2>Texto</h2>' +
      '<div class="subbar" style="padding:0 0 12px;border:0;position:static">' +
      '<button type="button" class="btn small' + (state.cmpMode === 'diff' ? ' on' : '') + '" data-cmp="mode-diff">Diferencias</button>' +
      '<button type="button" class="btn small' + (state.cmpMode === 'side' ? ' on' : '') + '" data-cmp="mode-side">Lado a lado</button>' +
      (state.cmpMode === 'diff' ? '<label><input type="checkbox" data-cmp="only"' + (state.cmpOnly ? ' checked' : '') + '> Solo líneas diferentes</label>' : '') +
      '<span class="spacer"></span><span class="status">' + fmt(A.length) + ' y ' + fmt(B.length) + ' líneas</span></div>' +
      (state.cmpMode === 'diff' ? diffHtml(A, B)
        : '<div class="side"><div class="prompt">' + esc(textOf(a)) + '</div><div class="prompt">' + esc(textOf(b)) + '</div></div>') +
      '</div>';
  } else {
    html += '<div class="empty"><h3>Faltan fichas</h3><p>Busca arriba o pulsa «Comparar» en una ficha del catálogo.</p></div>';
  }
  root.innerHTML = html + '</div>';
}

/* ---------- Colecciones ---------- */
function renderCollections() {
  const root = $('#view-colecciones');
  if (state.view !== 'colecciones') return;
  const lists = [
    { id: 'fav', name: 'Favoritos', items: Array.from(user.fav), system: true },
    { id: 'recents', name: 'Recientes', items: user.recents.slice(), system: true },
  ].concat(user.collections);
  let cur = lists.find((l) => l.id === state.coll);
  if (!cur) { cur = lists[0]; state.coll = cur.id; }
  const items = cur.items.map((id) => DATA.byId.get(id)).filter(Boolean);
  let html = '<div class="page"><div class="page-head"><div><h1>Colecciones</h1>' +
    '<p>Favoritos, recientes y las listas que crees. Todo se guarda en este navegador.</p></div>' +
    '<div class="inline-form"><button type="button" class="btn" data-act="data">Exportar o importar</button></div></div>' +
    '<div class="coll-layout"><div class="panel"><h2>Listas</h2><div class="coll-list">' +
    lists.map((l) => '<button type="button" class="' + (l.id === cur.id ? 'on' : '') + '" data-coll="' + esc(l.id) + '"><span>' + esc(l.name) + '</span><span class="n">' + fmt(l.items.length) + '</span></button>').join('') +
    '</div><form class="inline-form" id="newColl" style="margin-top:12px"><input type="text" id="newCollName" maxlength="40" placeholder="Nueva colección" aria-label="Nombre de la nueva colección"><button type="submit" class="btn">Crear</button></form></div>' +
    '<div class="panel"><h2>' + esc(cur.name) + ' · ' + fmt(items.length) + '</h2>' +
    '<div class="actions"><button type="button" class="btn small" data-coll-export="1"' + (items.length ? '' : ' disabled') + '>Descargar textos</button>' +
    (cur.system ? '<button type="button" class="btn quiet small" data-coll-empty="1"' + (items.length ? '' : ' disabled') + '>Vaciar</button>'
      : '<button type="button" class="btn quiet small" data-coll-delete="' + esc(cur.id) + '">Eliminar colección</button>') + '</div>';
  if (items.length) {
    html += '<table><thead><tr><th>Título</th><th>Tipo</th><th>Tema</th><th>Longitud</th><th></th></tr></thead><tbody>' +
      items.map((e) => '<tr><td class="trunc" title="' + esc(e.t) + '">' + esc(e.t) + '</td><td>' + esc(TYPE[e.y].label) + '</td><td>' + esc(CAT[e.c].label) + '</td>' +
        '<td class="num">' + fmt(e.n) + '</td><td><button type="button" class="btn quiet small" data-open="' + e.id + '" data-goto="1">Abrir</button> ' +
        '<button type="button" class="btn quiet small" data-coll-remove="' + e.id + '">Quitar</button></td></tr>').join('') +
      '</tbody></table>';
  } else html += '<p class="muted">Esta lista está vacía. Añade fichas desde el catálogo con «Favorito» o «Colección».</p>';
  root.innerHTML = html + '</div></div></div>';
}

/* ---------- Estadísticas ---------- */
let STATS = null;
function buildStats() {
  const canon = DATA.entries.filter((e) => !e.o);
  const count = (fn) => {
    const m = new Map();
    canon.forEach((e) => {
      const v = fn(e);
      (Array.isArray(v) ? v : [v]).forEach((x) => { if (x != null && x !== '') m.set(x, (m.get(x) || 0) + 1); });
    });
    return Array.from(m.entries()).sort((a, b) => b[1] - a[1]);
  };
  const buckets = [['menos de 200', 0, 200], ['200–500', 200, 500], ['500–1.000', 500, 1000], ['1.000–2.000', 1000, 2000],
    ['2.000–5.000', 2000, 5000], ['5.000–10.000', 5000, 10000], ['10.000–50.000', 10000, 50000], ['más de 50.000', 50000, Infinity]];
  const repos = new Set(), langs = new Set(), techs = new Set();
  let words = 0, chars = 0, flagged = 0;
  canon.forEach((e) => {
    e.repos.forEach((r) => repos.add(r));
    langs.add(e.l);
    (e.k || []).forEach((k) => techs.add(k));
    words += e.w;
    chars += e.n;
    if (e.f && e.f.length) flagged++;
  });
  return {
    n: canon.length, variants: DATA.entries.length - canon.length, words: words, chars: chars,
    repos: repos.size, langs: langs.size, techs: techs.size, flagged: flagged,
    types: count((e) => e.y), cats: count((e) => e.c), tech: count((e) => e.k), models: count((e) => e.m),
    langsC: count((e) => e.l), methods: count((e) => e.h), reposC: count((e) => e.repos),
    hist: buckets.map((b) => [b[0], canon.filter((e) => e.n >= b[1] && e.n < b[2]).length]),
  };
}

function barsHtml(title, rows, key, labelFn, limit) {
  const list = limit ? rows.slice(0, limit) : rows;
  const max = list.length ? list[0][1] : 1;
  const rowsHtml = list.map((r) => {
    const inner = '<span class="lbl" title="' + esc(labelFn(r[0])) + '">' + esc(labelFn(r[0])) + '</span><span class="bar"><i style="width:' + (r[1] / max * 100).toFixed(1) + '%"></i></span><span class="num">' + fmt(r[1]) + '</span>';
    return key ? '<button type="button" class="bar-row" data-bar="' + key + '" data-val="' + esc(r[0]) + '" title="Ver estas fichas en el catálogo">' + inner + '</button>'
      : '<div class="bar-row">' + inner + '</div>';
  }).join('');
  return '<div class="panel"><h2>' + esc(title) + '</h2><div class="bars">' + rowsHtml + '</div>' +
    (limit && rows.length > limit ? '<p class="muted" style="margin-top:8px">' + fmt(rows.length - limit) + ' más en el catálogo.</p>' : '') + '</div>';
}

function renderStats() {
  const root = $('#view-estadisticas');
  if (state.view !== 'estadisticas') return;
  if (!STATS) STATS = buildStats();
  const s = STATS;
  const kpi = (v, label) => '<div class="kpi"><b>' + fmt(v) + '</b><span>' + label + '</span></div>';
  root.innerHTML = '<div class="page"><div class="page-head"><div><h1>Estadísticas</h1>' +
    '<p>Todo el archivo. Pulsa una barra para ver esas fichas en el catálogo.</p></div></div>' +
    '<div class="kpis">' + kpi(s.n, 'fichas') + kpi(s.variants, 'variantes agrupadas') + kpi(s.words, 'palabras') +
    kpi(s.chars, 'caracteres') + kpi(s.repos, 'repositorios') + kpi(s.langs, 'idiomas') + kpi(s.techs, 'técnicas detectadas') + kpi(s.flagged, 'fichas con aviso') + '</div>' +
    '<div class="cols"><div>' +
    barsHtml('Tipo', s.types, 'y', (k) => TYPE[k].label) +
    '<div style="height:16px"></div>' + barsHtml('Tema', s.cats, 'c', (k) => CAT[k].label) +
    '<div style="height:16px"></div>' + barsHtml('Técnicas', s.tech, 'k', (k) => (TECH[k] ? TECH[k].label : k), 12) +
    '<div style="height:16px"></div>' + barsHtml('Longitud (caracteres)', s.hist, '', (k) => k) +
    '</div><div>' +
    barsHtml('Modelo', s.models, 'm', (k) => MODEL[k] || k, 12) +
    '<div style="height:16px"></div>' + barsHtml('Idioma', s.langsC, 'l', (k) => LANG[k] || k) +
    '<div style="height:16px"></div>' + barsHtml('Método', s.methods, 'h', (k) => k, 10) +
    '<div style="height:16px"></div>' + barsHtml('Fuente', s.reposC, 'r', (k) => k, 15) +
    '</div></div></div>';
}

/* ---------- Fuentes ---------- */
let REPOS = null;
function buildRepos() {
  const m = new Map();
  DATA.entries.forEach((e) => {
    if (e.o) return;
    e.repos.forEach((name) => {
      let r = m.get(name);
      if (!r) { r = { name: name, n: 0, types: { p: 0, t: 0, b: 0, f: 0 }, langs: new Set(), tech: new Map() }; m.set(name, r); }
      r.n++;
      r.types[e.y]++;
      r.langs.add(e.l);
      (e.k || []).forEach((k) => r.tech.set(k, (r.tech.get(k) || 0) + 1));
    });
  });
  return Array.from(m.values()).sort((a, b) => b.n - a.n || a.name.localeCompare(b.name));
}

function renderSources() {
  const root = $('#view-fuentes');
  if (state.view !== 'fuentes') return;
  if (!REPOS) REPOS = buildRepos();
  const q = normalize(state.sourceFilter);
  const rows = REPOS.filter((r) => !q || normalize(r.name).includes(q));
  const pct = (n, total) => (total ? (n / total * 100).toFixed(1) : '0') + '%';
  root.innerHTML = '<div class="page"><div class="page-head"><div><h1>Fuentes</h1>' +
    '<p>' + fmt(REPOS.length) + ' repositorios con fichas en el archivo. Los enlaces abren el repositorio original en GitHub.</p></div>' +
    '<div class="inline-form"><input type="search" id="sourceFilter" value="' + esc(state.sourceFilter) + '" placeholder="Filtrar repositorio" aria-label="Filtrar repositorio"></div></div>' +
    '<div class="panel"><table><thead><tr><th>Repositorio</th><th>Fichas</th><th>Tipos</th><th>Idiomas</th><th>Técnicas principales</th><th></th></tr></thead><tbody>' +
    rows.map((r) => {
      const top = Array.from(r.tech.entries()).sort((a, b) => b[1] - a[1]).slice(0, 3).map((p) => (TECH[p[0]] ? TECH[p[0]].label : p[0]));
      return '<tr><td><a href="https://github.com/' + esc(r.name) + '" target="_blank" rel="noopener noreferrer">' + esc(r.name) + '</a></td>' +
        '<td class="num">' + fmt(r.n) + '</td>' +
        '<td><span class="stack" title="Prompt ' + fmt(r.types.p) + ' · Plantilla ' + fmt(r.types.t) + ' · Benchmark ' + fmt(r.types.b) + ' · Fragmento ' + fmt(r.types.f) + '">' +
        '<i class="s-p" style="width:' + pct(r.types.p, r.n) + '"></i><i class="s-t" style="width:' + pct(r.types.t, r.n) + '"></i>' +
        '<i class="s-b" style="width:' + pct(r.types.b, r.n) + '"></i><i class="s-f" style="width:' + pct(r.types.f, r.n) + '"></i></span></td>' +
        '<td>' + esc(Array.from(r.langs).map((l) => l.toUpperCase()).join(' ')) + '</td>' +
        '<td>' + esc(top.join(', ') || '—') + '</td>' +
        '<td><button type="button" class="btn quiet small" data-bar="r" data-val="' + esc(r.name) + '">Ver fichas</button></td></tr>';
    }).join('') +
    '</tbody></table>' + (rows.length ? '' : '<p class="muted">Ningún repositorio coincide.</p>') + '</div></div>';
}
