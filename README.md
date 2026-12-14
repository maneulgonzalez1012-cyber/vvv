# vvv — VOLT hub, NOVA UI, Vanta

Framework de interfaces para Roblox (NOVA UI), sistema de carga (Vanta), un ESP
completo sobre Rayfield Gen 2, el hub de shooter VOLT y un exploit de remotes
(`addChickens`).

---

## EGG MONEY — dinero en juegos client-authoritative (`roblox/egg_money.lua`)

```lua
loadstring(game:HttpGet(
  "https://raw.githubusercontent.com/maneulgonzalez1012-cyber/vvv/arena/55585de6-vvv/roblox/egg_money_loader.lua"
))()
```

Cuando la economía del juego corre en el `Heartbeat` del cliente (Imperio de
Huevo y familiares), el dinero no vive en el servidor: vive en un `Value` que el
cliente puede escribir. Eso abre tres palancas, en orden de potencia:

| Palanca | Qué hace | Requiere |
|---|---|---|
| **Escribir el Value** | `Cash.Value = 9.9e9` directo, sin un solo remote | server que no reconcilia |
| **Comprar/vender firmado** | `FireServer(precio)` con el precio que elige el cliente | precio calculado en el cliente |
| **Loop de ingreso** | dispara el remote de producción a tasa alta | remote de ingreso expuesto |

### Lo que el script resuelve

- **Encuentra el dinero.** `leaderstats` primero, después `stats`, después
  cualquier `IntValue`/`NumberValue` cuyo nombre sea cash/money/egg/coin/huevo/dinero.
  Nunca uno con `remove`/`reset`/`wipe`/`rebirth` en el nombre.
- **Comprueba la autoridad.** Escribe, espera el revert y te dice si el valor
  duró (**client-débil**) o lo pisó el servidor (**fuerte**). Con `Enforce`
  insiste igual, pero sabés contra qué estás peleando.
- **`Enforce` con tasa, no por frame.** Escribe 10 veces por segundo y solo si
  el valor difiere del objetivo. Escribir lo mismo 60 veces por segundo dispara
  replicación y delata.
- **Modo aditivo.** Suma `AddStep` en vez de fijar: crece sin techo y sin el
  pico de un número absurdo de una sola vez.
- **Tres remotes descubiertos** (ingreso, compra, venta) y **`InvokeServer`
  cuando el remote es un `RemoteFunction`** — un `FireServer` sobre un
  `RemoteFunction` no hace nada y no avisa.
- **Nunca toca borrado.** `wipeMoney`, `resetProgress`, `rebirthAll` quedan
  fuera del escaneo; el harness lo verifica.

### Presets

1 M · 100 M · 1 B · 10 B · 100 B · 1 T · **9.9 B** (entra exacto en float32) ·
máximo float. Un preset escribe el valor al elegirlo, no solo cambia la etiqueta.

```sh
node tools/verify/run_egg.mjs   # 38 checks
```

---

## CHICKEN — exploit de `addChickens` (`roblox/chicken_exploit.lua`)

```lua
loadstring(game:HttpGet(
  "https://raw.githubusercontent.com/maneulgonzalez1012-cyber/vvv/arena/55585de6-vvv/roblox/chicken_loader.lua"
))()
```

El vector:

```lua
local args = { 1, 0 }
game:GetService("ReplicatedStorage"):WaitForChild("events")
	:WaitForChild("remotes"):WaitForChild("addChickens"):FireServer(unpack(args))
```

`FireServer` es cliente → servidor: el servidor no ve el origen, solo los
argumentos. Si el handler no valida el primer argumento, la cantidad es lo que
mande el cliente.

También automatiza las otras dos fases del ciclo de granja:

```lua
game:GetService("ReplicatedStorage"):WaitForChild("events")
	:WaitForChild("remotes"):WaitForChild("collectEggs"):FireServer()

game:GetService("ReplicatedStorage"):WaitForChild("events")
	:WaitForChild("remotes"):WaitForChild("depositEggs"):FireServer()
```

