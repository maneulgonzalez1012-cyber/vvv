# vvv — NOVA UI + Vanta + VOLT ESP

Framework de interfaces para Roblox (NOVA UI), sistema de carga (Vanta) y un ESP
completo sobre Rayfield Gen 2.

---

## VOLT ESP — ESP con Rayfield Gen 2

Un archivo, sin Drawing, sin assets, sin dependencias. Cajas ajustadas al
bounding box real, barra de vida, nombre, distancia, tracer, esqueleto R6/R15,
punto de cabeza y chams por `Highlight`.

**Un solo loadstring (recomendado):**

```lua
loadstring(game:HttpGet(
  "https://raw.githubusercontent.com/maneulgonzalez1012-cyber/vvv/arena/55585de6-vvv/roblox/volt_esp_loader.lua"
))()
```

**Dos pasos (Rayfield explícito):**

```lua
local Rayfield = loadstring(game:HttpGet("https://sirius.menu/gen2"))()
loadstring(game:HttpGet(
  "https://raw.githubusercontent.com/maneulgonzalez1012-cyber/vvv/arena/55585de6-vvv/roblox/volt_esp.lua"
))()
```

| Archivo | Qué es |
|---|---|
| `roblox/volt_esp.lua` | El ESP + ventana Rayfield Gen 2 (3 tabs) |
| `roblox/volt_esp_loader.lua` | Loader de un paso: fetch, 404-detect, compile, re-ejecución segura |

### API

```lua
local ESP = getgenv().VOLT_ESP
ESP.Config.Chams = true        -- todo el estado vive acá
ESP.Disable(); ESP.Enable()    -- encender / apagar sin descargar
ESP.Save(); ESP.Load()         -- writefile/readfile si el executor lo permite
ESP.Unload()                   -- desconecta, destruye GUI, saca los Highlight
```

### Qué controla la ventana

`ESP` · `Colores` · `Ajustes`

- Encender, cajas, esqueleto, punto de cabeza, chams
- Nombre, vida, distancia, tracer
- Distancia máxima (100–5000 studs), grosor, tamaño de texto
- Color de enemigo, aliado, texto, tracer
- Ignorar compañeros de equipo
- Guardar / cargar / reiniciar config, tecla para ocultar la ventana

### Detalles que importan

- **Proyección**: `WorldToViewportPoint` devuelve un `Vector3` y el segundo valor
  es "dentro del frustum", no "visible". El `ScreenGui` lleva
  `IgnoreGuiInset = true` o todo sube el alto del topbar.
- **Caja**: `Model:GetBoundingBox()` es un frame orientado al mundo; se proyectan
  las 8 esquinas, así un personaje rotado o acostado sigue encajando.
- **Chams**: `Highlight` con `DepthMode = AlwaysOnTop`; se recrea al respawnear y
  se destruye al desactivar, al perder el personaje y en `Unload()`.
- **Sin Rayfield**: si `sirius.menu` no responde, el payload arranca con un panel
  mínimo (activar, cajas, esqueleto, chams) en vez de quedarse mudo.
- **Re-ejecución**: cargar dos veces apaga la instancia anterior primero.

### Verificación

No hay Roblox en este entorno, así que el artefacto corre en **Luau real**
(`@luau-rs/luau`, v739 en WebAssembly) contra un stub del cliente: instancias,
señales, servicios, datatypes, scheduler y `Camera:WorldToViewportPoint`.

```sh
npm install --no-save @luau-rs/luau
node tools/verify/run_esp.mjs      # 30 checks — ESP + loader
node tools/verify/run_hitbox.mjs   # 34 checks — hitbox + loader
node tools/verify/run_verify.mjs   # 40 checks — NOVA UI
```

Lo que los checks cubren: draw / stop / redraw, cajas dentro del viewport,
chams attach y detach, filtro de distancia, team check, jugador que se va,
`Unload()` sin fugas, propiedades GUI inexistentes, y el camino completo del
loader (fetch → compile → run). Los dos últimos comandos fallan con código de
salida = checks fallidos.

---

## HITBOX — hitbox expander con Rayfield Gen 2

```lua
loadstring(game:HttpGet(
  "https://raw.githubusercontent.com/maneulgonzalez1012-cyber/vvv/arena/55585de6-vvv/roblox/hitbox_loader.lua"
))()
```

Dos pasos:

```lua
local Rayfield = loadstring(game:HttpGet("https://sirius.menu/gen2"))()
loadstring(game:HttpGet(
  "https://raw.githubusercontent.com/maneulgonzalez1012-cyber/vvv/arena/55585de6-vvv/roblox/hitbox_expander.lua"
))()
```

