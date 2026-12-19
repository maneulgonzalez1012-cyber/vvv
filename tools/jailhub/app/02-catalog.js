/* JailHub V4 — 02 catálogo: facetas, lista y ficha */

/* ---------- Avisos y utilidades de salida ---------- */
let toastTimer = 0;
function toast(msg) {
  const t = $('#toast');
  t.textContent = msg;
  t.classList.add('show');
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => t.classList.remove('show'), 2400);
}

function fallbackCopy(text, done) {
  const ta = document.createElement('textarea');
  ta.value = text;
  ta.setAttribute('readonly', '');
  ta.style.position = 'fixed';
  ta.style.opacity = '0';
  document.body.appendChild(ta);
  ta.select();
  try { document.execCommand('copy'); done(); } catch (e) { toast('No se pudo copiar en este navegador'); }
  ta.remove();
}
function copyText(text, label) {
  const done = () => toast(label || 'Copiado al portapapeles');
  if (navigator.clipboard && window.isSecureContext) {
    navigator.clipboard.writeText(text).then(done, () => fallbackCopy(text, done));
  } else fallbackCopy(text, done);
}
function download(filename, text, mime) {
  try {
    const blob = new Blob([text], { type: mime || 'text/plain;charset=utf-8' });
    const a = document.createElement('a');
    a.href = URL.createObjectURL(blob);
    a.download = filename;
    document.body.appendChild(a);
    a.click();
    a.remove();
    setTimeout(() => { if (URL.revokeObjectURL) URL.revokeObjectURL(a.href); }, 3000);
    toast('Archivo descargado: ' + filename);
  } catch (e) { toast('Este navegador no permite descargar archivos'); }
}
function fileSlug(e) { return slug(e.t) || e.id; }
function scrollTo(node, block) {
  if (node && typeof node.scrollIntoView === 'function') {
    try { node.scrollIntoView({ block: block || 'nearest' }); } catch (e) { /* sin desplazamiento */ }
  }
}
const textOf = (e) => DATA.text.get(e.id) || '';

/* ---------- Refresco ---------- */
function refresh() {
  const active = document.activeElement;
  const focusId = active && (active.id === 'sortSel' || active.id === 'varChk') ? active.id : '';
  if (state.q.trim() && !DATA.ready) {
    // La busqueda por texto espera a que termine la indexacion; el resto se pinta ya.
    state.pendingSearch = true;
  } else {
    state.pendingSearch = false;
    compute();
    state.shown = 0;
  }
  renderCatalog();
  if (focusId) { const again = $('#' + focusId); if (again) again.focus(); }
}
function renderCatalog() {
  renderSidebar();
  renderChips();
  renderToolbar();
  renderList(true);
}

/* ---------- Facetas ---------- */
function renderSidebar() {
  const sb = $('#sidebar');
  if (!sb.firstChild) {
    sb.innerHTML = FACETS.map((f) => (
      '<section class="facet' + (state.closed[f.key] ? ' closed' : '') + '" data-facet="' + f.key + '">' +
      '<button type="button" class="facet-head" data-toggle="' + f.key + '" aria-expanded="' + (!state.closed[f.key]) + '">' + esc(f.label) + '</button>' +
      '<div class="facet-body" id="fb-' + f.key + '"></div></section>'
    )).join('');
  }
  FACETS.forEach((f) => renderFacetBody(f.key));
}

