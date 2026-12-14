#!/usr/bin/env node
/**
 * tools/verify/run_chicken.mjs — run roblox/chicken_exploit.lua and roblox/chicken_loader.lua
 * against the Roblox stub.
 *
 *   node tools/verify/run_chicken.mjs
 *
 * Covers the addChickens exploit: remote discovery (exact path and by name),
 * argument order, Stream/Chunk/Burst pacing, the MaxTotal cap, the refusal to
 * touch a remove* remote, the named error when the remote is gone, unload, and
 * the loader's fetch -> compile -> run path.
 *
 * Dependencies: npm install --no-save @luau-rs/luau
 * Exit code = number of failed checks.
 */
import { readFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const ROOT = resolve(HERE, '..', '..');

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
const harness = readFileSync(resolve(HERE, 'harness_chicken.luau'), 'utf8');
const payloadSource = readFileSync(resolve(ROOT, 'roblox/chicken_exploit.lua'), 'utf8');
const loaderSource = readFileSync(resolve(ROOT, 'roblox/chicken_loader.lua'), 'utf8');

const lua = await Lua.create({ sandbox: false });
const lines = [];
lua.addEventListener('print', (event) => lines.push(event.text));

let runtimeError = null;
try {
  lua.globals.set('__STUBX__', lua.execute(`return (function()\n${stubSource}\nend)()`)[0]);
  lua.globals.set('__PAYLOAD__', lua.load(payloadSource, { chunkName: 'chicken_exploit.lua' }));

  // The loader is written to be pasted into an executor, not returned. Run it
  // as a chunk of its own so its `return warn(...)` early exits behave.
  lua.globals.set('__LOADER_RUN__', lua.load(loaderSource, { chunkName: 'chicken_loader.lua' }));

  // Hand the loader the payload: game:HttpGet is what it calls to fetch it.
  lua.globals.set('__PAYLOAD_SOURCE__', payloadSource);

  lua.execute(harness.replace('local Stub = __STUBX__', 'local Stub = __STUBX__'));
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
