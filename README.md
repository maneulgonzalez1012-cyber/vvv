# vvv — NOVA UI + Vanta

Framework de interfaces para Roblox (NOVA UI) y sistema de carga (Vanta).

## Cargar NOVA UI en un executor

**Usa este loader (recomendado):**

```lua
loadstring(game:HttpGet(
  "https://raw.githubusercontent.com/maneulgonzalez1012-cyber/vvv/fix/loader-demo/examples/nova_loader.lua"
))()
```

O manual (dos pasos):

```lua
local REPO = "https://raw.githubusercontent.com/maneulgonzalez1012-cyber/vvv/abfb90f8d4e640e82bf3e12f9c8537e4d02d5c91"

local NOVA = loadstring(game:HttpGet(REPO .. "/roblox/nova.lua"))()
-- getgenv().NOVA queda seteado por nova.lua

loadstring(game:HttpGet(REPO .. "/examples/nova_demo.lua"))()
```

### ⚠️ Path correcto

| Archivo | Path real |
|---------|-----------|
| Framework | `roblox/nova.lua` |
| Demo | `examples/nova_demo.lua` |
| Loader robusto | `examples/nova_loader.lua` (branch `fix/loader-demo`) |

**No uses** `roblox/nova_demo.lua` — ese path no existe.

## Fixes recientes (`fix/loader-demo`)

- Comentario del demo apuntaba al path incorrecto → corregido.
- Lookup de `NOVA` más resistente (`getgenv` o `_G`).
- Nuevo `nova_loader.lua` con `pcall` y mensajes de error claros.

## Commit estable del artefacto

`abfb90f8d4e640e82bf3e12f9c8537e4d02d5c91` (incluye el fix de `script.Core` en el build).

## Controles del demo

- **Ctrl+K** — Command Palette
- **RightShift** — Ocultar/mostrar ventana

## ESP + Hitbox expander

Motor propio para Roblox: ESP de jugadores (caja, vida, huesos, tracer,
check de visibilidad, chams, objetos) y expansor de hitbox (raíz, cuerpo
completo, grupos, boosts, hitbox de cámara y de mira).

La **GUI es Rayfield Gen2 real** (`https://sirius.menu/gen2`), no una copia:
el motor no trae panel, la ventana se arma con la librería oficial.

### Archivos

| Archivo | Qué es |
|---|---|
| `src/ESP/` | fuente modular (10 módulos) |
| `tools/build_esp.py` | empaquetador → `roblox/esp_hitbox.lua` |
| `roblox/esp_hitbox.lua` | artefacto de un solo `loadstring` |
| `examples/esp_rayfield.lua` | GUI Rayfield Gen2 del motor |
| `examples/esp_loader.lua` | carga segura: Rayfield + motor + GUI |
| `examples/esp_loader_short.lua` | carga corta, una línea + variante con control de errores |
| `examples/esp_nova_demo.lua` | control del motor desde NOVA UI |
| `tools/esp_mock.lua` | mock de Roblox que usan los tests |
| `tools/esp_selftest.lua` | banco de pruebas del motor |
| `tools/esp_gui_selftest.lua` | banco de pruebas de la GUI de Rayfield |

### Uso

La línea más corta que sirve:

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/maneulgonzalez1012-cyber/vvv/75dbf72/roblox/esp_hitbox.lua"))()
```

Eso carga **solo el motor**: dibuja el ESP, escucha los atajos y expone la
API. Para tener la ventana de Rayfield, se carga la GUI:

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/maneulgonzalez1012-cyber/vvv/75dbf72/examples/esp_rayfield.lua"))()
```

O el loader, que hace las tres cosas (Rayfield Gen2 → motor → GUI) y reporta
los errores de red y de `loadstring` con el URL incluido:

```lua
loadstring(game:HttpGet(
  "https://raw.githubusercontent.com/maneulgonzalez1012-cyber/vvv/b1e540c/examples/esp_loader.lua"
))()
```

El motor se autostartea. Con `getgenv().ESP_AUTOSTART = false` queda apagado
y se arranca a mano con `ESP:Start()`.

### Rayfield Gen2

La GUI usa la librería oficial, canal **stable**:

```lua
local Rayfield = loadstring(game:HttpGet("https://sirius.menu/gen2"))()
```

