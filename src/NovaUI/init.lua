--[[
	NOVA UI — framework de interfaces para Roblox.

	Entrada única. Carga perezosa de los subsistemas y expone las fachadas.

		local NOVA = loadstring(game:HttpGet(".../nova.lua"))()

		local UI = NOVA:CreateWindow({
			Title = "NOVA UI",
			Subtitle = "Ultimate Framework",
			Theme = "Midnight",
			Size = UDim2.fromOffset(850, 560),
		})

		local Main = UI:CreateTab({ Name = "Dashboard", Icon = "home" })
		Main:CreateSection("General")
		Main:CreateToggle({ Name = "Ejemplo", Default = false, Callback = print })

	Sin dependencias externas. Sin exploits. Solo APIs documentadas de Roblox.
]]

local Theme = require(script.Core.Theme)
local Animation = require(script.Core.Animation)
local State = require(script.Core.State)
local Input = require(script.Core.Input)
local Config = require(script.Core.Config)
local Notify = require(script.Core.Notify)
local Palette = require(script.Core.CommandPalette)
local History = require(script.Core.History)
local Plugins = require(script.Core.Plugins)
local Signal = require(script.Core.Signal)
local Util = require(script.Core.Util)

local Window = require(script.Window)

local NOVA = {}
NOVA.__index = NOVA
NOVA.VERSION = "1.0.0"

-- fachadas: un solo camino para llegar a cada subsistema
NOVA.Theme = Theme
NOVA.Animation = Animation
NOVA.State = State
NOVA.Input = Input
NOVA.Config = Config
NOVA.Notify = Notify
NOVA.Palette = Palette
NOVA.History = History
NOVA.Plugins = Plugins
NOVA.Signal = Signal
NOVA.Util = Util

-- eventos del core: la UI avisa acá y un script externo puede escuchar
NOVA.Events = {
	WindowCreated = Signal.new(),
	WindowDestroyed = Signal.new(),
	TabChanged = Signal.new(),
	ThemeChanged = Theme.OnChanged,
	ConfigSaved = Config.OnSave,
	ConfigLoaded = Config.OnLoad,
}

------------------------------------------------------------------------
-- ventanas
------------------------------------------------------------------------

function NOVA:CreateWindow(opts)
	opts = opts or {}

	local win = Window.new(self, opts)

	NOVA.Events.WindowCreated:Fire(win)

	-- parchear Destroy para emitir el evento sin duplicar la lógica
	local originalDestroy = win.Destroy
	win.Destroy = function(...)
		NOVA.Events.WindowDestroyed:Fire(win)
		return originalDestroy(...)
	end
	win.destroy = win.Destroy

	return win
end

-- la ventana activa más reciente; atajo para scripts de una sola ventana
function NOVA:GetWindow()
	local wins = Window.open
	return wins[#wins]
end

function NOVA:GetWindows()
	return Window.open
end

------------------------------------------------------------------------
-- temas
------------------------------------------------------------------------

function NOVA:SetTheme(name: string): boolean
	local ok = Theme.Use(name)
	if ok then
		for _, win in ipairs(Window.open) do
			win:Repaint()
		end
	end
	return ok
end

function NOVA:GetThemes(): { string }
	return Theme.Names()
end

function NOVA:RegisterTheme(name, def)
	local ok = Theme.Register(name, def)
	if ok then
		NOVA.Events.ThemeChanged:Fire(Theme.All(), name)
	end
	return ok
end

------------------------------------------------------------------------
-- notificaciones (atajo sin ventana)
------------------------------------------------------------------------

function NOVA:Notify(opts)
	Notify.Push(opts)
end

------------------------------------------------------------------------
-- estado global del framework
------------------------------------------------------------------------

-- preferencias globales del framework (no por ventana). Cada clave es un
-- nodo State independiente con su propio OnChanged.
local prefs: { [string]: any } = {}

function NOVA:SetPreference(key: string, value: any)
	local node = prefs[key]
	if not node then
		node = State.new(key, value)
		prefs[key] = node
	else
		node:Set(value)
	end

	if key == "ReducedMotion" then
		Animation.SetReducedMotion(value == true)
	elseif key == "AnimSpeed" then
		Animation.SetSpeed(value)
	end
end

function NOVA:GetPreference(key: string, default: any): any
	local node = prefs[key]
	if not node then
		return default
	end
	return node:Get()
end

function NOVA:OnPreferenceChanged(key: string, fn: (any) -> ())
	local node = prefs[key]
	if not node then
		return nil
	end
	return node.OnChanged:Connect(fn)
end

------------------------------------------------------------------------
-- paleta de comandos
------------------------------------------------------------------------

function NOVA:OpenPalette()
	Palette.Open()
end

function NOVA:RegisterCommand(label: string, run: () -> (), hint: string?)
	return Palette.Register({ label = label, hint = hint, run = run })
end

------------------------------------------------------------------------
-- plugins
------------------------------------------------------------------------

function NOVA:RegisterPlugin(name: string, def)
	return Plugins.Register(name, def)
end

------------------------------------------------------------------------
-- destruir todo
------------------------------------------------------------------------

function NOVA:Destroy()
	for _, win in ipairs(NOVA:GetWindows()) do
		win:Destroy()
	end
	Notify.Destroy()
	Palette.Destroy()
	Plugins.Clear()
	for _, node in pairs(prefs) do
		node:Destroy()
	end
	table.clear(prefs)

	for _, sig in pairs(NOVA.Events) do
		if sig.DisconnectAll then
			sig:DisconnectAll()
		end
	end
end

------------------------------------------------------------------------
-- instalación
------------------------------------------------------------------------

getgenv = getgenv or function()
	return _G
end
getgenv().NOVA = NOVA

return NOVA
