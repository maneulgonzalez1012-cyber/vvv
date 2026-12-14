--[[
	volt_esp.lua — ESP completo para Roblox con GUI Rayfield Gen 2.

	Carga:
		local Rayfield = loadstring(game:HttpGet("https://sirius.menu/gen2"))()
		loadstring(game:HttpGet("<URL>/roblox/volt_esp.lua"))()

	O con el loader de un paso: roblox/volt_esp_loader.lua

	Qué hace: cajas ajustadas al bounding box real del personaje, barra de vida,
	nombre, distancia en studs, tracer, esqueleto R6/R15, punto de cabeza y
	chams por Highlight. Todo con instancias nativas — sin Drawing, sin
	rbxassetid, sin dependencias.

	APIs usadas, con la trampa de cada una:
	  · Camera:WorldToViewportPoint(v) -> (Vector3, boolean). X/Y en píxeles desde
	    la esquina superior izquierda, Z = profundidad en studs. Devuelve un
	    Vector3, no un Vector2: usar pos.X/pos.Y. Solo es correcto contra un
	    ScreenGui con IgnoreGuiInset = true, si no los elementos suben el alto
	    del topbar. *El segundo valor es "dentro del frustum", no "visible": un
	    jugador tapado por una pared sigue con onScreen = true.*
	  · Model:GetBoundingBox() -> (CFrame, Vector3). Es el frame de la caja
	    orientada al mundo, así que proyectar las 8 esquinas cubre personajes
	    rotados y acostados; proyectar solo Head y HumanoidRootPart no.
	  · ScreenGui: solo se dibuja parented a PlayerGui; ResetOnSpawn = false y
	    sobrevive al respawn sin reconstruir nada. *Los ScreenGui también
	    existen bajo CoreGui en executors, pero PlayerGui es lo documentado.*
	  · Highlight: FillColor/OutlineColor/FillTransparency/DexMode. DepthMode
	    AlwaysOnTop atraviesa paredes (chams); Occluded dibuja solo lo tapado.
	  · RenderStepped corre antes del frame de cámara: mover GUI acá evita el
	    frame de lag que produce Heartbeat.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")

local LocalPlayer = Players.LocalPlayer
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")
local Camera = workspace.CurrentCamera
local atan2 = math.atan2 or function(y, x)
	return math.atan(y, x)
end

local env = (type(getgenv) == "function" and getgenv()) or _G

------------------------------------------------------------------------
-- fallo visible
-- Si LocalPlayer o PlayerGui no existen todavía, el payload no puede dibujar.
-- En ese caso tira un error con nombre y causa en vez de morir en un índice
-- nil que el ejecutor reporta como "attempt to index nil".
------------------------------------------------------------------------

local function fail(reason)
	error(string.format("[VOLT_ESP] %s — \n  · Rayfield Gen2 cargado? %s\n  · getgenv listo? %s",
		reason,
		tostring(type(env.Rayfield) == "table"),
		tostring(type(getgenv) == "function")
	), 0)
end

if not LocalPlayer then
	fail("Players.LocalPlayer es nil (ejecutá esto en el cliente, no en el servidor)")
end
if not PlayerGui then
	fail("PlayerGui no encontrado (el ejecutor está en el cliente?)")
end
if not Camera then
	fail("workspace.CurrentCamera es nil")
end

-- re-ejecución segura: si ya hay una instancia viva, se apaga antes de seguir
if env.VOLT_ESP and type(env.VOLT_ESP.Unload) == "function" then
	pcall(env.VOLT_ESP.Unload)
end

------------------------------------------------------------------------
-- configuración
------------------------------------------------------------------------

local Config = {
	Enabled = true,
	Boxes = true,
	Skeleton = true,
	Health = true,
	Names = true,
	Distance = true,
	Tracers = false,
	HeadDot = true,
	Chams = false,
	TeamCheck = true,
	MaxDistance = 2000,
	Thickness = 1,
	TextSize = 13,
	TracerFrom = "Bottom", -- "Bottom" | "Mouse"

	Enemy = Color3.fromRGB(255, 72, 72),
	Ally = Color3.fromRGB(96, 168, 255),
	Tracer = Color3.fromRGB(255, 255, 255),
	Text = Color3.fromRGB(255, 255, 255),
}

local function dual(name, value)
	-- Rayfield Gen 2 lee unas claves en TitleCase (Name, CurrentValue, Range) y
	-- las versiones viejas en minúscula (name, value, range). Mandar las dos
	-- es inocuo: la librería ignora las que no conoce.
	local out = { [name] = value, [name:sub(1, 1):lower() .. name:sub(2)] = value }
	return out
end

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

------------------------------------------------------------------------
-- persistencia (writefile/readfile son del executor, no de Roblox)
------------------------------------------------------------------------

local CONFIG_FILE = "volt_esp.cfg"
local hasDisk = (typeof(writefile) == "function" and typeof(readfile) == "function")

local function encodeValue(v)
	local t = typeof(v)
	if t == "boolean" then
		return "b:" .. tostring(v)
	elseif t == "number" then
		return "n:" .. string.format("%.4f", v)
	elseif t == "Color3" then
		return string.format("c:%02X%02X%02X", math.floor(v.R * 255), math.floor(v.G * 255), math.floor(v.B * 255))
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
	elseif tag == "c" then
		local r = tonumber(rest:sub(1, 2), 16) or 255
		local g = tonumber(rest:sub(3, 4), 16) or 255
		local b = tonumber(rest:sub(5, 6), 16) or 255
		return Color3.fromRGB(r, g, b)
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
	local ok = pcall(writefile, CONFIG_FILE, table.concat(lines, "\n"))
	return ok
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
-- jerarquía de dibujo
------------------------------------------------------------------------

local gui = Instance.new("ScreenGui")
gui.Name = "VOLT_ESP"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 9999
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = PlayerGui

local function frame(parent, zIndex)
	local f = Instance.new("Frame")
	f.BackgroundTransparency = 1
	f.BorderSizePixel = 0
	f.Visible = false
	f.ZIndex = zIndex or 2
	f.Parent = parent
	return f
end

local function label(parent, size)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.BorderSizePixel = 0
	l.Font = Enum.Font.GothamBold
	l.TextSize = size
	l.TextColor3 = Config.Text
	l.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
	l.TextStrokeTransparency = 0.25
	l.Text = ""
	l.TextXAlignment = Enum.TextXAlignment.Center
	l.TextYAlignment = Enum.TextYAlignment.Center
	l.Visible = false
	l.ZIndex = 3
	l.Parent = parent
	return l
end

------------------------------------------------------------------------
-- rig: nombres de partes por versión (R6 y R15)
------------------------------------------------------------------------

local R6_JOINTS = {
	{ "Head", "Torso" },
	{ "Torso", "Left Arm" },
	{ "Torso", "Right Arm" },
	{ "Torso", "Left Leg" },
	{ "Torso", "Right Leg" },
}

local R15_JOINTS = {
	{ "Head", "UpperTorso" },
	{ "UpperTorso", "LowerTorso" },
	{ "UpperTorso", "LeftUpperArm" },
	{ "LeftUpperArm", "LeftLowerArm" },
	{ "LeftLowerArm", "LeftHand" },
	{ "UpperTorso", "RightUpperArm" },
	{ "RightUpperArm", "RightLowerArm" },
	{ "RightLowerArm", "RightHand" },
	{ "LowerTorso", "LeftUpperLeg" },
	{ "LeftUpperLeg", "LeftLowerLeg" },
	{ "LeftLowerLeg", "LeftFoot" },
	{ "LowerTorso", "RightUpperLeg" },
	{ "RightUpperLeg", "RightLowerLeg" },
	{ "RightLowerLeg", "RightFoot" },
}

local function jointSet(character)
	-- R15 se detecta por UpperTorso; R6 no lo tiene. Un R6 con accesorios no
	-- gana UpperTorso, así que la detección es estable.
	return character:FindFirstChild("UpperTorso") and R15_JOINTS or R6_JOINTS
end

local function partOf(character, name)
	local part = character:FindFirstChild(name)
	if part and part:IsA("BasePart") then
		return part
	end
	return nil
end

------------------------------------------------------------------------
-- cache por jugador
------------------------------------------------------------------------

local cache = {}

local function ensure(player)
	local e = cache[player]
	if not e then
		e = {
			box = frame(gui, 1),
			healthBg = frame(gui, 2),
			healthFg = frame(gui, 2),
			name = label(gui, Config.TextSize),
			dist = label(gui, Config.TextSize - 2),
			head = frame(gui, 3),
			tracer = frame(gui, 1),
			bones = {},
			character = nil,
			highlight = nil,
		}
		e.stroke = Instance.new("UIStroke")
		e.stroke.Thickness = Config.Thickness
		e.stroke.Color = Config.Enemy
		e.stroke.Parent = e.box

		Instance.new("UICorner", e.head).CornerRadius = UDim.new(1, 0)
		Instance.new("UICorner", e.healthBg).CornerRadius = UDim.new(1, 0)
		Instance.new("UICorner", e.healthFg).CornerRadius = UDim.new(1, 0)

		cache[player] = e
	end
	return e
end

local function destroyEntry(player)
	local e = cache[player]
	if not e then
		return
	end
	if e.highlight then
		e.highlight:Destroy()
		e.highlight = nil
	end
	for _, inst in pairs(e) do
		if typeof(inst) == "Instance" then
			inst:Destroy()
		elseif type(inst) == "table" then
			for _, bone in ipairs(inst) do
				bone:Destroy()
			end
		end
	end
	cache[player] = nil
end

local function releaseChams(e)
	if e.highlight then
		e.highlight:Destroy()
		e.highlight = nil
	end
	e.character = nil
end

local function hide(e)
	releaseChams(e)
	e.box.Visible = false
	e.healthBg.Visible = false
	e.healthFg.Visible = false
	e.name.Visible = false
	e.dist.Visible = false
	e.head.Visible = false
	e.tracer.Visible = false
	for _, bone in ipairs(e.bones) do
		bone.Visible = false
	end
end

------------------------------------------------------------------------
-- utilidades de color / geometría
------------------------------------------------------------------------

local function colorFor(player)
	if player.Team == LocalPlayer.Team and LocalPlayer.Team ~= nil then
		return Config.Ally
	end
	return Config.Enemy
end

local function project(point)
	local pos, onScreen = Camera:WorldToViewportPoint(point)
	return pos, onScreen
end

-- dibuja un segmento entre dos puntos ya proyectados
local function drawSegment(target, ax, ay, bx, by, thickness)
	local dx, dy = bx - ax, by - ay
	local length = math.sqrt(dx * dx + dy * dy)
	if length < 0.5 then
		target.Visible = false
		return
	end
	target.Visible = true
	target.AnchorPoint = Vector2.new(0, 0.5)
	target.Position = UDim2.fromOffset(ax, ay)
	target.Size = UDim2.fromOffset(math.floor(length), thickness)
	target.Rotation = math.deg(atan2(dy, dx))
end

------------------------------------------------------------------------
-- render
------------------------------------------------------------------------

local function renderPlayer(player, vp)
	local e = ensure(player)

	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")

	if not character or not humanoid or humanoid.Health <= 0 or not root then
		hide(e)
		return
	end

	local cameraPos = Camera.CFrame.Position
	local distance = (cameraPos - root.Position).Magnitude
	if distance > Config.MaxDistance then
		hide(e)
		return
	end

	local teamMismatch = (player.Team ~= LocalPlayer.Team) or LocalPlayer.Team == nil or player.Team == nil
	local friendly = not teamMismatch
	if Config.TeamCheck and friendly then
		hide(e)
		return
	end

	local color = colorFor(player)

	-- bounding box real, orientada al mundo
	local cf, size = character:GetBoundingBox()
	local minX, minY, maxX, maxY = math.huge, math.huge, -math.huge, -math.huge
	local anyOnScreen = false
	for _, sx in ipairs({ -0.5, 0.5 }) do
		for _, sy in ipairs({ -0.5, 0.5 }) do
			for _, sz in ipairs({ -0.5, 0.5 }) do
				local world = (cf * CFrame.new(size.X * sx, size.Y * sy, size.Z * sz)).Position
				local pos, onScreen = project(world)
				if pos.Z > 0 and onScreen then
					anyOnScreen = true
					minX = math.min(minX, pos.X)
					maxX = math.max(maxX, pos.X)
					minY = math.min(minY, pos.Y)
					maxY = math.max(maxY, pos.Y)
				end
			end
		end
	end

	if not anyOnScreen or minX > maxX then
		hide(e)
		return
	end

	local boxW = math.max(4, maxX - minX)
	local boxH = math.max(6, maxY - minY)

	-- caja
	e.box.Visible = Config.Boxes
	if Config.Boxes then
		e.box.Position = UDim2.fromOffset(math.floor(minX), math.floor(minY))
		e.box.Size = UDim2.fromOffset(math.floor(boxW), math.floor(boxH))
		e.box.BackgroundTransparency = 1
		e.stroke.Color = color
		e.stroke.Thickness = Config.Thickness
	end
	e.stroke.Enabled = Config.Boxes

	-- barra de vida, pegada al borde izquierdo de la caja
	local ratio = math.clamp(humanoid.Health / math.max(1, humanoid.MaxHealth), 0, 1)
	e.healthBg.Visible = Config.Health
	e.healthFg.Visible = Config.Health
	if Config.Health then
		local barH = math.floor(boxH)
		e.healthBg.BackgroundColor3 = Color3.fromRGB(12, 12, 14)
		e.healthBg.BackgroundTransparency = 0.35
		e.healthBg.Position = UDim2.fromOffset(math.floor(minX - 5), math.floor(minY))
		e.healthBg.Size = UDim2.fromOffset(3, barH)

		local filled = math.floor(barH * ratio)
		e.healthFg.BackgroundColor3 = Color3.fromRGB(
			math.floor(255 * (1 - ratio) + 60 * ratio),
			math.floor(60 * (1 - ratio) + 220 * ratio),
			70
		)
		e.healthFg.Position = UDim2.fromOffset(math.floor(minX - 5), math.floor(minY + (barH - filled)))
		e.healthFg.Size = UDim2.fromOffset(3, filled)
	end

	-- nombre
	e.name.Visible = Config.Names
	if Config.Names then
		e.name.Text = player.Name
		e.name.TextSize = Config.TextSize
		e.name.TextColor3 = Config.Text
		e.name.Position = UDim2.fromOffset(math.floor(minX), math.floor(minY - Config.TextSize - 6))
		e.name.Size = UDim2.fromOffset(math.floor(math.max(boxW, 80)), Config.TextSize + 4)
	end

	-- distancia
	e.dist.Visible = Config.Distance
	if Config.Distance then
		e.dist.Text = string.format("%d studs", math.floor(distance))
		e.dist.TextSize = math.max(8, Config.TextSize - 2)
		e.dist.TextColor3 = color
		e.dist.Position = UDim2.fromOffset(math.floor(minX), math.floor(maxY + 2))
		e.dist.Size = UDim2.fromOffset(math.floor(math.max(boxW, 60)), Config.TextSize)
	end

	-- punto de cabeza
	e.head.Visible = Config.HeadDot
	if Config.HeadDot then
		local head = partOf(character, "Head")
		local pos = head and project(head.Position) or nil
		if pos and pos.Z > 0 then
			local s = math.clamp(900 / math.max(1, pos.Z), 3, 10)
			e.head.BackgroundColor3 = color
			e.head.BackgroundTransparency = 0
			e.head.AnchorPoint = Vector2.new(0.5, 0.5)
			e.head.Position = UDim2.fromOffset(math.floor(pos.X), math.floor(pos.Y))
			e.head.Size = UDim2.fromOffset(math.floor(s), math.floor(s))
		else
			e.head.Visible = false
		end
	end

	-- tracer: de un ancla fija al centro inferior de la caja
	e.tracer.Visible = Config.Tracers
	if Config.Tracers then
		local anchor
		if Config.TracerFrom == "Mouse" and UIS:GetMouseLocation() then
			local m = UIS:GetMouseLocation()
			anchor = Vector2.new(m.X, m.Y)
		else
			anchor = Vector2.new(vp.X / 2, vp.Y)
		end
		e.tracer.BackgroundColor3 = Config.Tracer
		e.tracer.BackgroundTransparency = 0.35
		drawSegment(e.tracer, anchor.X, anchor.Y, minX + boxW / 2, maxY, 1)
	end

	-- esqueleto
	if Config.Skeleton then
		local joints = jointSet(character)
		for i, pair in ipairs(joints) do
			local a = partOf(character, pair[1])
			local b = partOf(character, pair[2])
			local bone = e.bones[i]
			if not bone then
				bone = frame(gui, 2)
				bone.BackgroundTransparency = 0
				e.bones[i] = bone
			end
			if a and b then
				local pa, oa = project(a.Position)
				local pb, ob = project(b.Position)
				if oa and ob and pa.Z > 0 and pb.Z > 0 then
					bone.BackgroundColor3 = color
					bone.BackgroundTransparency = 0.15
					drawSegment(bone, pa.X, pa.Y, pb.X, pb.Y, math.max(1, Config.Thickness))
				else
					bone.Visible = false
				end
			else
				bone.Visible = false
			end
		end
		for i = #joints + 1, #e.bones do
			e.bones[i].Visible = false
		end
	else
		for _, bone in ipairs(e.bones) do
			bone.Visible = false
		end
	end

	-- chams
	if Config.Chams then
		if e.character ~= character then
			if e.highlight then
				e.highlight:Destroy()
			end
			local h = Instance.new("Highlight")
			h.Name = "VOLT_Cham"
			h.FillColor = color
			h.FillTransparency = 0.55
			h.OutlineColor = color
			h.OutlineTransparency = 0
			h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
			h.Parent = character
			e.highlight = h
			e.character = character
		end
		if e.highlight then
			e.highlight.FillColor = color
			e.highlight.OutlineColor = color
		end
	elseif e.highlight then
		e.highlight:Destroy()
		e.highlight = nil
		e.character = nil
	end
end

local function render()
	if not gui.Parent then
		return
	end
	local vp = Camera.ViewportSize
	if not Config.Enabled then
		for _, e in pairs(cache) do
			hide(e)
		end
		return
	end
	local seen = {}
	for _, player in ipairs(Players:GetPlayers()) do
		if player ~= LocalPlayer then
			seen[player] = true
			renderPlayer(player, vp)
		end
	end
	-- un jugador que salió no vuelve a pasar por renderPlayer: sus frames se
	-- quedarían congelados en pantalla. Se recogen acá, una vez por frame.
	for player in pairs(cache) do
		if not seen[player] then
			destroyEntry(player)
		end
	end
end

local renderConn = RunService.RenderStepped:Connect(function()
	local ok, err = pcall(render)
	if not ok then
		warn("[VOLT_ESP] render: " .. tostring(err))
	end
end)

local cleanup = {}

local function onPlayerAdded(player)
	cleanup[#cleanup + 1] = player.AncestryChanged:Connect(function()
		if not player.Parent then
			destroyEntry(player)
		end
	end)
end

for _, player in ipairs(Players:GetPlayers()) do
	onPlayerAdded(player)
end
cleanup[#cleanup + 1] = Players.PlayerAdded:Connect(onPlayerAdded)
cleanup[#cleanup + 1] = Players.PlayerRemoving:Connect(destroyEntry)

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

local Window, TabMain, TabColors, TabConfig

-- fallback: si sirius.menu está caído, el ESP no se queda mudo. Panel mínimo
-- con los controles que importan y el mismo objeto de configuración.
local function buildFallbackPanel()
	local holder = Instance.new("Frame")
	holder.Name = "VOLT_ESP_Fallback"
	holder.Size = UDim2.fromOffset(220, 190)
	holder.Position = UDim2.fromOffset(24, 120)
	holder.BackgroundColor3 = Color3.fromRGB(14, 15, 20)
	holder.BorderSizePixel = 0
	holder.Active = true
	holder.Parent = PlayerGui
	Instance.new("UICorner", holder).CornerRadius = UDim.new(0, 10)
	local stroke = Instance.new("UIStroke", holder)
	stroke.Color = Color3.fromRGB(42, 46, 60)

	local title = Instance.new("TextLabel")
	title.BackgroundTransparency = 1
	title.Size = UDim2.new(1, -20, 0, 30)
	title.Position = UDim2.fromOffset(10, 6)
	title.Font = Enum.Font.GothamBold
	title.TextSize = 13
	title.TextColor3 = Color3.fromRGB(235, 238, 245)
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Text = "VOLT ESP · sin Rayfield"
	title.Parent = holder

	local dragging, dragStart, startPos
	title.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			dragging = true
			dragStart = input.Position
			startPos = holder.Position
		end
	end)
	UIS.InputChanged:Connect(function(input)
		if dragging and input.UserInputType == Enum.UserInputType.MouseMovement then
			holder.Position = UDim2.fromOffset(
				startPos.X.Offset + (input.Position.X - dragStart.X),
				startPos.Y.Offset + (input.Position.Y - dragStart.Y)
			)
		end
	end)
	UIS.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			dragging = false
		end
	end)

	local rows = {
		{ label = "Activar", key = "Enabled" },
		{ label = "Cajas", key = "Boxes" },
		{ label = "Esqueleto", key = "Skeleton" },
		{ label = "Chams", key = "Chams" },
	}
	local buttons = {}
	local function paint()
		for _, b in ipairs(buttons) do
			local on = Config[b.key] == true
			b.BackgroundColor3 = on and Color3.fromRGB(46, 108, 255) or Color3.fromRGB(28, 31, 42)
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
		b.TextColor3 = Color3.fromRGB(230, 232, 240)
		b.TextXAlignment = Enum.TextXAlignment.Left
		b._label = row.label
		b._key = row.key
		b.Parent = holder
		Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)
		local pad = Instance.new("UIPadding", b)
		pad.PaddingLeft = UDim.new(0, 8)
		b.Activated:Connect(function()
			Config[b._key] = not Config[b._key]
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
	Window = Rayfield:CreateWindow(merge(dual("Name", "VOLT ESP"), dual("Subtitle", "vision suite"), {
		LoadingTitle = "VOLT ESP",
		LoadingSubtitle = "compilando overlay",
		Theme = "DarkBlue",
		ConfigurationSaving = { Enabled = false, FolderName = nil, FileName = nil },
		Discord = { Enabled = false, Invite = "", RememberJoiner = false },
		KeySystem = false,
	}))

	TabMain = Window:CreateTab(merge(dual("Name", "ESP"), { Icon = "eye", icon = "eye" }))
	TabColors = Window:CreateTab(merge(dual("Name", "Colores"), { Icon = "palette", icon = "palette" }))
	TabConfig = Window:CreateTab(merge(dual("Name", "Ajustes"), { Icon = "settings", icon = "settings" }))

	-- ayuda: cada setter guarda el handle para que un load de config mueva el
	-- control sin volver a disparar el callback (que re-guardaría y rebotaría)
	local setters = {}
	cleanup[#cleanup + 1] = { Disconnect = function()
		table.clear(setters)
	end }

	local function toggle(tab, titleKey, configKey, description)
		local handle = tab:CreateToggle(merge(dual("Name", titleKey), dual("CurrentValue", Config[configKey]), {
			Flag = "esp_" .. configKey,
			Description = description,
			Callback = function(value)
				Config[configKey] = value == true
			end,
		}))
		setters[configKey] = function(v)
			pcall(handle.Set, handle, v, true)
		end
		return handle
	end

	local function slider(tab, titleKey, configKey, min, max, step, suffix)
		local handle = tab:CreateSlider(merge(dual("Name", titleKey), dual("Range", { min, max }), {
			Increment = step,
			Suffix = suffix or "",
			Flag = "esp_" .. configKey,
			CurrentValue = Config[configKey],
			Callback = function(value)
				Config[configKey] = value
			end,
		}))
		setters[configKey] = function(v)
			pcall(handle.Set, handle, v, true)
		end
		return handle
	end

	local function picker(tab, titleKey, configKey)
		local handle = tab:CreateColorPicker(merge(dual("Name", titleKey), dual("Color", Config[configKey]), {
			Flag = "esp_" .. configKey,
			Callback = function(color)
				Config[configKey] = color
			end,
		}))
		setters[configKey] = function(v)
			pcall(handle.Set, handle, v, true)
		end
		return handle
	end

	-- ESP
	TabMain:CreateSection(merge(dual("Name", "Mundo")))
	toggle(TabMain, "Activar ESP", "Enabled")
	toggle(TabMain, "Cajas", "Boxes")
	toggle(TabMain, "Esqueleto", "Skeleton")
	toggle(TabMain, "Punto de cabeza", "HeadDot")
	toggle(TabMain, "Chams (Highlight)", "Chams")

	TabMain:CreateSection(merge(dual("Name", "Información")))
	toggle(TabMain, "Nombre", "Names")
	toggle(TabMain, "Vida", "Health")
	toggle(TabMain, "Distancia", "Distance")
	toggle(TabMain, "Tracer", "Tracers")

	TabMain:CreateSection(merge(dual("Name", "Rango")))
	slider(TabMain, "Distancia máxima", "MaxDistance", 100, 5000, 50, " studs")
	slider(TabMain, "Grosor", "Thickness", 1, 4, 1)
	slider(TabMain, "Tamaño de texto", "TextSize", 8, 24, 1)

	-- Colores
	TabColors:CreateSection(merge(dual("Name", "Equipos")))
	picker(TabColors, "Enemigo", "Enemy")
	picker(TabColors, "Aliado", "Ally")
	TabColors:CreateSection(merge(dual("Name", "Texto y tracer")))
	picker(TabColors, "Texto", "Text")
	picker(TabColors, "Tracer", "Tracer")

	-- Ajustes
	TabConfig:CreateSection(merge(dual("Name", "Comportamiento")))
	toggle(TabConfig, "Ignorar compañeros de equipo", "TeamCheck")

	local keyHandle = TabConfig:CreateKeybind(merge(dual("Name", "Mostrar / ocultar"), {
		CurrentKeybind = "RightShift",
		HoldToInteract = false,
		Flag = "esp_key_ui",
		Callback = function()
			if Window and type(Window.ToggleHide) == "function" then
				Window:ToggleHide()
			elseif Window and type(Window.Minimize) == "function" then
				Window:Minimize()
			end
		end,
	}))
	if not keyHandle then
		-- versiones que devuelven nil al crear keybind: se ignora sin romper
	end

	TabConfig:CreateSection(merge(dual("Name", "Persistencia")))
	TabConfig:CreateButton(merge(dual("Name", "Guardar config"), {
		Callback = function()
			local ok = saveConfig()
			Window:Notify(merge(dual("Title", "VOLT ESP"), dual("Content", ok and "config guardada" or "sin API de disco"), { Duration = 3 }))
		end,
	}))
	TabConfig:CreateButton(merge(dual("Name", "Cargar config"), {
		Callback = function()
			local applied = loadConfig()
			for key, set in pairs(setters) do
				set(Config[key])
			end
			Window:Notify(merge(dual("Title", "VOLT ESP"), dual("Content", string.format("%d valores cargados", applied)), { Duration = 3 }))
		end,
	}))
	TabConfig:CreateButton(merge(dual("Name", "Reiniciar valores"), {
		Callback = function()
			for key, value in pairs({
				Enabled = true, Boxes = true, Skeleton = true, Health = true, Names = true,
				Distance = true, Tracers = false, HeadDot = true, Chams = false, TeamCheck = true,
				MaxDistance = 2000, Thickness = 1, TextSize = 13,
			}) do
				Config[key] = value
				if setters[key] then
					setters[key](value)
				end
			end
			Window:Notify(merge(dual("Title", "VOLT ESP"), dual("Content", "valores por defecto"), { Duration = 3 }))
		end,
	}))

	TabConfig:CreateSection(merge(dual("Name", "Salida")))
	TabConfig:CreateButton(merge(dual("Name", "Descargar ESP"), {
		Callback = function()
			pcall(env.VOLT_ESP.Unload)
		end,
	}))
else
	local panel = buildFallbackPanel()
	warn("[VOLT_ESP] Rayfield no disponible — panel mínimo activo")
	Window = nil
	env.VOLT_ESP_FALLBACK = panel
end

------------------------------------------------------------------------
-- api pública + unload
------------------------------------------------------------------------

local api = {}
api.Config = Config
api.Enabled = function()
	Config.Enabled = true
end
api.Disable = function()
	Config.Enabled = false
end
api.Toggle = function()
	Config.Enabled = not Config.Enabled
	return Config.Enabled
end
api.Save = saveConfig
api.Load = loadConfig

function api.Unload()
	Config.Enabled = false
	for _, e in pairs(cache) do
		releaseChams(e)
	end
	if renderConn then
		renderConn:Disconnect()
		renderConn = nil
	end
	for _, c in ipairs(cleanup) do
		pcall(function()
			c:Disconnect()
		end)
	end
	table.clear(cleanup)
	for player in pairs(cache) do
		destroyEntry(player)
	end
	if gui then
		gui:Destroy()
		gui = nil
	end
	if Window and type(Window.Unload) == "function" then
		pcall(function()
			Window:Unload()
		end)
	end
	if env.VOLT_ESP_FALLBACK then
		pcall(env.VOLT_ESP_FALLBACK.Unload)
		env.VOLT_ESP_FALLBACK = nil
	end
	if env.VOLT_ESP == api then
		env.VOLT_ESP = nil
	end
end

env.VOLT_ESP = api

local loaded = loadConfig()
print(string.format(
	"[VOLT_ESP] live — %d jugadores · %s · %d valores restaurados",
	#Players:GetPlayers(),
	Window and "Rayfield Gen2" or "panel mínimo",
	loaded
))

return api