Versión verificada: **v1.2.6** (`a53d90b`). El canal preview
(`https://sirius.menu/gen2-preview`) se puede usar poniendo
`getgenv().ESP_RAYFIELD_URL` antes de cargar.

API que usa la GUI (confirmada contra la documentación oficial):

| Llamada | Para qué |
|---|---|
| `Rayfield:CreateWindow(props)` | ventana (`name`, `subtitle`, `sidebarLayout`, `theme`, `showName`) |
| `window:CreateTab(props)` | pestañas ESP / Hitbox / Objetos / Ajustes |
| `tab:CreateSection(props)` | secciones |
| `tab:CreateToggle(props)` | booleanos |
| `tab:CreateSlider(props)` | números (`range`, `increment`, `suffix`) |
| `tab:CreateDropdown(props)` | enums (`options`) |
| `tab:CreateColorPicker(props)` | colores (`color`) |
| `tab:CreateKeybind(props)` | teclas (`value`, `onChanged`) |
| `tab:CreateStat(props)` / `tab:CreateText(props)` | estado en vivo |
| `tab:CreateButton(props)` | acciones |
| `window:Notify(props)` | avisos |
| `window:ToggleHide()` | mostrar/ocultar la ventana |

Cada handle expone `.value` y `Set(valor, skipCallback?)`. La GUI usa el
segundo argumento para sincronizar sin disparar el callback otra vez.

La persistencia la maneja el motor (`ESP:SaveConfig` / `ESP:LoadConfig`),
no Rayfield: Rayfield guardaría cada elemento por flag y el motor guarda la
configuración completa, así que usar los dos a la vez los hace pisar.

### URL corta

El SHA abreviado a 7 caracteres es lo que GitHub resuelve para el raw: el
commit entero no hace falta y la URL se acorta 33 caracteres.

| Forma | URL | Nota |
|---|---|---|
| directa | `https://raw.githubusercontent.com/OWNER/REPO/b1e540c/ruta` | va al archivo, sin redirect |
| con redirect | `https://github.com/OWNER/REPO/raw/b1e540c/ruta` | además abre en el navegador |
| móvil | `https://raw.githubusercontent.com/OWNER/REPO/RAMA/ruta` | la más corta, pero se mueve con cada push |

`game:HttpGet` sigue redirects, así que las dos primeras funcionan igual
desde el executor.

API:

```lua
ESP:Get("esp.maxDistance")            -- leer
ESP:Set("esp.boxStyle", "Corners")    -- escribir (valida y clampa)
ESP:OnChanged(function(path, value) end)   -- avisar de cada cambio
ESP:OnPanelToggle(function() end)           -- la GUI se registra acá
ESP:TogglePanel()                    -- la GUI muestra/oculta la ventana
ESP:RestoreHitbox()                   -- devuelve las hitboxes a su tamaño
ESP:ResetConfig()                     -- vuelve a los defaults
ESP:SaveConfig() / ESP:LoadConfig()  -- persistencia (writefile/readfile)
ESP:Stop() / ESP:Destroy()           -- para todo y restaura
```

La GUI de Rayfield se registra con `ESP:OnPanelToggle`: el atajo de panel
del motor dispara ese evento y la ventana se oculta. Si no hay GUI
registrada, `ESP:TogglePanel()` no hace nada y el motor sigue funcionando.

Si NOVA UI ya está cargado, el control se puede hacer también desde
`examples/esp_nova_demo.lua` (componentes reales de NOVA).

### Teclas

| Tecla | Acción |
|---|---|
| `F` | ESP on/off |
| `G` | Hitbox expander on/off |
| `RightShift` | Mostrar/ocultar la ventana |

Las tres se reasignan desde la pestaña *Ajustes* de la GUI. El motor las
escucha globalmente (`UserInputService.InputBegan`): funcionan aunque la
ventana esté oculta, y no disparan con un `TextBox` focalizado.

### Qué replica al servidor y qué no

Es la parte que decide si el hitbox sirve:

| Scope | Qué toca | ¿Replica al server? |
|---|---|---|
| `Local` | tu personaje | **Sí** — sos dueño del character, el servidor ve la hitbox agrandada |
| `Enemies` | los otros jugadores | **No** — el cambio existe solo en tu cliente |
| `All` | los dos | como arriba |