| Archivo | Qué es |
|---|---|
| `roblox/hitbox_expander.lua` | Escalador de partes + ventana Rayfield Gen 2 |
| `roblox/hitbox_loader.lua` | Loader de un paso, misma disciplina que el del ESP |

### Alcance — qué significa de verdad

| Opción | Efecto real |
|---|---|
| `Solo mi personaje` | El cliente es dueño del `character`, así que `Size` **replica al servidor**: te volvés un blanco más grande |
| `Enemigos` | Solo en tu cliente. `Size` no replica desde tu máquina: cambia lo que ves y raycastéas, no lo que el servidor calcula |
| `Todos` | Las dos cosas |

### Qué hace bien

- Guarda `Size`, `Transparency`, `CanCollide`, `CanTouch`, `CanQuery`, `Massless`
  por parte y restaura el **valor original exacto**, no un default.
- Reaplica cada frame con comparación de valor: los scripts de juego y los
  anticheats revierten `Size` en el mismo frame.
- `Massless = true` en las partes escaladas — si no, el ragdoll se hunde.
- No toca `CanCollide` en tu personaje salvo que lo pidas: apagarlo te hace
  caer por el mundo.
- Rescanea al respawnear, al entrar jugadores y al salir; limpia al morir.
- Ignora accesorios (`Accessory`), así los sombreros no crecen.
- Modo `Solo raíz` / `Cuerpo completo` / `Personalizado` por grupo.

```sh
node tools/verify/run_hitbox.mjs    # 34 checks
```

---

## NOVA UI (`roblox/nova.lua`)

Framework de interfaces completo, escrito desde cero. API en **PascalCase**,
artefacto de un solo `loadstring`.

**Fuente modular**: 18 módulos en `src/NovaUI/`. El artefacto lo genera
`tools/build_nova.py`, que resuelve `require(script.Parent.X)` en tiempo de build
y concatena en orden topológico verificado.

```lua
local NOVA = loadstring(game:HttpGet(
    "https://raw.githubusercontent.com/maneulgonzalez1012-cyber/vvv/arena/55585de6-vvv/roblox/nova.lua"
))()

local UI = NOVA:CreateWindow({
    Title = "NOVA UI",
    Subtitle = "Ultimate Framework",
    Theme = "Midnight",
    Size = UDim2.fromOffset(850, 560),
})

local Main = UI:CreateTab({ Name = "Dashboard", Icon = "home" })
Main:CreateSection("General")
Main:CreateToggle({ Name = "Ejemplo", Default = false, Callback = function(on) print(on) end })
Main:CreateSlider({ Name = "Velocidad", Min = 8, Max = 200, Default = 16, Step = 1 })
```

### Componentes

`Section` `Label` `Paragraph` `Divider` `Button` `Toggle` `Slider` `Dropdown`
`MultiDropdown` `Textbox` `Keybind` `ColorPicker` `SearchBar` `ProgressBar`
`Image` `Tabs` — más `Notify` y `CommandPalette` en el core.

Cada uno responde a `Set`, `Get`, `SetEnabled`, `IsEnabled`, `Destroy`
(+ `OnChanged` cuando tiene estado).

### Temas

`Midnight` `Obsidian` `Aurora` `Cyberpunk` `Minimal` `AMOLED` `Glass`

```lua
NOVA.Theme.Export("Cyberpunk")   -- string
NOVA.Theme.Import(text)          -- registra como <nombre>_imported
```

### Atajos

| Tecla | Acción |
|---|---|
| `Ctrl+K` | Command palette |
| `RightShift` | Mostrar/ocultar la ventana |
| click + arrastrar topbar | Mover |
| arrastrar esquinas | Redimensionar |

---

## Vanta — pantalla de carga

Tres capas, un tema.

| Capa | Archivo |
|---|---|
| Boot screen | `src/ReplicatedFirst/VantaLoader/init.client.luau` |
| Loader | `src/ReplicatedStorage/Vanta/Loader.luau` |
| Ring loader | `src/ReplicatedStorage/Vanta/LoadingScreen.luau` |

`RESEARCH.md` tiene el teardown a nivel de fuente de lo que hacen las librerías
de script-UI; cada número en `Loader.luau` traza a una línea de ahí.

```lua
local Vanta  = require(game.ReplicatedStorage.Vanta)
local loader = Vanta.Loader.new({
    wordmark = "VVV",
    tagline  = "vanta creation",
    style    = "comet",   -- comet | arc | dots | orbit
    dps      = 240,
})
loader:Show()
loader:Ready()
```

```sh
aftman install
rojo build -o vvv.rbxlx
```

---

## Build

```sh
python3 tools/build_nova.py     # src/NovaUI/ -> roblox/nova.lua
```
