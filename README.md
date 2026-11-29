# vvv

vanta creation

Roblox loading kit. Three layers, one theme:

| Layer | File | What it is |
|---|---|---|
| Boot screen | `src/ReplicatedFirst/VantaLoader/init.client.luau` | Full-screen boot, kills Roblox's default screen on frame one |
| Loader | `src/ReplicatedStorage/Vanta/Loader.luau` | The researched one — ring, bar, card, four styles |
| Ring loader | `src/ReplicatedStorage/Vanta/LoadingScreen.luau` | Minimal spinner for post-boot waits |

`RESEARCH.md` has the source-level teardown of what the script-UI libraries
actually do. Every number in `Loader.luau` traces to a line in there.

```
src/
  ReplicatedFirst/VantaLoader/init.client.luau   boot screen
  ReplicatedStorage/Vanta/init.luau              module root
  ReplicatedStorage/Vanta/Loader.luau            main loader (comet/arc/dots/orbit)
  ReplicatedStorage/Vanta/LoadingScreen.luau     minimal ring
  ReplicatedStorage/Vanta/Theme.luau             palette, timing, wordmark
  ServerScriptService/VantaReady.luau            ready handoff
examples/LoaderDemo.client.luau                  every style, in sequence
default.project.json                             Rojo tree
aftman.toml                                      rojo 7.5.1
```

## Build

```sh
aftman install
rojo build -o vvv.rbxlx
```

## Loader

```lua
local Vanta  = require(game.ReplicatedStorage.Vanta)
local Loader = Vanta.Loader

local loader = Loader.new({
    wordmark = "VVV",
    tagline  = "vanta creation",
    style    = "comet",         -- comet | arc | dots | orbit
    dps      = 240,             -- 240 = Lumen-Modified, 550 = FriseX
    steps    = { "preparing interface", "loading assets", "almost there" },
    duration = 1.6,             -- seconds the fake phase runs
})
loader:Show()
```

Close it any of three ways:

```lua
-- a) timer
loader:Ready()

-- b) the truth, from ContentProvider
Loader.preload(loader, workspace:GetDescendants(), "preloading world")

-- c) manual milestones
loader:SetProgress(0.35, "maps")
loader:SetProgress(0.80, "sounds")
loader:Ready()
```

`SetProgress` kills the fake climb permanently on first call — after real
numbers exist the bar never inflates itself again, and it never walks
backwards.

## What makes it feel like the reference

- **Fake climb is asymptotic** toward 0.92 (`1 - exp(-dt*2.2)`), so it moves
  every frame, never stalls, never claims done.
- **Hand-off snaps to 100** before fading so the bar can't vanish at 84%.
- **Fade is Exponential/In** — dark holds, then drops. Same easing family
  Rayfield uses for its window hand-off.
- **Ring is geometry**, not a bitmap. `4965945816` and `10262657333` are what
  Lumen and FriseX use; both are 40px and upscaled blurry. This draws a disc,
  a UIGradient tail and a hole frame — crisp at any size, no CDN dependency.
- **Sheen repeats forever** on the 4px track while loading, AirFlow-style.

## Boot screen

Self-terminating, three ways, first wins:

1. `ReplicatedStorage` attribute `VantaReady == true` → fade immediately
2. `Theme.MinBootSeconds` (1.6s) floor → the mark is never a flash
3. `Theme.MaxBootSeconds` (20s) ceiling → can't wedge

`ServerScriptService/VantaReady.luau` sets the attribute. It's an attribute
and not a `BindableEvent` on purpose: events fired before the client
subscribes are gone forever, attributes are state and survive a late listener.


## loadstring (URL raw)

El archivo suelto vive en `roblox/vanta_loader.lua`. URL pineada a commit —
sobrevive a force-push, siempre sirve el mismo contenido:

```lua
local Vanta = loadstring(game:HttpGet(
    "https://raw.githubusercontent.com/maneulgonzalez1012-cyber/vvv/aec2f1caf952774cdd7bbc0e88ecfb6fc39979d4/roblox/vanta_loader.lua"
))()

Vanta.run({ wordmark = "VVV", tagline = "vanta creation" })     -- 1.6s y se va
Vanta.splash(1.2)                                               -- solo la marca, sin tarjeta
```

