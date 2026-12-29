# vvv executor

Nuestro propio executor para Roblox: para no depender de executors de terceros
y para tener el runtime, el panel y las APIs de executor bajo control.

---

## Anatomia de un executor (y lo que hay que construir)

Un executor son **tres piezas**, no una:

| Pieza | Donde vive | Que hace |
|-------|-----------|----------|
| **Inyector** | proceso externo (`vvv-injector.exe`) | encuentra el cliente, abre handle, inyecta el runtime |
| **Runtime** | DLL dentro de `RobloxPlayerBeta.exe` | ejecuta el codigo **en la VM Luau del cliente**, no en una VM aparte |
| **Panel** | GUI (nativa o web local) | escribir/ejecutar scripts, ver logs, autoexec, manage de scripts |

La pieza clave es la del medio: los scripts tienen que correr en el `lua_State`
del cliente, porque solo ahí existen `game`, `workspace`, `Instance`, `Vector3`,
`task`, el `DataModel` real y el scheduler real. Un `luaL_newstate()` aparte te
da un intérprete Luau sin Roblox: sirve para testear, **no** para jugar.

Extras que un executor real expone y que el script del usuario espera:
`getgenv`, `getgc`, `setclipboard`, `getcallingscript`, `identifyexecutor`,
`hookfunction`, `hookmetamethod`, `queue_on_teleport`, `request`.

---

## Por qué el volcado de memoria del proceso oficial NO es el camino

El cliente oficial va con **Hyperion** (anti-cheat con driver). En la práctica:

- `OpenProcess(PROCESS_VM_READ)` sobre el cliente protegido → `ERROR_ACCESS_DENIED`
  (el driver filtra los handles con callbacks de kernel).
- `MiniDumpWriteDump` → mismo bloqueo.
- Un volcador user-mode generado por IA (sin handle de kernel) sale **vacío o corrupto**.

Se puede intentar con un handle de kernel obtenido vía driver firmado vulnerable
(el flujo "Sentinel bypass" clásico), pero es frágil, pesado y dependent de que
la cadena de drivers siga viva. **No es el primer paso.**

## La ruta que sí funciona (y es la que vamos a usar)

### A) El binario en disco no está protegido

`RobloxPlayerBeta.exe` y las DLLs de `%LOCALAPPDATA%\Roblox\Versions\<ver>\` se
leen del disco sin permisos especiales, sin driver y sin Hyperion ahí dentro.
Ahí están: la tabla de strings de Luau, los nombres de función de la VM
(`luau_compile`, `luaD_call`, `luau_execute`...), el RTTI de Roblox (`rbx::...`),
y los caches de reflexión.

→ `tools/collect_client.ps1` junta eso y hace un zip para pasar el análisis.

### B) Desde dentro del juego se ve más que desde fuera

`debug.info`, `debug.getupvalues`, `debug.getconstants`, `getgenv`, `getgc`:
la introspección viva del entorno que ejecuta el script. Sin Hyperion de por
medio, porque ya estás dentro.

→ `tools/introspect.lua` (corre en cualquier executor).

### C) El volcador queda para targets sin protección

`tools/memdump` sirve igual para otros procesos, para el cliente viejo/no
protegido, y para auto-diagnóstico (dumpearse a sí mismo). Útil, pero no es
el paso crítico.

---

## Estado

| Pieza | Estado |
|-------|--------|
| `tools/memdump` — dumper Win + Linux, manifest, sha256 | ✅ |
| `tools/analyze_dump.py` — PE/ELF, strings, AOB, firmas Luau | ✅ |
| `tools/collect_client.ps1` — coleta del cliente desde disco | ✅ |
| `tools/introspect.lua` — introspección desde dentro | ✅ |
| Runtime DLL (bridge a la VM Luau + scheduler del cliente) | ⏳ |
| Inyector (proceso externo + IPC) | ⏳ |
| Panel (GUI + script store + autoexec) | ⏳ |
| Harness de tests del core | ⏳ |

## Qué necesito de vos

1. **`roblox_client_<ver>.zip`** generado con `collect_client.ps1` → con eso
   hago el análisis estático y saco los offsets/firma de la VM.
2. **Salida de `introspect.lua`** (el texto que imprime) → mapa del entorno
   real: qué globals existen, qué extras da el executor que usamos de
   referencia, qué funciones del juego son enganchables.
3. (Opcional) **dump de memoria** si conseguimos el handle.

Con 1 y 2 se puede escribir el runtime sin adivinar.
