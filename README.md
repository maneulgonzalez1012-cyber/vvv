# vvv — NOVA UI + Vanta

Framework de interfaces para Roblox (NOVA UI) y sistema de carga (Vanta).

## Executor propio (`executor/`)

Vamos por un executor propio: inyector + runtime dentro de la VM Luau del
cliente + panel. La anatomía, el estado y lo que falta están en
[`executor/README.md`](executor/README.md).

Herramientas de análisis ya listas:

| Tool | Qué hace |
|------|----------|
| `executor/tools/analyze_dump.py` | PE/ELF, strings, AOB con wildcards, mapa offset→VA, firmas Luau/Roblox |
| `executor/tools/memdump/` | volcador de memoria (Win/Linux) con manifest + sha256 |
| `executor/tools/collect_client.ps1` | junta el cliente de Roblox desde disco (sin Hyperion) y genera el JSON del reporte |
| `executor/tools/client_report.py` | genera ese JSON (PE/ELF, firmas Luau/Roblox, imports/exports) — texto, para pegar por chat |
| `executor/tools/introspect.lua` | introspección desde dentro del juego (`debug.*`, `getgenv`, globals) |

```bash
# analizar el cliente (carpeta de dump o binario suelto)
python3 executor/tools/analyze_dump.py ruta/al/dump --find-lua
python3 executor/tools/analyze_dump.py RobloxPlayerBeta.exe --pe-info --strings --grep "luau"
```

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