`hitbox.cameraHitbox` crea una `Part` desde el cliente: **tampoco replica**.
Sirve solo con hit detection del lado del cliente.

`Config.GAME.hitAuthority` está en `"Unknown"` a propósito: el motor no
adivina quién decide el impacto. Si el juego valida el disparo en el
servidor, `Enemies` no cambia nada; si lo valida en el cliente, `Enemies`
es lo que sirve.

`hitbox.keepCollision` conserva el `CanCollide` original: con la colisión
apagada, tu personaje puede caer al vacío (en R15 el torso y las piernas
sostienen el cuerpo).

### Render

`esp.renderMode`:

- `Auto` — `Drawing` del executor si existe; si no, overlay con instancias
  de Roblox.
- `Drawing` — fuerza la librería `Drawing`.
- `Gui` — fuerza el overlay con `Frame` + `UIStroke` + `TextLabel`, sin
  `Drawing`.

La caja se calcula con el AABB del personaje en espacio mundo y se proyecta
a mano (`Util.project`), no con `WorldToViewportPoint`: un personaje que
atraviesa la cámara se recorta en vez de saltar al lado contrario de la
pantalla. Los accessories no entran en el cálculo.

### Config

Todo lo que depende del juego o del build vive en `src/ESP/Config.lua`:

- `Config.DEFAULTS` — valores por defecto
- `Config.GAME` — datos del juego; lo que no está verificado queda en `"Unknown"`
- `Config.validate(cfg)` — clampa rangos, valida enums y devuelve la lista
  de correcciones aplicadas

### Build y verificación

```sh
python3 tools/build_esp.py                                  # src/ESP/ -> roblox/esp_hitbox.lua
lua tools/esp_selftest.lua roblox/esp_hitbox.lua           # 58 checks del motor
lua tools/esp_gui_selftest.lua roblox/esp_hitbox.lua examples/esp_rayfield.lua  # 31 checks
```

El build falla si el artefacto usa `script` (ese global no existe tras el
empaquetado) o si un módulo queda fuera del orden topológico. No hay runtime
de Luau en CI: la compuerta es el self-test, que ejercita el motor real
contra un mock de `Players`, `Workspace`, `RunService`, `Instance`,
`Drawing`, `Vector3`, `CFrame` y `Enum` (`tools/esp_mock.lua`).

El segundo test corre la GUI real contra un mock de Rayfield Gen2 que
respeta la API documentada: verifica que la ventana y los cuatro tabs se
crean, que cada control apunta a una ruta de configuración existente, que
mover un control escribe en la configuración del motor, que cambiar la
configuración desde el motor mueve el control, y que el atajo de panel
llama a `window:ToggleHide()`.

Lo que **no** se puede verificar sin Roblox: el render real (Drawing vs
GUI), la replicación de las hitboxes al servidor, la resolución de la URL
`raw.githubusercontent.com` desde el executor y el comportamiento visual de
la ventana de Rayfield. Eso se prueba a mano en un executor.

---

## Turbo de velocidad — Driving Empire

Módulo aparte del ESP. Hace una sola cosa: que el auto corra mucho más de
lo que el juego permite, y que se pueda **volver atrás** en cualquier
momento.

### Antes de nada: los números no son inventados

Estos son los umbrales reales del juego, y son la razón de que el turbo
tenga techo:

| Valor | Qué pasa |
|---|---|
| ~525 studs/s | `VehicleTeleportDetectionController` (guardia del cliente) empieza a leer el movimiento como teletransporte |
| >1000 studs/s | reportes de la comunidad ubican ahí la detección del servidor |
| 250–500 | rango en el que trabajan los hubs que siguen vivos |

Por eso el modo **Suave** apunta a 480 y el modo **Turbo** a 512: los dos
quedan debajo del primer umbral. El motor no deja poner 5000 aunque se lo
pidas — recorta y avisa.

**Esto no hace la cuenta invisible.** Bajar el riesgo no es lo mismo que
eliminarlo: es tu cuenta y la decisión es tuya.

### Archivos

