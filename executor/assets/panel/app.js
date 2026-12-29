// vvv panel — cliente del panel web del executor.
(() => {
  const $ = (s) => document.querySelector(s);
  const src = $('#src');
  const logEl = $('#log');
  const listEl = $('#script-list');

  let lastLogId = 0;
  let current = { id: '', name: 'consola', gameId: '0', autoExec: false };
  let polling = null;

  // ---------------------------------------------------------------- helpers
  async function api(path, opts) {
    const res = await fetch(path, opts);
    if (!res.ok) throw new Error(`${path} -> ${res.status}`);
    return res.json();
  }
  const post = (path, body) =>
    api(path, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(body || {}),
    });

  function esc(s) {
    return String(s).replace(/[&<>]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;' }[c]));
  }

  function appendLog(entry) {
    const row = document.createElement('div');
    row.className = 'row ' + entry.level;
    row.innerHTML = `<span class="ts">${esc(entry.ts)}</span><span class="txt">${esc(entry.text)}</span>`;
    logEl.appendChild(row);
    logEl.scrollTop = logEl.scrollHeight;
    if (entry.id > lastLogId) lastLogId = entry.id;
    $('#log-count').textContent = `${logEl.children.length} lineas`;
  }

  // ---------------------------------------------------------------- estado
  async function refreshStatus() {
    try {
      const st = await api('/api/status');
      $('#st-vm').textContent = 'vm: ' + (st.vm || '?');
      $('#st-place').textContent = 'place: ' + (st.placeId ?? '?');
      $('#st-up').textContent = 'up: ' + Math.floor(st.uptime || 0) + 's';
      if (st.placeId) $('#chk-auto').checked = true;
    } catch (e) { /* panel caido */ }
  }

  async function pollLogs() {
    try {
      const data = await api('/api/logs?since=' + lastLogId);
      (data.entries || []).forEach(appendLog);
    } catch (e) { /* ignore */ }
  }

  // ---------------------------------------------------------------- scripts
  async function refreshScripts() {
    const data = await api('/api/scripts');
    listEl.innerHTML = '';
    (data.scripts || []).forEach((s) => {
      const li = document.createElement('li');
      if (s.id === current.id) li.classList.add('active');
      li.innerHTML =
        `<span>${esc(s.name)}</span>` +
        (s.autoExec ? `<span class="tag auto">auto</span>` : '') +
        (s.gameId && s.gameId !== '0' ? `<span class="tag">${esc(s.gameId)}</span>` : '') +
        `<span class="del" data-id="${esc(s.id)}">x</span>`;
      li.addEventListener('click', (e) => {
        if (e.target.classList.contains('del')) return;
        loadScript(s);
      });
      li.querySelector('.del').addEventListener('click', async (e) => {
        e.stopPropagation();
        await post('/api/delete', { id: s.id });
        refreshScripts();
      });
      listEl.appendChild(li);
    });
  }

  function loadScript(s) {
    current = s;
    src.value = s.source || '';
    $('#ed-name').textContent = s.name || 'consola';
    refreshScripts();
  }

  async function saveScript() {
    const name = $('#ed-name').textContent === 'consola' && !current.id ? 'script-1' : $('#ed-name').textContent;
    current.name = name;
    current.source = src.value;
    current.gameId = current.gameId || '0';
    current.autoExec = $('#chk-auto').checked;
    await post('/api/save', current);
    await refreshScripts();
  }

  // ---------------------------------------------------------------- acciones
  async function run() {
    const t0 = performance.now();
    try {
      const r = await post('/api/exec', { source: src.value });
      $('#ed-ms').textContent = `${(performance.now() - t0).toFixed(0)}ms`;
      if (!r.ok && r.error) {
        appendLog({ id: Date.now(), ts: now(), level: 'error', text: r.error + (r.traceback ? '\n' + r.traceback : '') });
      }
    } catch (e) {
      appendLog({ id: Date.now(), ts: now(), level: 'error', text: String(e) });
    }
  }

  function now() {
    const d = new Date();
    return d.toTimeString().slice(0, 8) + '.' + String(d.getMilliseconds()).padStart(3, '0');
  }

  // ---------------------------------------------------------------- eventos
  $('#btn-run').addEventListener('click', run);
  $('#btn-reset').addEventListener('click', async () => {
    await post('/api/reset');
    logEl.innerHTML = '';
    lastLogId = 0;
  });
  $('#btn-clear').addEventListener('click', () => {
    logEl.innerHTML = '';
    $('#log-count').textContent = '0 lineas';
  });
  $('#btn-new').addEventListener('click', () => {
    current = { id: '', name: 'script-' + (document.querySelectorAll('#script-list li').length + 1), gameId: '0', autoExec: false };
    src.value = '';
    $('#ed-name').textContent = current.name;
    refreshScripts();
  });
  $('#chk-auto').addEventListener('change', saveScript);

  src.addEventListener('keydown', (e) => {
    if ((e.ctrlKey || e.metaKey) && e.key === 'Enter') {
      e.preventDefault();
      run();
    }
  });
  src.addEventListener('blur', () => {
    if (current.id) saveScript();
  });

  // ---------------------------------------------------------------- arranque
  refreshStatus();
  refreshScripts();
  pollLogs();
  polling = setInterval(() => { pollLogs(); refreshStatus(); }, 1000);
})();
