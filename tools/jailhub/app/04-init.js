/* JailHub V4 — 04 arranque: preferencias, estado en la URL, eventos e inicio */

function applyPrefs() {
  document.documentElement.setAttribute('data-theme', state.theme);
  document.body.classList.toggle('dense', state.density === 'dense');
  const b = $('#btnTheme');
  if (b) b.textContent = state.theme === 'dark' ? 'Claro' : 'Oscuro';
  store.set('theme', state.theme);
  store.set('density', state.density);
}
function toggleTheme() {
  state.theme = state.theme === 'dark' ? 'light' : 'dark';
  applyPrefs();
}

/* ---------- Estado en la URL ---------- */
function stateToHash() {
  const p = new URLSearchParams();
  if (state.view !== 'catalogo') p.set('v', state.view);
  if (state.q.trim()) p.set('q', state.q.trim());
  FACETS.forEach((f) => { if (state.facets[f.key].size) p.set(f.key, Array.from(state.facets[f.key]).join('~')); });
  if (state.sortTouched && state.sort !== 'rec') p.set('s', state.sort);
  if (state.showVariants) p.set('var', '1');
  if (state.sel) p.set('sel', state.sel);
  if (state.tab !== 'texto') p.set('tab', state.tab);
  return '#' + p.toString();
}
const syncHash = debounce(() => {
  try { history.replaceState(null, '', stateToHash()); } catch (e) { /* sin historial */ }
}, 250);

