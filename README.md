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

Motor propio para Roblox: ESP de jugadores (caja, vida, nombre, distancia,
tracer, check de visibilidad) y expansor de hitbox (raíz, cuerpo completo y
hitbox de cámara).

### Archivos

| Archivo | Qué es |
|---|---|
| `src/ESP/` | fuente modular (8 módulos) |
| `tools/build_esp.py` | empaquetador → `roblox/esp_hitbox.lua` |
| `roblox/esp_hitbox.lua` | artefacto de un solo `loadstring` |
| `examples/esp_loader.lua` | carga segura (URL pineada a commit) |
| `examples/esp_loader_short.lua` | carga corta, una línea + variante con control de errores |
| `examples/esp_nova_demo.lua` | control del motor desde NOVA UI |
| `tools/esp_selftest.lua` | banco de pruebas contra un mock de Roblox |

### Uso

La línea más corta que sirve:

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/maneulgonzalez1012-cyber/vvv/381d3d9/roblox/esp_hitbox.lua"))()
```

El motor se autostartea: ya dibuja el ESP y arma su panel propio. Con
`getgenv().ESP_AUTOSTART = false` queda apagado y se arranca a mano con
`ESP:Start()`.

O el loader, que reporta los errores de red y de `loadstring` con el URL
incluido, y si detecta NOVA UI cargado le pasa el control al framework:

```lua
loadstring(game:HttpGet(
  "https://raw.githubusercontent.com/maneulgonzalez1012-cyber/vvv/381d3d9/examples/esp_loader.lua"
))()
```

### URL corta

El SHA abreviado a 7 caracteres es lo que GitHub resuelve para el raw: el
commit entero no hace falta y la URL se acorta 33 caracteres.

| Forma | URL | Nota |
|---|---|---|
| directa | `https://raw.githubusercontent.com/OWNER/REPO/381d3d9/ruta` | va al archivo, sin redirect |
| con redirect | `https://github.com/OWNER/REPO/raw/381d3d9/ruta` | además abre en el navegador |
| móvil | `https://raw.githubusercontent.com/OWNER/REPO/RAMA/ruta` | la más corta, pero se mueve con cada push |

`game:HttpGet` sigue redirects, así que las dos primeras funcionan igual
desde el executor.

API:

```lua
ESP:Get("esp.maxDistance")            -- leer
ESP:Set("esp.boxStyle", "Corners")    -- escribir (valida y clampa)
ESP:OnChanged(function(path, value) end)
ESP:RestoreHitbox()                   -- devuelve las hitboxes a su tamaño
ESP:ResetConfig()                     -- vuelve a los defaults
ESP:BuildPanel() / ESP:TogglePanel()  -- panel propio
```

Si NOVA UI ya está cargado, el motor **no** arma su panel: el control se
hace desde `examples/esp_nova_demo.lua`.

### Teclas

| Tecla | Acción |
|---|---|
| `F` | ESP on/off |
| `G` | Hitbox expander on/off |
| `RightShift` | Mostrar/ocultar el panel |

Las tres se reasignan desde el panel (pestaña *Teclas*).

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
python3 tools/build_esp.py                             # src/ESP/ -> roblox/esp_hitbox.lua
lua tools/esp_selftest.lua roblox/esp_hitbox.lua      # 30 checks contra un mock de Roblox
```

El build falla si el artefacto usa `script` (ese global no existe tras el
empaquetado) o si un módulo queda fuera del orden topológico. No hay runtime
de Luau en CI: la compuerta es el self-test, que ejercita el motor real
contra un mock de `Players`, `Workspace`, `RunService`, `Instance`,
`Drawing`, `Vector3`, `CFrame` y `Enum`.