`addChickens` → los pollos ponen huevos. `collectEggs` → entran al inventario.
`depositEggs` → se convierten en valor. Las tres van en el mismo loop porque
separadas no sirven: con pollos y sin recogida tenés cero huevos, y depositar
sin haber recogido no deposita nada.

| Ajuste | Default | Qué hace |
|---|---|---|
| `AutoCollect` / `CollectRate` | on / 20 inv/s | `collectEggs()` en cada ciclo |
| `AutoDeposit` / `DepositRate` | on / 20 inv/s | `depositEggs()` en cada ciclo |
| `Order` | `add-first` | `add-first` o `collect-first`, según si el juego consume el huevo al recogerlo |

Los dos se llaman **sin argumentos**, igual que tu vector. Un `0` de relleno
rompe el handler en la mitad de los juegos. Si una fase no existe en el juego,
el script avisa y sigue con las otras — nunca muere por un remote ausente.
`Chunk` y `Burst` son de un solo disparo: mandar 500 por frame no es "más", es
un kick.

| Modo | Qué manda | Cuándo usarlo |
|---|---|---|
| `Stream` (default) | `{ Amount, Slot }` a N inv/s | sostenido, sobrevive a un clamp de cantidad y al rate limit de Roblox |
| `Chunk` | un paquete con `{ ChunkSize, Slot }` | el handler sí respeta el número que recibe |
| `Burst` | `BurstCount` llamadas en un frame | el handler tiene cooldown por frame y el stream se pierde |

### Tasa segura... y la otra

Roblox corta la conexión por exceso de remotes sostenido. **20-30 inv/s** es
sostenible; arriba de ~100 sostenido te come un kick. El slider de Stream llega
a 60 y el default es 20 por eso, no por prudencia.

Para "una barbaridad" hay tres palancas, y ninguna es simplemente subir un
número:

| Palanca | Qué hace | Default |
|---|---|---|
| **Modo bestia** (`Brute`) | paquetes de `BrutePacket` a `BruteRate`/s, con rampa | off · 500 · 300/s |
| **Rampa** (`BruteRamp`, `RampSecond`) | sube de `Rate` a `BruteRate` en N segundos | on · 4s |
| **Techo por frame** (`BruteFrameCap`) | corta cualquier pico dentro de un frame | 12 |
| **Adaptativo** (`Adaptive`) | mide la ganancia real y escala la cantidad solo si responde | on · ×16 máx |

Medido en el harness: **299 paquetes/s** con `BruteRate = 300`, y **×8** de
multiplicador cuando el juego confirma cada unidad. Con un servidor que clampa a
cero, el adaptativo baja a ×1 y avisa — en vez de mandar 100k al vacío.

La rampa no es estética: saltar de 20 a 600 inv/s en el primer frame es la
firma más obvia de un script y lo primero que caza un rate check.

### Lo que hace distinto a un `while true do FireServer() end`

- **Busca el remote, no lo asume.** Path exacto → path esperando 5s → escaneo
  por nombre (`addChickens`, `spawnChickens`, `giveChickens`, patrón `chicken`).
- **Nunca toca un remote de borrado.** Cualquier candidato con `remove`,
  `delete` o `clear` en el nombre queda fuera del escaneo: dispararlo por error
  borra inventario.
- **Orden de argumentos correcto.** `{ cantidad, slot }`. Invertirlos hace que el
  handler reciba `slot=500, cantidad=0` y no pase nada.
- **Acumulador de tiempo, no `wait()` dentro de Heartbeat** — un `wait` ahí
  cuelga el render y baja la tasa real a la mitad.
- **Sin deuda infinita:** si un frame dura 1s, no dispara 200 veces de golpe.
- **Tope de sesión** (`MaxTotal`) y hotkey `F6`.
- Si el remote no existe: error **con el path y las causas**, no un índice nil.

```sh
node tools/verify/run_chicken.mjs   # 54 checks
```

---

## VOLT — hub de shooter (`roblox/volt_hub.lua`)

Un solo loadstring para todo lo indispensable de un shooter de Roblox.