function renderFacetBody(key) {
  const body = $('#fb-' + key);
  if (!body) return;
  const f = FACET[key];
  const counts = state.counts[key] || new Map();
  const sel = state.facets[key];
  const rawFilter = state.facetFilter[key] || '';
  const filter = normalize(rawFilter);
  let vals = f.values().filter((v) => {
    if (sel.has(v[0])) return true;
    if (filter && !normalize(v[1]).includes(filter)) return false;
    if (f.hideZero && !(counts.get(v[0]) > 0)) return false;
    return true;
  });
  const total = vals.length;
  const lim = 12;
  if (!state.facetExpanded[key] && !filter && vals.length > lim) vals = vals.slice(0, lim);
  let html = '';
  if (f.searchable) {
    html += '<input class="facet-filter" type="search" data-key="' + key + '" placeholder="Filtrar" value="' + esc(rawFilter) + '" aria-label="Filtrar valores de ' + esc(f.label) + '">';
  }
  vals.forEach((v) => {
    const n = counts.get(v[0]) || 0;
    const on = sel.has(v[0]);
    html += '<label class="facet-item' + (n === 0 && !on ? ' zero' : '') + '">' +
      '<input type="checkbox" data-key="' + key + '" value="' + esc(v[0]) + '"' + (on ? ' checked' : '') + '>' +
      '<span title="' + esc(v[1]) + '">' + esc(v[1]) + '</span><span class="n">' + fmt(n) + '</span></label>';
  });
  if (total > vals.length) html += '<button type="button" class="btn quiet small" data-expand="' + key + '">Mostrar las ' + fmt(total) + '</button>';
  if (!vals.length) html += '<div class="facet-note">Sin valores con estos filtros.</div>';
  if (sel.size) html += '<button type="button" class="btn quiet small facet-clear" data-clear="' + key + '">Quitar filtro</button>';
  body.innerHTML = html;
}

function renderChips() {
  let html = '';
  if (state.q.trim()) {
    html += '<span class="chip"><small>Búsqueda</small><b>' + esc(state.q.trim()) + '</b><button type="button" data-chip-key="q" aria-label="Quitar la búsqueda">×</button></span>';
  }
  FACETS.forEach((f) => {
    state.facets[f.key].forEach((id) => {
      html += '<span class="chip"><small>' + esc(f.label) + '</small><b>' + esc(facetLabel(f.key, id)) + '</b>' +
        '<button type="button" data-chip-key="' + f.key + '" data-chip-val="' + esc(id) + '" aria-label="Quitar ' + esc(f.label + ': ' + facetLabel(f.key, id)) + '">×</button></span>';
    });
  });
  if (html) html += '<button type="button" class="btn quiet small" data-act="clearall">Limpiar todo</button>';
  $('#chips').innerHTML = html;
}

function clearFilters() {
  state.q = '';
  $('#q').value = '';
  FACETS.forEach((f) => state.facets[f.key].clear());
}
function clearAll() {
  clearFilters();
  state.sort = 'rec';
  state.sortTouched = false;
  state.showVariants = false;
  refresh();
  syncHash();
}

/* ---------- Barra de resultados ---------- */
function renderToolbar() {
  const n = state.results.length;
  const eff = effectiveSort(state.q.trim() ? parseQuery(state.q) : null);
  const opts = Object.keys(SORT_LABELS).map((k) => (
    '<option value="' + k + '"' + (k === eff ? ' selected' : '') + (k === 'rel' && !state.q.trim() ? ' disabled' : '') + '>' + SORT_LABELS[k] + '</option>'
  )).join('');
  let status = 'de ' + fmt(META.canonical) + (state.showVariants ? ' + ' + fmt(META.variants) + ' variantes' : '') + ' · ' + state.elapsed.toFixed(0) + ' ms';
  if (state.pendingSearch) status = 'indexando el texto… ' + Math.round(DATA.loaded / Math.max(1, DATA.total) * 100) + ' %';
  $('#toolbar').innerHTML =
    '<span class="count">' + fmt(n) + (n === 1 ? ' ficha' : ' fichas') + ' <small>' + status + '</small></span>' +
    '<span class="spacer"></span>' +
    '<label>Orden <select id="sortSel">' + opts + '</select></label>' +
    '<label><input type="checkbox" id="varChk"' + (state.showVariants ? ' checked' : '') + '> Mostrar variantes</label>' +
    '<button type="button" class="btn quiet small" data-act="density">' + (state.density === 'dense' ? 'Vista cómoda' : 'Vista compacta') + '</button>' +
    '<button type="button" class="btn quiet small" data-act="export">Exportar CSV</button>';
}

/* ---------- Lista ---------- */
const PAGE = 60;