O construido y manejado a mano:

```lua
local l = Vanta.new({ style = "comet", dps = 240 })
l:Show()
Vanta.preload(l, workspace:GetDescendants(), "cargando mundo")
l:Ready()
```

También queda en `getgenv().Vanta`, así que después del primer loadstring
lo llamas sin volver a bajarlo.

**Efímera, para probar:** `.../vvv/arena/b79f5921-vvv/roblox/vanta_loader.lua`
— se mueve con cada push. Para un script fijo, usa la URL con SHA y actualízala
cuando cambies algo.


## GUI estilo Rayfield Gen2 (`roblox/vanta_ui.lua`)

Interfaz completa, un archivo, **cero assets**. Nada de `rbxassetid`, nada de
sprite sheets: los botones de cerrar y minimizar son glifos, los iconos no
existen, todo el dibujo sale de `Frame` + `UICorner` + `UIStroke` + `UIGradient`.

```lua
local UI = loadstring(game:HttpGet(
    "https://raw.githubusercontent.com/maneulgonzalez1012-cyber/vvv/b25bc077d20425b289e5049e3493034eb82e7910/roblox/vanta_ui.lua"
))()

local win = UI:CreateWindow({
    name = "VANTA",
    subtitle = "vanta creation",
    sidebarLayout = true,
})
```

Demo completo, con todos los elementos y lógica real sobre el personaje
(WalkSpeed, JumpPower, fullbright, lista de jugadores en vivo):

```lua
loadstring(game:HttpGet(
    "https://raw.githubusercontent.com/maneulgonzalez1012-cyber/vvv/b25bc077d20425b289e5049e3493034eb82e7910/roblox/vanta_ui.lua"
))()
loadstring(game:HttpGet(
    "https://raw.githubusercontent.com/maneulgonzalez1012-cyber/vvv/b25bc077d20425b289e5049e3493034eb82e7910/roblox/vanta_demo.lua"
))()
```

### API

Misma forma que la documentación real de Gen2 (`docs.sirius.menu/rayfield-gen2`):
tabla en vez de argumentos posicionales, handles con métodos.

| Método | Opciones |
|---|---|
| `CreateWindow` | `name`, `subtitle`, `sidebarLayout` |
| `CreateTab` | `name` (acepta string suelto) |
| `CreateSection` | `name` |
| `CreateButton` | `name`, `callback()` |
| `CreateToggle` | `name`, `value`, `callback(bool)` |
| `CreateSlider` | `name`, `range={min,max}`, `increment`, `value`, `suffix`, `callback(v, dragging)` |
| `CreateDropdown` | `name`, `options`, `value`, `callback(opt)` |
| `CreateInput` | `name`, `placeholder`, `value`, `clearOnFocusLost`, `callback(text, enter)` |
| `CreateKeybind` | `name`, `value`, `pressed()`, `released()` |
| `CreateParagraph` | `text` |
| `CreateDivider` | `text` opcional |
| `CreateProgress` | `name`, luego `:Set(0..1)` |
| `CreateStat` | `name`, `value`, `prefix` |
| `CreateLabel` | `text`, `color`, `size` |
| `Window:Notify` | `title`, `content`, `duration`, `color` |

Handles: `Set`, `Get`, `Lock`, `Unlock`, `IsLocked`, `Remove`.
El dropdown además tiene `SetOptions(tabla)` para reconstruir la lista en caliente.

### Lo que trae

- Arrastre por topbar con clamp a la pantalla — la ventana no se pierde fuera del viewport
- Minimizar a solo la barra de título
- `RightShift` muestra/oculta
- Toasts que entran desde la derecha y se van solos (`duration`)
- Cuatro esquinas redondeadas, stroke de 1px, sombra falsa detrás de la ventana
- Scroll en cada pestaña con `AutomaticCanvasSize` — la página crece sola

## Demo

Drop `examples/LoaderDemo.client.luau` into `StarterPlayerScripts` (the Rojo
tree already does). Cycles comet@240 → comet@550 → arc → dots → orbit →
real-progress, clicking through each.

## Skin

`Vanta.Theme` for palette. Boot timing and camera in `Theme.luau`. Loader
styling is per-instance through `Loader.new{}` — nothing is hardcoded.