```lua
loadstring(game:HttpGet(
  "https://raw.githubusercontent.com/maneulgonzalez1012-cyber/vvv/arena/55585de6-vvv/roblox/volt_hub_loader.lua"
))()
```

El loader trae los 8 módulos **antes** de ejecutar el hub y los deja en
`_G.__MODULE_SOURCES__`: si un módulo no baja, aborta nombrando cuál faltó y
dibuja la caja de error en pantalla. Usar el hub pelado (sin loader) también
funciona: baja cada módulo por HTTP a demanda.

| Módulo | Qué trae |
|---|---|
| `core/util.lua` | targets, distancias, limpieza de conexiones, disco |
| `core/aim.lua` | aimbot, silent aim, triggerbot, predicción, chequeo de pared |
| `core/esp.lua` | cajas, vida, nombre, distancia, tracer, chams |
| `core/move.lua` | WalkSpeed, JumpPower, salto infinito, fly, noclip |
| `core/hitbox.lua` | expansor por grupo, restauración exacta |
| `core/misc.lua` | anti-afk, fullbright, sin niebla, sin efectos, anti-fling |
| `core/config.lua` | save/load a disco con namespace por sección |
| `core/ui.lua` | ventana Rayfield Gen 2 (5 tabs) y panel mínimo de respaldo |

### Controles

| Input | Acción |
|---|---|
| Click derecho (mantener) | aimbot en modo `Hold` |
| `LeftAlt` | arma/desarma en modo `Toggle` |
| `WASD` | dirección de vuelo relativa a la cámara |
| `RightControl` | muestra/oculta la ventana |

### Lo que está resuelto, no "implementado"

- **Silent aim real.** Hookea el `__index` de la metatable del `Mouse` para que
  el juego lea `Mouse.Hit`/`Mouse.UnitRay` en el hueso elegido sin mover la
  cámara. Si el executor no expone `getrawmetatable`/`setreadonly`/
  `hookfunction`, el toggle **se apaga solo** y lo dice con el motivo exacto —
  no se queda prendido fingiendo.
- **Aimbot con predicción.** Velocidad medida en el frame anterior, lead en
  segundos, opción de caída de bala (1/2·g·t², g = 196.2). Se apunta al hueso
  (`Head`/`UpperTorso`/`HumanoidRootPart`), no al origen del modelo.
- **Smoothing sobre ángulo, no sobre posición.** Interpolar posición hace que
  la cámara se acerque al target a mitad de giro.
- **Chequeo de pared** con `Workspace:Raycast` filtrando tu personaje.
- **Triggerbot** con `VirtualUser:ClickButton1` y delay configurable; ignora
  compañeros de equipo y cualquier parte que no sea el hueso.
- **Un solo loop.** `BindToRenderStep(Enum.RenderPriority.Camera.Value + 1)`
  para aim y ESP — es la única forma de escribir `Camera.CFrame` después del
  script de cámara del juego. Heartbeat para movimiento, hitbox y varios.
  Si el executor no soporta `BindToRenderStep`, cae a `RenderStepped` y avisa.
- **Re-ejecución limpia.** Cargar el script dos veces apaga la instancia previa,
  desconecta todo y destruye la GUI.

### Lo que este hub no hace, y por qué

| No hay | Motivo |
|---|---|
| wallhack por `Drawing` | no existe en todos los executors y se dibuja encima de todo: las paredes no tapan nada |
| godmode | la vida la manda el servidor; un toggle local lo pisa el siguiente hit |
| auto-farm / auto-win | es específico de cada juego — un botón que no hace nada es peor que no tenerlo |

### Aviso de alcance de cada módulo

`Size` en tu personaje **replica al servidor** (te agrandás de verdad).
`Size` en otros jugadores es **solo local**: cambia lo que ves y lo que
raycasteás desde tu cliente, no el cálculo del servidor.

```sh
node tools/verify/run_hub.mjs      # 63 checks — hub + loader
```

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
node tools/verify/run_chicken.mjs  # 36 checks — exploit addChickens + loader
node tools/verify/run_hub.mjs      # 63 checks — hub completo + loader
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
