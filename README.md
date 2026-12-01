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
| `UI` | Fachada: adaptador **Rayfield Gen2** (v1.2.0) con fallback a la GUI dark integrada si Rayfield no puede cargarse |
| `RayfieldUI` | Adaptador sobre Rayfield Gen2: 7 pestañas, lista de llamadas virtualizada, editor, consola, reglas, diff, settings |
| `LegacyUI` | GUI dark por código (lista virtualizada, draggable/resize/minimize), solo fallback |
| `Spy` | Controlador `Start` / `Restore`, guardas de auto-inicio |

### Controles (Rayfield Gen2)

- **Tecla de menú**: la keybind de menú integrada de Rayfield (engranaje *Rayfield Settings*, arriba a la derecha) oculta/muestra la ventana; close/minimise están en la barra de título.
- **Uninject** (pestaña `Settings`): restaura hooks, desconecta listeners, detiene loops y destruye la GUI (popup de confirmación).
- Pestañas: `Calls`, `Payload`, `Origin`, `Diff`, `Rules`, `Console`, `Settings`.
- Seleccionar una llamada en `Calls` navega a `Payload` con el snippet editable; `Arm Exec` + `Execute` abre el popup de confirmación.
- Si se usa el fallback integrado: **RightShift** oculta/muestra, **[SPY]** restaura, pestañas `1 Code`…`5 Console`.

### Notas de capacidad

El script nunca asume que una API de executor existe. Si falta `hookmetamethod`, `hookfunction`, `getnamecallmethod`, `checkcaller`, `decompile`, `getsenv`, `writefile`, `loadstring` o clipboard, lo reporta en la consola interna y degrada de forma explícita. Los valores no verificados no se inventan: las rutas de Instances se reconstruyen desde `game`, y los tipos no soportados se muestran como comentarios Luau válidos.

### Hardening v1.1.0

- **Bloqueo directo corregido:** `makeDirectWrapper` evalúa la regla Block antes de llamar a la función original; una llamada bloqueada ya no se envía al servidor ni al Bindable.
- **Incoming RemoteFunction:** captura de `OnClientInvoke` además de `OnClientEvent`. Envuelve callbacks existentes, intercepta nuevas asignaciones vía `__newindex` cuando el executor lo permite, y usa polling de 1s como fallback. `Restore` devuelve los callbacks originales.
- **Ejecución de editor blindada:** `Execute` requiere armar explícitamente (`Arm Exec`, apagado por defecto) y pasar por un modal de confirmación con preview y heurística de APIs sensibles (`HttpGet`, `request`, `writefile`, `loadstring`, hooks, etc.). `Replay:executeCode` rechaza payloads si no está armado.
- **Límites de replay reducidos:** máximo 100 repeticiones (antes 10,000), delay mínimo 0.05s, máximo 60s. Los valores fuera de rango se ajustan al límite y se avisa en consola. `STOP ALL` sigue siendo interruptible.
- **Superficie de red (v1.1.0):** el núcleo del inspector no contiene `HttpGet`, `HttpPost` ni `request()`; la única escritura local es `writefile` para exportaciones bajo `UltraSimpleSpy/`, con fallback manual si no existe. *(Ver v1.2.0 para la carga de Rayfield.)*

### GUI Rayfield Gen2 (v1.2.0)

- La GUI ahora es **Rayfield Gen2** (Sirius Software, MPL-2.0). El adaptador carga la librería oficial con `loadstring(game:HttpGet("https://sirius.menu/rayfield-gen2"))()`, con fallback al asset de release `1.2.7` en GitHub. Se puede inyectar una librería ya cargada vía `getgenv().USS_RAYFIELD` o forzar otra URL con `getgenv().USS_RAYFIELD_URL`.
- **Núcleo intacto:** Capture/Store/Rules/Replay/Export/Serializer/Diff/EnvInspector no cambian; solo se reemplazó la capa de presentación. Todas las funciones (captura bidireccional, replay/loop, editor armado, diff A/B, reglas, export, consola) siguen disponibles a través de Rayfield.
- **Lista de llamadas virtualizada** dentro de una pestaña Rayfield (Rayfield no trae lista virtual, se compone sobre su `tabPage`), editor multilínea, consolas con append incremental, dropdowns de tipo/tema, toggles y grupos de botones.
- **Analytics de Rayfield desactivadas por defecto** (`getgenv().RAYFIELD_ANALYTICS = false` si no estaba definido); no se envía telemetría SIA salvo opt-in explícito.
- **Fallback:** si `loadstring`/`HttpGet` no están disponibles o la carga falla, el inspector sigue funcionando con la GUI dark integrada (`LegacyUI`) y lo avisa en consola.
- **Superficie de red (v1.2.0):** la única llamada de red del archivo es `game:HttpGet` para descargar Rayfield Gen2 (más el `HttpGet` interno de la propia librería para fuentes/iconos). El núcleo de captura/replay no añade red.
