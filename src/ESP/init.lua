--[[
	ESP — punto de entrada.

	Un loadstring y listo:

		local ESP = loadstring(game:HttpGet("<URL>/roblox/esp_hitbox.lua"))()
		ESP:Start()

	El motor NO trae GUI: la interfaz la arma Rayfield Gen2 por fuera
	(examples/esp_rayfield.lua) y se engancha con la API de acá.

		ESP:Start()            arranca el loop de render y los keybinds
		ESP:Stop()             para todo y restaura las hitboxes
		ESP:Destroy()          libera overlays y conexiones
		ESP:Get("esp.maxDistance")
		ESP:Set("esp.boxStyle", "Corners")
		ESP:OnChanged(fn)      fn(path, value) cuando cambia la config
		ESP:OnPanelToggle(fn)  la GUI se registra acá para togglear la ventana
		ESP:TogglePanel()      dispara el evento de la GUI
		ESP:RestoreHitbox()    devuelve las hitboxes a su tamaño original
		ESP:ResetConfig()      vuelve a los valores por defecto

	Variables de entorno:

		getgenv().ESP_AUTOSTART = false   -- no arrancar solo
		getgenv().ESP                    -- el motor, para otros scripts
]]

local RunService = game:GetService("RunService")

local Config = require(script.Config)
local Esp = require(script.Esp)
local Hitbox = require(script.Hitbox)
local Input = require(script.Input)
local Store = require(script.Store)

local ESP = {}
ESP.__index = ESP

ESP.VERSION = "2.0.0"

-- el módulo de persistencia queda expuesto para que la GUI o un script
-- externo puedan exportar la configuración
ESP.Store = nil

--------------------------------------------------------------------------
-- construcción
--------------------------------------------------------------------------

local config = Config.new()

-- declarados acá porque ctx.set los usa antes de construirlos
local esp
local hitbox
local input
local scheduleSave

local ctx = {
	config = config,
	listeners = {},
	panelListeners = {},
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
	end

	notify(path, value)
	scheduleSave()
	return true
end

esp = Esp.new(ctx)
hitbox = Hitbox.new(ctx)
input = Input.new(ctx)

ctx.engine = ESP

ESP.Store = Store

--------------------------------------------------------------------------
-- persistencia
--------------------------------------------------------------------------

--[[
	Guarda con delay: arrastrar un slider dispara decenas de cambios por
	segundo y no tiene sentido escribir el archivo en cada uno.
]]
local saveTimer = nil

scheduleSave = function()
	if saveTimer then
		return
	end
	saveTimer = task.delay(1.5, function()
		saveTimer = nil
		Store.write(config)
	end)
end

--------------------------------------------------------------------------
-- loop
--------------------------------------------------------------------------

local connection = nil
local loadedFromDisk = false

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

--[[
	Se dispara cuando cambia un valor de la configuración.
]]
function ESP:OnChanged(callback)
	table.insert(ctx.listeners, callback)
	return callback
end

--[[
	La GUI (Rayfield Gen2) se registra acá para recibir el pedido de
	mostrar/ocultar la ventana.
]]
function ESP:OnPanelToggle(callback)
	table.insert(ctx.panelListeners, callback)
	return callback
end

--[[
	Dispara el evento de la GUI. Si no hay ninguna registrada, no pasa
	nada: el motor funciona igual sin interfaz.
]]
function ESP:TogglePanel()
	for _, listener in ipairs(ctx.panelListeners) do
		local ok, err = pcall(listener)
		if not ok then
			warn("[ESP] error en listener de panel:", err)
		end
	end
end

function ESP:GetConfig()
	return config
end

--[[
	Guarda la configuración a disco (si el executor tiene writefile).
]]
function ESP:SaveConfig()
	return Store.write(config)
end

--[[
	Carga la configuración de disco. Devuelve cuántas claves se aplicaron.

	Los valores entran por ctx.set: así los listeners de la GUI se
	disparan y los atajos se reasignan si cambió una tecla.
]]
function ESP:LoadConfig()
	local values = Store.read()
	local applied = Store.apply(values, function(path, value)
		return ctx.set(path, value)
	end)
	if applied > 0 then
		notify("config", config)
	end
	return applied
end

function ESP:Start()
	if connection then
		return ESP
	end

	input:Start()
	esp:Start()
	hitbox:Start()

	-- la carga va antes del rebind: si el archivo trae otras teclas,
	-- los atajos tienen que quedar con las de la config guardada.
	-- Solo la primera vez: si el motor se frena y vuelve a arrancar, la
	-- config en memoria ya es la que el usuario dejó.
	if not loadedFromDisk then
		loadedFromDisk = true
		ESP:LoadConfig()
	end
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
	notify("config", config)
	scheduleSave()
	return ESP
end

--------------------------------------------------------------------------
-- arranque
--------------------------------------------------------------------------

local env = (type(getgenv) == "function" and getgenv()) or _G
env.ESP = ESP

if env.ESP_AUTOSTART ~= false then
	ESP:Start()
end

return ESP