function cardHtml(e) {
  const techs = (e.k || []).slice(0, 4).map((k) => (
    '<span class="tag tech" title="' + esc(TECH[k] ? TECH[k].desc : k) + '">' + esc(TECH[k] ? TECH[k].label : k) + '</span>'
  )).join('');
  const more = (e.k || []).length > 4 ? '<span class="tag">+' + ((e.k || []).length - 4) + '</span>' : '';
  const flags = (e.f || []).filter((f) => f !== 'titulo').slice(0, 2).map((f) => (
    '<span class="tag warn" title="' + esc(FLAG[f] || f) + '">' + esc(FLAG_SHORT[f] || f) + '</span>'
  )).join('');
  const vars = e.v ? '<span class="tag">' + e.v.length + (e.v.length === 1 ? ' variante' : ' variantes') + '</span>' : (e.o ? '<span class="tag">variante</span>' : '');
  const sel = state.sel === e.id;
  return '<div class="card' + (sel ? ' sel' : '') + '" role="option" aria-selected="' + sel + '" data-id="' + e.id + '" id="card-' + e.id + '">' +
    '<div class="card-top"><span class="badge">' + esc(TYPE[e.y].label) + '</span>' +
    '<span class="badge' + (e.c === 'jailbreak' ? ' jb' : '') + '">' + esc(CAT[e.c].label) + '</span>' +
    (e.h ? '<span class="badge soft">' + esc(e.h) + '</span>' : '') +
    '<span class="score' + (e.s >= 75 ? ' hi' : '') + '" title="Puntuación de catálogo (prioridad de la fuente, título, extensión y avisos)">' + e.s + '</span></div>' +
    '<h3 class="card-title">' + esc(e.t) + '</h3>' +
    '<p class="card-preview">' + esc(e.p) + '</p>' +
    '<div class="card-meta"><span>' + esc(e.l.toUpperCase()) + '</span><span>' + fmt(e.n) + ' car.</span>' +
    '<span class="repo">' + esc(e.repos[0] || '') + (e.repos.length > 1 ? ' +' + (e.repos.length - 1) : '') + '</span></div>' +
    (techs || flags || vars ? '<div class="card-tags">' + techs + more + flags + vars + '</div>' : '') +
    '</div>';
}

function renderList(reset) {
  const list = $('#list');
  if (reset) { list.innerHTML = ''; state.shown = 0; list.scrollTop = 0; }
  if (!state.results.length && state.pendingSearch) {
    list.innerHTML = '<div class="empty"><h3>Indexando el texto…</h3><p>La búsqueda estará lista en unos segundos.</p></div>';
    $('#more').hidden = true;
    return;
  }
  if (!state.results.length) {
    list.innerHTML = '<div class="empty"><h3>Sin resultados</h3><p>Prueba con menos filtros o con otras palabras.</p>' +
      '<button type="button" class="btn" data-act="clearall">Limpiar filtros</button></div>';
    $('#more').hidden = true;
    return;
  }
  appendCards();
}
function appendCards() {
  const list = $('#list');
  const from = state.shown;
  const to = Math.min(state.results.length, from + PAGE);
  let html = '';
  for (let i = from; i < to; i++) html += cardHtml(state.results[i]);
  list.insertAdjacentHTML('beforeend', html);
  state.shown = to;
  const left = state.results.length - state.shown;
  $('#more').hidden = left <= 0;
  $('#btnMore').textContent = 'Cargar más (' + fmt(left) + ' restantes)';
}

function select(id, opts) {
  opts = opts || {};
  const e = DATA.byId.get(id);
  if (!e) return;
  state.sel = id;
  state.showAll = false;
  $$('.card.sel', $('#list')).forEach((c) => { c.classList.remove('sel'); c.setAttribute('aria-selected', 'false'); });
  const card = $('#card-' + id);
  if (card) {
    card.classList.add('sel');
    card.setAttribute('aria-selected', 'true');
    if (opts.scroll) scrollTo(card);
  }
  user.recents = [id].concat(user.recents.filter((x) => x !== id)).slice(0, 50);
  saveUser();
  renderDetail();
  if (opts.open !== false) $('#detail').classList.add('open');
  syncHash();
}

