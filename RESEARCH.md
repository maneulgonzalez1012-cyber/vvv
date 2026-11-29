# Loaders in the wild

What the Roblox script-UI libraries actually do for a loading screen, pulled
from source, with the numbers. Everything in `src/ReplicatedStorage/Vanta/Loader.luau`
traces back to a line in this file.

Method: cloned each repo, grepped for `Rotation`, `RenderStepped`, `Loading`,
`rbxassetid`, then read the surrounding block. Roblox's asset CDN is blocked
from this sandbox, so asset ids are cited **as used in source** — none of them
were rendered here. Where a page needs actual pixels, the kit builds geometry
instead of betting on an id.

## The repos

| Repo | What it is | Stars | License |
|---|---|---|---|
| [SiriusSoftwareLtd/Rayfield](https://github.com/SiriusSoftwareLtd/Rayfield) | The most-deployed script hub UI. `source.lua`, 4,448 lines. | 80 | Apache-2.0 |
| [Xyraniz/VaultUI](https://github.com/Xyraniz/VaultUI) | Archive of 41 script-UI libraries with sources + examples. | 27 | none declared |
| [dawid-scripts/Fluent](https://github.com/dawid-scripts/Fluent) | MIT UI lib, Flipper springs. | 123 | MIT |
| [violin-suzutsuki/LinoriaLib](https://github.com/violin-suzutsuki/LinoriaLib) | Long-running hub library. | 99 | MIT |
| [Footagesus/WindUI](https://github.com/Footagesus/WindUI) | Current popular lib. | 397 | MIT |
| [xHeptc/Kavo-UI-Library](https://github.com/xHeptc/Kavo-UI-Library) | The old standby, still loadstring'd everywhere. | 21 | none declared |

`VaultUI` is the useful one: it is where the dead-Pastebin libraries actually
live now. 41 directories under `Libraries/`, one `source.lua` each.

## Rayfield — the card morph

The loading state is not a screen, it is the window itself in a pre-state.
`source.lua`:

```lua
Main.Size = UDim2.new(0, 420, 0, 100)
Main.Visible = true
Main.BackgroundTransparency = 1
LoadingFrame.Title.TextTransparency = 1
...
LoadingFrame.Title.Text    = Settings.LoadingTitle or "Rayfield"
LoadingFrame.Subtitle.Text = Settings.LoadingSubtitle or "Interface Suite"
```

Text arrives in a 0.05s stagger, all on Exponential/Out at 0.7s:

```lua
TweenService:Create(LoadingFrame.Title,    TweenInfo.new(0.7, Enum.EasingStyle.Exponential), {TextTransparency = 0}):Play()
task.wait(0.05)
TweenService:Create(LoadingFrame.Subtitle, TweenInfo.new(0.7, Enum.EasingStyle.Exponential), {TextTransparency = 0}):Play()
task.wait(0.05)
TweenService:Create(LoadingFrame.Version,  TweenInfo.new(0.7, Enum.EasingStyle.Exponential), {TextTransparency = 0}):Play()
```

Hand-off is a three-beat: 1.1s hold, then the title stack fades in 0.2s while
`Main` shrinks to 390×90, then 0.1s later grows to 500×475 on
Exponential/Out 0.6s.

```lua
task.wait(1.1)
TweenService:Create(Main, TweenInfo.new(0.7, ..., InOut), {Size = UDim2.new(0, 390, 0, 90)}):Play()
task.wait(0.3)
TweenService:Create(LoadingFrame.Title, TweenInfo.new(0.2, Enum.EasingStyle.Exponential), {TextTransparency = 1}):Play()
task.wait(0.1)
TweenService:Create(Main, TweenInfo.new(0.6, Exponential, Out), {Size = UDim2.new(0, 500, 0, 475)}):Play()
```

The banner is a real asset: `assets/111263549366178.png`, **420×96**, a
near-white wordmark on white. Injected via `Rayfield.Loading.Banner.Image`.
Frame asset: `rbxassetid://10804731440` (`RayfieldAssetId`).

**What the kit took:** the 420×100 pre-state, the 0.05s label stagger, the
Exponential hand-off, the three-tier text stack. Not the morph itself — this
kit is a full-screen layer, not a window that reopens.

**What it is not:** the whole UI is a binary model fetched with
`game:GetObjects("rbxassetid://"..id)` — you cannot read the card from source,
only the script driving it.

## The spinners: two lines, both trivial

Every library that ships a loading icon does the same thing — bitmap plus
degrees per second. There is no shader, no arc math, no SVG.

**Lumen-Modified** (`VaultUI/Libraries/Lumen-Modified/source.lua:4870`), image
`rbxassetid://4965945816`, 40×40, `ImageColor3` = theme accent, in a 5px-corner
panel with `UIShadow` 20px blur / 5,5 spread / 0.65 transparency:

```lua
local SpinConn = RunService.RenderStepped:Connect(function(dt)
    if Loading.Visible then
        Spin.Rotation = (Spin.Rotation + dt * 240) % 360
    end
end)
```

240°/s = 0.667 rev/s.

**FriseX** (`VaultUI/Libraries/FriseX/source.lua:5244`), image
`http://www.roblox.com/asset/?id=10262657333`, 17×17 with a
`UIAspectRatioConstraint`, clock-driven instead of dt-accumulated:

```lua
Run.RenderStepped:Connect(function()
    fr.Loading.Loading.Rotation = (os.clock()*550)%360
end)
```

550°/s = 1.53 rev/s. Faster than Lumen, and free of accumulation drift —
`os.clock()` is the source of truth, so a dropped frame just skips ahead.

**What the kit took:** both speeds, both as styles. `dps = 240` is the
default; `dps = 550` gives the FriseX feel. The `% 360` wrap and the
`dt`-accumulation vs clock-derived split are both reproduced in `_renderRing`.

## AirFlow — the bar (VaultUI/Libraries/AirFlow/source.lua:~2826)

A 4px track, clipped, with a rounded fill and a 40%-wide white sheen at 0.6
transparency sweeping across on a 1.1s Sine/InOut loop:

```lua
local s = T:Create(n, TweenInfo.new(1.1, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1),
    { Position = UDim2.fromScale(1, 0) })
s:Play()
b(l, { Size = UDim2.fromScale(0.85, 1) }, m * 0.8, Enum.EasingStyle.Quart)
```

Note `-1`: the sheen repeats forever while the loader is up, independent of
the fill. Step text rotates every `duration/#steps`:

```lua
for a, b in ipairs(g.LoadingSteps or { "Preparing interface", "Loading icons", "Almost there" }) do
    task.delay(m * (a - 1) / #v, function() A.Text = b end)
end
```

Card is 300×132 with a 12px corner, two shadows (320×140/0.85/90° and
240×100/0.9/270°), scale 0.92 → 1 on Back.

**What the kit took:** exactly this — 4px track, 1.1s Sine sheen on repeat,
step text at `duration/#steps`, card fade.

## Fluent / Linoria / Kavo — checked, nothing there

Grepped all three. No spinner, no loading bar, no boot screen.

- **Fluent**: `src/Components/` has Dialog, Notification, TitleBar, Window —
  no loader element. Uses Flipper springs, `Creator.SpringMotor`, and
  `rbxassetid://` icons only for chrome (close/min/max at `9886659xxx`).
- **LinoriaLib**: `Library.lua` is 119,266 bytes and contains zero
  `Rotation`/`spinner` hits outside config-loading comments.
- **Kavo**: 2,648 lines, no rotation, no spinner. Its `source.lua` on GitHub
  is a stub — the working library ships via raw CDN, not the repo.

That absence is the finding: the loading *screen* is a Rayfield-class feature.
Mid-tier libraries bolt a 40px bitmap spinner onto a button and call it done.

## Assets referenced (as-used, not verified here)

| Id | Used by | Role |
|---|---|---|
| `4965945816` | Lumen-Modified | spinner bitmap, 40×40, accent-tinted |
| `10262657333` | FriseX | spinner bitmap, 17×17, aspect-locked |
| `10804731440` | Rayfield | whole-UI binary via `game:GetObjects` |
| `111263549366178` | Rayfield | banner PNG, 420×96 |
| `5028857472` | Venyx | 9-slice panel — **not** a glow |
| `5028857084` | multiple | 9-slice panel |

`5028857472` appears in Venyx as `ScaleType = Slice` with
`SliceCenter = Rect.new(4, 4, 296, 296)` on sections, notifications and
buttons. It is a rounded panel, full stop. Anyone using it as a radial bloom
is using a rectangle and will get a rectangle.

## License note

Rayfield is Apache-2.0: its code is safe to read and cite, its banner asset
is not yours to ship. Fluent, LinoriaLib, WindUI are MIT. VaultUI declares no
license — the archives inside keep their own terms. The kit here is
geometry-only (frames, gradients, strokes) with no borrowed asset, which
sidesteps all of it.
