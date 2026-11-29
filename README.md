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