function applyHash() {
  const p = new URLSearchParams(location.hash.replace(/^#/, ''));
  clearFilters();
  state.view = VIEWS.indexOf(p.get('v')) >= 0 ? p.get('v') : 'catalogo';
  state.q = p.get('q') || '';
  $('#q').value = state.q;
  FACETS.forEach((f) => {
    const raw = p.get(f.key);
    state.facets[f.key].clear();
    if (raw) raw.split('~').forEach((v) => { if (f.values().some((x) => x[0] === v)) state.facets[f.key].add(v); });
  });
  const s = p.get('s');
  state.sortTouched = !!s && Object.prototype.hasOwnProperty.call(SORTS, s);
  state.sort = state.sortTouched ? s : 'rec';
  state.showVariants = p.get('var') === '1';
  state.sel = p.get('sel') && DATA.byId.has(p.get('sel')) ? p.get('sel') : null;
  const tab = p.get('tab');
  state.tab = ['texto', 'estructura', 'fuentes', 'notas'].indexOf(tab) >= 0 ? tab : 'texto';
}

/* ---------- Acciones de vista ---------- */
function openEntry(id, goto) {
  const e = DATA.byId.get(id);
  if (!e) return;
  if (goto) {
    if (state.view !== 'catalogo') setView('catalogo');
    let idx = state.results.findIndex((x) => x.id === id);
    if (idx < 0 && e.o && !state.showVariants) { state.showVariants = true; refresh(); idx = state.results.findIndex((x) => x.id === id); }
    if (idx < 0) { clearFilters(); refresh(); idx = state.results.findIndex((x) => x.id === id); }
    if (idx >= 0 && !$('#card-' + id)) {
      const list = $('#list');
      list.innerHTML = '';
      state.shown = 0;
      const pages = Math.ceil((idx + 1) / PAGE);
      for (let p = 0; p < pages; p++) appendCards();
    }
  }
  select(id, { scroll: !!goto });
}

function chipRemove(n) {
  const key = n.dataset.chipKey;
  if (key === 'q') { state.q = ''; $('#q').value = ''; }
  else state.facets[key].delete(n.dataset.chipVal);
  refresh();
  syncHash();
}

function cmpAction(n) {
  const a = n.dataset.cmp;
  if (a === 'swap') state.cmp.reverse();
  else if (a === 'clear') state.cmp = [null, null];
  else if (a === 'remove') state.cmp[Number(n.dataset.slot)] = null;
  else if (a === 'mode-diff') state.cmpMode = 'diff';
  else if (a === 'mode-side') state.cmpMode = 'side';
  else return;
  renderComparator();
}

function currentList() {
  if (state.coll === 'fav') return { id: 'fav', items: user.fav };
  if (state.coll === 'recents') return { id: 'recents', items: user.recents };
  return user.collections.find((c) => c.id === state.coll) || null;
}
function collRemove(id) {
  const cur = currentList();
  if (!cur) return;
  if (cur.id === 'fav') user.fav.delete(id);
  else cur.items = cur.items.filter((x) => x !== id);
  saveUser();
  renderCollections();
  renderDetail();
}
function collDelete(collId) {
  if (state.pendingDelete !== collId) { state.pendingDelete = collId; renderCollections(); return; }
  user.collections = user.collections.filter((c) => c.id !== collId);
  state.pendingDelete = null;
  state.coll = 'fav';
  saveUser();
  renderCollections();
  toast('Colección eliminada');
}
function collEmpty() {
  if (state.coll === 'fav') user.fav.clear();
  else if (state.coll === 'recents') user.recents = [];
  saveUser();
  renderCollections();
  renderDetail();
}
function collExport() {
  const cur = currentList();
  if (!cur) return;
  const items = cur.items.map((id) => DATA.byId.get(id)).filter(Boolean);
  if (!items.length) return;
  const out = items.map((e) => '===== ' + e.t + ' =====\n[' + TYPE[e.y].label + ' · ' + CAT[e.c].label + ' · ' + (e.repos[0] || '') + ' · ' + e.id + ']\n\n' + textOf(e)).join('\n\n');
  download('jailhub-' + (slug(cur.id === 'fav' ? 'favoritos' : cur.id === 'recents' ? 'recientes' : cur.name) || 'coleccion') + '.txt', out);
}
function collToggle(collId, on, input) {
  const c = user.collections.find((x) => x.id === collId);
  if (!c) return;
  if (on && c.items.indexOf(state.modalEntry) < 0) c.items.push(state.modalEntry);
  if (!on) c.items = c.items.filter((x) => x !== state.modalEntry);
  saveUser();
  const n = input.closest('.facet-item').querySelector('.n');
  if (n) n.textContent = fmt(c.items.length);
}

function gotoLine(n) {
  if (state.tab !== 'texto' || (n > LINE_LIMIT && !state.showAll)) { state.tab = 'texto'; state.showAll = true; renderDetail(); }
  const row = $('#promptText .pl[data-l="' + n + '"]');
  if (row) {
    scrollTo(row, 'start');
    row.classList.add('flash');
    setTimeout(() => row.classList.remove('flash'), 1400);
  }
}

function barClick(key, val) {
  clearFilters();
  state.facets[key].add(val);
  state.view = 'catalogo';
  refresh();
  setView('catalogo');
}

const onPick = debounce((ev) => {
  const slot = Number(ev.target.dataset.pick);
  const box = $('#pickList' + slot);
  const q = ev.target.value;
  if (!box) return;
  if (!q.trim()) { box.hidden = true; box.innerHTML = ''; return; }
  const hits = quickSearch(q, 8);
  box.innerHTML = hits.length ? hits.map((e) => (
    '<button type="button" data-pick-id="' + e.id + '" data-slot="' + slot + '">' + esc(e.t) +
    '<small>' + esc(TYPE[e.y].label + ' · ' + CAT[e.c].label + ' · ' + (e.repos[0] || '')) + '</small></button>'
  )).join('') : '<div class="facet-note">Sin coincidencias.</div>';
  box.hidden = false;
}, 160);

const saveNote = debounce((value) => {
  const id = state.sel;
  if (!id) return;
  if (value.trim()) user.notes[id] = { text: value, at: Date.now() }; else delete user.notes[id];
  saveUser();
  const st = $('#noteStatus');
  if (st) st.textContent = value.trim() ? 'Guardada el ' + new Date().toLocaleString('es-ES') : 'Sin nota.';
}, 400);

function importFile(input) {
  const f = input.files && input.files[0];
  if (!f) return;
  const reader = new FileReader();
  reader.onload = () => importUser(String(reader.result || ''));
  reader.onerror = () => toast('No se pudo leer el archivo');
  reader.readAsText(f);
}

/* ---------- Eventos ---------- */
function onClick(ev) {
  const t = ev.target;
  if (t.closest('#modal')) { modalClick(ev); return; }
  let n;
  if ((n = t.closest('#views button'))) { setView(n.dataset.view); return; }
  if ((n = t.closest('#list .card'))) { select(n.dataset.id); return; }
  if ((n = t.closest('[data-act]'))) { doAction(n.dataset.act); return; }
  if ((n = t.closest('[data-tab]'))) { state.tab = n.dataset.tab; renderDetail(); syncHash(); return; }
  if ((n = t.closest('[data-open]'))) { openEntry(n.dataset.open, n.dataset.goto === '1'); return; }
  if ((n = t.closest('[data-toggle]'))) {
    const k = n.dataset.toggle;
    state.closed[k] = !state.closed[k];
    n.closest('.facet').classList.toggle('closed', state.closed[k]);
    n.setAttribute('aria-expanded', String(!state.closed[k]));
    return;
  }
  if ((n = t.closest('[data-expand]'))) { state.facetExpanded[n.dataset.expand] = true; renderFacetBody(n.dataset.expand); return; }
  if ((n = t.closest('[data-clear]'))) { state.facets[n.dataset.clear].clear(); refresh(); syncHash(); return; }
  if ((n = t.closest('[data-chip-key]'))) { chipRemove(n); return; }
  if ((n = t.closest('[data-cmp]'))) { cmpAction(n); return; }
  if ((n = t.closest('[data-pick-id]'))) { state.cmp[Number(n.dataset.slot)] = n.dataset.pickId; renderComparator(); return; }
  if ((n = t.closest('[data-coll]'))) { state.coll = n.dataset.coll; state.pendingDelete = null; renderCollections(); return; }
  if ((n = t.closest('[data-coll-remove]'))) { collRemove(n.dataset.collRemove); return; }
  if ((n = t.closest('[data-coll-delete]'))) { collDelete(n.dataset.collDelete); return; }
  if ((n = t.closest('[data-coll-empty]'))) { collEmpty(); return; }
  if ((n = t.closest('[data-coll-export]'))) { collExport(); return; }
  if ((n = t.closest('[data-line]'))) { gotoLine(Number(n.dataset.line)); return; }
  if ((n = t.closest('[data-bar]'))) { barClick(n.dataset.bar, n.dataset.val); return; }
}

function modalClick(ev) {
  const n = ev.target.closest('[data-act]');
  if (!n) return;
  const act = n.dataset.act;
  if (act === 'export-user') exportUser();
  else if (act === 'wipe-user') {
    if (!n.dataset.armed) { n.dataset.armed = '1'; n.textContent = 'Pulsa otra vez para borrar'; n.classList.add('on'); return; }
    user.fav.clear();
    user.recents = [];
    user.notes = {};
    user.collections = [];
    saveUser();
    closeModal();
    toast('Datos borrados');
    renderDetail();
    if (state.view === 'colecciones') renderCollections();
  } else if (act === 'editor-copy') copyText($('#editorArea').value, 'Copia editada copiada');
  else if (act === 'editor-download') {
    const e = DATA.byId.get(state.sel);
    if (e) download(fileSlug(e) + '-editado.txt', $('#editorArea').value);
  }
}

function onChange(ev) {
  const t = ev.target;
  if (t.dataset.collToggle) { collToggle(t.dataset.collToggle, t.checked, t); return; }
  if (t.matches('.facet-item input[type="checkbox"]') && t.dataset.key) {
    const key = t.dataset.key, value = t.value;
    const set = state.facets[key];
    if (t.checked) set.add(value); else set.delete(value);
    refresh();
    const again = $$('#fb-' + key + ' input').find((x) => x.value === value);
    if (again) again.focus();
    syncHash();
    return;
  }
  if (t.id === 'sortSel') { state.sort = t.value; state.sortTouched = true; refresh(); syncHash(); return; }
  if (t.id === 'varChk') { state.showVariants = t.checked; refresh(); syncHash(); return; }
  if (t.dataset.opt) { state[t.dataset.opt] = t.checked; renderDetail(); return; }
  if (t.dataset.cmp === 'only') { state.cmpOnly = t.checked; renderComparator(); return; }
  if (t.id === 'importFile') importFile(t);
}

function refocus(selector, pos) {
  const again = $(selector);
  if (!again) return;
  again.focus();
  try { again.setSelectionRange(pos, pos); } catch (e) { /* sin seleccion */ }
}

function onInput(ev) {
  const t = ev.target;
  if (t.classList.contains('facet-filter')) {
    const key = t.dataset.key;
    const pos = t.selectionStart;
    state.facetFilter[key] = t.value;
    renderFacetBody(key);
    refocus('#fb-' + key + ' .facet-filter', pos);
    return;
  }
  if (t.dataset.var != null) { state.varValues[t.dataset.var] = t.value; return; }
  if (t.id === 'noteArea') { saveNote(t.value); return; }
  if (t.dataset.pick != null) { onPick(ev); return; }
  if (t.id === 'sourceFilter') {
    const pos = t.selectionStart;
    state.sourceFilter = t.value;
    renderSources();
    refocus('#sourceFilter', pos);
  }
}

function onSubmit(ev) {
  if (ev.target.id === 'newColl') {
    ev.preventDefault();
    const c = createCollection($('#newCollName').value);
    if (c) { state.coll = c.id; state.pendingDelete = null; renderCollections(); toast('Colección creada'); }
  } else if (ev.target.id === 'newCollModal') {
    ev.preventDefault();
    const c = createCollection($('#newCollModalName').value, state.modalEntry);
    if (c) { closeModal(); toast('Añadida a «' + c.name + '»'); }
  }
}

function onKey(ev) {
  const t = ev.target;
  const typing = !!t && (t.tagName === 'INPUT' || t.tagName === 'TEXTAREA' || t.tagName === 'SELECT' || t.isContentEditable);
  if (ev.key === 'Escape') {
    if (!$('#modal').hidden) { closeModal(); return; }
    if (typing) { t.blur(); return; }
    $('#detail').classList.remove('open');
    return;
  }
  if (typing || ev.ctrlKey || ev.metaKey || ev.altKey || !$('#modal').hidden) return;
  switch (ev.key) {
    case '/': ev.preventDefault(); $('#q').focus(); $('#q').select(); break;
    case 'ArrowDown': ev.preventDefault(); moveSel(1); break;
    case 'ArrowUp': ev.preventDefault(); moveSel(-1); break;
    case 'r': case 'R': randomEntry(); break;
    case 'c': case 'C': doAction('copy'); break;
    case 'f': case 'F': doAction('fav'); break;
    case 't': case 'T': toggleTheme(); break;
    case '?': openHelp(); break;
    case '1': case '2': case '3': case '4': case '5': setView(VIEWS[Number(ev.key) - 1]); break;
    default: break;
  }
}

function bind() {
  const q = $('#q');
  $('#searchForm').addEventListener('submit', (ev) => { ev.preventDefault(); state.q = q.value; refresh(); syncHash(); });
  q.addEventListener('input', debounce(() => { state.q = q.value; refresh(); syncHash(); }, 160));
  q.addEventListener('keydown', (ev) => {
    if (ev.key === 'ArrowDown' || ev.key === 'Enter') { ev.preventDefault(); $('#list').focus(); moveSel(1); }
  });
  document.addEventListener('click', onClick);
  document.addEventListener('change', onChange);
  document.addEventListener('input', onInput);
  document.addEventListener('submit', onSubmit);
  document.addEventListener('keydown', onKey);
  $('#list').addEventListener('scroll', () => {
    const l = $('#list');
    if (l.scrollTop + l.clientHeight > l.scrollHeight - 500 && state.shown < state.results.length) appendCards();
  });
  window.addEventListener('hashchange', () => {
    applyHash();
    setView(state.view);
    refresh();
    renderDetail();
  });
  const skip = $('.skip');
  if (skip) skip.addEventListener('click', (ev) => { ev.preventDefault(); $('#list').focus(); });
  $('#modal').addEventListener('click', (ev) => { if (ev.target.id === 'modal') closeModal(); });
  $('#modalClose').addEventListener('click', closeModal);
}

function fatal(err) {
  if (window.console && console.error) console.error(err);
  $('#list').innerHTML = '<div class="empty"><h3>No se pudo cargar el archivo</h3><p>' + esc(String((err && err.message) || err)) + '</p>' +
    '<p>Hace falta un navegador reciente con descompresión gzip (Chrome, Edge, Firefox o Safari).</p></div>';
  $('#loadbar').classList.add('done');
}

function migrateLegacy() {
  // V3 guardaba favoritos y recientes en otras claves; los ids de las fichas se conservan.
  if (store.get('migrated', false)) return;
  try {
    const ids = (key) => {
      const v = JSON.parse(localStorage.getItem(key) || '[]');
      return Array.isArray(v) ? v.filter((x) => typeof x === 'string' && DATA.byId.has(x)) : [];
    };
    ids('jailhub-favorites').forEach((id) => user.fav.add(id));
    user.recents = ids('jailhub-recents').concat(user.recents).filter((x, i, a) => a.indexOf(x) === i).slice(0, 50);
    saveUser();
  } catch (e) { /* sin datos anteriores */ }
  store.set('migrated', true);
}

async function init() {
  state.theme = store.get('theme', 'light') === 'dark' ? 'dark' : 'light';
  state.density = store.get('density', 'comfortable') === 'dense' ? 'dense' : 'comfortable';
  applyPrefs();
  $('#notice').hidden = !!store.get('notice', false);
  bind();
  try { await loadIndex(); } catch (err) { fatal(err); return; }
  migrateLegacy();
  buildOrders();
  applyHash();
  setView(state.view);
  refresh();
  renderDetail();
  try {
    await loadTexts((p) => { $('#loadfill').style.width = (p * 100).toFixed(1) + '%'; });
    $('#loadbar').classList.add('done');
    if (state.pendingSearch || state.q.trim()) refresh();
    if (state.sel) renderDetail();
    if (state.view === 'comparador') renderComparator();
  } catch (err) { fatal(err); }
}

/* ---------- API interna (pruebas) ---------- */
window.JailHub = {
  DATA, META, state, user, FACETS, TYPE, CAT, LANG, MODEL, TECH, FLAG,
  parseQuery, compute, refresh, select, setView, doAction, clearAll, randomEntry, quickSearch,
  diffOps, analyze, markLine, foldLine, applyVars, buildStats, buildRepos, openEntry, renderDetail,
  renderComparator, renderCollections, renderStats, renderSources, stateToHash, applyHash,
  exportCsv, exportUser, importUser, openCollect, closeModal, toggleFav, moveSel,
};

init();
})();