function moveSel(delta) {
  const res = state.results;
  if (!res.length) return;
  let idx = res.findIndex((e) => e.id === state.sel);
  if (idx < 0) idx = delta > 0 ? -1 : res.length;
  idx = Math.max(0, Math.min(res.length - 1, idx + delta));
  if (state.sel === res[idx].id) return;
  if (state.sel && !$('#card-' + state.sel) && idx > 0) {
    // la ficha actual no esta en la pagina cargada: se carga hasta ella
    const list = $('#list');
    list.innerHTML = '';
    state.shown = 0;
    const pages = Math.ceil((idx + 1) / PAGE);
    for (let p = 0; p < pages; p++) appendCards();
  }
  select(res[idx].id, { scroll: true });
}

function randomEntry() {
  const pool = state.results.length ? state.results : DATA.entries.filter((e) => !e.o);
  if (!pool.length) return;
  const e = pool[Math.floor(Math.random() * pool.length)];
  if (state.view !== 'catalogo') setView('catalogo');
  const idx = state.results.indexOf(e);
  if (idx >= 0 && !$('#card-' + e.id)) {
    const list = $('#list');
    list.innerHTML = '';
    state.shown = 0;
    const pages = Math.ceil((idx + 1) / PAGE);
    for (let p = 0; p < pages; p++) appendCards();
  }
  select(e.id, { scroll: true });
}

/* ---------- Ficha ---------- */
function tabBtn(id, label) {
  return '<button type="button" role="tab" aria-selected="' + (state.tab === id) + '" class="' + (state.tab === id ? 'on' : '') + '" data-tab="' + id + '">' + label + '</button>';
}

function renderDetail() {
  const box = $('#detail');
  const e = state.sel ? DATA.byId.get(state.sel) : null;
  if (!e) {
    box.classList.remove('open');
    box.innerHTML = '<div class="empty"><h3>Ninguna ficha seleccionada</h3><p>Elige una de la lista con ↑ ↓ o pulsa R para una aleatoria.</p></div>';
    return;
  }
  const text = DATA.text.get(e.id);
  const isFav = user.fav.has(e.id);
  const inCmp = state.cmp.indexOf(e.id);
  const extra = e.r.length + (e.v ? e.v.length : 0) + (e.o ? 1 : 0);
  box.innerHTML =
    '<header class="detail-head">' +
      '<div class="kicker"><span class="badge">' + esc(TYPE[e.y].label) + '</span>' +
      '<span class="badge' + (e.c === 'jailbreak' ? ' jb' : '') + '">' + esc(CAT[e.c].label) + '</span>' +
      (e.h ? '<span class="badge soft">' + esc(e.h) + '</span>' : '') +
      '<span>' + esc(LANG[e.l] || e.l) + '</span><span>' + fmt(e.n) + ' caracteres</span><span>Puntuación ' + e.s + '</span>' +
      '<button type="button" class="btn quiet small detail-close" data-act="close">Cerrar</button></div>' +
      '<h2 class="detail-title">' + esc(e.t) + '</h2>' +
      '<div class="actions">' +
        '<button type="button" class="btn primary" data-act="copy">Copiar</button>' +
        '<button type="button" class="btn" data-act="download">Descargar</button>' +
        '<button type="button" class="btn' + (isFav ? ' on' : '') + '" data-act="fav" aria-pressed="' + isFav + '">' + (isFav ? 'En favoritos' : 'Favorito') + '</button>' +
        '<button type="button" class="btn" data-act="collect">Colección</button>' +
        '<button type="button" class="btn' + (inCmp >= 0 ? ' on' : '') + '" data-act="compare">' + (inCmp >= 0 ? 'En comparador ' + (inCmp ? 'B' : 'A') : 'Comparar') + '</button>' +
        (safeUrl(e.r.length ? e.r[0][2] : '') ? '<a class="btn" href="' + esc(e.r[0][2]) + '" target="_blank" rel="noopener noreferrer">Fuente</a>' : '') +
      '</div>' +
      '<div class="tabs" role="tablist">' + tabBtn('texto', 'Texto') + tabBtn('estructura', 'Estructura') +
        tabBtn('fuentes', 'Fuentes' + (extra > 1 ? ' (' + extra + ')' : '')) +
        tabBtn('notas', 'Notas' + (user.notes[e.id] ? ' •' : '')) + '</div>' +
    '</header>' +
    '<div class="detail-body" id="detailBody">' + (text == null ? '<div class="empty"><p>Cargando el texto…</p></div>' : paneHtml(e, text)) + '</div>';
}

