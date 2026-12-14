#!/usr/bin/env node
/**
 * tools/verify/run_hub.mjs — run roblox/volt_hub.lua and roblox/volt_hub_loader.lua
 * against the Roblox stub.
 *
 *   node tools/verify/run_hub.mjs
 *
 * The hub is module-based, so every file under roblox/volt/core/ is loaded as a
 * chunk and handed to the payload as `__MODULE_SOURCES__` — exactly what the
 * embedded loader does in the real client.
 *
 * Dependencies: npm install --no-save @luau-rs/luau
 * Exit code = number of failed checks.
 */
import { readFileSync, readdirSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const ROOT = resolve(HERE, '..', '..');
const CORE = resolve(ROOT, 'roblox/volt/core');

let Lua;
try {
  ({ Lua } = await import('@luau-rs/luau'));
} catch {
  console.error(
    'verify: @luau-rs/luau is not installed.\n' +
      '        npm install --no-save @luau-rs/luau\n' +
      '        (Luau v739 in WebAssembly; no Roblox Studio needed)',
  );
  process.exit(2);
}

const stubSource = readFileSync(resolve(HERE, 'roblox_stub.luau'), 'utf8');
const harness = readFileSync(resolve(HERE, 'harness_hub.luau'), 'utf8');
const hubSource = readFileSync(resolve(ROOT, 'roblox/volt_hub.lua'), 'utf8');
const loaderSource = readFileSync(resolve(ROOT, 'roblox/volt_hub_loader.lua'), 'utf8');

const moduleFiles = readdirSync(CORE).filter((f) => f.endsWith('.lua')).sort();
const moduleSources = Object.fromEntries(
  moduleFiles.map((f) => [f.replace(/\.lua$/, ''), readFileSync(resolve(CORE, f), 'utf8')]),
);

const lua = await Lua.create({ sandbox: false });
const lines = [];
lua.addEventListener('print', (event) => lines.push(event.text));

// Hand the hub its module sources the same way the embedded loader does.
const moduleTable = lua.execute('return {}')[0];
lua.globals.set('__MODULE_SOURCES__', moduleTable);
// Each module is precompiled here: luau-rs has no `load(string)`, so the hub's
// own loadstring() has to be served from chunks the host compiled.
const moduleChunks = lua.execute('return {}')[0];
lua.globals.set('__CHUNKS__', moduleChunks);
for (const [name, source] of Object.entries(moduleSources)) {
  lua.globals.set(`__MOD_SRC_${name}`, source);
  lua.globals.set(`__MOD_FN_${name}`, lua.load(source, { chunkName: `volt/core/${name}.lua` }));
  // luau.load gives a host-side callable; Lua needs a plain function wrapper.
  lua.execute(`__MOD_CHUNK_${name} = function() return __MOD_FN_${name}() end`);
  lua.execute(`__MODULE_SOURCES__["${name}"] = __MOD_SRC_${name}`);
  lua.execute(`__CHUNKS__["${name}"] = __MOD_CHUNK_${name}`);
}

let runtimeError = null;
try {
  lua.globals.set('__STUBX__', lua.execute(`return (function()\n${stubSource}\nend)()`)[0]);
  lua.globals.set('__HUB__', lua.load(hubSource, { chunkName: 'volt_hub.lua' }));
  lua.globals.set('__LOADER_RUN__', lua.load(loaderSource, { chunkName: 'volt_hub_loader.lua' }));
  lua.globals.set('__HUB_SOURCE__', hubSource);
  lua.execute(harness);
} catch (error) {
  runtimeError = error;
}

for (const line of lines) console.log(line);
if (runtimeError) console.error('verify: runtime error → ' + (runtimeError.message ?? runtimeError));

const checks = lines.filter((l) => l.startsWith('CHECK '));
const failed = checks.filter((l) => l.split(' ')[2] === 'fail');
if (!lines.includes('DONE')) {
  console.error('verify: harness did not reach DONE');
  process.exit(Math.max(1, failed.length));
}
console.log(
  `\nverify: ${checks.length - failed.length}/${checks.length} checks passed` +
    (failed.length ? ` — failed: ${failed.map((l) => l.split(' ')[1]).join(', ')}` : ''),
);
process.exit(failed.length);
