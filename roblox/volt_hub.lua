--[[
	volt_hub.lua — hub de shooter para Roblox: aimbot, silent aim, triggerbot,
	ESP con chams, movement (speed/jump/fly/noclip), hitbox expander, anti-afk,
	fullbright y anti-fling. GUI Rayfield Gen 2.

	Carga:
		local Rayfield = loadstring(game:HttpGet("https://sirius.menu/gen2"))()
		loadstring(game:HttpGet("<URL>/roblox/volt_hub.lua"))()

	O de un paso, con el loader: roblox/volt_hub_loader.lua

	Arquitectura: no es un archivo de 3000 líneas. El loader de abajo arma un
	ctx, ejecuta cada módulo en orden, y cada módulo devuelve una tabla. Los
	módulos viven en roblox/volt/core/*.lua y se cargan por HTTP del mismo repo
	(o del payload embebido, si el loader ya los trajo). Un solo archivo
	monolítico es imposible de arreglar cuando el juego cambia una propiedad.

	Un solo loop:
	  · RenderStepped @ Camera para aim + ESP. Corre antes del render; escribir
	    la cámara en Heartbeat produce un frame de lag visible en el aim.
	  · Heartbeat para el resto (movimiento, hitbox, varios). No necesita
	    precisión sub-frame y ahí no pelea con el script de cámara del juego.

	Lo que este hub NO hace, y por qué:
	  · no hay wallhack por Drawing: Drawing no existe en todos los executors y
	    además se dibuja *encima* de todo, así que las paredes no tapan nada.
	  · no hay "auto-win" ni farmeo de monedas: eso es específico del juego y un
	    botón que no hace nada es peor que no tenerlo.
	  · no hay godmode: el humanoide lo controla el servidor. Cualquier "godmode"
	    de cliente es un toggle de Health que el server pisa en el siguiente hit.
]]

local ctx = {}

------------------------------------------------------------------------
-- servicios
-- comprobar todo antes de tocar nada: si esto falla, el usuario merece un
-- error con nombre, no un "attempt to index nil" del executor.
------------------------------------------------------------------------

local function fatal(message)
	error("[VOLT] " .. message, 0)
end

if type(game) ~= "userdata" and type(game) ~= "table" then
	fatal("no hay `game` — esto se ejecuta en el cliente de Roblox")
end

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local LocalPlayer = Players.LocalPlayer
if not LocalPlayer then
	fatal("Players.LocalPlayer es nil — ejecutá esto en el cliente, no en el servidor")
end

local PlayerGui = LocalPlayer:FindFirstChild("PlayerGui")
if not PlayerGui then
	pcall(function()
		PlayerGui = LocalPlayer:WaitForChild("PlayerGui", 8)
	end)
end
if not PlayerGui then
	fatal("PlayerGui no apareció en 8s — el executor está en el cliente?")
end

local Camera = Workspace.CurrentCamera
if not Camera then
	fatal("workspace.CurrentCamera es nil")
end

local env = (type(getgenv) == "function" and getgenv()) or _G

-- re-ejecución segura
if env.VOLT and type(env.VOLT.Unload) == "function" then
	pcall(env.VOLT.Unload)
	print("[VOLT] instancia anterior apagada")
end

------------------------------------------------------------------------
-- config
-- un solo lugar. todo lo que la GUI toca vive acá, así el guardado a disco y
-- la API pública leen exactamente lo mismo.
------------------------------------------------------------------------

local Config = {
	aim = {
		Enabled = false,
		Mode = "Hold", -- Hold | Toggle
		Active = false,
		HitPart = "Head",
		Priority = "FOV", -- FOV | Distancia
		FOV = 90,
		Smoothing = 0.12,
		Lead = 0.12,
		Drop = false,
		WallCheck = false,
		WallCheckIgnoreChar = true,
		TeamCheck = true,
		MaxDistance = 800,
		Silent = false,
		Trigger = false,
		TriggerDelay = 0.08,
	},
	esp = {
		Enabled = true,
		Boxes = true,
		HealthBar = true,
		Names = true,
		Distance = true,
		Tracers = false,
		Chams = false,
		ChamsThroughWall = true,
		ChamsTransparency = 0.55,
		TeamCheck = true,
		ShowSelf = false,
		MaxDistance = 900,
		Thickness = 1,
		TextSize = 12,
		Enemy = Color3.fromRGB(255, 90, 140),
		Ally = Color3.fromRGB(120, 200, 255),
	},
	move = {
		Speed = false,
		SpeedValue = 32,
		Jump = false,
		JumpValue = 80,
		Fly = false,
		FlySpeed = 60,
		NoClip = false,
	},
	hitbox = {
		Enabled = false,
		Scope = "Enemies", -- Self | Enemies | All
		Mode = "Root", -- Root | Body | Custom
		RootBoost = 2.0,
		HeadBoost = 1.5,
		TorsoBoost = 1.6,
		LimbBoost = 1.3,
		UseRoot = true,
		UseHead = true,
		UseTorso = true,
		UseLimb = true,
		KeepCollision = true,
		Hide = false,
		TeamCheck = true,
		MaxDistance = 400,
	},
	misc = {
		AntiAfk = true,
		FullBright = false,
		NoFog = false,
		NoEffects = false,
		InfJump = false,
		AntiFling = false,
	},
}

------------------------------------------------------------------------
-- ctx compartido
------------------------------------------------------------------------

ctx.env = env
ctx.config = Config
ctx.services = {
	Players = Players,
	RunService = RunService,
	UserInputService = UserInputService,
	Workspace = Workspace,
	Lighting = game:GetService("Lighting"),
	VirtualUser = (function()
		local ok, service = pcall(function()
			return game:GetService("VirtualUser")
		end)
		if ok then
			return service
		end
		return nil
	end)(),
}
ctx.players = Players
ctx.localPlayer = LocalPlayer
ctx.camera = Camera
ctx.workspace = Workspace
ctx.userInput = UserInputService
ctx.placeName = game.PlaceId and tostring(game.PlaceId) or "?"
ctx.connections = {}
ctx.guis = {}
ctx.modules = {}
ctx.keysHeld = {}
ctx.alive = false
ctx.window = nil
ctx.rayfield = nil

-- Rayfield: si el usuario ya lo cargó, se reusa. si no, se intenta una vez.
do
	local Rayfield = env.Rayfield
	if type(Rayfield) ~= "table" or type(Rayfield.CreateWindow or Rayfield.createWindow) ~= "function" then
		local ok, result = pcall(function()
			return loadstring(game:HttpGet("https://sirius.menu/gen2"))()
		end)
		if ok and type(result) == "table" then
			env.Rayfield = result
			Rayfield = result
		end
	end
	ctx.rayfield = Rayfield
end

------------------------------------------------------------------------
-- helpers de motor
------------------------------------------------------------------------

local function newRaycastParams()
	local ok, params = pcall(function()
		return RaycastParams.new()
	end)
	if ok then
		return params
	end
	return nil
end

ctx.newRaycastParams = newRaycastParams
ctx.raycast = function(origin, direction, params)
	local ok, result = pcall(function()
		return Workspace:Raycast(origin, direction, params)
	end)
	if ok then
		return result
	end
	return nil
end

ctx.mouse = (function()
	local mouse = LocalPlayer:GetMouse()
	if mouse then
		return mouse
	end
	return nil
end)()

------------------------------------------------------------------------
-- modulos
-- `self` es la tabla de módulos ya cargados: util tiene que ir primero.
------------------------------------------------------------------------

local MODULES = {
	"util", "config", "aim", "move", "esp", "hitbox", "misc", "ui",
}

-- Los módulos viven en roblox/volt/core/. Se pueden traer por HTTP (hub usado
-- solo con su URL) o venir embebidos si el loader ya los descargó — el loader
-- embebido evita N requests por carga y funciona cuando raw.githubusercontent
-- está bloqueado a mitad de sesión.
local MODULE_BASE = env.VOLT_MODULE_BASE
	or "https://raw.githubusercontent.com/maneulgonzalez1012-cyber/vvv/arena/55585de6-vvv/roblox/volt/core/"

local MODULE_SOURCES = rawget(_G, "__MODULE_SOURCES__")

local function fetchText(url)
	local ok, body = pcall(function()
		return game:HttpGet(url)
	end)
	if ok and type(body) == "string" and #body > 64 then
		return body
	end
	ok, body = pcall(function()
		return game:GetService("HttpService"):GetAsync(url)
	end)
	if ok and type(body) == "string" and #body > 64 then
		return body
	end
	return nil
end

local function moduleSource(name)
	if type(MODULE_SOURCES) == "table" and type(MODULE_SOURCES[name]) == "string" then
		return MODULE_SOURCES[name], "embebido"
	end
	local body = fetchText(MODULE_BASE .. name .. ".lua")
	if body then
		return body, "http"
	end
	return nil, "sin fuente"
end

local loaded = {}
ctx.modules = loaded

local function loadModule(name)
	local source, via = moduleSource(name)
	if not source then
		fatal(string.format("módulo %s no se pudo cargar (%s) — el repo es privado o la rama cambió", name, via))
	end
	local chunk, compileError = loadstring(source, "@volt/core/" .. name .. ".lua")
	if type(chunk) ~= "function" then
		fatal(string.format("módulo %s no compila: %s", name, tostring(compileError)))
	end
	local ok, result = pcall(chunk, ctx)
	if not ok then
		fatal(string.format("módulo %s falló al ejecutar: %s", name, tostring(result)))
	end
	-- dos estilos válidos: `return M` o `return function(ctx) return M end`.
	-- aceptamos ambos para que un módulo se pueda escribir como fábrica sin
	-- que el hub tenga que saber cuál eligió.
	if type(result) == "function" then
		local okFactory, built = pcall(result, ctx)
		if not okFactory then
			fatal(string.format("módulo %s (fábrica) falló: %s", name, tostring(built)))
		end
		result = built
	end
	if type(result) ~= "table" then
		fatal(string.format("módulo %s no devolvió tabla", name))
	end
	loaded[name] = result
	return result
end

-- util primero: todos los demás lo consumen desde ctx.modules.util
for _, name in ipairs(MODULES) do
	loadModule(name)
end

------------------------------------------------------------------------
-- input: aim hold, keys para el fly
------------------------------------------------------------------------

local aimModule = loaded.aim
local moveModule = loaded.move
local miscModule = loaded.misc
local espModule = loaded.esp
local hitboxModule = loaded.hitbox

local AIM_BUTTON = Enum.UserInputType.MouseButton2
local AIM_TOGGLE_KEY = Enum.KeyCode.LeftAlt

local function onInputBegan(input, processed)
	if input.UserInputType == AIM_BUTTON then
		aimModule.aim.setHolding(true)
	elseif input.UserInputType == Enum.UserInputType.Keyboard then
		local key = input.KeyCode
		local name = key.Name or tostring(key)
		if name == "W" then
			ctx.keysHeld.W = true
		elseif name == "A" then
			ctx.keysHeld.A = true
		elseif name == "S" then
			ctx.keysHeld.S = true
		elseif name == "D" then
			ctx.keysHeld.D = true
		end
	end
end

local function onInputEnded(input)
	if input.UserInputType == AIM_BUTTON then
		aimModule.aim.setHolding(false)
	elseif input.UserInputType == Enum.UserInputType.Keyboard then
		local name = input.KeyCode and input.KeyCode.Name or ""
		if name == "W" then
			ctx.keysHeld.W = false
		elseif name == "A" then
			ctx.keysHeld.A = false
		elseif name == "S" then
			ctx.keysHeld.S = false
		elseif name == "D" then
			ctx.keysHeld.D = false
		end
	end
end

table.insert(ctx.connections, UserInputService.InputBegan:Connect(function(input, processed)
	if processed then
		return
	end
	-- toggle mode: la tecla arma/desarma el aim en vez de mantenerla
	if input.UserInputType == Enum.UserInputType.Keyboard
		and input.KeyCode == AIM_TOGGLE_KEY
		and Config.aim.Mode == "Toggle" then
		aimModule.aim.setActive(not Config.aim.Active)
	end
	onInputBegan(input, processed)
end))

table.insert(ctx.connections, UserInputService.InputEnded:Connect(function(input, processed)
	onInputEnded(input)
end))

------------------------------------------------------------------------
-- ciclo de personaje
------------------------------------------------------------------------

local function onCharacterAdded(character)
	local humanoid = character:WaitForChild("Humanoid")
	if humanoid and humanoid.WaitForChild then
		character:WaitForChild("HumanoidRootPart")
	end
	ctx.alive = true
	aimModule.aim.reset()
	moveModule.move.captureSentinels()
	table.insert(ctx.connections, humanoid.Died:Connect(function()
		ctx.alive = false
		aimModule.aim.reset()
	end))
end

if LocalPlayer.Character then
	onCharacterAdded(LocalPlayer.Character)
end
table.insert(ctx.connections, LocalPlayer.CharacterAdded:Connect(onCharacterAdded))

------------------------------------------------------------------------
-- panel mínimo (sin Rayfield): filas que la UI dibuja como botones
------------------------------------------------------------------------

function ctx.fallbackRows()
	return {
		{ tbl = Config.aim, key = "Enabled", label = "Aimbot" },
		{ tbl = Config.aim, key = "Silent", label = "Silent aim" },
		{ tbl = Config.aim, key = "Trigger", label = "Triggerbot" },
		{ tbl = Config.esp, key = "Enabled", label = "ESP" },
		{ tbl = Config.esp, key = "Chams", label = "Chams" },
		{ tbl = Config.move, key = "Speed", label = "WalkSpeed" },
		{ tbl = Config.move, key = "Fly", label = "Fly", callback = function(value)
			ctx.modules.move.move.setFly(value)
		end },
		{ tbl = Config.move, key = "NoClip", label = "NoClip" },
		{ tbl = Config.hitbox, key = "Enabled", label = "Hitbox" },
		{ tbl = Config.misc, key = "AntiAfk", label = "Anti-AFK" },
		{ tbl = Config.misc, key = "FullBright", label = "Fullbright" },
		{ tbl = Config.misc, key = "AntiFling", label = "Anti-fling" },
	}
end

------------------------------------------------------------------------
-- ventana
------------------------------------------------------------------------

local uiModule = loaded.ui
uiModule.build()

------------------------------------------------------------------------
-- restore / disable globales que la UI llama
------------------------------------------------------------------------

function ctx.restoreAll()
	hitboxModule.revertAll()
	moveModule.move.reset()
end

function ctx.disableAll()
	Config.aim.Enabled = false
	Config.esp.Enabled = false
	Config.hitbox.Enabled = false
	Config.move.Speed = false
	Config.move.Jump = false
	Config.misc.InfJump = false
	miscModule.setInfiniteJump(false)
	moveModule.move.setFly(false)
	Config.move.NoClip = false
	return ctx.restoreAll()
end

------------------------------------------------------------------------
-- loop único
------------------------------------------------------------------------

local RenderStepped = RunService.RenderStepped
local Heartbeat = RunService.Heartbeat

local function frameStep()
	if not ctx.alive then
		return
	end
	aimModule.aim.tick()
	espModule.render()
end

-- BindToRenderStep(Enum.RenderPriority.Camera + 1) es la única forma de escribir
-- Camera.CFrame DESPUÉS del script de cámara del juego: en RenderStepped normal
-- el orden depende de quién se conectó antes. Si el executor no lo permite,
-- caemos a RenderStepped y lo dice.
local frameBound = false
if type(Enum.RenderPriority) == "table" then
	frameBound = pcall(function()
		RunService:BindToRenderStep("VOLT_Frame", Enum.RenderPriority.Camera.Value + 1, frameStep)
	end)
end

if frameBound then
	table.insert(ctx.connections, {
		Disconnect = function()
			pcall(function()
				RunService:UnbindFromRenderStep("VOLT_Frame")
			end)
		end,
	})
else
	warn("[VOLT] BindToRenderStep no disponible — aim en RenderStepped (puede competir con el script de cámara)")
	table.insert(ctx.connections, RenderStepped:Connect(frameStep))
end

local lastMisc = 0

table.insert(ctx.connections, Heartbeat:Connect(function(delta)
	local now = os.clock and os.clock() or 0
	if not ctx.alive then
		-- sin personaje vivo igual hay que mantener el hitbox limpio
		return
	end
	moveModule.move.tick()
	hitboxModule.tick()
	aimModule.aim.triggerTick()
	if now - lastMisc > 0.5 then
		lastMisc = now
		miscModule.tick(now)
	end
end))

-- jugadores que entran/salen: el ESP los descubre en su propio render, pero el
-- hitbox necesita re-evaluar el set cuando cambia la lista.
table.insert(ctx.connections, Players.PlayerRemoving:Connect(function(player)
	if player.Character then
		hitboxModule.revertCharacter(player.Character)
	end
end))

------------------------------------------------------------------------
-- api pública
------------------------------------------------------------------------

local api = {}
api.Config = Config
api.Modules = loaded

function api.EnableAll()
	Config.aim.Enabled = true
	Config.esp.Enabled = true
	Config.hitbox.Enabled = true
	uiModule.syncHandles()
end

function api.DisableAll()
	ctx.disableAll()
	uiModule.syncHandles()
end

function api.Restore()
	ctx.restoreAll()
end

function api.Save()
	return loaded.config.save("volt_hub.cfg", Config)
end

function api.Load()
	local count = loaded.config.load("volt_hub.cfg", Config)
	uiModule.syncHandles()
	return count
end

function api.Stats()
	return hitboxModule.stats(), #loaded.util.targets(Config.aim)
end

function api.Unload()
	for _, connection in ipairs(ctx.connections) do
		pcall(function()
			connection:Disconnect()
		end)
	end
	table.clear(ctx.connections)

	pcall(aimModule.aim.removeHook)
	pcall(hitboxModule.destroy)
	pcall(moveModule.destroy or moveModule.move.reset)
	pcall(miscModule.destroy)
	pcall(espModule.destroy)
	pcall(uiModule.destroy)

	for _, gui in ipairs(ctx.guis) do
		pcall(function()
			gui:Destroy()
		end)
	end

	moveModule.move.setFly(false)
	hitboxModule.revertAll()

	if env.VOLT == api then
		env.VOLT = nil
	end
end

env.VOLT = api

------------------------------------------------------------------------
-- disco: aplicar lo guardado sin sorprender al usuario
------------------------------------------------------------------------

do
	local count = loaded.config.load("volt_hub.cfg", Config)
	if count and count > 0 then
		Config.aim.Enabled = false -- nunca arrancar apuntando solo
		Config.hitbox.Enabled = false
		uiModule.syncHandles()
		print(string.format("[VOLT] %d valores cargados desde volt_hub.cfg (aim y hitbox quedan apagados)", count))
	end
end

print(string.format("[VOLT] live — place %s · módulos %d · silent %s",
	ctx.placeName, #MODULES, tostring(aimModule.aim.hookState)))

return api
