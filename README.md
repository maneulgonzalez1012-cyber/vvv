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

---

## Ultra Simple Spy — Advanced Remote & Execution Inspector

Archivo único autocontenido: [`roblox/ultra_simple_spy.lua`](roblox/ultra_simple_spy.lua).

### Ejecutar en un executor

```lua
loadstring(game:HttpGet(
  "https://raw.githubusercontent.com/maneulgonzalez1012-cyber/vvv/arena/3d7e97d8-vvv/roblox/ultra_simple_spy.lua"
))()
```

O cargar el archivo local directamente. El script se auto-inyecta; para cargarlo sin arrancar automáticamente (tests/manual):

```lua
getgenv().USS_NO_AUTO_START = true
local Spy = loadstring(readfile("roblox/ultra_simple_spy.lua"))()
Spy.Start()
-- Spy.Restore() para desinyectar y restaurar hooks/GUI
```

### Arquitectura interna

| Módulo | Responsabilidad |
|--------|-----------------|
| `Config` | Límites, depth, hotkey, defaults |
| `Env / Cap` | Detección explícita de APIs del executor |
| `Util` | Pack/unpack, escapado Luau, identificadores, tiempo |
| `Serializer` | Valores Roblox → código Luau válido (datatypes, Instances, tablas, ciclos, depth) |
| `JsonSafe / Json` | Proyección JSON segura + encoder JSON independiente |
| `Diff` | Comparación estructural de argumentos con rutas exactas de cambio |
| `Rules` | Ignore/Block por nombre o ruta exacta |
| `Store` | Historial FIFO (500), colapso anti-spam consecutivo |
| `Capture` | `__namecall`, hooks directos (`hookfunction` / fallback `__index`), listeners `OnClientEvent` |
| `EnvInspector` | `decompile`, `getsenv`, `getupvalues`, `getconstants` con avisos limpios |
| `Replay` | Ejecución protegida de payload editado + loop tester con STOP ALL |
| `Export` | Sesión filtrada a `.txt` / `.json` vía `writefile` con fallback manual |
| `UI` | Dark theme por código, lista virtualizada, 5 pestañas, draggable/resize/minimize |
| `Spy` | Controlador `Start` / `Restore`, guardas de auto-inicio |

### Controles

- **RightShift** (configurable en la barra superior, p. ej. `F9`): ocultar/mostrar UI.
- **[SPY]** flotante: restaurar ventana minimizada.
- **Uninject**: restaura hooks, desconecta listeners, detiene loops y destruye la GUI.
- Pestañas: `1 Code`, `2 Origin`, `3 Diff`, `4 Rules`, `5 Console`.

### Notas de capacidad

El script nunca asume que una API de executor existe. Si falta `hookmetamethod`, `hookfunction`, `getnamecallmethod`, `checkcaller`, `decompile`, `getsenv`, `writefile`, `loadstring` o clipboard, lo reporta en la consola interna y degrada de forma explícita. Los valores no verificados no se inventan: las rutas de Instances se reconstruyen desde `game`, y los tipos no soportados se muestran como comentarios Luau válidos.

### Hardening v1.1.0

- **Bloqueo directo corregido:** `makeDirectWrapper` evalúa la regla Block antes de llamar a la función original; una llamada bloqueada ya no se envía al servidor ni al Bindable.
- **Incoming RemoteFunction:** captura de `OnClientInvoke` además de `OnClientEvent`. Envuelve callbacks existentes, intercepta nuevas asignaciones vía `__newindex` cuando el executor lo permite, y usa polling de 1s como fallback. `Restore` devuelve los callbacks originales.
- **Ejecución de editor blindada:** `Execute` requiere armar explícitamente (`Arm Exec`, apagado por defecto) y pasar por un modal de confirmación con preview y heurística de APIs sensibles (`HttpGet`, `request`, `writefile`, `loadstring`, hooks, etc.). `Replay:executeCode` rechaza payloads si no está armado.
- **Límites de replay reducidos:** máximo 100 repeticiones (antes 10,000), delay mínimo 0.05s, máximo 60s. Los valores fuera de rango se ajustan al límite y se avisa en consola. `STOP ALL` sigue siendo interruptible.
- **Superficie de red:** el archivo inspector no contiene `HttpGet`, `HttpPost` ni `request()`; la única escritura local es `writefile` para exportaciones bajo `UltraSimpleSpy/`, con fallback manual si no existe.
