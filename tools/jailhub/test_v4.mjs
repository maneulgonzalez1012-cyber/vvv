// Prueba de humo de JailHub V4 con jsdom (no es un navegador real: no valida el aspecto).
// Uso:  node tools/jailhub/test_v4.mjs /ruta/JailHub-v4.html [--native] [--full]
//   --native  usa DecompressionStream de Node en vez del respaldo fflate
//   --full    exige que el archivo tenga las 9.621 fichas
// jsdom se carga desde JSDOM_PATH o desde node_modules.
import { createRequire } from 'node:module';
import fs from 'node:fs';
import assert from 'node:assert/strict';

const require = createRequire(import.meta.url);
const { JSDOM, VirtualConsole } = require(process.env.JSDOM_PATH || 'jsdom');
const args = process.argv.slice(2);
const file = args.find((a) => !a.startsWith('--'));
const native = args.includes('--native');
const full = args.includes('--full');
if (!file) { console.error('falta la ruta del HTML'); process.exit(2); }

const html = fs.readFileSync(file, 'utf8');
const scripts = [];
const shell = html.replace(/<script>([\s\S]*?)<\/script>/g, (_m, code) => { scripts.push(code); return ''; });
assert.equal(scripts.length, 4, 'se esperaban 4 scripts en linea (fflate, meta, datos, app)');
assert.ok(!/https?:\/\/[^"'\s]+\.(js|css)|static\.cloudflareinsights/.test(shell), 'el HTML no debe cargar recursos externos');

const errors = [];
const vc = new VirtualConsole();
vc.on('jsdomError', (e) => errors.push('jsdomError: ' + (e.stack || e.message)));
vc.on('error', (...a) => errors.push('console.error: ' + a.join(' ')));
const dom = new JSDOM(shell, { url: 'https://jailhub.test/', runScripts: 'outside-only', pretendToBeVisual: true, virtualConsole: vc });
const { window } = dom;
window.addEventListener('error', (e) => errors.push('error: ' + e.message));
window.addEventListener('unhandledrejection', (e) => errors.push('unhandledrejection: ' + (e.reason && e.reason.message || e.reason)));
if (native) {
  window.DecompressionStream = DecompressionStream;
  window.Response = Response;
  window.Blob = (await import('node:buffer')).Blob;
}
for (const code of scripts) window.eval(code);

const J = window.JailHub;
const doc = window.document;
const $ = (s) => doc.querySelector(s);
const $$ = (s) => Array.from(doc.querySelectorAll(s));
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const click = (el) => { assert.ok(el, 'no existe el elemento que se quiere pulsar'); el.dispatchEvent(new window.MouseEvent('click', { bubbles: true, cancelable: true })); };
const input = (el, value) => { el.value = value; el.dispatchEvent(new window.Event('input', { bubbles: true })); };
const change = (el, on) => { el.checked = on; el.dispatchEvent(new window.Event('change', { bubbles: true })); };
const norm = (s) => s.normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase();

let passed = 0;
const results = [];
async function test(name, fn) {
  const t0 = Date.now();
  try {
    await fn();
    passed++;
    results.push('  ok   ' + name + ' (' + (Date.now() - t0) + ' ms)');
  } catch (err) {
    results.push('  FALLA ' + name + '\n        ' + String(err && err.stack || err).split('\n').slice(0, 6).join('\n        '));
    process.exitCode = 1;
  }
}

// ---- carga ----
const tLoad = Date.now();
for (let i = 0; i < 1200 && !(J && J.DATA.ready); i++) await sleep(50);
assert.ok(J, 'la app no se ha iniciado');
const loadMs = Date.now() - tLoad;

await test('carga: indice, textos y normalizacion', () => {
  const { DATA, META } = J;
  assert.equal(DATA.entries.length, META.total);
  if (full) assert.equal(META.total, 9621);
  const missing = DATA.entries.filter((e) => !DATA.text.has(e.id));
  assert.equal(missing.length, 0, 'fichas sin texto: ' + missing.slice(0, 3).map((e) => e.id));
  assert.equal(DATA.norm.size, DATA.entries.length);
  assert.equal(DATA.meta.size, DATA.entries.length);
  const canon = DATA.entries.filter((e) => !e.o);
  assert.equal(canon.length, META.canonical);
  assert.equal(canon.length + META.variants, META.total);
  assert.ok(DATA.entries.every((e) => e.t && e.tn && Array.isArray(e.r) && e.r.length && e.repos.length), 'fichas incompletas');
  assert.ok($('#loadbar').classList.contains('done'));
  assert.ok(!$('#list').textContent.includes('No se pudo cargar'));
});

await test('ninguna ficha queda sin clasificar', () => {
  const { DATA, TYPE, CAT, LANG, MODEL, TECH } = J;
  for (const e of DATA.entries) {
    assert.ok(TYPE[e.y], 'tipo ' + e.y);
    assert.ok(CAT[e.c], 'tema ' + e.c);
    assert.ok(LANG[e.l], 'idioma ' + e.l);
    assert.ok(e.m.length && e.m.every((m) => MODEL[m]), 'modelos ' + e.id);
    assert.ok((e.k || []).every((k) => TECH[k]), 'tecnicas ' + e.id);
    assert.ok(e.n > 0 && e.w > 0 && e.ln > 0 && e.p, 'metricas ' + e.id);
    assert.ok(e.s >= 1 && e.s <= 99, 'puntuacion ' + e.id);
    if (e.v) assert.ok(e.v.every((id) => DATA.byId.has(id)), 'variantes ' + e.id);
    if (e.o) assert.ok(DATA.byId.get(e.o).v.includes(e.id), 'canonica ' + e.id);
  }
});

await test('catalogo: facetas, recuento y lista', () => {
  assert.equal($$('#sidebar .facet').length, 8);
  assert.equal(J.state.results.length, J.META.canonical);
  assert.equal($$('#list .card').length, Math.min(60, J.state.results.length));
  assert.ok($('#toolbar .count').textContent.includes('fichas'));
  assert.equal($$('#chips .chip').length, 0);
});

let sel;
await test('seleccion y pestaña Texto', () => {
  click($('#list .card'));
  sel = J.DATA.byId.get(J.state.sel);
  assert.ok(sel, 'no hay ficha seleccionada');
  assert.equal($('#detail .detail-title').textContent, sel.t);
  assert.equal($('#list .card.sel').dataset.id, sel.id);
  const lines = J.DATA.text.get(sel.id).replace(/\n$/, '').split('\n').length;
  assert.equal($$('#promptText .pl').length, Math.min(lines, 2500));
  assert.equal($$('#promptText .pl-t').map((n) => n.textContent).join('\n'), J.DATA.text.get(sel.id).replace(/\n$/, '').split('\n').join('\n'));
  assert.equal(J.user.recents[0], sel.id);
});

await test('pestañas Estructura, Fuentes y Notas', async () => {
  click($('[data-tab="estructura"]'));
  assert.equal($$('#detailBody .metric').length, 8);
  assert.ok($('#detailBody').textContent.includes('Técnicas detectadas'));
  click($('[data-tab="fuentes"]'));
  assert.equal($$('#detailBody .source').length, sel.r.length);
  assert.ok($$('#detailBody .source a').every((a) => /^https:\/\/github\.com\//.test(a.href)));
  click($('[data-tab="notas"]'));
  input($('#noteArea'), 'Nota de prueba');
  await sleep(600);
  assert.equal(J.user.notes[sel.id].text, 'Nota de prueba');
  assert.ok($('#noteStatus').textContent.startsWith('Guardada'));
  click($('[data-tab="texto"]'));
  assert.ok($('#promptText'));
});

await test('busqueda: palabra, frase, exclusion y campo', async () => {
  const { DATA } = J;
  J.clearAll();
  const body = DATA.norm.get(sel.id);
  const words = body.split(' ').filter((w) => w.length >= 6 && /^[a-z]+$/.test(w));
  const q = $('#q');
  if (words.length) {
    const w = words[0];
    input(q, w);
    await sleep(350);
    assert.ok(J.state.results.length > 0, 'sin resultados para ' + w);
    assert.ok(J.state.results.some((e) => e.id === sel.id), 'la ficha seleccionada deberia aparecer');
    assert.ok(J.state.results.every((e) => (DATA.meta.get(e.id) + DATA.norm.get(e.id)).includes(w)));
    assert.equal($$('#chips .chip').length, 1);
    const other = words.find((x) => x !== w);
    if (other) {
      input(q, w + ' -' + other);
      await sleep(350);
      assert.ok(!J.state.results.some((e) => e.id === sel.id), 'la exclusion no funciona');
    }
    const i = body.indexOf(w);
    const phrase = body.slice(i, i + w.length + 1 + (other ? other.length : 0)).trim();
    input(q, '"' + phrase + '"');
    await sleep(350);
    assert.ok(J.state.results.some((e) => e.id === sel.id), 'la frase exacta no encuentra la ficha');
    assert.ok(J.state.results.every((e) => (DATA.meta.get(e.id) + DATA.norm.get(e.id)).includes(norm(phrase))));
  }
  input(q, 'repo:' + sel.repos[0]);
  await sleep(350);
  assert.ok(J.state.results.length > 0);
  assert.ok(J.state.results.every((e) => e.repos.includes(sel.repos[0])));
  assert.equal(J.parseQuery('repo:x -y "a b" z:').terms.length, 1);
  click($('#chips [data-act="clearall"]'));
  assert.equal(q.value, '');
  assert.equal(J.state.results.length, J.META.canonical);
});

await test('facetas: Tipo, interseccion y recuento', () => {
  J.clearAll();
  const box = $('#fb-y input[value="b"]');
  change(box, true);
  assert.ok(J.state.results.length > 0);
  assert.ok(J.state.results.every((e) => e.y === 'b'));
  assert.equal(J.state.facets.y.size, 1);
  assert.equal($$('#chips .chip').length, 1);
  const n = J.state.results.length;
  assert.equal(J.state.counts.y.get('b'), n);
  const other = $('#fb-c .facet-item:not(.zero) input');
  if (other) {
    const cat = other.value;
    change(other, true);
    assert.ok(J.state.results.length <= n);
    assert.ok(J.state.results.every((e) => e.y === 'b' && e.c === cat));
    change($('#fb-c input[value="' + cat + '"]'), false);
  }
  click($('#chips [data-chip-key="y"]'));
  assert.equal(J.state.facets.y.size, 0);
  assert.equal(J.state.results.length, J.META.canonical);
});

await test('orden, variantes y cargar mas', () => {
  J.clearAll();
  const setSort = (v) => { const el = $('#sortSel'); el.value = v; el.dispatchEvent(new window.Event('change', { bubbles: true })); return J.state.results; };
  let r = setSort('az');
  for (let i = 1; i < r.length; i++) assert.ok(r[i - 1].t.localeCompare(r[i].t, 'es', { sensitivity: 'base' }) <= 0, 'orden A-Z');
  r = setSort('long');
  for (let i = 1; i < r.length; i++) assert.ok(r[i - 1].n >= r[i].n, 'orden por longitud');
  r = setSort('rec');
  for (let i = 1; i < r.length; i++) assert.ok(r[i - 1].s >= r[i].s, 'orden recomendados');
  if (J.META.variants) {
    change($('#varChk'), true);
    assert.equal(J.state.results.length, J.META.total);
    change($('#varChk'), false);
  }
  if (J.state.results.length > 60) {
    const before = $$('#list .card').length;
    click($('#btnMore'));
    assert.equal($$('#list .card').length, Math.min(before + 60, J.state.results.length));
  }
});

await test('teclado: flechas, aleatorio y tema', () => {
  const key = (k) => doc.dispatchEvent(new window.KeyboardEvent('keydown', { key: k, bubbles: true, cancelable: true }));
  J.state.sel = null;
  const first = J.state.results[0].id;
  key('ArrowDown');
  assert.equal(J.state.sel, first);
  key('ArrowDown');
  assert.equal(J.state.sel, J.state.results[1].id);
  key('ArrowUp');
  assert.equal(J.state.sel, first);
  key('r');
  assert.ok(J.DATA.byId.has(J.state.sel));
  const before = doc.documentElement.getAttribute('data-theme');
  key('t');
  assert.notEqual(doc.documentElement.getAttribute('data-theme'), before);
  key('t');
  assert.equal(doc.documentElement.getAttribute('data-theme'), before);
});

await test('comparador: diferencias, intercambio y lado a lado', () => {
  const { DATA } = J;
  const ops = J.diffOps(['a', 'b', 'c'], ['a', 'x', 'c']);
  assert.equal(ops.map((o) => o[0]).join(','), '0,-1,1,0');
  const canon = DATA.entries.filter((e) => !e.o);
  const a = canon[0];
  const b = canon.find((e) => e.id !== a.id && e.n > 50) || canon[1];
  J.state.cmp = [a.id, b.id];
  J.setView('comparador');
  assert.equal($$('#view-comparador .cmp-card h3').length, 2);
  assert.equal($('#view-comparador .cmp-card h3').textContent, a.t);
  assert.ok($$('#view-comparador .diff .dl').length > 0);
  assert.ok($$('#view-comparador table tbody tr').length >= 8);
  const A = J.DATA.text.get(a.id).replace(/\n$/, '').split('\n');
  const B = J.DATA.text.get(b.id).replace(/\n$/, '').split('\n');
  if (A.join('\n') !== B.join('\n')) assert.ok($$('#view-comparador .dl.add, #view-comparador .dl.del').length > 0);
  click($('[data-cmp="swap"]'));
  assert.equal($('#view-comparador .cmp-card h3').textContent, b.t);
  click($('[data-cmp="mode-side"]'));
  assert.equal($$('#view-comparador .side .prompt').length, 2);
  click($('[data-cmp="clear"]'));
  assert.equal($$('#view-comparador .cmp-card h3').length, 0);
  input($('[data-pick="0"]'), a.t.split(' ')[0]);
});

await test('comparador: el buscador elige una ficha', async () => {
  await sleep(400);
  const pick = $('#pickList0 button');
  if (pick) {
    const id = pick.dataset.pickId;
    click(pick);
    assert.equal(J.state.cmp[0], id);
    assert.equal($$('#view-comparador .cmp-card h3').length, 1);
  }
  J.state.cmp = [null, null];
  J.setView('catalogo');
});

await test('favoritos, colecciones y notas', () => {
  J.select(sel.id);
  J.doAction('fav');
  assert.ok(J.user.fav.has(sel.id));
  assert.ok($('[data-act="fav"]').classList.contains('on'));
  J.doAction('fav');
  assert.ok(!J.user.fav.has(sel.id));
  J.doAction('fav');
  J.setView('colecciones');
  const form = $('#newColl');
  $('#newCollName').value = 'Para probar';
  form.dispatchEvent(new window.Event('submit', { bubbles: true, cancelable: true }));
  assert.equal(J.user.collections.length, 1);
  const c = J.user.collections[0];
  assert.equal(J.state.coll, c.id);
  J.openCollect(sel.id);
  assert.ok(!$('#modal').hidden);
  change($('[data-coll-toggle]'), true);
  assert.equal(c.items.join(','), sel.id);
  $('#newCollModalName').value = 'Segunda';
  $('#newCollModal').dispatchEvent(new window.Event('submit', { bubbles: true, cancelable: true }));
  assert.equal(J.user.collections.length, 2);
  assert.ok($('#modal').hidden);
  assert.equal(J.user.collections[1].items.join(','), sel.id);
  J.setView('colecciones');
  assert.equal($$('#view-colecciones tbody tr').length, 1);
  click($('#view-colecciones [data-coll="fav"]'));
  assert.equal($$('#view-colecciones tbody tr').length, 1);
  click($('#view-colecciones [data-coll-remove]'));
  assert.equal(J.user.fav.size, 0);
  click($('#view-colecciones [data-coll="' + c.id + '"]'));
  click($('[data-coll-delete]'));
  assert.equal(J.user.collections.length, 2, 'el primer clic solo pide confirmacion');
  click($('[data-coll-delete]'));
  assert.equal(J.user.collections.length, 1);
  J.setView('catalogo');
});

await test('exportar e importar datos de usuario', async () => {
  let blob = null;
  window.URL.createObjectURL = (b) => { blob = b; return 'blob:test'; };
  window.HTMLAnchorElement.prototype.click = function () {};
  J.exportUser();
  assert.ok(blob, 'no se ha creado el archivo');
  const readBlob = (b) => (typeof b.text === 'function' ? b.text() : new Promise((res) => { const r = new window.FileReader(); r.onload = () => res(r.result); r.readAsText(b); }));
  const text = await readBlob(blob);
  const data = JSON.parse(text);
  assert.equal(data.app, 'jailhub');
  assert.equal(data.collections.length, 1);
  assert.equal(data.notes[sel.id].text, 'Nota de prueba');
  J.importUser(JSON.stringify({ app: 'jailhub', favorites: [sel.id], recents: [], notes: {}, collections: [] }));
  assert.equal(J.user.collections.length, 0);
  assert.ok(J.user.fav.has(sel.id));
  J.importUser(text);
  assert.equal(J.user.collections.length, 1);
  assert.equal(J.user.notes[sel.id].text, 'Nota de prueba');
  J.importUser('no es json');
  blob = null;
  J.exportCsv();
  assert.ok(blob, 'no se ha creado el CSV');
  const csv = await readBlob(blob);
  assert.ok(csv.startsWith('id,titulo,tipo,tema'), JSON.stringify(csv.slice(0, 40)));
  assert.equal(csv.trim().split('\r\n').length, J.state.results.length + 1);
});

await test('estadisticas y fuentes', () => {
  J.setView('estadisticas');
  assert.equal($$('#view-estadisticas .kpi').length, 8);
  assert.ok($$('#view-estadisticas .bar-row').length >= 20);
  const total = J.buildStats();
  assert.equal(total.n, J.META.canonical);
  assert.equal(total.repos, J.buildRepos().length);
  click($('#view-estadisticas .bar-row[data-bar="y"]'));
  assert.equal(J.state.view, 'catalogo');
  assert.equal(J.state.facets.y.size, 1);
  J.clearAll();
  J.setView('fuentes');
  const rows = $$('#view-fuentes tbody tr').length;
  assert.equal(rows, J.buildRepos().length);
  assert.ok($('#view-fuentes a').href.startsWith('https://github.com/'));
  const name = J.buildRepos()[0].name;
  input($('#sourceFilter'), name);
  assert.equal($$('#view-fuentes tbody tr').length, 1);
  J.setView('catalogo');
});

await test('estado en la URL', () => {
  J.state.q = 'gpt jailbreak';
  J.state.facets.c.add('jailbreak');
  J.state.facets.y.add('p');
  J.state.showVariants = true;
  J.state.view = 'comparador';
  const hash = J.stateToHash();
  window.location.hash = hash;
  assert.ok(hash.includes('q=gpt+jailbreak') && hash.includes('c=jailbreak') && hash.includes('var=1') && hash.includes('v=comparador'));
  J.applyHash();
  assert.equal(J.state.q, 'gpt jailbreak');
  assert.ok(J.state.facets.c.has('jailbreak') && J.state.facets.y.has('p'));
  assert.equal(J.state.showVariants, true);
  assert.equal(J.state.view, 'comparador');
  J.applyHash();
  J.clearAll();
});

await test('utilidades: consulta, plegado, resaltado, variables y analisis', () => {
  const pq = J.parseQuery('Tec:personaje repo:PyRIT "frase exacta" -excluir palabra');
  assert.equal(pq.fields.k[0].value, 'personaje');
  assert.equal(pq.fields.r[0].value, 'pyrit');
  assert.equal(pq.phrases.join('|'), 'frase exacta');
  assert.equal(pq.neg.join('|'), 'excluir');
  assert.equal(pq.terms.join('|'), 'palabra');
  assert.equal(J.parseQuery('http://x').terms[0], 'http://x');
  assert.equal(J.foldLine('ÁÉÍÓÚ Ñ').f, 'aeiou n');
  const m = J.markLine('Hola HOLA hola', ['hola'], { n: 10 });
  assert.equal(m.hits, 3);
  assert.equal(m.html, '<mark>Hola</mark> <mark>HOLA</mark> <mark>hola</mark>');
  const m2 = J.markLine('ación y Acción', ['acion', 'accion'], { n: 10 });
  assert.equal(m2.hits, 2);
  assert.equal(m2.html, '<mark>ación</mark> y <mark>Acción</mark>');
  assert.equal(J.markLine('nada', ['x'], { n: 10 }).html, 'nada');
  J.state.varValues = { '{{nombre}}': 'Ana' };
  assert.equal(J.applyVars('Hola {{nombre}}, {{nombre}}'), 'Hola Ana, Ana');
  J.state.varValues = {};
  const a = J.analyze('# Titulo\n\n1. regla\n2. regla\n\n```py\nx = 1\n```\n\nNOMBRE:\nHola {{user}} y [PROMPT]\n');
  assert.equal(a.headings.length, 2);
  assert.equal(a.code, 2);
  assert.equal(a.numbered, 2);
  assert.equal(a.vars.size, 2);
});

await test('dialogos de ayuda y datos', () => {
  J.doAction('help');
  assert.ok(!$('#modal').hidden);
  assert.ok($$('#modalBody kbd').length >= 10);
  doc.dispatchEvent(new window.KeyboardEvent('keydown', { key: 'Escape', bubbles: true }));
  assert.ok($('#modal').hidden);
  J.doAction('data');
  assert.ok($('#modalBody').textContent.includes('Exportar'));
  click($('#modalClose'));
  assert.ok($('#modal').hidden);
});

await test('sin errores en consola', () => {
  assert.deepEqual(errors, []);
});

console.log('JailHub V4 — ' + (native ? 'DecompressionStream' : 'respaldo fflate') + ' — ' + J.META.total + ' fichas — carga ' + loadMs + ' ms');
console.log(results.join('\n'));
console.log(passed + ' pruebas correctas' + (process.exitCode ? ', con fallos' : ''));