| Archivo | Qué es |
|---|---|
| `src/CARDRIVE/` | fuente modular (7 módulos + entrada) |
| `tools/build_cardrive.py` | empaquetador → `roblox/de_turbo.lua` |
| `roblox/de_turbo.lua` | artefacto de un solo `loadstring` |
| `examples/de_turbo_rayfield.lua` | panel Rayfield Gen2 (medidor en vivo + diagnóstico) |
| `examples/de_turbo_loader.lua` | carga segura: Rayfield + motor + panel |
| `examples/de_turbo_loader_short.lua` | la línea corta |
| `tools/de_mock.lua` | mock de Roblox (instancias, auto, teclado, disco) |
| `tools/de_selftest.lua` | banco de pruebas del motor |
| `tools/de_gui_selftest.lua` | banco de pruebas del panel |
| `tools/run_de_tests.py` | corre las dos suites (Lua 5.4 vía lupa) |

### Uso

```lua
loadstring(game:HttpGet(
  "https://raw.githubusercontent.com/maneulgonzalez1012-cyber/vvv/9d9af21/examples/de_turbo_loader.lua"
))()
```

Solo el motor, sin panel:

```lua
loadstring(game:HttpGet(
  "https://raw.githubusercontent.com/maneulgonzalez1012-cyber/vvv/9d9af21/roblox/de_turbo.lua"
))()
```

Atajos: **RightCtrl** prende/apaga · **RightAlt** cambia Suave/Turbo.
Ninguna tecla de manejo se toca (nada de W, A, S, D, flechas ni espacio), y
`K` queda libre para la ventana de Rayfield.

### Cómo empuja

Dos canales, y el panel deja elegir:

**`assist` (por defecto).** Crea un `LinearVelocity` sobre el asiento del
auto, empuja mientras el pedal está pisado y lo **destruye** al soltarlo. No
escribe ni un número en el vehículo: para el servidor el auto sigue siendo
el de fábrica y el empujón solo existe en la simulación local mientras dura.

**`legacy`.** Abre `MaxSpeed`/`Torque` del asiento, los `NumberValue` de la
carpeta `Handling`/`DriveInfo` y las ruedas. Es el método clásico y el que
funciona en temporadas donde el chasis expone sus números, pero escribe en
el auto: el dueño de red manda esos valores al servidor.

Cada escritura guarda el original antes de tocar nada. Al soltar el pedal,
al bajarte del auto, al cambiar de vehículo y al apagar el turbo, **todo
vuelve a su valor de fábrica** — el contador de la pestaña Diagnóstico
muestra cuántos valores se restauraron.

### Reglas de convivencia

- **Sin pedal no empuja.** El turbo acelera tu auto; no lo maneja.
- **Al bajarte, se apaga solo.** No queda un auto prestado con la config abierta.
- **Recargar el script no duplica nada.** `Turbo.install()` devuelve la
  instancia viva; si querés empezar de cero, `T:destroy()` y volvés a cargar.
- **El panel es opcional.** Si Rayfield no carga, el motor sigue con los atajos.

### Detecta el auto de tres formas

En orden, y corta en la primera que dé algo:

1. `Humanoid.SeatPart` — el jugador está sentado (lo más confiable)
2. el personaje quedó dentro del modelo del auto
3. `workspace.Vehicles` con un `Owner`/`Driver` que apunte al jugador

La pestaña **Diagnóstico** dice cuál de las tres se usó. Si dice "sin
detectar" con el jugador manejando, ese es el dato que hace falta para
arreglarlo.

### Diagnóstico

Escribí `?diagnostico` en la barra de comandos, o tocá el botón del panel.
Imprime auto detectado, origen, pedal, velocidad, canal y último error.

### Pruebas

```bash
python3 tools/run_de_tests.py     # build + motor + panel
```

Verificación actual: **motor 102 checks**, **panel 51 checks**, cero fallos.
El motor está escrito para correr también en Lua 5.4 (sin `math.clamp` ni
`table.clear`) justamente para poder probarlo sin Roblox.

Lo que **no** se puede verificar sin el juego: que el `LinearVelocity` mueva
el chasis de verdad, cómo se comporta el servidor ante cada canal y si el
juego cambió de estructura esta semana. Eso se prueba a mano, en una cuenta
que no te importe.
