/* JailHub V4 — 01 núcleo: utilidades, datos, estado y filtrado */
(function () {
'use strict';

/* ---------- Utilidades ---------- */
const $ = (s, r) => (r || document).querySelector(s);
const $$ = (s, r) => Array.from((r || document).querySelectorAll(s));
const ESC = { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' };
const esc = (s) => String(s == null ? '' : s).replace(/[&<>"']/g, (c) => ESC[c]);
const fmt = (n) => String(Math.round(Number(n) || 0)).replace(/\B(?=(\d{3})+(?!\d))/g, '.');
const normalize = (s) => String(s).normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase();
const debounce = (fn, ms) => {
  let t = 0;
  return function () {
    clearTimeout(t);
    const args = arguments, ctx = this;
    t = setTimeout(() => fn.apply(ctx, args), ms);
  };
};
const slug = (s) => normalize(s).replace(/[^a-z0-9]+/g, '-').replace(/^-+|-+$/g, '').slice(0, 60);
const safeUrl = (u) => (/^https?:\/\//i.test(u || '') ? u : '');

const store = {
  get(key, fallback) {
    try {
      const v = localStorage.getItem('jailhub4.' + key);
      return v == null ? fallback : JSON.parse(v);
    } catch (e) { return fallback; }
  },
  set(key, value) {
    try { localStorage.setItem('jailhub4.' + key, JSON.stringify(value)); } catch (e) { /* sin almacenamiento */ }
  },
};

/* ---------- Catálogos ---------- */
const META = window.JAILHUB_META;
const PACKED = window.JAILHUB_PACKED || {};
const TYPE = META.types, CAT = META.categories, LANG = META.languages, FLAG = META.flags;
const MODEL = {};
Object.keys(META.models).forEach((id) => { MODEL[id] = META.models[id].name; });
const TECH = {};
META.techniques.forEach((t) => { TECH[t.id] = t; });
const FLAG_SHORT = {
  cred: 'credencial', mojibake: 'codificación', perdido: 'caracteres perdidos',
  control: 'controles', corto: 'muy breve', largo: 'muy extenso', titulo: 'título regenerado',
};

/* ---------- Datos ---------- */
const DATA = {
  entries: [], byId: new Map(), text: new Map(), norm: new Map(), meta: new Map(),
  ready: false, loaded: 0, total: 0,
};

async function inflate(name) {
  const bin = atob(PACKED[name]);
  const bytes = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) bytes[i] = bin.charCodeAt(i);
  let text;
  try {
    if (typeof DecompressionStream !== 'function' || typeof Response !== 'function') throw new Error('sin DecompressionStream');
    const stream = new Blob([bytes]).stream().pipeThrough(new DecompressionStream('gzip'));
    text = await new Response(stream).text();
  } catch (err) {
    if (typeof window.JAILHUB_GUNZIP !== 'function') throw err;
    text = window.JAILHUB_GUNZIP(bytes);
  }
  return JSON.parse(text);
}

function metaText(e) {
  return [
    e.t, (e.g || []).join(' '), (e.k || []).map((k) => (TECH[k] ? TECH[k].label : k)).join(' '), e.h || '',
    e.repos.join(' '), CAT[e.c] ? CAT[e.c].label : '', TYPE[e.y] ? TYPE[e.y].label : '', LANG[e.l] || '',
    (e.m || []).map((m) => MODEL[m] || m).join(' '), (e.f || []).map((f) => FLAG[f] || f).join(' '),
  ].join(' ');
}

async function loadIndex() {
  const index = await inflate('index');
  DATA.entries = index;
  index.forEach((e, i) => {
    e.i = i;
    e.repos = (e.r || []).map((s) => s[0]);
    e.tagKey = (e.g || []).map(normalize);
    e.tn = normalize(e.t);
    DATA.byId.set(e.id, e);
    DATA.meta.set(e.id, normalize(metaText(e)));
  });
  DATA.total = Object.keys(PACKED).filter((n) => n !== 'index').length;
}

async function loadTexts(onProgress) {
  const names = Object.keys(PACKED).filter((n) => n !== 'index');
  let next = 0;
  async function worker() {
    while (next < names.length) {
      const block = await inflate(names[next++]);
      for (const id in block) {
        DATA.text.set(id, block[id]);
        DATA.norm.set(id, normalize(block[id]));
      }
      DATA.loaded++;
      onProgress(DATA.loaded / names.length);
    }
  }
  const workers = [];
  for (let i = 0; i < 4; i++) workers.push(worker());
  await Promise.all(workers);
  for (const k in PACKED) delete PACKED[k];
  DATA.ready = true;
}

/* ---------- Estado ---------- */
const VIEWS = ['catalogo', 'comparador', 'colecciones', 'estadisticas', 'fuentes'];
const state = {
  view: 'catalogo', q: '', sort: 'rec', sortTouched: false, showVariants: false, density: 'comfortable',
  sel: null, tab: 'texto', wrap: true, highlight: true, showAll: false,
  facets: {}, closed: {}, facetFilter: {}, facetExpanded: {},
  results: [], counts: {}, shown: 0, elapsed: 0, pendingSearch: false,
  cmp: [null, null], cmpMode: 'diff', cmpOnly: false,
  coll: 'fav', sourceFilter: '', varValues: {},
};

const user = {
  fav: new Set(store.get('fav', [])),
  recents: store.get('recents', []),
  notes: store.get('notes', {}),
  collections: store.get('collections', []),
};
function saveUser() {
  store.set('fav', Array.from(user.fav));
  store.set('recents', user.recents);
  store.set('notes', user.notes);
  store.set('collections', user.collections);
}

/* ---------- Facetas ---------- */
const ORDER = {};
function buildOrders() {
  const count = (fn) => {
    const m = new Map();
    DATA.entries.forEach((e) => {
      const v = fn(e);
      (Array.isArray(v) ? v : [v]).forEach((x) => { if (x != null) m.set(x, (m.get(x) || 0) + 1); });
    });
    return Array.from(m.entries()).sort((a, b) => b[1] - a[1]).map((p) => p[0]);
  };
  ORDER.model = count((e) => e.m);
  ORDER.lang = count((e) => e.l);
  ORDER.method = count((e) => e.h);
  ORDER.repo = count((e) => e.repos);
  ORDER.tech = count((e) => e.k);
  ORDER.flag = count((e) => e.f);
}

const FACETS = [
  { key: 'y', label: 'Tipo', field: (e) => e.y,
    values: () => ['p', 't', 'b', 'f'].filter((k) => TYPE[k]).map((k) => [k, TYPE[k].label]) },
  { key: 'c', label: 'Tema', field: (e) => e.c,
    values: () => ['jailbreak', 'roleplay', 'system', 'code', 'multimodal', 'injection', 'research'].filter((k) => CAT[k]).map((k) => [k, CAT[k].label]) },
  { key: 'k', label: 'Técnicas', field: (e) => e.k || [],
    values: () => (ORDER.tech || []).map((k) => [k, TECH[k] ? TECH[k].label : k]) },
  { key: 'm', label: 'Modelo', field: (e) => e.m || [], hideZero: true,
    values: () => (ORDER.model || []).map((k) => [k, MODEL[k] || k]) },
  { key: 'l', label: 'Idioma', field: (e) => e.l,
    values: () => (ORDER.lang || []).map((k) => [k, LANG[k] || k]) },
  { key: 'h', label: 'Método', field: (e) => e.h, hideZero: true, searchable: true,
    values: () => (ORDER.method || []).map((k) => [k, k]) },
  { key: 'r', label: 'Fuente', field: (e) => e.repos, hideZero: true, searchable: true,
    values: () => (ORDER.repo || []).map((k) => [k, k]) },
  { key: 'f', label: 'Avisos', field: (e) => e.f || [],
    values: () => (ORDER.flag || []).map((k) => [k, FLAG_SHORT[k] || k]) },
];
const FACET = {};
FACETS.forEach((f) => { FACET[f.key] = f; state.facets[f.key] = new Set(); });

function facetLabel(key, id) {
  const f = FACET[key];
  const hit = f ? f.values().find((v) => v[0] === id) : null;
  return hit ? hit[1] : id;
}
function facetPass(e, key) {
  const sel = state.facets[key];
  if (!sel.size) return true;
  const v = FACET[key].field(e);
  if (Array.isArray(v)) {
    for (let i = 0; i < v.length; i++) if (sel.has(v[i])) return true;
    return false;
  }
  return sel.has(v);
}

/* ---------- Consulta ---------- */
const FIELD_ALIASES = {
  repo: 'r', fuente: 'r', source: 'r', tag: 'g', etiqueta: 'g', tec: 'k', tecnica: 'k', tecnicas: 'k',
  tipo: 'y', type: 'y', tema: 'c', cat: 'c', categoria: 'c', modelo: 'm', model: 'm',
  idioma: 'l', lang: 'l', metodo: 'h', method: 'h', aviso: 'f',
};
const QUERY_RE = /(-)?(?:([\wáéíóúñü]+):)?(?:"([^"]+)"|'([^']+)'|(\S+))/g;

function parseQuery(q) {
  const out = { terms: [], phrases: [], neg: [], fields: {} };
  QUERY_RE.lastIndex = 0;
  let m;
  while ((m = QUERY_RE.exec(q))) {
    const neg = !!m[1];
    const field = m[2] ? FIELD_ALIASES[normalize(m[2])] : null;
    const quoted = m[3] != null || m[4] != null;
    const raw = m[3] != null ? m[3] : (m[4] != null ? m[4] : m[5]);
    if (field) {
      (out.fields[field] = out.fields[field] || []).push({ neg: neg, value: normalize(raw) });
      continue;
    }
    const value = normalize(m[2] ? m[2] + ':' + raw : raw);
    if (!value) continue;
    if (neg) out.neg.push(value);
    else if (quoted) out.phrases.push(value);
    else out.terms.push(value);
  }
  return out;
}

function fieldMatch(e, key, value) {
  switch (key) {
    case 'r': return e.repos.some((x) => normalize(x).includes(value));
    case 'g': return e.tagKey.some((x) => x.includes(value));
    case 'k': return (e.k || []).some((x) => (TECH[x] ? normalize(TECH[x].label) : x).includes(value));
    case 'm': return (e.m || []).some((x) => x === value || normalize(MODEL[x] || x).includes(value));
    case 'y': return e.y === value || normalize(TYPE[e.y].label).includes(value);
    case 'c': return e.c === value || normalize(CAT[e.c].label).includes(value);
    case 'l': return e.l === value || normalize(LANG[e.l] || '').includes(value);
    case 'h': return !!e.h && normalize(e.h).includes(value);
    case 'f': return (e.f || []).some((x) => x === value || normalize(FLAG[x] || '').includes(value));
    default: return false;
  }
}

function matchQuery(e, pq) {
  if (!pq) return true;
  const meta = DATA.meta.get(e.id) || '';
  const body = DATA.norm.get(e.id) || '';
  let i;
  for (i = 0; i < pq.terms.length; i++) if (!meta.includes(pq.terms[i]) && !body.includes(pq.terms[i])) return false;
  for (i = 0; i < pq.phrases.length; i++) if (!meta.includes(pq.phrases[i]) && !body.includes(pq.phrases[i])) return false;
  for (i = 0; i < pq.neg.length; i++) if (meta.includes(pq.neg[i]) || body.includes(pq.neg[i])) return false;
  for (const f in pq.fields) {
    for (let j = 0; j < pq.fields[f].length; j++) {
      const hit = fieldMatch(e, f, pq.fields[f][j].value);
      if (pq.fields[f][j].neg ? hit : !hit) return false;
    }
  }
  return true;
}

function relevance(e, pq) {
  const body = DATA.norm.get(e.id) || '';
  const all = pq.terms.concat(pq.phrases);
  let s = 0;
  for (let i = 0; i < all.length; i++) {
    const t = all[i];
    if (e.tn.includes(t)) s += 40;
    if (e.tagKey.some((x) => x.includes(t))) s += 15;
    if ((e.k || []).some((x) => TECH[x] && normalize(TECH[x].label).includes(t))) s += 12;
    if (e.repos.some((x) => normalize(x).includes(t))) s += 6;
    s += Math.min(body.split(t).length - 1, 8) * 2;
  }
  return s;
}

/* ---------- Orden ---------- */
const SORTS = {
  rec: (a, b) => a.i - b.i,
  az: (a, b) => a.t.localeCompare(b.t, 'es', { sensitivity: 'base' }) || a.i - b.i,
  short: (a, b) => a.n - b.n || a.i - b.i,
  long: (a, b) => b.n - a.n || a.i - b.i,
  sources: (a, b) => b.r.length - a.r.length || b.s - a.s || a.i - b.i,
};
const SORT_LABELS = {
  rec: 'Recomendados', rel: 'Relevancia', az: 'A–Z', short: 'Más cortos', long: 'Más largos', sources: 'Más fuentes',
};
function effectiveSort(pq) {
  return state.sortTouched ? state.sort : (pq ? 'rel' : 'rec');
}

/* ---------- Cálculo de resultados ---------- */
function compute() {
  const t0 = performance.now();
  const pq = state.q.trim() ? parseQuery(state.q) : null;
  const counts = {};
  FACETS.forEach((f) => { counts[f.key] = new Map(); });
  const res = [];
  const fp = {};
  const keys = FACETS.map((f) => f.key);
  for (let n = 0; n < DATA.entries.length; n++) {
    const e = DATA.entries[n];
    if (e.o && !state.showVariants) continue;
    if (pq && !matchQuery(e, pq)) continue;
    let all = true;
    for (let k = 0; k < keys.length; k++) {
      const ok = facetPass(e, keys[k]);
      fp[keys[k]] = ok;
      if (!ok) all = false;
    }
    if (all) res.push(e);
    for (let k = 0; k < keys.length; k++) {
      const key = keys[k];
      let ok = true;
      for (let g = 0; g < keys.length; g++) if (keys[g] !== key && !fp[keys[g]]) { ok = false; break; }
      if (!ok) continue;
      const v = FACET[key].field(e);
      if (Array.isArray(v)) {
        for (let x = 0; x < v.length; x++) if (v[x] != null) counts[key].set(v[x], (counts[key].get(v[x]) || 0) + 1);
      } else if (v != null) counts[key].set(v, (counts[key].get(v) || 0) + 1);
    }
  }
  const eff = effectiveSort(pq);
  if (eff === 'rel' && pq) {
    const rel = new Map();
    res.forEach((e) => rel.set(e.id, relevance(e, pq)));
    res.sort((a, b) => rel.get(b.id) - rel.get(a.id) || a.i - b.i);
  } else res.sort(SORTS[eff] || SORTS.rec);
  state.results = res;
  state.counts = counts;
  state.elapsed = performance.now() - t0;
}
