# vvv

vanta creation

Roblox loading screen kit, two layers:

- **Boot screen** — `ReplicatedFirst` LocalScript. Removes Roblox's default
  screen on frame one, paints a black floor before anything replicates,
  staggers the wordmark in, runs the bar, fades to the world.
- **Ring loader** — reusable module for everything after boot: teleports,
  streaming waits, scene swaps.

## Layout

```
src/
  ReplicatedFirst/
    VantaLoader/init.client.luau   boot sequence (LocalScript)
  ReplicatedStorage/
    Vanta/init.luau                module root
    Vanta/Theme.luau               palette, sizing, timing, wordmark
    Vanta/LoadingScreen.luau       reusable ring loader
  ServerScriptService/
    VantaReady.luau                marks ReplicatedStorage on setup done
default.project.json              Rojo tree
aftman.toml                       rojo 7.5.1
```

## Build

```sh
aftman install
rojo build -o vvv.rbxlx
```

Or `rojo serve` and connect from the Rojo plugin. Either way the tree lands
in `ReplicatedFirst`, `ReplicatedStorage`, `ServerScriptService`.

## How the boot screen ends

Three ways out, first one wins:

1. `ReplicatedStorage` attribute `VantaReady == true` → fade immediately.
2. `Theme.MinBootSeconds` (1.6s) floor → the mark is never a flash.
3. `Theme.MaxBootSeconds` (20s) ceiling → the screen can never wedge.

`ServerScriptService/VantaReady.luau` sets that attribute. It's an attribute
and not a `BindableEvent` on purpose: events fired before the client subscribes
are gone forever, attributes are state and survive a late listener. Call
`markReady()` from wherever your real setup ends.

Asset preload is capped at `Theme.PreloadCapSeconds` (4s) so one slow decal
can't hold the join.

## Ring loader

```lua
local Vanta = require(game.ReplicatedStorage.Vanta)

local ring = Vanta.LoadingScreen.new({ status = "teleporting" })
ring:SetProgress(0.4)   -- darkens the veil, 0..1
ring:SetStatus("waking")
ring:Ready()            -- fades out and destroys itself
```

`{ blockInput = false }` lets clicks through. `{ autoSpin = false }` if you
drive rotation yourself.

## Skin

Everything visual lives in `Theme.luau` — wordmark, tagline, tracking, palette,
bar width, ring size, all three timing floors. No loader file needs opening.

`Theme.GlowTexture` is optional. Set it to a radial decal id for a real bloom;
leave it empty and the loader builds a gradient glow with no asset dependency.
