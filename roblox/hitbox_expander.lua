--[[
	hitbox_expander.lua — hitbox expander para Roblox, GUI Rayfield Gen 2.

		local Rayfield = loadstring(game:HttpGet("https://sirius.menu/gen2"))()
		loadstring(game:HttpGet("<URL>/roblox/hitbox_expander.lua"))()

	O con un solo loadstring: roblox/hitbox_loader.lua

	Qué hace: escala el tamaño de las partes del personaje sin romper el rig.
	Guarda el tamaño original, lo reaplica cada frame si el juego lo revierte,
	y lo restaura exacto al apagar.

	Alcance, y qué significa de verdad:
	  · "Solo yo"    -> las partes de TU personaje. El cliente es dueño del
	    character, así que `part.Size` REPLICA al servidor: te volvés un blanco
	    más grande. Útil para que te peguen, no para pegar.
	  · "Enemigos"   -> las partes de los OTROS jugadores, solo en tu cliente.
	    `Size` no replica desde tu máquina, así que esto cambia lo que VOS
	    sentís y raycastéas, no lo que el servidor ve. Sirve en juegos con
	    hit detection del lado del cliente; en los server-authoritative no
	    hace nada más que desalinear el modelo.
	  · "Todos"      -> las dos cosas.

	Lo que este archivo hace bien, que casi ninguno:
	  · guarda Size, Transparency, CanCollide, CanTouch, CanQuery, Massless
	    por parte y los restaura al apagar (no "pone 2,1,1 y que Dios ayude")
	  · reaplica cada frame con detección de cambio: los anticheats y los
	    scripts de juego revierten Size en el mismo frame
	  · Massless = true en las partes escaladas o el ragdoll se hunde
	  · rescanea al respawnear y cuando entran jugadores nuevos
	  · opción de no tocar CanCollide: apagarlo en tu torso te hace caer
	    por el mundo
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local LocalPlayer = Players.LocalPlayer
if not LocalPlayer then
	error("[HITBOX] Players.LocalPlayer es nil — ejecutá esto en el cliente", 0)
end
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")
if not PlayerGui then
	error("[HITBOX] PlayerGui no encontrado", 0)
end

local env = (type(getgenv) == "function" and getgenv()) or _G

if env.HITBOX and type(env.HITBOX.Unload) == "function" then
	pcall(env.HITBOX.Unload)
end

------------------------------------------------------------------------
-- configuración
------------------------------------------------------------------------

local Config = {
	Enabled = false,
	Scope = "Enemies", -- "Self" | "Enemies" | "All"
	PartMode = "Body", -- "Root" | "Body" | "Custom"

	-- multiplicadores por grupo (1 = sin cambio)
	RootBoost = 2.0,
	HeadBoost = 1.5,
	TorsoBoost = 1.8,
	LimbBoost = 1.4,

	-- Custom: qué grupos entran
	UseRoot = true,
	UseHead = true,
	UseTorso = true,
	UseLimb = true,

	KeepCollision = true, -- no tocar CanCollide en el personaje local
	Invisible = false, -- ocultar la raíz escalada
	HideBody = false, -- ocultar torso/cabeza/extremidades

	ShowOutline = true, -- Highlight sobre los personajes afectados
	MaxDistance = 300, -- studs; 0 = sin límite
}

local ACCENT = Color3.fromRGB(255, 88, 168)

local function merge(...)
	local out = {}
	for i = 1, select("#", ...) do
		local t = select(i, ...)
		if type(t) == "table" then
			for k, v in pairs(t) do
				out[k] = v
			end
		end
	end
	return out
end

local function dual(name, value)
	return { [name] = value, [name:sub(1, 1):lower() .. name:sub(2)] = value }
end

------------------------------------------------------------------------
-- persistencia
------------------------------------------------------------------------

local CONFIG_FILE = "hitbox_expander.cfg"
local hasDisk = (typeof(writefile) == "function" and typeof(readfile) == "function")

local function encodeValue(v)
	local t = typeof(v)
	if t == "boolean" then
		return "b:" .. tostring(v)
	elseif t == "number" then
		return "n:" .. string.format("%.3f", v)
	elseif t == "string" then
		return "s:" .. v
	end
	return nil
end

local function decodeValue(raw)
	local tag, rest = raw:match("^(%a):(.*)$")
	if tag == "b" then
		return rest == "true"
	elseif tag == "n" then
		return tonumber(rest)
	elseif tag == "s" then
		return rest
	end
	return nil
end

local function saveConfig()
	if not hasDisk then
		return false
	end
	local lines = {}
	for key, value in pairs(Config) do
		local encoded = encodeValue(value)
		if encoded then
			table.insert(lines, key .. "=" .. encoded)
		end
	end
	table.sort(lines)
	return pcall(writefile, CONFIG_FILE, table.concat(lines, "\n"))
end

local function loadConfig()
	if not hasDisk then
		return 0
	end
	local has = false
	pcall(function()
		has = isfile(CONFIG_FILE)
	end)
	if not has then
		return 0
	end
	local data
	if not pcall(function()
		data = readfile(CONFIG_FILE)
	end) or type(data) ~= "string" then
		return 0
	end
	local applied = 0
	for line in data:gmatch("[^\n]+") do
		local key, raw = line:match("^([%w_]+)=(.*)$")
		if key and Config[key] ~= nil then
			local value = decodeValue(raw)
			if value ~= nil then
				Config[key] = value
				applied += 1
			end
		end
	end
	return applied
end

------------------------------------------------------------------------
-- clasificación de partes
------------------------------------------------------------------------

local HEAD = { Head = true }
local TORSO = {
	Torso = true,
	UpperTorso = true,
	LowerTorso = true,
}
local LIMB = {
	["Left Arm"] = true,
	["Right Arm"] = true,
	["Left Leg"] = true,
	["Right Leg"] = true,
	LeftUpperArm = true,
	RightUpperArm = true,
	LeftLowerArm = true,
	RightLowerArm = true,
	LeftHand = true,
	RightHand = true,
	LeftUpperLeg = true,
	RightUpperLeg = true,
	LeftLowerLeg = true,
	RightLowerLeg = true,
	LeftFoot = true,
	RightFoot = true,
}

local function categoryOf(part)
	local name = part.Name
	if name == "HumanoidRootPart" then
		return "root"
	elseif HEAD[name] then
		return "head"
	elseif TORSO[name] then
		return "torso"
	elseif LIMB[name] then
		return "limb"
	end
	return nil
end

local function boostFor(category)
	if category == "root" then
		return Config.RootBoost
	elseif category == "head" then
		return Config.HeadBoost
	elseif category == "torso" then
		return Config.TorsoBoost
	elseif category == "limb" then
		return Config.LimbBoost
	end
	return 1
end

local function categoryEnabled(category)
	if Config.PartMode == "Root" then
		return category == "root"
	elseif Config.PartMode == "Body" then
		return true
	end
	if category == "root" then
		return Config.UseRoot
	elseif category == "head" then
		return Config.UseHead
	elseif category == "torso" then
		return Config.UseTorso
	elseif category == "limb" then
		return Config.UseLimb
	end
	return false
end

local function clampBoost(value)
	return math.clamp(tonumber(value) or 1, 0.2, 10)
end

------------------------------------------------------------------------
-- motor
------------------------------------------------------------------------

-- [part] = { size, transparency, canCollide, canTouch, canQuery, massless, applied }
local saved = setmetatable({}, { __mode = "k" })
-- [character] = { highlight, parts = { part, ... } }
local targets = {}

local function sameVector3(a, b)
	return a and b and a.X == b.X and a.Y == b.Y and a.Z == b.Z
end

local function remember(part)
	local record = saved[part]
	if record then
		return record
	end
	record = {
		size = part.Size,
		transparency = part.Transparency,
		canCollide = part.CanCollide,
		canTouch = part.CanTouch,
		canQuery = part.CanQuery,
		massless = part.Massless,
		applied = nil,
	}
	saved[part] = record
	return record
end

local function restorePart(part)
	local record = saved[part]
	if not record then
		return
	end
	if part.Parent then
		part.Size = record.size
		part.Transparency = record.transparency
		part.CanCollide = record.canCollide
		part.CanTouch = record.canTouch
		part.CanQuery = record.canQuery
		part.Massless = record.massless
	end
	saved[part] = nil
end

local function toggleHighlight(character, on)
	local entry = targets[character]
	if not entry then
		return
	end
	if on and not entry.highlight then
		local h = Instance.new("Highlight")
		h.Name = "HITBOX_Outline"
		h.FillColor = ACCENT
		h.FillTransparency = 0.82
		h.OutlineColor = ACCENT
		h.OutlineTransparency = 0
		h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		h.Parent = character
		entry.highlight = h
	elseif not on and entry.highlight then
		entry.highlight:Destroy()
		entry.highlight = nil
	end
end

local function dropTarget(character)
	local entry = targets[character]
	if not entry then
		return
	end
	if entry.highlight then
		entry.highlight:Destroy()
		entry.highlight = nil
	end
	for _, part in ipairs(entry.parts) do
		restorePart(part)
	end
	targets[character] = nil
end

local function collectParts(character, out)
	out = out or {}
	for _, descendant in ipairs(character:GetDescendants()) do
		if descendant:IsA("BasePart") and not descendant:IsA("Accessory") then
			local category = categoryOf(descendant)
			if category and categoryEnabled(category) then
				table.insert(out, descendant)
			end
		end
	end
	return out
end

local function shouldAffect(player)
	if Config.Scope == "Self" then
		return player == LocalPlayer
	elseif Config.Scope == "Enemies" then
		return player ~= LocalPlayer
	end
	return true
end

local function withinRange(player)
	if Config.MaxDistance <= 0 or player == LocalPlayer then
		return true
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local camera = workspace.CurrentCamera
	if not root or not camera then
		return false
	end
	return (camera.CFrame.Position - root.Position).Magnitude <= Config.MaxDistance
end

local function applyToCharacter(character, isLocal)
	if not character or not character.Parent then
		return
	end
	local entry = targets[character]
	if not entry then
		entry = { parts = {}, highlight = nil }
		targets[character] = entry
	end

	local parts = collectParts(character)

	-- validar contra el frame anterior: un grupo que salió de Custom (o un modo
	-- que dejó de incluir la raíz) tiene que volver a su tamaño original. Sin
	-- esto, cambiar de "Solo raíz" a "Personalizado" deja la raíz gigante.
	local stillWanted = {}
	for _, part in ipairs(parts) do
		stillWanted[part] = true
	end
	for _, part in ipairs(entry.parts) do
		if not stillWanted[part] then
			restorePart(part)
		end
	end

	entry.parts = parts

	for _, part in ipairs(parts) do
		local category = categoryOf(part)
		local scale = clampBoost(boostFor(category))
		local record = remember(part)

		local target = Vector3.new(
			record.size.X * scale,
			record.size.Y * scale,
			record.size.Z * scale
		)

		-- solo escribe si cambió: comparar y escribir cada frame en 40 partes es
		-- justo lo que dispara los detectores de "parte modificada"
		if not sameVector3(part.Size, target) or record.applied ~= scale then
			part.Size = target
			record.applied = scale
		end

		part.Massless = true
		part.CanQuery = true

		-- la raíz ya es invisible de fábrica; si el usuario la oculta, se oculta
		if Config.Invisible and category == "root" then
			part.Transparency = 1
		elseif Config.HideBody and category ~= "root" then
			part.Transparency = 1
		elseif part.Transparency ~= record.transparency then
			part.Transparency = record.transparency
		end

		-- CanCollide: en el personaje LOCAL apagarlo te hace caer al vacío.
		-- En enemigos no importa, pero tampoco se toca sin pedirlo.
		if not Config.KeepCollision then
			part.CanCollide = false
		elseif part.CanCollide ~= record.canCollide then
			part.CanCollide = record.canCollide
		end
	end

	toggleHighlight(character, Config.ShowOutline and #parts > 0)
end

local function revertCharacter(character)
	local entry = targets[character]
	if not entry then
		return
	end
	if entry.highlight then
		entry.highlight:Destroy()
		entry.highlight = nil
	end
	for _, part in ipairs(entry.parts) do
		restorePart(part)
	end
	entry.parts = {}
	targets[character] = nil
end

local function revertAll()
	for character in pairs(targets) do
		revertCharacter(character)
	end
	-- resto huérfanas: cualquier parte que haya quedado en `saved`
	for part in pairs(saved) do
		restorePart(part)
	end
end

local function tick()
	if not Config.Enabled then
		return
	end
	for _, player in ipairs(Players:GetPlayers()) do
		local character = player.Character
		if character and shouldAffect(player) and withinRange(player) then
			local ok, err = pcall(applyToCharacter, character, player == LocalPlayer)
			if not ok then
				warn("[HITBOX] " .. player.Name .. ": " .. tostring(err))
			end
		elseif character and targets[character] then
			revertCharacter(character)
		end
	end
	-- personajes que dejaron de existir (muerte, salida, respawn)
	for character in pairs(targets) do
		local player = nil
		for _, candidate in ipairs(Players:GetPlayers()) do
			if candidate.Character == character then
				player = candidate
				break
			end
		end
		if not player or not character.Parent or not Config.Enabled then
			revertCharacter(character)
		end
	end
end

local connections = {}
local alive = true

table.insert(connections, RunService.RenderStepped:Connect(function()
	if not alive then
		return
	end
	local ok, err = pcall(tick)
	if not ok then
		warn("[HITBOX] tick: " .. tostring(err))
	end
end))

------------------------------------------------------------------------
-- respawn / entrada / salida de jugadores
------------------------------------------------------------------------

local function onCharacterAdded(player, character)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		table.insert(connections, humanoid.Died:Connect(function()
			revertCharacter(character)
		end))
	end
end

local function hookPlayer(player)
	if player.Character then
		onCharacterAdded(player, player.Character)
	end
	table.insert(connections, player.CharacterAdded:Connect(function(character)
		onCharacterAdded(player, character)
	end))
end

for _, player in ipairs(Players:GetPlayers()) do
	hookPlayer(player)
end
table.insert(connections, Players.PlayerAdded:Connect(hookPlayer))
table.insert(connections, Players.PlayerRemoving:Connect(function(player)
	for character in pairs(targets) do
		if character.Parent == nil then
			revertCharacter(character)
		end
	end
end))

------------------------------------------------------------------------
-- interfaz
------------------------------------------------------------------------

local RAYFIELD_URL = "https://sirius.menu/gen2"
local Rayfield = env.Rayfield

if not Rayfield then
	local ok, result = pcall(function()
		return loadstring(game:HttpGet(RAYFIELD_URL))()
	end)
	if ok and type(result) == "table" and result.CreateWindow then
		Rayfield = result
		env.Rayfield = result
	end
end

local Window
local setters = {}

local function setter(name, fn)
	setters[name] = fn
end

local function buildFallbackPanel()
	local holder = Instance.new("Frame")
	holder.Name = "HITBOX_Fallback"
	holder.Size = UDim2.fromOffset(230, 200)
	holder.Position = UDim2.fromOffset(24, 340)
	holder.BackgroundColor3 = Color3.fromRGB(16, 12, 18)
	holder.BorderSizePixel = 0
	holder.Parent = PlayerGui
	Instance.new("UICorner", holder).CornerRadius = UDim.new(0, 10)
	local stroke = Instance.new("UIStroke", holder)
	stroke.Color = ACCENT
	stroke.Thickness = 1

	local title = Instance.new("TextLabel")
	title.BackgroundTransparency = 1
	title.Size = UDim2.new(1, -20, 0, 30)
	title.Position = UDim2.fromOffset(10, 6)
	title.Font = Enum.Font.GothamBold
	title.TextSize = 13
	title.TextColor3 = Color3.fromRGB(255, 220, 235)
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Text = "HITBOX · sin Rayfield"
	title.Parent = holder

	local rows = {
		{ label = "Activar", key = "Enabled" },
		{ label = "Solo mi personaje", key = "SelfOnly" },
		{ label = "Ocultar cuerpo", key = "HideBody" },
		{ label = "Contorno", key = "ShowOutline" },
	}
	local buttons = {}
	local function paint()
		for _, b in ipairs(buttons) do
			local on
			if b._key == "SelfOnly" then
				on = Config.Scope == "Self"
			else
				on = Config[b._key] == true
			end
			b.BackgroundColor3 = on and ACCENT or Color3.fromRGB(30, 24, 34)
			b.Text = (on and "[x] " or "[ ] ") .. b._label
		end
	end
	for i, row in ipairs(rows) do
		local b = Instance.new("TextButton")
		b.Size = UDim2.new(1, -20, 0, 26)
		b.Position = UDim2.fromOffset(10, 38 + (i - 1) * 30)
		b.BorderSizePixel = 0
		b.Font = Enum.Font.Gotham
		b.TextSize = 12
		b.TextColor3 = Color3.fromRGB(235, 230, 240)
		b.TextXAlignment = Enum.TextXAlignment.Left
		b._label = row.label
		b._key = row.key
		b.Parent = holder
		Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)
		Instance.new("UIPadding", b).PaddingLeft = UDim.new(0, 8)
		b.Activated:Connect(function()
			if b._key == "SelfOnly" then
				Config.Scope = (Config.Scope == "Self") and "Enemies" or "Self"
			else
				Config[b._key] = not Config[b._key]
			end
			paint()
		end)
		table.insert(buttons, b)
	end
	paint()

	return {
		Unload = function()
			holder:Destroy()
		end,
	}
end

if Rayfield and type(Rayfield.CreateWindow) == "function" then
	Window = Rayfield:CreateWindow(merge(dual("Name", "HITBOX"), dual("Subtitle", "expander"), {
		LoadingTitle = "HITBOX",
		LoadingSubtitle = "escalando partes",
		Theme = "Amethyst",
		ConfigurationSaving = { Enabled = false },
		Discord = { Enabled = false, Invite = "", RememberJoiner = false },
		KeySystem = false,
	}))

	local Main = Window:CreateTab(merge(dual("Name", "Hitbox"), { Icon = "box", icon = "box" }))
	local Sizes = Window:CreateTab(merge(dual("Name", "Tamaños"), { Icon = "maximize", icon = "maximize" }))
	local Settings = Window:CreateTab(merge(dual("Name", "Ajustes"), { Icon = "settings", icon = "settings" }))

	local function toggle(tab, title, key, description)
		local handle = tab:CreateToggle(merge(dual("Name", title), dual("CurrentValue", Config[key]), {
			Flag = "hitbox_" .. key,
			Description = description,
			Callback = function(value)
				Config[key] = value == true
			end,
		}))
		setter(key, function(v)
			pcall(handle.Set, handle, v, true)
		end)
	end

	local function slider(tab, title, key, min, max, step, suffix)
		local handle = tab:CreateSlider(merge(dual("Name", title), dual("Range", { min, max }), {
			Increment = step,
			Suffix = suffix or "x",
			Flag = "hitbox_" .. key,
			CurrentValue = Config[key],
			Callback = function(value)
				Config[key] = value
			end,
		}))
		setter(key, function(v)
			pcall(handle.Set, handle, v, true)
		end)
	end

	Main:CreateSection(merge(dual("Name", "Estado")))
	toggle(Main, "Activar", "Enabled", "Reaplica el tamaño cada frame si el juego lo revierte")

	local scopeHandle = Main:CreateDropdown(merge(dual("Name", "Alcance"), dual("Options", {
		"Solo mi personaje",
		"Enemigos",
		"Todos",
	}), {
		Flag = "hitbox_scope",
		CurrentOption = Config.Scope == "Self" and "Solo mi personaje"
			or (Config.Scope == "Enemies" and "Enemigos" or "Todos"),
		Callback = function(option)
			if option == "Solo mi personaje" then
				Config.Scope = "Self"
			elseif option == "Enemigos" then
				Config.Scope = "Enemies"
			else
				Config.Scope = "All"
			end
		end,
	}))
	setter("Scope", function(v)
		local label = v == "Self" and "Solo mi personaje" or (v == "Enemies" and "Enemigos" or "Todos")
		pcall(scopeHandle.Set, scopeHandle, label, true)
	end)

	Main:CreateSection(merge(dual("Name", "Qué partes")))
	local modeHandle = Main:CreateDropdown(merge(dual("Name", "Modo"), dual("Options", {
		"Solo raíz",
		"Cuerpo completo",
		"Personalizado",
	}), {
		Flag = "hitbox_mode",
		CurrentOption = Config.PartMode == "Root" and "Solo raíz"
			or (Config.PartMode == "Body" and "Cuerpo completo" or "Personalizado"),
		Callback = function(option)
			if option == "Solo raíz" then
				Config.PartMode = "Root"
			elseif option == "Cuerpo completo" then
				Config.PartMode = "Body"
			else
				Config.PartMode = "Custom"
			end
		end,
	}))
	setter("PartMode", function(v)
		local label = v == "Root" and "Solo raíz" or (v == "Body" and "Cuerpo completo" or "Personalizado")
		pcall(modeHandle.Set, modeHandle, label, true)
	end)

	toggle(Main, "Raíz", "UseRoot", "Solo aplica en modo Personalizado")
	toggle(Main, "Cabeza", "UseHead", "Solo aplica en modo Personalizado")
	toggle(Main, "Torso", "UseTorso", "Solo aplica en modo Personalizado")
	toggle(Main, "Extremidades", "UseLimb", "Solo aplica en modo Personalizado")

	Main:CreateSection(merge(dual("Name", "Visual")))
	toggle(Main, "Ocultar cuerpo", "HideBody", "Oculta torso, cabeza y extremidades")
	toggle(Main, "Contorno", "ShowOutline", "Highlight sobre los personajes afectados")

	Sizes:CreateSection(merge(dual("Name", "Multiplicadores")))
	slider(Sizes, "Raíz", "RootBoost", 1, 6, 0.1)
	slider(Sizes, "Cabeza", "HeadBoost", 1, 6, 0.1)
	slider(Sizes, "Torso", "TorsoBoost", 1, 6, 0.1)
	slider(Sizes, "Extremidades", "LimbBoost", 1, 6, 0.1)

	Settings:CreateSection(merge(dual("Name", "Comportamiento")))
	toggle(Settings, "Mantener colisión", "KeepCollision",
		"Apagado en tu personaje te hace caer por el mundo")
	toggle(Settings, "Ocultar raíz escalada", "Invisible", "")
	slider(Settings, "Distancia máxima", "MaxDistance", 0, 1000, 25, " studs")

	Settings:CreateSection(merge(dual("Name", "Persistencia")))
	Settings:CreateButton(merge(dual("Name", "Guardar config"), {
		Callback = function()
			Window:Notify(merge(dual("Title", "HITBOX"),
				dual("Content", saveConfig() and "config guardada" or "sin API de disco"), { Duration = 3 }))
		end,
	}))
	Settings:CreateButton(merge(dual("Name", "Cargar config"), {
		Callback = function()
			local applied = loadConfig()
			for key, set in pairs(setters) do
				set(Config[key])
			end
			Window:Notify(merge(dual("Title", "HITBOX"),
				dual("Content", string.format("%d valores cargados", applied)), { Duration = 3 }))
		end,
	}))
	Settings:CreateButton(merge(dual("Name", "Restaurar todo"), {
		Callback = function()
			revertAll()
			Window:Notify(merge(dual("Title", "HITBOX"), dual("Content", "tamaños originales"), { Duration = 3 }))
		end,
	}))
else
	env.HITBOX_FALLBACK = buildFallbackPanel()
	warn("[HITBOX] Rayfield no disponible — panel mínimo activo")
end

------------------------------------------------------------------------
-- api pública
------------------------------------------------------------------------

local api = {}
api.Config = Config

function api.Enable()
	Config.Enabled = true
	if setters.Enabled then
		setters.Enabled(true)
	end
end

function api.Disable()
	Config.Enabled = false
	if setters.Enabled then
		setters.Enabled(false)
	end
	revertAll()
end

function api.Toggle()
	if Config.Enabled then
		api.Disable()
	else
		api.Enable()
	end
	return Config.Enabled
end

function api.Restore()
	revertAll()
end

api.Save = saveConfig
api.Load = loadConfig

function api.Stats()
	local characters, parts = 0, 0
	for _, entry in pairs(targets) do
		characters += 1
		parts += #entry.parts
	end
	return characters, parts
end

function api.Unload()
	Config.Enabled = false
	alive = false
	for _, connection in ipairs(connections) do
		pcall(function()
			connection:Disconnect()
		end)
	end
	table.clear(connections)
	revertAll()
	if Window and type(Window.Unload) == "function" then
		pcall(function()
			Window:Unload()
		end)
	end
	if env.HITBOX_FALLBACK then
		pcall(env.HITBOX_FALLBACK.Unload)
		env.HITBOX_FALLBACK = nil
	end
	if env.HITBOX == api then
		env.HITBOX = nil
	end
end

env.HITBOX = api

local restored = loadConfig()
print(string.format(
	"[HITBOX] live — alcance %s · modo %s · %d valores restaurados",
	Config.Scope, Config.PartMode, restored
))

return api