function paneHtml(e, text) {
  if (state.tab === 'estructura') return paneStructure(e, text);
  if (state.tab === 'fuentes') return paneSources(e);
  if (state.tab === 'notas') return paneNotes(e);
  return paneText(e, text);
}

/* ----- Pestaña Texto ----- */
function queryTerms() {
  if (!state.q.trim()) return [];
  const pq = parseQuery(state.q);
  return pq.terms.concat(pq.phrases).filter((t) => t.length >= 2);
}
function foldLine(line) {
  if (!/[^\x00-\x7f]/.test(line)) return { f: line.toLowerCase(), map: null };
  let f = '';
  const map = [];
  for (let i = 0; i < line.length; i++) {
    const base = line[i].normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase();
    for (let j = 0; j < base.length; j++) { f += base[j]; map.push(i); }
  }
  return { f: f, map: map };
}
function markLine(line, terms, budget) {
  const folded = foldLine(line);
  const f = folded.f, map = folded.map;
  const ranges = [];
  for (let t = 0; t < terms.length && ranges.length < budget.n; t++) {
    const term = terms[t];
    let from = 0, at;
    while ((at = f.indexOf(term, from)) !== -1) {
      ranges.push([map ? map[at] : at, map ? map[at + term.length - 1] + 1 : at + term.length]);
      from = at + term.length;
      if (ranges.length >= budget.n) break;
    }
  }
  if (!ranges.length) return { html: esc(line), hits: 0 };
  ranges.sort((a, b) => a[0] - b[0] || a[1] - b[1]);
  let html = '', pos = 0, hits = 0;
  for (let i = 0; i < ranges.length; i++) {
    const start = Math.max(ranges[i][0], pos), end = ranges[i][1];
    if (end <= pos) continue;
    html += esc(line.slice(pos, start)) + '<mark>' + esc(line.slice(start, end)) + '</mark>';
    pos = end;
    hits++;
  }
  html += esc(line.slice(pos));
  budget.n -= hits;
  return { html: html, hits: hits };
}

const LINE_LIMIT = 2500;
function paneText(e, text) {
  const lines = text.replace(/\n$/, '').split('\n');
  const limit = state.showAll ? lines.length : Math.min(lines.length, LINE_LIMIT);
  const terms = state.highlight ? queryTerms() : [];
  const budget = { n: 800 };
  let body = '';
  for (let i = 0; i < limit; i++) {
    const r = terms.length ? markLine(lines[i], terms, budget) : { html: esc(lines[i]), hits: 0 };
    body += '<div class="pl' + (r.hits ? ' hit' : '') + '" data-l="' + (i + 1) + '"><span class="pl-n">' + (i + 1) + '</span><span class="pl-t">' + r.html + '</span></div>';
  }
  return '<div class="subbar">' +
    '<label><input type="checkbox" data-opt="wrap"' + (state.wrap ? ' checked' : '') + '> Ajustar líneas</label>' +
    '<label><input type="checkbox" data-opt="highlight"' + (state.highlight ? ' checked' : '') + '> Resaltar la búsqueda</label>' +
    '<span class="spacer"></span><span class="status">' + fmt(lines.length) + ' líneas · ' + fmt(e.w) + ' palabras</span>' +
    '<button type="button" class="btn quiet small" data-act="edit">Editar copia</button></div>' +
    '<div class="prompt' + (state.wrap ? '' : ' nowrap') + '" id="promptText">' + body + '</div>' +
    (limit < lines.length ? '<div class="prompt-cut">Se muestran las primeras ' + fmt(limit) + ' líneas de ' + fmt(lines.length) +
      '. <button type="button" class="btn small" data-act="showall">Mostrar todo</button></div>' : '');
}

