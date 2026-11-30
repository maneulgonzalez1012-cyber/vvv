--[[
	ESP — punto de entrada.

	Un loadstring y listo:

		local ESP = loadstring(game:HttpGet("<URL>/roblox/esp_hitbox.lua"))()
		ESP:Start()

	La API pública:

		ESP:Start()            arranca el loop de render y los keybinds
		ESP:Stop()             para todo y restaura las hitboxes
		ESP:Destroy()          libera overlays, panel y conexiones
		ESP:Get("esp.maxDistance")
		ESP:Set("esp.boxStyle", "Corners")
		ESP:OnChanged(fn)      fn(path, value)
		ESP:RestoreHitbox()    devuelve las hitboxes a su tamaño original
		ESP:ResetConfig()      vuelve a los valores por defecto
		ESP:BuildPanel()       panel propio (si no hay NOVA UI cargado)
		ESP:TogglePanel()

	Si NOVA UI ya está en el entorno, el panel propio no se arma: se supone
	que examples/esp_nova_demo.lua arma el suyo con los componentes del
	framework.

	Variables de entorno:

		getgenv().ESP_AUTOSTART = false   -- no arrancar solo
		getgenv().ESP                    -- el motor, para otros scripts
]]

local RunService = game:GetService("RunService")

local Config = require(script.Config)
local Esp = require(script.Esp)
local Hitbox = require(script.Hitbox)
local Input = require(script.Input)
local Panel = require(script.Panel)

local ESP = {}
ESP.__index = ESP

ESP.VERSION = "1.0.0"

--------------------------------------------------------------------------
-- construcción
--------------------------------------------------------------------------

local config = Config.new()

-- declarados acá porque ctx.set los usa antes de construirlos
local esp
local hitbox
local input
local panel

local ctx = {
	config = config,
	listeners = {},
}

local function notify(path, value)
	for _, listener in ipairs(ctx.listeners) do
		local ok, err = pcall(listener, path, value)
		if not ok then
			warn("[ESP] error en listener:", err)
		end
	end
end

function ctx.get(path)
	return Config.get(config, path)
end

function ctx.set(path, value)
	if not Config.set(config, path, value) then
		return false
	end

	local _, fixes = Config.validate(config)
	for _, fix in ipairs(fixes) do
		warn("[ESP] config:", fix)
	end

	-- cambios que requieren trabajo extra
	if path == "esp.renderMode" then
		esp:ResetRenderer()
	end
	if string.sub(path, 1, 5) == "keys." then
		ESP:Rebind()
		if panel then
			panel:Refresh()
		end
	end

	notify(path, value)
	return true
end

esp = Esp.new(ctx)
hitbox = Hitbox.new(ctx)
input = Input.new(ctx)
panel = nil

ctx.input = input
ctx.engine = ESP

--------------------------------------------------------------------------
-- loop
--------------------------------------------------------------------------

local connection = nil

local function onRenderStep()
	esp:Update()
	hitbox:Update()
end

--------------------------------------------------------------------------
-- keybinds
--------------------------------------------------------------------------

function ESP:Rebind()
	input.binds = {}

	local espKey = Config.get(config, "keys.esp")
	local hitboxKey = Config.get(config, "keys.hitbox")
	local panelKey = Config.get(config, "keys.panel")

	if espKey then
		input:Bind(espKey, function()
			ctx.set("esp.enabled", not ctx.get("esp.enabled"))
		end)
	end

	if hitboxKey then
		input:Bind(hitboxKey, function()
			ctx.set("hitbox.enabled", not ctx.get("hitbox.enabled"))
		end)
	end

	if panelKey then
		input:Bind(panelKey, function()
			ESP:TogglePanel()
		end)
	end
end

--------------------------------------------------------------------------
-- API
--------------------------------------------------------------------------

function ESP:Get(path)
	return Config.get(config, path)
end

function ESP:Set(path, value)
	return ctx.set(path, value)
end

function ESP:OnChanged(callback)
	table.insert(ctx.listeners, callback)
	return callback
end

function ESP:GetConfig()
	return config
end

function ESP:Start()
	if connection then
		return ESP
	end

	input:Start()
	esp:Start()
	hitbox:Start()
	ESP:Rebind()

	connection = RunService.RenderStepped:Connect(onRenderStep)
	return ESP
end

function ESP:Stop()
	if connection then
		connection:Disconnect()
		connection = nil
	end
	input:Stop()
	esp:Stop()
	hitbox:Stop()
	return ESP
end

function ESP:Destroy()
	ESP:Stop()
	if panel then
		panel:Close()
		panel = nil
	end
	return ESP
end

--[[
	Devuelve las hitboxes a su tamaño original sin tocar la configuración.
]]
function ESP:RestoreHitbox()
	hitbox:restoreAll()
	return ESP
end

--[[
	Vuelve a los valores por defecto.
]]
function ESP:ResetConfig()
	local defaults = Config.clone(Config.DEFAULTS)
	for key in pairs(config) do
		config[key] = nil
	end
	for key, value in pairs(defaults) do
		config[key] = value
	end
	Config.validate(config)

	esp:ResetRenderer()
	hitbox:restoreAll()
	ESP:Rebind()
	if panel then
		panel:Refresh()
	end
	notify("config", config)
	return ESP
end

--[[
	Panel propio. Si NOVA está cargado se deja el panel en manos del
	framework (examples/esp_nova_demo.lua).
]]
function ESP:BuildPanel()
	if panel then
		return panel
	end

	local env = (type(getgenv) == "function" and getgenv()) or _G
	if env.NOVA then
		return nil
	end

	panel = Panel.new(ctx)
	panel:Build()
	return panel
end

function ESP:GetPanel()
	return panel
end

function ESP:TogglePanel()
	if panel and not panel.built then
		panel = nil
	end
	if not panel then
		ESP:BuildPanel()
		if not panel then
			return nil
		end
	end
	panel:Toggle()
	return panel
end

--------------------------------------------------------------------------
-- arranque
--------------------------------------------------------------------------

local env = (type(getgenv) == "function" and getgenv()) or _G
env.ESP = ESP

if env.ESP_AUTOSTART ~= false then
	ESP:Start()
	ESP:BuildPanel()
end

return ESP
