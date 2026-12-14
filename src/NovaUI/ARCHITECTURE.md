# Arquitectura — NOVA UI

Framework de interfaces para Roblox. Sin dependencias, sin assets, sin
`loadstring` dentro del código. Un solo artefacto distribuible, fuente modular.

## Principio rector

Cada módulo tiene una responsabilidad y no conoce a sus vecinos más de lo
necesario. Los componentes no saben de temas; el tema se aplica por tokens.
Las animaciones no conocen componentes; piden un tween por una API.

```
NovaUI/
  init.lua                  entrada: CreateWindow + facades
  Core/
    Signal.lua              emisor de eventos propio (conexiones desconectables)
    Util.lua                helpers puros: Instance, tween, interpolación
    Theme.lua               tokens + 7 temas + derivación de variantes
    Animation.lua           motor de animaciones con presets y spring
    State.lua               estado reactivo con suscripciones
    Input.lua               teclado global, drag, clamp al viewport
    Config.lua              exportar/importar, persistencia
    Notify.lua              gestor de notificaciones
    CommandPalette.lua      búsqueda global de acciones
    History.lua             historial de acciones con undo/redo
    Plugins.lua             registro de extensiones
  Window/
    init.lua                gestor de ventanas, sidebar, tabs, layout responsive
  Components/
    init.lua                fachada: nombre de componente -> builder
    Controls.lua            Button / Toggle / Slider / Keybind
    Inputs.lua              Dropdown / MultiDropdown / Textbox / ColorPicker
    Display.lua             Section / Label / Paragraph / Divider
                            SearchBar / ProgressBar / Image / Tabs anidados
    Tooltip.lua             tooltip flotante (módulo aparte: Controls <-> Display
                            sería un ciclo si viviera en Display)
```

## Dependencias

Dirección única, sin ciclos:

```
Util ← Theme ← Animation
Util ← Signal
Util ← State
Theme, Animation, Util ← Tooltip
Tooltip, Theme, Animation, Util, CommandPalette ← Controls / Inputs / Display
Controls, Inputs, Display ← Components
Theme, Animation, Notify, Config, History, Plugins ← Window
Components, CommandPalette, Plugins ← init
```

`Core/Util.lua` no depende de nada. Es el piso.

## Los 12 subsistemas

| Subsistema | Archivo | Responsabilidad |
|---|---|---|
| Core Engine | `init.lua` | Montaje, orden de carga, ciclo de vida |
| Window Manager | `Window/init.lua` | Crear, arrastrar, redimensionar, minimizar, persistir |
| Component Manager | `Components/init.lua` | Registro, construcción, limpieza |
| Theme Engine | `Core/Theme.lua` | Tokens, 7 temas, crear/editar/guardar/compartir |
| Animation Engine | `Core/Animation.lua` | Easing, presets, spring, reducción por accesibilidad |
| Notification Manager | `Core/Notify.lua` | Cola, duración, acciones |
| Configuration Manager | `Core/Config.lua` | Export/import por líneas (sin HttpService), guardado por sesión |
| Input Manager | `Core/Input.lua` | Atajos, drag unificado, clamp |
| State Manager | `Core/State.lua` | Valores reactivos, suscripciones |
| Event System | `Core/Signal.lua` | Emisor propio, no RBXScriptSignal |
| Action History | `Core/History.lua` | Undo/redo real, tope configurable |
| Responsive Layout | `Window/init.lua` | Escala por viewport, modo compacto |
| Plugin Architecture | `Core/Plugins.lua` | Registrar componentes nuevos en runtime |

## Ciclo de vida

Todo lo creado se registra en el dueño. `:Destroy()` desconecta señales, mata
tweens, limpia tablas. Nada queda escuchando.

```
Nova:CreateWindow{}  →  Window  ──┬─ Tabs ── Elements
                                 ├─ Notify
                                 ├─ Config
                                 └─ Plugins
Destroy()  →  todos los hijos primero, luego el dueño
```

## Rendimiento

- Un solo `RenderStepped` por ventana, usado únicamente cuando hay algo animando
  por frame (por ejemplo el arrastre de slider).
- Tweens en vez de bucles donde alcanza.
- `AutomaticCanvasSize` en vez de recalcular alturas.
- Los elementos se construyen una vez; `Set` no reconstruye.

## Distribución

`tools/build_nova.py` concatena los módulos en `roblox/nova.lua` con un
resolver `require` mínimo. El artefacto es un archivo; la fuente sigue siendo
modular. Un solo `HttpGet` carga todo.