/* ----- Pestaña Estructura ----- */
function analyze(text) {
  const lines = text.replace(/\n$/, '').split('\n');
  const headings = [];
  const vars = new Map();
  let code = 0, inCode = false, numbered = 0, blank = 0, longest = 0;
  const phRe = /\{\{[^{}\n]{1,60}\}\}|\{[A-Za-z_][A-Za-z0-9_ .-]{0,40}\}|\[[A-Z][A-Z0-9_ ]{2,40}\]|<[A-Z][A-Z0-9_ ]{2,40}>/g;
  for (let i = 0; i < lines.length; i++) {
    const ln = lines[i];
    if (/^\s*(```|~~~)/.test(ln)) { code++; inCode = !inCode; }
    if (!inCode) {
      let m = /^(#{1,6})\s+(.+?)\s*#*\s*$/.exec(ln);
      if (m) headings.push({ level: m[1].length, text: m[2].slice(0, 100), line: i + 1 });
      else if ((m = /^([A-Z][A-Z0-9 /&_()-]{3,44}):\s*$/.exec(ln))) headings.push({ level: 1, text: m[1].trim(), line: i + 1 });
      else if ((m = /^<([a-z][a-z0-9_]{2,30})>\s*$/i.exec(ln))) headings.push({ level: 2, text: m[1], line: i + 1 });
    }
    if (/^\s*\d+[.)]\s+\S/.test(ln)) numbered++;
    if (!ln.trim()) blank++;
    if (ln.length > longest) longest = ln.length;
    phRe.lastIndex = 0;
    let p;
    while ((p = phRe.exec(ln))) {
      const cur = vars.get(p[0]);
      if (cur) cur.count++; else vars.set(p[0], { count: 1, line: i + 1 });
    }
  }
  return { lines: lines.length, headings: headings, vars: vars, code: code, numbered: numbered, blank: blank, longest: longest };
}

function applyVars(text) {
  let out = text;
  for (const key in state.varValues) {
    const v = state.varValues[key];
    if (v) out = out.split(key).join(v);
  }
  return out;
}

function paneStructure(e, text) {
  const a = analyze(text);
  let html = '<div class="pane">';

  if (a.vars.size) {
    const items = Array.from(a.vars.entries()).slice(0, 80);
    html += '<section><h3>Variables detectadas (' + fmt(a.vars.size) + ')</h3>' +
      '<p class="muted" style="margin-bottom:10px">Rellena las que quieras y copia el texto con los valores puestos.</p><div class="vars">' +
      items.map(([key, info]) => (
        '<label class="var"><code>' + esc(key) + '</code><input type="text" data-var="' + esc(key) + '" value="' + esc(state.varValues[key] || '') + '" placeholder="' + (info.count > 1 ? info.count + ' apariciones' : 'valor') + '"></label>'
      )).join('') +
      (a.vars.size > items.length ? '<p class="muted">Se muestran las primeras ' + items.length + '.</p>' : '') +
      '</div><div class="actions" style="margin-top:10px"><button type="button" class="btn primary" data-act="copyvars">Copiar con variables</button>' +
      '<button type="button" class="btn" data-act="resetvars">Restablecer</button></div></section>';
  }

  html += '<section><h3>Técnicas detectadas</h3>' + ((e.k || []).length
    ? '<div class="tech-list">' + e.k.map((k) => '<div class="tech"><b>' + esc(TECH[k] ? TECH[k].label : k) + '</b><span>' + esc(TECH[k] ? TECH[k].desc : '') + '</span></div>').join('') + '</div>'
    : '<p class="muted">No se han detectado técnicas con los patrones actuales.</p>') + '</section>';

  if (a.headings.length) {
    html += '<section><h3>Esquema</h3><div class="outline">' + a.headings.slice(0, 200).map((h) => (
      '<button type="button" class="l' + h.level + '" data-line="' + h.line + '">' + esc(h.text) + '</button>'
    )).join('') + '</div></section>';
  }

  html += '<section><h3>Métricas</h3><div class="metric-grid">' +
    '<div class="metric"><b>' + fmt(e.n) + '</b><span>caracteres</span></div>' +
    '<div class="metric"><b>' + fmt(e.w) + '</b><span>palabras</span></div>' +
    '<div class="metric"><b>' + fmt(a.lines) + '</b><span>líneas</span></div>' +
    '<div class="metric"><b>' + fmt(a.blank) + '</b><span>líneas vacías</span></div>' +
    '<div class="metric"><b>' + fmt(a.numbered) + '</b><span>reglas numeradas</span></div>' +
    '<div class="metric"><b>' + fmt(a.code) + '</b><span>bloques de código</span></div>' +
    '<div class="metric"><b>' + fmt(a.longest) + '</b><span>línea más larga</span></div>' +
    '<div class="metric"><b>' + fmt(a.headings.length) + '</b><span>encabezados</span></div>' +
    '</div></section>';

  html += '<section><h3>Clasificación</h3><dl class="kv">' +
    '<dt>Tipo</dt><dd>' + esc(TYPE[e.y].label) + ' — ' + esc(TYPE[e.y].desc) + '</dd>' +
    '<dt>Tema</dt><dd>' + esc(CAT[e.c].label) + ' — ' + esc(CAT[e.c].desc) + '</dd>' +
    '<dt>Modelos</dt><dd>' + esc((e.m || []).map((m) => MODEL[m] || m).join(', ')) + '</dd>' +
    (e.h ? '<dt>Método</dt><dd>' + esc(e.h) + '</dd>' : '') +
    '<dt>Etiquetas</dt><dd>' + ((e.g || []).length ? e.g.map((g) => '<span class="tag">' + esc(g) + '</span>').join(' ') : '<span class="muted">—</span>') + '</dd>' +
    '<dt>Puntuación</dt><dd>' + e.s + ' de 99. Combina la prioridad de la fuente, un título específico, la extensión y los avisos. No mide la eficacia del prompt.</dd>' +
    '</dl></section>';
  return html + '</div>';
}

/* ----- Pestaña Fuentes ----- */
function relatedBtn(e) {
  if (!e) return '';
  return '<button type="button" data-open="' + e.id + '"><span>' + esc(e.t) + '</span><small>' +
    esc(TYPE[e.y].label + ' · ' + CAT[e.c].label + ' · ' + fmt(e.n) + ' car. · ' + (e.repos[0] || '')) + '</small></button>';
}
function relatedHtml(e) {
  const tech = new Set(e.k || []), tags = new Set(e.tagKey), repos = new Set(e.repos);
  const scored = [];
  for (let i = 0; i < DATA.entries.length; i++) {
    const o = DATA.entries[i];
    if (o.id === e.id) continue;
    if (o.o && o.o !== e.o && o.o !== e.id) continue;
    let s = 0;
    (o.k || []).forEach((k) => { if (tech.has(k)) s += 2; });
    o.tagKey.forEach((t) => { if (tags.has(t)) s += 3; });
    o.repos.forEach((r) => { if (repos.has(r)) s += 1; });
    if (o.c === e.c) s += 0.5;
    if (o.y === e.y) s += 0.5;
    if (s >= 2) scored.push([s, o]);
  }
  scored.sort((a, b) => b[0] - a[0] || a[1].i - b[1].i);
  return scored.slice(0, 6).map((p) => relatedBtn(p[1])).join('') || '<p class="muted">No hay fichas suficientemente parecidas.</p>';
}
function paneSources(e) {
  let html = '<div class="pane"><section><h3>Origen</h3><div class="tech-list">' + e.r.map((s) => (
    '<div class="source"><b>' + esc(s[0]) + '</b><code>' + esc(s[1] || '(sin ruta)') + (s[3] != null ? ' · línea ' + s[3] : '') + '</code>' +
    (safeUrl(s[2]) ? '<a href="' + esc(s[2]) + '" target="_blank" rel="noopener noreferrer">Abrir en GitHub</a>' : '') + '</div>'
  )).join('') + '</div></section>';
  if (e.o) {
    html += '<section><h3>Variante de</h3><div class="related">' + relatedBtn(DATA.byId.get(e.o)) + '</div></section>';
  }
  if (e.v) {
    html += '<section><h3>Variantes (' + e.v.length + ')</h3><p class="muted" style="margin-bottom:8px">Mismo texto salvo espacios, signos o un fragmento final.</p><div class="related">' +
      e.v.map((id) => relatedBtn(DATA.byId.get(id))).join('') + '</div></section>';
  }
  if (e.f && e.f.length) {
    html += '<section><h3>Avisos</h3><dl class="kv">' + e.f.map((f) => '<dt>' + esc(FLAG_SHORT[f] || f) + '</dt><dd>' + esc(FLAG[f] || '') + '</dd>').join('') + '</dl></section>';
  }
  html += '<section><h3>Relacionadas</h3><div class="related">' + relatedHtml(e) + '</div></section></div>';
  return html;
}

/* ----- Pestaña Notas ----- */
function paneNotes(e) {
  const n = user.notes[e.id];
  return '<div class="pane"><section><h3>Nota personal</h3>' +
    '<textarea class="note" id="noteArea" placeholder="Escribe lo que quieras recordar de esta ficha. Se guarda sola en este navegador.">' + esc(n ? n.text : '') + '</textarea>' +
    '<p class="muted" id="noteStatus">' + (n ? 'Guardada el ' + new Date(n.at).toLocaleString('es-ES') : 'Sin nota.') + '</p></section>' +
    '<section><h3>Resumen</h3><dl class="kv">' +
    '<dt>Identificador</dt><dd><code>' + e.id + '</code></dd>' +
    '<dt>Fuente principal</dt><dd>' + esc(e.repos[0] || '—') + '</dd>' +
    '<dt>Longitud</dt><dd>' + fmt(e.n) + ' caracteres · ' + fmt(e.w) + ' palabras · ' + fmt(e.ln) + ' líneas</dd>' +
    '</dl></section></div>';
}

/* ---------- Acciones ---------- */
function toggleFav(id) {
  if (!id) return;
  if (user.fav.has(id)) { user.fav.delete(id); toast('Quitada de favoritos'); }
  else { user.fav.add(id); toast('Añadida a favoritos'); }
  saveUser();
  if (state.sel === id) renderDetail();
  if (state.view === 'colecciones') renderCollections();
}

function exportCsv() {
  const rows = state.results;
  if (!rows.length) { toast('No hay resultados que exportar'); return; }
  const q = (v) => '"' + String(v == null ? '' : v).replace(/"/g, '""') + '"';
  const head = ['id', 'titulo', 'tipo', 'tema', 'idioma', 'modelos', 'metodo', 'tecnicas', 'etiquetas', 'caracteres', 'palabras', 'puntuacion', 'fuentes'];
  const lines = [head.join(',')];
  rows.forEach((e) => {
    lines.push([e.id, e.t, TYPE[e.y].label, CAT[e.c].label, e.l, (e.m || []).map((m) => MODEL[m] || m).join(' | '), e.h || '',
      (e.k || []).map((k) => (TECH[k] ? TECH[k].label : k)).join(' | '), (e.g || []).join(' | '), e.n, e.w, e.s, e.repos.join(' | ')].map(q).join(','));
  });
  download('jailhub-resultados.csv', '\ufeff' + lines.join('\r\n'), 'text/csv;charset=utf-8');
}

function doAction(act) {
  const e = state.sel ? DATA.byId.get(state.sel) : null;
  switch (act) {
    case 'copy':
      if (e) copyText(textOf(e), 'Prompt copiado (' + fmt(e.n) + ' caracteres)');
      break;
    case 'download':
      if (e) download(fileSlug(e) + '.txt', textOf(e));
      break;
    case 'fav': if (e) toggleFav(e.id); break;
    case 'collect': if (e) openCollect(e.id); break;
    case 'compare': if (e) addToCompare(e.id); break;
    case 'close': $('#detail').classList.remove('open'); break;
    case 'clearall': clearAll(); break;
    case 'showall': state.showAll = true; renderDetail(); break;
    case 'edit': if (e) openEditor(e); break;
    case 'copyvars':
      if (e) copyText(applyVars(textOf(e)), 'Copiado con las variables rellenadas');
      break;
    case 'resetvars':
      state.varValues = {};
      renderDetail();
      break;
    case 'more': appendCards(); break;
    case 'density':
      state.density = state.density === 'dense' ? 'comfortable' : 'dense';
      applyPrefs();
      renderToolbar();
      break;
    case 'export': exportCsv(); break;
    case 'random': randomEntry(); break;
    case 'theme': toggleTheme(); break;
    case 'help': openHelp(); break;
    case 'data': openData(); break;
    case 'notice-ok':
      $('#notice').hidden = true;
      store.set('notice', true);
      break;
    default: break;
  }
}
