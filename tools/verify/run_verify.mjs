#!/usr/bin/env node
/**
 * tools/verify/run_verify.mjs — run the shipped NOVA artifact in real Luau with a
 * Roblox stub in front of it.
 *
 *   node tools/verify/run_verify.mjs                 # roblox/nova.lua
 *   node tools/verify/run_verify.mjs path/to.lua     # any loadstring-able build
 *
 * Dependencies: @luau-rs/luau (Luau v739 compiled to WebAssembly). Not in the
 * repo's git tree on purpose — `npm install --no-save @luau-rs/luau`, then run.
 *
 * Why this exists: tools/build_nova.py catches a broken require path and
 * nothing else. Everything that only fails at runtime — a component indexing a
 * nil field, a callback that throws, a Destroy that orphans a ScreenGui, a
 * property name the API doesn't have — needs the artifact to actually run.
 *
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

const artifactPath = resolve(ROOT, process.argv[2] ?? 'roblox/nova.lua');
const stubSource = readFileSync(resolve(HERE, 'roblox_stub.luau'), 'utf8');
const harnessSource = readFileSync(resolve(HERE, 'harness.luau'), 'utf8');
const bundleSource = readFileSync(artifactPath, 'utf8');

const lua = await Lua.create({ sandbox: false });
const lines = [];
lua.addEventListener('print', (event) => lines.push(event.text));

let runtimeError = null;
try {
  // 1. the stub, as its own chunk
  lua.globals.set('__STUBX__', lua.execute(`return (function()\n${stubSource}\nend)()`)[0]);
  // 2. the world it describes
  lua.execute(`local S = __STUBX__
local game_, services = S.makeWorld()
S.installTweenService(services)
S.installGlobals(game_)
__GAME__ = game_`);
  // 3. the artifact, compiled but not invoked: the harness decides when
  lua.globals.set('__NOVA_BUNDLE__', lua.load(bundleSource, { chunkName: artifactPath }));
  // 4. the checks
  lua.execute(harnessSource.replace('local Stub = __STUB__', 'local Stub = __STUBX__'));
} catch (error) {
  runtimeError = error;
}

for (const line of lines) console.log(line);
if (runtimeError) {
  console.error('verify: runtime error → ' + (runtimeError.message ?? runtimeError));
}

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
