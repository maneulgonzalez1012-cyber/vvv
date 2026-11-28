--[[
	vanta · combat
	Suite para shooters: ESP con telemetría de movimiento, aimbot con FOV y
	silent aim por hook de Raycast, hitbox expander, movilidad, y una zona
	de teleport que se autoactualiza con cada jugador (o NPC) vivo.

	La parte que no tiene vanta_shooter
	  · Entities: un solo lugar que resuelve personaje / HRP / humanoid / head
	    y publica velocidad, velocidad escalar y estado de movimiento por
	    entidad. Todo lo demás lee de acá.
	  · Zona TP: lista viva ordenada por distancia, con [i] nombre · dist ·
	    st/s · estado. TP puntual, TP en seguimiento (re-teletransporta cada
	    N segundos al que se mueve), TP en ciclo por todos, offset por
	    delante/detrás/encima/centro, y anti-caída.
	  · Silent aim: hook de __namecall sobre Workspace:Raycast /
	    FindPartOnRayWithIgnoreList. Redirige el rayo al hitbox elegido sin
	    mover la cámara. Es lo que hace que el disparo pegue donde el cliente
	    dice, no donde apunta la cámara.
	  · Aimbot con suavizado independiente del framerate y chequeo de línea
	    de vista por Raycast.

	Lo que NO está, porque no es universal: munición infinita, no-recoil y
	no-spread viven en la lógica del arma de cada juego. Tocar Humanoid.WalkSpeed
	sí es universal; el arma no.
]]

if not game:IsLoaded() then
	game.Loaded:Wait()
end

local Players    = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace  = game:GetService("Workspace")

local LP = Players.LocalPlayer
if not LP then
	Players:GetPropertyChangedSignal("LocalPlayer"):Wait()
	LP = Players.LocalPlayer
end
assert(LP, "vanta: sin LocalPlayer")

local genv = (getgenv and getgenv()) or _G
if genv.VANTA_COMBAT then
	pcall(function() genv.VANTA_COMBAT.destroy() end)
end

local V3 = Vector3.new
local function atan2(y, x)
	if math.atan2 then return math.atan2(y, x) end
	return math.atan(y, x)
end

-- =====================================================================
-- Config
-- =====================================================================

local cfg = {
	esp = {
		enabled     = false,
		box         = true,
		health      = true,
		name        = true,
		distance    = true,
		speed       = true,     -- st/s en vivo
		moveArrow   = true,     -- a dónde va, en pantalla
		tracer      = false,
		headDot     = false,
		outline     = true,
		teamCheck   = true,
		maxDistance = 0,
		thickness   = 1.5,
		textSize    = 13,
		color       = Color3.fromRGB(96, 205, 255),
		visibleColor= Color3.fromRGB(255, 214, 92),
		textColor   = Color3.fromRGB(235, 240, 255),
	},
	aim = {
		enabled     = false,
		key         = "hold",       -- hold | always
		part        = "Head",       -- Head | HumanoidRootPart | Nearest
		fov         = 220,          -- píxeles de viewport
		smooth      = 0.35,         -- 0 = instantáneo
		predict     = 0.12,         -- s de adelanto por velocidad
		visibleOnly = true,
		teamCheck   = true,
		maxDist     = 0,
		wallCheck   = true,
		drawFov     = true,
	},
	silent = {
		enabled     = false,
		part        = "Head",
		teamCheck   = true,
		maxDist     = 250,
		fovDeg      = 35,           -- cono alrededor del rayo
	},
	hitbox = {
		enabled    = false,
		mode       = "Auto",
		partName   = "",
		noCollide  = true,
		visual     = false,
		multiplier = 1.6,
		teammates  = false,
		color      = Color3.fromRGB(255, 92, 92),
	},
	tp = {
		offset      = "Detrás",     -- Detrás | Encima | Delante | Centro
		freeze      = true,         -- anula velocidad al llegar
		antiFall    = true,
		includeNpcs = true,
		rangeMax    = 0,
		followRate  = 0.35,
		follow      = false,
		autoFollow  = false,
		cycle       = false,
		cycleRate   = 2.0,
		hitboxOnly  = "Root",       -- Root | Head
	},
	move = {
		walk       = false,
		walkSpeed  = 32,
		jump       = false,
		jumpPower  = 70,
		noclip     = false,
		fly        = false,
		flySpeed   = 60,
	},
	ui = {
		theme = "cobalt",
	},
}

-- =====================================================================
-- Entidades · una sola fuente de verdad para el resto del script
-- =====================================================================

local cfg_measureSpeed = true

local Entities = {
	list   = {},     -- array ordenado por distancia
	byKey  = {},     -- [key] = target
	npcs   = {},
	lastScan = 0,
	lastPos  = {},   -- [key] = { pos, t }
}

local LIMB_NAMES = {
	Head = true, Torso = true, UpperTorso = true, LowerTorso = true,
	HumanoidRootPart = true,
	["Left Arm"] = true, ["Right Arm"] = true,
	["Left Leg"] = true, ["Right Leg"] = true,
	LeftArm = true, RightArm = true, LeftLeg = true, RightLeg = true,
	LeftUpperArm = true, LeftLowerArm = true, LeftHand = true,
	RightUpperArm = true, RightLowerArm = true, RightHand = true,
	LeftUpperLeg = true, LeftLowerLeg = true, LeftFoot = true,
	RightUpperLeg = true, RightLowerLeg = true, RightFoot = true,
}

local function isGear(part)
	local okA, a = pcall(function() return part:FindFirstAncestorOfClass("Accessory") end)
	if okA and a then return true end
	local okB, b = pcall(function() return part:FindFirstAncestorWhichIsA("Tool") end)
	return okB and b ~= nil
end

local function isEnemyTeam(plr)
	if plr == LP then return false end
	local myTeam = LP.Team
	return not (myTeam ~= nil and plr.Team == myTeam)
end

local function humanoidOf(char)
	local ok, hum = pcall(function() return char:FindFirstChildOfClass("Humanoid") end)
	return ok and hum or nil
end

local function rootOf(char)
	local ok, root = pcall(function() return char.PrimaryPart end)
	if ok and root then return root end
	local names = { "HumanoidRootPart", "RootPart", "UpperTorso", "Torso", "Head" }
	for i = 1, #names do
		ok, root = pcall(function() return char:FindFirstChild(names[i]) end)
		if ok and root then return root end
	end
	return nil
end

local function velocityOf(part)
	local ok, v = pcall(function() return part.AssemblyLinearVelocity end)
	if ok and v then return v end
	ok, v = pcall(function() return part.Velocity end)
	return ok and v or V3(0, 0, 0)
end

local function stateName(hum)
	local ok, st = pcall(function() return hum:GetState() end)
	if not ok or not st then return "?" end
	local okN, n = pcall(function() return st.Name end)
	return okN and n or "?"
end

local function buildTarget(key, kind, plr, char)
	-- Un rig custom puede no tener Humanoid: si hay raíz, la entidad existe.
	local hum = humanoidOf(char)
	local hrp = rootOf(char)
	if not hrp then return nil end
	local hp, maxHp = 100, 100
	if hum then
		hp = hum.Health or 0
		maxHp = hum.MaxHealth or 100
		if hp <= 0 then return nil end
	end

	local head = nil
	pcall(function() head = char:FindFirstChild("Head") end)

	local cam = Workspace.CurrentCamera
	local camPos = cam and cam.CFrame.Position or V3(0, 0, 0)
	local pos = hrp.Position
	local vel = velocityOf(hrp)
	local speed = vel.Magnitude
	local moving = false
	local okMove, md = pcall(function() return hum.MoveDirection end)
	if okMove and md then
		moving = md.Magnitude > 0.1
	else
		moving = speed > 1.5
	end

	local name = tostring(plr and ((plr.DisplayName ~= "" and plr.DisplayName) or plr.Name) or char.Name)

	return {
		key     = key,
		kind    = kind,
		player  = plr,
		char    = char,
		hum     = hum,
		hrp     = hrp,
		head    = head,
		name    = name,
		pos     = pos,
		vel     = vel,
		speed   = speed,
		moving  = moving,
		state   = stateName(hum),
		dist    = (pos - camPos).Magnitude,
		hp      = hp,
		hpFrac  = math.clamp(hp / math.max(maxHp, 1), 0, 1),
		hasHumanoid = hum ~= nil,
		airborne = stateName(hum) == "Freefall",
	}
end

-- NPCs: cualquier Model con Humanoid que no cuelgue de un Player.
-- Los shooters de aim/training viven de esto.
-- Modelos del mapa que se mueven solos (NPCs, dummies, bots del servidor).
-- La firma de "esto es un jugador" se resuelve antes, en resolveChar, así que
-- acá sólo queda lo que ningún Player reclamó.
local function isBoringMapModel(inst)
	local ok, hum = pcall(function() return inst:FindFirstChildOfClass("Humanoid") end)
	if not ok or not hum then return true end
	local hp = hum.Health
	if hp ~= nil and hp <= 0 then return true end
	return false
end

local function scanNpcs(claimed)
	local out = {}
	local ok = pcall(function()
		for _, inst in ipairs(Workspace:GetDescendants()) do
			local cls = inst.ClassName
			if (cls == "Model") and not claimed[inst] then
				local isMine = false
				pcall(function() isMine = inst == LP.Character end)
				if not isMine and not isBoringMapModel(inst) then
					out[#out + 1] = inst
				end
			end
		end
	end)
	if not ok then return {} end
	return out
end

-- Cómo encontrar el modelo de un jugador. Hay shooters donde
-- plr.Character es nil (rigs manejados por el propio juego) o apunta a un
-- shell sin Humanoid, y ahí es donde el cheat antes sólo veía objetos.
local function looksLikeCharacter(m)
	if not m then return false end
	local okP, parent = pcall(function() return m.Parent end)
	if not okP or not parent then return false end
	if humanoidOf(m) then return true end
	return rootOf(m) ~= nil
end

local function playerByName(name)
	if type(name) ~= "string" or name == "" then return nil end
	local ok, plr = pcall(function() return Players:FindFirstChild(name) end)
	return ok and plr or nil
end

-- Índice nombre -> modelo, refrescado 1 vez por segundo. Sirve para el caso
-- en que el modelo del jugador existe pero nada lo referencia: si se llama
-- como el jugador, se encuentra.
local charIndex, charIndexAt = {}, nil
local function buildCharIndex()
	local map = {}
	local ok = pcall(function()
		for _, inst in ipairs(Workspace:GetDescendants()) do
			local cls = inst.ClassName
			if cls == "Model" and not humanoidOf(inst) then
				-- sigue siendo candidato si tiene raíz
				if rootOf(inst) then
					local okN, nm = pcall(function() return inst.Name end)
					if okN and type(nm) == "string" and map[nm] == nil then
						map[nm] = inst
					end
				end
			elseif cls == "Model" then
				local okN, nm = pcall(function() return inst.Name end)
				if okN and type(nm) == "string" and map[nm] == nil then
					map[nm] = inst
				end
			end
		end
	end)
	if not ok then return {} end
	return map
end

local function indexedChar(name)
	if type(name) ~= "string" or name == "" then return nil end
	local now = os.clock()
	if not charIndexAt or now - charIndexAt > 1.0 then
		charIndexAt = now
		charIndex = buildCharIndex()
	end
	local m = charIndex[name]
	if m and looksLikeCharacter(m) then return m end
	return nil
end

-- Coincidencia parcial: los rigs custom suelen llamarse "Nombre_Character",
-- "NombreRig" o "Character_Nombre". Se acepta si el nombre del jugador
-- aparece como palabra completa dentro del nombre del modelo.
local function fuzzyChar(name)
	if type(name) ~= "string" or #name < 3 then return nil end
	local now = os.clock()
	if not charIndexAt or now - charIndexAt > 1.0 then
		charIndexAt = now
		charIndex = buildCharIndex()
	end
	local lowerName = string.lower(name)
	local best, bestLen = nil, math.huge
	for nm, m in pairs(charIndex) do
		local low = string.lower(nm)
		if low ~= lowerName then
			local from, to = string.find(low, lowerName, 1, true)
			if from then
				local before = from == 1 and "" or string.sub(low, from - 1, from - 1)
				local after = to == #low and "" or string.sub(low, to + 1, to + 1)
				local okBefore = before == "" or not string.match(before, "[%w]")
				local okAfter = after == "" or not string.match(after, "[%w]")
				if okBefore and okAfter and looksLikeCharacter(m) and #nm < bestLen then
					best, bestLen = m, #nm
				end
			end
		end
	end
	return best
end

-- Devuelve el modelo del jugador o nil. Ordenado de más barato a más caro.
local function resolveChar(plr)
	-- 1. el camino normal
	local ok, c = pcall(function() return plr.Character end)
	if ok and looksLikeCharacter(c) then return c end

	-- 2. CharacterEndedThreads / personaje en proceso: reintentar el directo
	if ok and type(c) == "table" then
		local parent = c.Parent
		if parent and looksLikeCharacter(c) then return c end
	end

	-- 3. el modelo puede llamarse como el jugador y colgar de Workspace
	local name = plr.Name
	if type(name) == "string" and name ~= "" then
		local okW, m = pcall(function() return Workspace:FindFirstChild(name) end)
		if okW and m ~= plr.Character and looksLikeCharacter(m) then return m end
	end

	-- 4. índice por nombre de todo Workspace (cacheado 1 s)
	local byName = indexedChar(name)
	if byName and byName ~= plr.Character then return byName end
	local okD, dn = pcall(function() return plr.DisplayName end)
	if okD and type(dn) == "string" then
		local byDisplay = indexedChar(dn)
		if byDisplay and byDisplay ~= plr.Character then return byDisplay end
	end

	-- 5. último recurso: nombre parcial ("Nombre_Character")
	local fuzzy = fuzzyChar(name)
	if fuzzy and fuzzy ~= plr.Character then return fuzzy end
	if okD and type(dn) == "string" then
		local fd = fuzzyChar(dn)
		if fd and fd ~= plr.Character then return fd end
	end

	return nil
end

-- El modelo del jugador local, por el mismo camino que los rivales.
local function myCharacterModel()
	local ok, c = pcall(function() return LP.Character end)
	if ok and looksLikeCharacter(c) then return c end
	return resolveChar(LP)
end

function Entities:update()
	local now = os.clock()
	local list, byKey = {}, {}

	-- 1. mi propio modelo: nunca debe aparecer como objetivo
	local claimed = {}
	local mine = myCharacterModel()
	if mine then claimed[mine] = "yo" end

	-- 2. jugadores. resolveChar cubre rigs custom, Character nil y shells.
	-- El filtro por modelo es independiente del filtro por identidad: si el
	-- juego devuelve el LocalPlayer dos veces, o un clon suyo, no entra.
	local myName = nil
	pcall(function() myName = LP.Name end)
	local seenChars = {}
	local totalPlayers, sinModelo = 0, 0
	for _, plr in ipairs(Players:GetPlayers()) do
		local isMe = (plr == LP)
		if not isMe and myName then
			local okN, pn = pcall(function() return plr.Name end)
			if okN and pn == myName then isMe = true end
		end
		if not isMe then
			totalPlayers = totalPlayers + 1
			local char = resolveChar(plr)
			if char and char ~= mine and not claimed[char] and not seenChars[char] then
				seenChars[char] = true
				claimed[char] = plr.Name
				local t = buildTarget(plr, "player", plr, char)
				if t then
					list[#list + 1] = t
					byKey[plr] = t
				end
			elseif not char then
				sinModelo = sinModelo + 1
			end
		end
	end
	self.playersTotal = totalPlayers
	self.playersNoChar = sinModelo

	-- 3. NPCs / modelos sueltos, sin reclamar lo que ya es de alguien
	if cfg.tp.includeNpcs then
		if now - self.lastScan > 1.0 then
			self.lastScan = now
			self.npcs = scanNpcs(claimed)
		end
		for _, model in ipairs(self.npcs) do
			local okP, parent = pcall(function() return model.Parent end)
			if okP and parent and not claimed[model] and not seenChars[model] then
				seenChars[model] = true
				local t = buildTarget(model, "npc", nil, model)
				if t then
					list[#list + 1] = t
					byKey[model] = t
				end
			end
		end
	end

	table.sort(list, function(a, b) return a.dist < b.dist end)

	-- velocidad medida por desplazamiento real: AssemblyLinearVelocity
	-- incluye el arrastre de la plataforma y no distingue "corriendo" de
	-- "siendo empujado". Esta sí.
	local speedVel = cfg_measureSpeed
	for i = 1, #list do
		local t = list[i]
		local prev = self.lastPos[t.key]
		if prev and now > prev.t then
			local dt = now - prev.t
			if dt > 0.001 then
				t.speedMeasured = (t.pos - prev.pos).Magnitude / dt
			end
		end
		if not t.speedMeasured then t.speedMeasured = t.speed end
		if speedVel == false then t.speed = t.speedMeasured end
		self.lastPos[t.key] = { pos = t.pos, t = now }
	end

	-- limpiar entradas viejas
	local alive = {}
	for i = 1, #list do alive[list[i].key] = true end
	for k in pairs(self.lastPos) do
		if not alive[k] then self.lastPos[k] = nil end
	end

	self.list = list
	self.byKey = byKey
	return list
end

function Entities:nearestToRay(origin, dir, maxDist, fovDeg)
	local best, bestScore
	local cosLimit = math.cos(math.rad(fovDeg))

	for i = 1, #self.list do
		local t = self.list[i]
		if not cfg.silent.teamCheck or t.kind == "npc" or isEnemyTeam(t.player) then
			if maxDist <= 0 or t.dist <= maxDist then
				local aimPart = (cfg.silent.part == "Head" and t.head) or t.hrp
				local to = aimPart.Position - origin
				local d = to.Magnitude
				if d > 0.01 then
					local cosA = to.Unit:Dot(dir.Unit)
					if cosA >= cosLimit then
						local score = d * (2 - cosA)
						if not bestScore or score < bestScore then
							best, bestScore = t, score
						end
					end
				end
			end
		end
	end
	return best
end

function Entities:enemies()
	local out = {}
	for i = 1, #self.list do
		local t = self.list[i]
		if t.kind == "npc" or isEnemyTeam(t.player) then
			out[#out + 1] = t
		end
	end
	return out
end

function Entities:get(key)
	return self.byKey[key]
end

-- Modelo propio, disponible para todo el archivo (rigs custom incluidos).
local function ownCharEarly()
	local ok, c = pcall(function() return LP.Character end)
	if ok and c and rootOf(c) then return c end
	local okN, n = pcall(function() return LP.Name end)
	if okN and type(n) == "string" then
		local okW, m = pcall(function() return Workspace:FindFirstChild(n) end)
		if okW and m and rootOf(m) then return m end
	end
	return nil
end

-- =====================================================================
-- ESP · ScreenGui puro, cero Drawing
--   Caja (con las esquinas reales del AABB transformadas), barra de vida,
--   nombre, distancia y st/s, flecha de movimiento, tracer y punto de
--   cabeza. Los colores cambian si la entidad está visible (Raycast) o no.
-- =====================================================================

local function getUIParent()
	if type(gethui) == "function" then
		local ok, res = pcall(gethui)
		if ok and res then return res end
	end
	return LP:FindFirstChild("PlayerGui") or game:GetService("CoreGui")
end

local ESP = {
	gui     = nil,
	root    = nil,
	objs    = {},   -- [key] = { box, stroke, hpBg, hpFill, label, speed, tracer, dot, arrow }
	corners = {},   -- [key] = { char, corners, at }
	visible = {},   -- [key] = { vis, at }
	running = false,
}

local function mk(class, props, parent)
	local o = Instance.new(class)
	for k, v in pairs(props) do
		if v ~= nil then
			local ok = pcall(function() o[k] = v end)
			_ = ok
		end
	end
	o.Parent = parent
	return o
end

function ESP:mount()
	if self.gui and self.gui.Parent then return end
	local gui = Instance.new("ScreenGui")
	gui.Name = "vanta_combat_esp"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 12
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = getUIParent()

	local root = mk("Frame", {
		Name = "root",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Active = false,
	}, gui)
	root.ZIndex = 1

	self.gui, self.root = gui, root
end

function ESP:ensure(key)
	local o = self.objs[key]
	if o then return o end
	local r = self.root

	local box = mk("Frame", {
		BorderSizePixel = 0,
		BackgroundTransparency = 1,
		Active = false,
		Visible = false,
	}, r)
	box.ZIndex = 4

	local stroke = mk("UIStroke", {
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		LineJoinMode = Enum.LineJoinMode.Miter,
		Color = cfg.esp.color,
		Thickness = cfg.esp.thickness,
	}, box)

	local hpBg = mk("Frame", {
		BorderSizePixel = 0,
		BackgroundColor3 = Color3.fromRGB(20, 20, 24),
		Visible = false,
	}, r)
	hpBg.ZIndex = 3

	local hpFill = mk("Frame", {
		BorderSizePixel = 0,
		BackgroundColor3 = Color3.fromRGB(90, 220, 120),
		Size = UDim2.fromScale(1, 1),
	}, hpBg)
	hpFill.ZIndex = 4

	-- Enum.Font puede faltar en entornos raros: se usa SourceSans si está
	local font = (Enum and Enum.Font and (Enum.Font.GothamMedium or Enum.Font.SourceSans))
		or nil
	local label = mk("TextLabel", {
		BackgroundTransparency = 1,
		Font = font,
		TextSize = cfg.esp.textSize,
		TextColor3 = cfg.esp.textColor,
		TextStrokeTransparency = 0.4,
		TextXAlignment = Enum.TextXAlignment.Center,
		Visible = false,
		Size = UDim2.fromOffset(240, 34),
	}, r)
	label.ZIndex = 5

	local speedTxt = mk("TextLabel", {
		BackgroundTransparency = 1,
		Font = font,
		TextSize = math.max(cfg.esp.textSize - 3, 9),
		TextColor3 = Color3.fromRGB(170, 185, 205),
		TextStrokeTransparency = 0.5,
		TextXAlignment = Enum.TextXAlignment.Center,
		Visible = false,
		Size = UDim2.fromOffset(240, 14),
	}, r)
	speedTxt.ZIndex = 5

	local tracer = mk("Frame", {
		BorderSizePixel = 0,
		BackgroundColor3 = cfg.esp.color,
		BackgroundTransparency = 0.45,
		Visible = false,
		AnchorPoint = Vector2.new(0.5, 0),
	}, r)
	tracer.ZIndex = 2

	local dot = mk("Frame", {
		BorderSizePixel = 0,
		BackgroundColor3 = cfg.esp.color,
		Visible = false,
		Size = UDim2.fromOffset(6, 6),
		AnchorPoint = Vector2.new(0.5, 0.5),
	}, r)
	dot.ZIndex = 5

	local arrow = mk("Frame", {
		BorderSizePixel = 0,
		BackgroundColor3 = cfg.esp.visibleColor,
		Visible = false,
		Size = UDim2.fromOffset(10, 3),
		AnchorPoint = Vector2.new(0.5, 0.5),
	}, r)
	arrow.ZIndex = 6

	local o = { box = box, stroke = stroke, hpBg = hpBg, hpFill = hpFill,
		label = label, speed = speedTxt, tracer = tracer, dot = dot, arrow = arrow }
	self.objs[key] = o
	return o
end

function ESP:hide(o)
	o.box.Visible = false
	o.hpBg.Visible = false
	o.label.Visible = false
	o.speed.Visible = false
	o.tracer.Visible = false
	o.dot.Visible = false
	o.arrow.Visible = false
end

function ESP:hideAll()
	for _, o in pairs(self.objs) do self:hide(o) end
end

-- 8 esquinas del AABB en espacio local de la raíz. Recalcula cada 0.35 s:
-- el frame sólo transforma puntos, no pide GetBoundingBox 60 veces por seg.
local function computeCorners(char, root)
	local ok, cf, size = pcall(function()
		local c, s = char:GetBoundingBox()
		return c, s
	end)
	if not ok or not cf then return nil end
	local hs = size * 0.5
	if hs.X <= 0 or hs.Y <= 0 or hs.Z <= 0 then return nil end
	local corners = table.create(8)
	for ix = -1, 1, 2 do
		for iy = -1, 1, 2 do
			for iz = -1, 1, 2 do
				corners[#corners + 1] = root.CFrame:PointToObjectSpace(
					cf * V3(hs.X * ix, hs.Y * iy, hs.Z * iz)
				)
			end
		end
	end
	return corners
end

-- Raycast de visibilidad cacheado 0.2 s: 5 jugadores = 25 raycasts/s, no 300
local function isVisible(t)
	local now = os.clock()
	local c = ESP.visible[t.key]
	if c and now - c.at < 0.2 then return c.vis end

	local cam = Workspace.CurrentCamera
	if not cam then return false end
	local origin = cam.CFrame.Position
	local dest = (t.head or t.hrp).Position

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { ownCharEarly() or LP.Character, t.char }
	params.IgnoreWater = true

	local ok, hit = pcall(function()
		return Workspace:Raycast(origin, dest - origin, params)
	end)
	local vis = ok and (hit == nil)
	ESP.visible[t.key] = { vis = vis, at = now }
	return vis
end

local function moveArrowDir(vel, cam)
	-- proyecta la velocidad horizontal al plano de la cámara y devuelve
	-- ángulo en grados para rotar el indicador
	local flat = V3(vel.X, 0, vel.Z)
	if flat.Magnitude < 1e-3 then return nil end
	local look = cam.CFrame.LookVector
	local lookFlat = V3(look.X, 0, look.Z)
	if lookFlat.Magnitude < 1e-3 then return nil end
	lookFlat = lookFlat.Unit
	local rightFlat = V3(lookFlat.Z, 0, -lookFlat.X)
	local x = flat.Unit:Dot(rightFlat)
	local z = flat.Unit:Dot(lookFlat)
	return math.deg(atan2(x, z))
end

function ESP:draw(t, corners, minX, minY, maxX, maxY)
	local o = self:ensure(t.key)
	local w = math.max(maxX - minX, 1)
	local h = math.max(maxY - minY, 1)
	local col = cfg.esp.color
	if cfg.esp.outline and isVisible(t) then col = cfg.esp.visibleColor end

	o.box.Visible = cfg.esp.box
	o.box.Position = UDim2.fromOffset(minX, minY)
	o.box.Size = UDim2.fromOffset(w, h)
	o.stroke.Color = col
	o.stroke.Thickness = cfg.esp.thickness

	o.hpBg.Visible = cfg.esp.health
	o.hpBg.Position = UDim2.fromOffset(minX - 6, minY)
	o.hpBg.Size = UDim2.fromOffset(3, h)
	o.hpFill.Size = UDim2.fromScale(1, t.hpFrac)
	o.hpFill.BackgroundColor3 = Color3.fromHSV(0.33 * t.hpFrac, 1, 0.95)

	local parts = {}
	if cfg.esp.name then parts[#parts + 1] = t.name end
	if cfg.esp.distance then parts[#parts + 1] = string.format("[%d]", math.floor(t.dist)) end
	local text = table.concat(parts, " ")

	o.label.Visible = text ~= ""
	o.label.Text = text
	o.label.TextSize = cfg.esp.textSize
	o.label.TextColor3 = cfg.esp.textColor
	o.label.Position = UDim2.fromOffset((minX + maxX) * 0.5 - 120, minY - 18)

	local spd = t.speedMeasured or t.speed
	local speedText = ""
	if cfg.esp.speed and spd > 0.5 then
		speedText = string.format("%d st/s%s", math.floor(spd + 0.5),
			t.airborne and " · aire" or "")
	end
	o.speed.Visible = speedText ~= ""
	o.speed.Text = speedText
	o.speed.Position = UDim2.fromOffset((minX + maxX) * 0.5 - 120, minY - 33)

	-- tracer
	local cam = Workspace.CurrentCamera
	if cam then
		local vp = cam.ViewportSize
		o.tracer.Visible = cfg.esp.tracer
		if cfg.esp.tracer then
			local ax, ay = vp.X * 0.5, vp.Y
			local bx, by = (minX + maxX) * 0.5, maxY
			local dx, dy = bx - ax, by - ay
			local len = math.sqrt(dx * dx + dy * dy)
			o.tracer.Position = UDim2.fromOffset((ax + bx) * 0.5, (ay + by) * 0.5)
			o.tracer.Size = UDim2.fromOffset(1, len)
			o.tracer.Rotation = math.deg(atan2(dx, -dy))
			o.tracer.BackgroundColor3 = col
		end

		o.dot.Visible = cfg.esp.headDot and t.head ~= nil
		if cfg.esp.headDot and t.head then
			local sp = cam:WorldToViewportPoint(t.head.Position)
			if sp.Z > 0 then
				o.dot.Position = UDim2.fromOffset(sp.X, sp.Y)
				o.dot.BackgroundColor3 = col
			else
				o.dot.Visible = false
			end
		end

		o.arrow.Visible = cfg.esp.moveArrow and spd > 1.5
		if cfg.esp.moveArrow and spd > 1.5 then
			local ang = moveArrowDir(t.vel, cam)
			if ang then
				o.arrow.Position = UDim2.fromOffset((minX + maxX) * 0.5, maxY + 9)
				o.arrow.Rotation = ang
				o.arrow.BackgroundColor3 = t.moving and col or cfg.esp.textColor
			else
				o.arrow.Visible = false
			end
		end
	end
end

function ESP:render()
	if not cfg.esp.enabled then
		-- apagado por API o config: no dejar cajas colgadas del frame anterior
		if self.lastEnabled then self:hideAll() end
		self.lastEnabled = false
		return
	end
	self.lastEnabled = true
	if not self.root then return end
	local cam = Workspace.CurrentCamera
	if not cam then return end

	local now = os.clock()
	local seen = {}
	local list = Entities:enemies()

	for i = 1, #list do
		local t = list[i]
		local show = true
		if cfg.esp.maxDistance > 0 and t.dist > cfg.esp.maxDistance then show = false end
		if cfg.esp.teamCheck and t.kind == "player" and not isEnemyTeam(t.player) then show = false end

		if show then
			local c = self.corners[t.key]
			if not c or c.char ~= t.char or now - c.at > 0.35 then
				local corners = computeCorners(t.char, t.hrp)
				if corners then
					c = { char = t.char, corners = corners, at = now }
					self.corners[t.key] = c
				end
			end

			if c then
				local minX, minY = math.huge, math.huge
				local maxX, maxY = -math.huge, -math.huge
				local onScreen = false
				local rootCF = t.hrp.CFrame

				for j = 1, #c.corners do
					local sp = cam:WorldToViewportPoint(rootCF * c.corners[j])
					if sp.Z > 0 then
						onScreen = true
						if sp.X < minX then minX = sp.X end
						if sp.Y < minY then minY = sp.Y end
						if sp.X > maxX then maxX = sp.X end
						if sp.Y > maxY then maxY = sp.Y end
					end
				end

				if onScreen then
					self:draw(t, c.corners, minX, minY, maxX, maxY)
					seen[t.key] = true
				end
			end
		end
	end

	for key, o in pairs(self.objs) do
		if not seen[key] then self:hide(o) end
	end
end

function ESP:destroy()
	for _, o in pairs(self.objs) do
		for _, v in pairs(o) do
			pcall(function() v:Destroy() end)
		end
	end
	for key in pairs(self.corners) do self.corners[key] = nil end
	for key in pairs(self.visible) do self.visible[key] = nil end
	if self.gui then pcall(function() self.gui:Destroy() end) end
	self.gui = nil
	self.root = nil
end

-- =====================================================================
-- Zona de teleport · lista viva, autoactualizada
-- =====================================================================

-- personaje propio, con el mismo criterio que Entities pero sin depender
-- de funciones declaradas más abajo
local function myOwnChar()
	local ch = nil
	pcall(function() ch = LP.Character end)
	if ch and rootOf(ch) then return ch, rootOf(ch) end
	local m = nil
	pcall(function() m = Workspace:FindFirstChild(LP.Name) end)
	if m and rootOf(m) then return m, rootOf(m) end
	return nil, nil
end

local Zone = {
	followKey = nil,
	lastTeleport = 0,
	cycleIdx = 0,
	lastCycle = 0,
	antiFallAt = 0,
	count = 0,
	lastError = nil,
}

local function hrpOf(char)
	if not char then return nil end
	local ok, r = pcall(function() return char:FindFirstChild("HumanoidRootPart") end)
	return ok and r or nil
end

local function offsetFor(t)
	if not t or not t.hrp then return nil, "sin HRP del objetivo" end
	-- el HRP propio también puede venir de un rig custom, no sólo de Character
	local myHrp = hrpOf(LP.Character)
	if not myHrp then
		local ok, m = pcall(function() return Workspace:FindFirstChild(LP.Name) end)
		myHrp = ok and m and hrpOf(m) or nil
	end
	if not myHrp then return nil, "sin HRP propio" end

	local base = t.hrp.Position
	local myRoot = myHrp.Position
	local off = cfg.tp.offset

	if off == "Centro" then
		return base
	elseif off == "Encima" then
		return base + V3(0, 6, 0)
	elseif off == "Delante" then
		-- 2.5 studs del lado del objetivo mirando hacia nosotros
		local dir = V3(base.X - myRoot.X, 0, base.Z - myRoot.Z)
		if dir.Magnitude < 0.01 then dir = V3(0, 0, -1) end
		return base - dir.Unit * 2.5 + V3(0, 0.5, 0)
	else -- Detrás: a espaldas del objetivo, contra su LookVector
		local look = t.hrp.CFrame.LookVector
		local flat = V3(look.X, 0, look.Z)
		if flat.Magnitude < 0.01 then flat = V3(0, 0, -1) end
		return base - flat.Unit * 2.5
	end
end

-- =====================================================================
-- Escritura de posición con verificación
--   pcall devolviendo true sólo dice "no lanzó error", NO que la posición
--   haya cambiado. En Roblox el servidor puede aceptar la escritura y
--   revertirla en el mismo frame sin avisar: de ahí el "no hace nada".
--   Cada método se aplica y se lee de vuelta.
-- =====================================================================

local function readPos(part)
	local ok, p = pcall(function() return part.Position end)
	return ok and p or nil
end

local function moved(from, to)
	if not from or not to then return false end
	return (to - from).Magnitude > 0.05
end

local TP_STEPS = {
	{ name = "CFrame", fn = function(hrp, char, cf, plr)
		pcall(function() hrp.CFrame = cf end)
	end },
	{ name = "PivotTo", fn = function(hrp, char, cf, plr)
		pcall(function() char:PivotTo(cf) end)
	end },
	{ name = "Position", fn = function(hrp, char, cf, plr)
		pcall(function() hrp.Position = cf.Position end)
	end },
	{ name = "red", fn = function(hrp, char, cf, plr)
		-- Sin dueño de red el cliente no puede mover la parte: se la pide.
		pcall(function() hrp:SetNetworkOwner(plr) end)
		pcall(function() hrp.CFrame = cf end)
	end },
	{ name = "ancla+estado", fn = function(hrp, char, cf, plr)
		pcall(function() hrp.Anchored = false end)
		pcall(function() char:PivotTo(cf) end)
		local okH, hum = pcall(function() return char:FindFirstChildOfClass("Humanoid") end)
		if okH and hum then
			pcall(function() hum:ChangeState(Enum.HumanoidStateType.Freefall) end)
		end
		pcall(function() hrp.CFrame = cf end)
	end },
}

-- Aplica el escalón idx y dice si la parte se movió de verdad.
local function applyStep(idx, hrp, char, cf, plr)
	local before = readPos(hrp)
	local step = TP_STEPS[idx]
	if not step then return false, before end
	pcall(step.fn, hrp, char, cf, plr)
	local after = readPos(hrp)
	return moved(before, after), after, before
end

function Zone:teleportTo(t, silent)
	if not t or not t.hrp then return false, "entidad inválida" end
	-- validar de verdad: Parent vivo y posición legible
	local okValid = pcall(function()
		return t.hrp.Parent ~= nil and t.hrp.Position ~= nil
	end)
	if not okValid then return false, "entidad inválida" end
	if readPos(t.hrp) == nil then return false, "objetivo sin posición" end

	local myChar, myHrp = myOwnChar()
	if not myHrp then return false, "sin HRP propio" end

	local dest, why = offsetFor(t)
	if not dest then return false, why or "destino inválido" end
	local cf = CFrame.new(dest.X, dest.Y, dest.Z)

	self.lastTeleport = os.clock()

	-- escalera: se prueban los métodos hasta que la posición cambie de verdad
	local used, lastErr = nil, nil
	for i = 1, #TP_STEPS do
		local ok, after, before = applyStep(i, myHrp, myChar, cf, LP)
		if ok then
			used = TP_STEPS[i].name
			break
		end
		lastErr = string.format("%s: sin efecto (en %s)", TP_STEPS[i].name,
			before and string.format("%.1f %.1f %.1f", before.X, before.Y, before.Z) or "?")
	end

	if not used then
		self.lastError = lastErr or "todos los métodos fallaron"
		self.pendingVerify = { t = t, cf = cf, step = 1, tries = 0, at = os.clock() }
		if not silent then
			pcall(function()
				window:Notify({ title = "TP bloqueado", content = self.lastError, duration = 6 })
			end)
		end
		return false, self.lastError
	end

	if cfg.tp.freeze then
		pcall(function() myHrp.AssemblyLinearVelocity = V3(0, 0, 0) end)
		pcall(function() myHrp.Velocity = V3(0, 0, 0) end)
	end

	self.lastError = nil
	self.lastMethod = used
	self.pendingVerify = { t = t, cf = cf, step = 1, tries = 0, at = os.clock() }
	return true
end

-- El servidor pudo aceptar y revertir: se comprueba en el siguiente tick y,
-- si volvimos al origen, se reintenta con el método siguiente.
function Zone:verifyTick()
	local pv = self.pendingVerify
	if not pv then return end
	local now = os.clock()
	if now - pv.at < 0.06 then return end
	pv.at = now
	pv.tries = pv.tries + 1

	local myChar, myHrp = myOwnChar()
	if not myHrp then self.pendingVerify = nil return end

	local pos = readPos(myHrp)
	if pos and (pos - pv.cf.Position).Magnitude < 1.2 then
		self.pendingVerify = nil
		self.lastMethod = "OK"
		return
	end

	if pv.tries > #TP_STEPS * 3 then
		self.pendingVerify = nil
		self.lastError = "el servidor revierte el teleport (antiteleport activo)"
		return
	end

	local idx = math.min(pv.tries, #TP_STEPS)
	local ok = applyStep(idx, myHrp, myChar, pv.cf, LP)
	if ok then
		self.lastMethod = TP_STEPS[idx].name .. " (reintento)"
	end
	if pv.tries >= #TP_STEPS * 3 then
		self.pendingVerify = nil
		self.lastError = "el servidor revierte el teleport (antiteleport activo)"
	end
end

function Zone:tickFollow()
	-- auto-TP: el objetivo es siempre el más cercano vivo
	if cfg.tp.autoFollow then
		local list = Entities:enemies()
		if #list > 0 then self.followKey = list[1].key end
	end
	if not cfg.tp.follow or not self.followKey then return end
	local t = Entities:get(self.followKey)
	if not t then
		-- se fue del server o murió: seguir al siguiente más cercano
		local list = Entities:enemies()
		if #list > 0 then
			self.followKey = list[1].key
			t = list[1]
		else
			return
		end
	end
	local _, myHrp = myOwnChar()
	if not myHrp then return end
	local now = os.clock()
	if now - self.lastTeleport < cfg.tp.followRate then return end
	local d = (t.hrp.Position - myHrp.Position).Magnitude
	-- si el juego revierte el TP, el umbral alto hacía que nunca reintentara
	local gate = self.lastError and 2 or 10
	if d > gate then
		self:teleportTo(t, true)
	end
end

function Zone:tickCycle()
	if not cfg.tp.cycle then return end
	local list = Entities:enemies()
	if #list == 0 then return end
	local now = os.clock()
	if now - self.lastCycle < cfg.tp.cycleRate then return end
	self.lastCycle = now
	self.cycleIdx = (self.cycleIdx % #list) + 1
	self:teleportTo(list[self.cycleIdx], true)
end

-- antikaída: mantiene el HRP por encima del piso de referencia
function Zone:tickAntiFall()
	if not cfg.tp.antiFall or not cfg.tp.enabled then return end
	local now = os.clock()
	if now - self.antiFallAt < 0.3 then return end
	self.antiFallAt = now
	local _, myHrp = myOwnChar()
	if not myHrp then return end
	local floorY = self.fallBase or (myHrp.Position.Y - 3)
	if myHrp.Position.Y < floorY - 8 then
		pcall(function()
			myHrp.CFrame = CFrame.new(myHrp.Position.X, floorY + 3, myHrp.Position.Z)
		end)
	end
end

function Zone:update()
	self.count = 0
	local list = Entities:enemies()
	if cfg.tp.rangeMax > 0 then
		local filtered = {}
		for i = 1, #list do
			if list[i].dist <= cfg.tp.rangeMax then filtered[#filtered + 1] = list[i] end
		end
		list = filtered
	end
	self.count = #list

	if cfg.tp.follow or cfg.tp.cycle then self:tickFollow() end
	if cfg.tp.cycle then self:tickCycle() end
	self:tickAntiFall()
	self:verifyTick()
end

function Zone:listText(maxRows)
	local list = Entities:enemies()
	if cfg.tp.rangeMax > 0 then
		local filtered = {}
		for i = 1, #list do
			if list[i].dist <= cfg.tp.rangeMax then filtered[#filtered + 1] = list[i] end
		end
		list = filtered
	end
	if #list == 0 then
		return "vacío · sin jugadores vivos en rango"
	end
	local rows = {}
	local n = math.min(maxRows or 10, #list)
	for i = 1, n do
		local t = list[i]
		local sp = t.speedMeasured or t.speed
		local tag = t.kind == "npc" and "NPC" or (t.moving and "mov" or "quieto")
		rows[#rows + 1] = string.format("%d. %s · %s · %d st/s · %s%s",
			i, t.name, string.format("%d st", math.floor(t.dist)),
			math.floor(sp + 0.5), tag, t.airborne and " · aire" or "")
	end
	return table.concat(rows, "\n")
end

-- =====================================================================
-- Hitbox expander
--   Igual que vanta_shooter en la mecánica (base persistente, re-aplicar
--   por frame porque el servidor revierte), pero con el punto de partida
--   que importa: el servidor NO acredita daño contra un Size que el
--   cliente infló. Sirve cuando el juego confía en el Raycast del cliente.
-- =====================================================================

local Hitbox = {
	state = {},
	originals = {},
	origCc = {},
	adorn = {},
	visualGui = nil,
	writes = 0,
	builds = 0,
	applied = {},   -- [part] = true al menos una vez
	running = false,
}

local MODES = { "Auto", "Head", "HumanoidRootPart", "Torso", "Limbs", "Todo", "Nombre" }

local function collect(char, mode, partName)
	local out, seen = {}, {}
	local function add(p)
		local okA, isPart = pcall(function() return p and p:IsA("BasePart") end)
		if okA and isPart and not seen[p] and not isGear(p) then
			seen[p] = true
			out[#out + 1] = p
		end
	end

	if mode == "Nombre" then
		if not partName or partName == "" then return out end
		for _, d in ipairs(char:GetDescendants()) do
			if d:IsA("BasePart") and d.Name == partName then add(d) end
		end
	elseif mode == "Head" then
		add(char:FindFirstChild("Head"))
	elseif mode == "HumanoidRootPart" then
		add(char:FindFirstChild("HumanoidRootPart"))
		add(char:FindFirstChild("RootPart"))
	elseif mode == "Torso" then
		add(char:FindFirstChild("UpperTorso"))
		add(char:FindFirstChild("Torso"))
		add(char:FindFirstChild("LowerTorso"))
	elseif mode == "Limbs" then
		for _, d in ipairs(char:GetDescendants()) do
			if LIMB_NAMES[d.Name] then add(d) end
		end
	elseif mode == "Todo" then
		for _, d in ipairs(char:GetDescendants()) do add(d) end
	else
		for _, d in ipairs(char:GetDescendants()) do
			if LIMB_NAMES[d.Name] then add(d) end
		end
		if #out == 0 then
			for _, d in ipairs(char:GetChildren()) do add(d) end
		end
	end
	return out
end

function Hitbox:visualFolder()
	if self.visualGui and self.visualGui.Parent then return self.visualGui end
	local parent = Workspace.CurrentCamera or getUIParent()
	local f = Instance.new("Folder")
	f.Name = "vanta_combat_hitbox"
	f.Parent = parent
	self.visualGui = f
	return f
end

function Hitbox:adornFor(p, want)
	local a = self.adorn[p]
	local color = cfg.hitbox.color
	if not a then
		a = Instance.new("BoxHandleAdornment")
		a.Name = "vanta_box"
		a.Adornee = p
		a.AlwaysOnTop = true
		a.ZIndex = 2
		a.Color3 = color
		a.Transparency = 0.6
		a.Parent = self:visualFolder()
		self.adorn[p] = a
	end
	a.Size = want + V3(0.05, 0.05, 0.05)
	a.Color3 = color
	return a
end

function Hitbox:clearVisual()
	for p, a in pairs(self.adorn) do
		pcall(function() a:Destroy() end)
		self.adorn[p] = nil
	end
	if self.visualGui then
		pcall(function() self.visualGui:Destroy() end)
		self.visualGui = nil
	end
end

function Hitbox:build(char, mult)
	local parts = collect(char, cfg.hitbox.mode, cfg.hitbox.partName)
	local entries = table.create(#parts)
	for i = 1, #parts do
		local p = parts[i]
		local base = self.originals[p]
		if not base then
			base = p.Size
			self.originals[p] = base
		end
		local cc = self.origCc[p]
		if cc == nil then
			cc = p.CanCollide
			self.origCc[p] = cc
		end
		entries[i] = { p = p, base = base, want = base * mult, cc = cc }
	end
	local st = { mult = mult, mode = cfg.hitbox.mode, partName = cfg.hitbox.partName,
		builtAt = os.clock(), n = #entries, entries = entries }
	self.state[char] = st
	self.builds += 1
	return st
end

local function applyState(st, noCollide, visual, self_)
	local writes = 0
	for i = 1, st.n do
		local e = st.entries[i]
		local p = e.p
		if p.Parent then
			if p.Size ~= e.want then
				local ok = pcall(function() p.Size = e.want end)
				if ok then writes += 1 end
			end
			if noCollide and p.CanCollide then
				pcall(function() p.CanCollide = false end)
			end
			if visual then self_:adornFor(p, e.want) end
			self_.applied[p] = true
		end
	end
	return writes
end

function Hitbox:restore(char)
	local st = self.state[char]
	if not st then return end
	for i = 1, st.n do
		local e = st.entries[i]
		local p = e.p
		if p.Parent then
			pcall(function()
				p.Size = e.base
				p.CanCollide = e.cc
			end)
		end
		local a = self.adorn[p]
		if a then
			pcall(function() a:Destroy() end)
			self.adorn[p] = nil
		end
		self.originals[p] = nil
		self.origCc[p] = nil
		self.applied[p] = nil
	end
	self.state[char] = nil
end

function Hitbox:reset()
	local chars = {}
	for c in pairs(self.state) do chars[#chars + 1] = c end
	for i = 1, #chars do
		if chars[i].Parent then
			pcall(self.restore, self, chars[i])
		else
			self.state[chars[i]] = nil
		end
	end
	self:clearVisual()
end

function Hitbox:prune()
	for c in pairs(self.state) do
		if not c.Parent then self.state[c] = nil end
	end
	for p in pairs(self.originals) do
		if not p.Parent then
			self.originals[p] = nil
			self.origCc[p] = nil
			self.applied[p] = nil
			local a = self.adorn[p]
			if a then
				pcall(function() a:Destroy() end)
				self.adorn[p] = nil
			end
		end
	end
end

function Hitbox:tick()
	if not cfg.hitbox.enabled then
		-- apagar debe devolver las partes a su tamaño original, no sólo dejar
		-- de escribir: si no, el hitbox queda agrandado para siempre.
		if self.wasEnabled then
			self.wasEnabled = false
			self:reset()
		end
		return
	end
	if not self.wasEnabled then
		self.wasEnabled = true
	end
	local mult = cfg.hitbox.multiplier
	local mode = cfg.hitbox.mode
	local partName = cfg.hitbox.partName
	local noCollide = cfg.hitbox.noCollide
	local visual = cfg.hitbox.visual
	local now = os.clock()

	if now - (self.prunedAt or 0) > 2 then
		self.prunedAt = now
		self:prune()
	end

	local list = Entities.list
	for i = 1, #list do
		local t = list[i]
		if t.kind == "npc" or cfg.hitbox.teammates or isEnemyTeam(t.player) then
			local char = t.char
			local st = self.state[char]
			if not st or st.mult ~= mult or st.mode ~= mode or st.partName ~= partName
				or st.builtAt + 2 < now then
				st = self:build(char, mult)
			end
			if st.n > 0 then
				local ok, wrote = pcall(applyState, st, noCollide, visual, self)
				if ok then
					self.writes += wrote
				else
					self.state[char] = nil
				end
			end
		end
	end

	-- personajes que salieron de la lista
	local alive = {}
	for i = 1, #list do alive[list[i].char] = true end
	for char in pairs(self.state) do
		if not alive[char] then
			if char.Parent then pcall(self.restore, self, char) else self.state[char] = nil end
		end
	end
end

-- Escribe, espera y lee de vuelta. Dice si el juego revierte el Size.
function Hitbox:diagnose()
	local list = Entities:enemies()
	local t = list[1]
	if not t then return false, "no hay otro jugador con personaje" end

	local parts = collect(t.char, cfg.hitbox.mode, cfg.hitbox.partName)
	if #parts == 0 then
		return false, string.format("0 parts en modo '%s' para %s", cfg.hitbox.mode, t.name)
	end

	local probe = table.create(#parts)
	for i = 1, #parts do
		probe[i] = { p = parts[i], size = parts[i].Size, name = parts[i].Name }
	end
	local blocked = 0
	for i = 1, #probe do
		local s = probe[i]
		local ok = pcall(function() s.p.Size = s.size * 1.5 end)
		if not ok then blocked += 1 end
	end

	task.wait(0.15)

	local stuck, reverted, gone = 0, 0, 0
	local revertedNames = {}
	for i = 1, #probe do
		local s = probe[i]
		if not s.p.Parent then
			gone += 1
		else
			local want = s.size * 1.5
			if (s.p.Size - want).Magnitude < 0.05 then
				stuck += 1
			else
				reverted += 1
				if #revertedNames < 4 then revertedNames[#revertedNames + 1] = s.name end
			end
			pcall(function() s.p.Size = s.size end)
		end
	end

	local verdict
	if stuck == 0 then
		verdict = "el cliente escribe Size y el juego lo revierte al frame siguiente"
	elseif reverted > 0 then
		verdict = "parte se queda, parte se revierte (" .. table.concat(revertedNames, ", ") .. ")"
	else
		verdict = "Size se queda. Si igual no pega, el hitreg corre en el servidor"
	end

	return true, string.format("%s · %d parts · %d quedan · %d revertidas · %d bloqueadas · %d desaparecidas. %s",
		t.name, #probe, stuck, reverted, blocked, gone, verdict)
end

function Hitbox:partNames()
	local seen, list = {}, {}
	for _, t in ipairs(Entities.list) do
		for _, d in ipairs(t.char:GetDescendants()) do
			if d:IsA("BasePart") and not seen[d.Name] then
				seen[d.Name] = true
				list[#list + 1] = d.Name
			end
		end
	end
	table.sort(list)
	return list
end

-- =====================================================================
-- Aimbot + Silent aim
--   Aimbot: mueve la cámara. Suavizado independiente del framerate
--   (exponencial por dt, no "1 - smooth" por frame) y selección por
--   ángulo, no por distancia.
--   Silent aim: no mueve nada. Hookea el Raycast que el arma del juego
--   hace con la cámara y lo redirige al hitbox elegido. Sirve sólo en
--   juegos cuyo hitreg es cliente -> servidor; en los que validan el
--   origen, el truco no entra.
-- =====================================================================

local Aim = {
	held = false,
	part = nil,
	target = nil,
	lastCalc = 0,
	active = false,
	keyConn = nil,
	fovConn = nil,
}

local function partFor(t, which)
	if which == "Head" then return t.head or t.hrp end
	if which == "HumanoidRootPart" then return t.hrp end
	return t.head or t.hrp
end

local function predictedPos(t, part, dt)
	if not cfg.aim.predict or cfg.aim.predict <= 0 then return part.Position end
	return part.Position + t.vel * cfg.aim.predict
end

local function hasLineOfSight(t, origin, dest)
	if not cfg.aim.wallCheck then return true end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { ownCharEarly() or LP.Character, t.char }
	params.IgnoreWater = true
	local ok, hit = pcall(function() return Workspace:Raycast(origin, dest - origin, params) end)
	return ok and hit == nil
end

-- elige objetivo: menor ángulo respecto del centro de pantalla, luego distancia
function Aim:pick()
	local cam = Workspace.CurrentCamera
	if not cam then return nil end
	local vp = cam.ViewportSize
	local cx, cy = vp.X * 0.5, vp.Y * 0.5
	local best, bestScore = nil, math.huge
	local origin = cam.CFrame.Position

	for _, t in ipairs(Entities.list) do
		local allowed = (t.kind == "npc") or (not cfg.aim.teamCheck) or isEnemyTeam(t.player)
		if allowed and (cfg.aim.maxDist <= 0 or t.dist <= cfg.aim.maxDist) then
			local p = partFor(t, cfg.aim.part)
			if p then
				local sp = cam:WorldToViewportPoint(p.Position)
				if sp.Z > 0 then
					local dx, dy = sp.X - cx, sp.Y - cy
					local radius = math.sqrt(dx * dx + dy * dy)
					if radius <= cfg.aim.fov then
						local vis = true
						if cfg.aim.visibleOnly or cfg.aim.wallCheck then
							vis = hasLineOfSight(t, origin, p.Position)
						end
						if vis then
							local score = radius + t.dist * 0.02
							if score < bestScore then
								best, bestScore = t, score
							end
						end
					end
				end
			end
		end
	end
	return best
end

local function smoothStep(dt, smooth)
	-- smooth 0 => instantáneo; smooth 1 => casi sin movimiento
	if smooth <= 0 then return 1 end
	local rate = 18 * (1 - math.clamp(smooth, 0, 0.98))
	return 1 - math.exp(-rate * dt)
end

function Aim:tick(dt)
	local cam = Workspace.CurrentCamera
	if not cam then return end

	local want = cfg.aim.enabled and (cfg.aim.key == "always" or self.held)
	local t = want and self:pick() or nil
	self.target = t

	if not t then return end

	local part = partFor(t, cfg.aim.part)
	if not part then return end

	local dest = predictedPos(t, part, dt)
	local origin = cam.CFrame.Position
	local targetCF = CFrame.lookAt(origin, dest)

	local cur = cam.CFrame
	local alpha = smoothStep(dt, cfg.aim.smooth)

	-- interpolación en el espacio de rotación: normalizar los dos CFrames
	-- para no arrastrar la posición
	local ok = pcall(function()
		cam.CFrame = CFrame.new(cur.Position):Lerp(targetCF, alpha)
	end)
	if not ok then
		pcall(function() cam.CFrame = targetCF end)
	end
end

-- ---------------------------- silent aim ----------------------------

local Silent = {
	installed = false,
	original = nil,
	redirects = 0,
	lastPart = nil,
}

local function newcclosure_and(fn)
	if type(newcclosure) == "function" then
		local ok, w = pcall(newcclosure, fn)
		if ok and type(w) == "function" then return w end
	end
	return fn
end

local RAY_METHODS = {
	Raycast = true,
	FindPartOnRay = true,
	FindPartOnRayWithIgnoreList = true,
	FindPartOnRayWithWhitelist = true,
	Ray = true,
}

local function rayArgsToOriginDir(method, a, b)
	-- Workspace:Raycast(origin, direction, params)
	if method == "Raycast" then return a, b end
	-- ray:FindPartOnRay(origin, direction, ignore, terrain) o un objeto Ray
	if method == "Ray" then
		if type(a) == "table" and a.Origin then return a.Origin, a.Direction end
		return nil, nil
	end
	return a, b
end

function Silent:install()
	if self.installed or type(hookmetamethod) ~= "function" then return self.installed end
	if type(getnamecallmethod) ~= "function" then return false end

	local ok, err = pcall(function()
		local original
		-- se reenvía la lista completa de argumentos: agregar un método a
		-- RAY_METHODS no obliga a tocar el hook
		local sender = function(self, ...)
			local method = getnamecallmethod()
			if not cfg.silent.enabled or not RAY_METHODS[method] or self ~= Workspace then
				return original(self, ...)
			end

			local args = table.pack(...)
			local origin, dir = rayArgsToOriginDir(method, args[1], args[2])
			if not origin or not dir then return original(self, ...) end
			if typeof(origin) ~= "Vector3" or typeof(dir) ~= "Vector3" then
				return original(self, ...)
			end
			if origin.Magnitude < 1 then return original(self, ...) end

			local target = Entities:nearestToRay(origin, dir, cfg.silent.maxDist, cfg.silent.fovDeg)
			if target then
				local p = (cfg.silent.part == "Head" and target.head) or target.hrp
				if p then
					local newDir = p.Position - origin
					if newDir.Magnitude > 0.5 then
						Silent.redirects += 1
						Silent.lastPart = p.Name
						args[2] = newDir
						Silent.lastArgs = { n = args.n, self = self, origin = origin, dir = newDir }
						local okR, res = pcall(original, self, table.unpack(args, 1, args.n))
						if okR then return res end
						Silent.lastResErr = tostring(res)
						return nil
					end
				end
			end
			return original(self, ...)
		end
		original = hookmetamethod(game, "__namecall", newcclosure_and(sender))
		self.original = original
		self.installed = true
	end)
	if not ok then
		self.lastError = tostring(err)
		return false
	end
	return true
end

function Silent:remove()
	self.enabled = false
end

-- ---------------------------- movimiento ----------------------------

local Move = {
	noclipConn = nil,
	flyConn = nil,
	saved = {},
}

local function myChar()
	return LP.Character
end

local function myHum()
	local c = myChar()
	if not c then return nil end
	local ok, h = pcall(function() return c:FindFirstChildOfClass("Humanoid") end)
	return ok and h or nil
end

local function myHrp()
	local c = myChar()
	return c and hrpOf(c) or nil
end

function Move:apply()
	local hum = myHum()
	if not hum then return end
	if cfg.move.walk then
		if self.saved.walk == nil then self.saved.walk = hum.WalkSpeed end
		hum.WalkSpeed = cfg.move.walkSpeed
	elseif self.saved.walk ~= nil then
		hum.WalkSpeed = self.saved.walk
		self.saved.walk = nil
	end
	if cfg.move.jump then
		if self.saved.jump == nil then self.saved.jump = hum.JumpPower or hum.UseJumpPower end
		pcall(function() hum.JumpPower = cfg.move.jumpPower end)
		pcall(function() hum.UseJumpPower = true end)
	elseif self.saved.jump ~= nil then
		pcall(function() hum.JumpPower = self.saved.jump end)
		self.saved.jump = nil
	end
end

function Move:installNoclip()
	if self.noclipConn then return end
	self.noclipConn = RunService.Stepped:Connect(function()
		if not cfg.move.noclip then return end
		local c = myChar()
		if not c then return end
		for _, d in ipairs(c:GetDescendants()) do
			if d:IsA("BasePart") and d.CanCollide then
				d.CanCollide = false
			end
		end
	end)
end

function Move:flyTick(dt)
	if not cfg.move.fly then return end
	local hrp = myHrp()
	if not hrp then return end
	local cam = Workspace.CurrentCamera
	if not cam then return end
	local hum = myHum()
	if hum then
		pcall(function() hum.PlatformStand = true end)
	end
	-- con PlatformStand el Humanoid no lee el input, así que se leen las
	-- teclas directo del UserInputService y se mueve el HRP por CFrame
	local dir = V3(0, 0, 0)
	local uis = game:GetService("UserInputService")
	local function down(name)
		local ok, res = pcall(function() return uis:IsKeyDown(Enum.KeyCode[name]) end)
		return ok and res
	end
	local f = cam.CFrame
	local flat = V3(f.LookVector.X, 0, f.LookVector.Z)
	if flat.Magnitude > 0.01 then flat = flat.Unit else flat = V3(0, 0, -1) end
	local right = V3(flat.Z, 0, -flat.X)
	if down("W") then dir += flat end
	if down("S") then dir -= flat end
	if down("D") then dir += right end
	if down("A") then dir -= right end
	if down("Space") then dir += V3(0, 1, 0) end
	if down("LeftControl") then dir -= V3(0, 1, 0) end
	if dir.Magnitude > 0.01 then
		dir = dir.Unit
	end
	local spd = cfg.move.flySpeed
	pcall(function()
		hrp.CFrame = hrp.CFrame + dir * spd * dt
	end)
end

-- =====================================================================
-- UI · Rayfield Gen2
-- =====================================================================

local Rayfield = loadstring(game:HttpGet("https://sirius.menu/gen2"))()

local window = Rayfield:CreateWindow({
	name = "vanta · combat",
	subtitle = "movement-aware suite · gen2",
	sidebarLayout = true,
	theme = cfg.ui.theme,
	configuration = {
		autoSave = true,
		autoLoad = true,
		fileName = "vanta_combat",
	},
})

local ui = {
	window = window,
	zoneText = nil,
	zoneDrop = nil,
	infoText = nil,
	optNames = {},
}

local function notify(title, content, dur)
	pcall(function()
		window:Notify({ title = title, content = content, duration = dur or 5 })
	end)
end

-- ---------------------------- TELEPORT (primera tab: es la que importa) ----------------------------

local tpTab = window:CreateTab({ name = "Zona TP" })
tpTab:CreateSection({ name = "Objetivos vivos" })

ui.zoneText = tpTab:CreateText({
	name = "Lista",
	text = "midiendo…",
})

ui.zoneDrop = tpTab:CreateDropdown({
	name = "Objetivo",
	options = { "(sin objetivos)" },
	value = "(sin objetivos)",
	callback = function(choice)
		ui.picked = choice
	end,
})

tpTab:CreateButton({
	name = "TP al seleccionado",
	callback = function()
		local t = nil
		local name = ui.picked
		if name then
			for _, e in ipairs(Entities:enemies()) do
				if e.name == name then t = e break end
			end
		end
		if not t then
			notify("TP", "elegí un objetivo de la lista", 5)
			return
		end
		local ok, err = Zone:teleportTo(t)
		notify(ok and "TP" or "TP falló", ok and (t.name .. " · " .. t.kind) or tostring(err), 4)
	end,
})

tpTab:CreateButton({
	name = "TP al más cercano",
	callback = function()
		local list = Entities:enemies()
		if #list == 0 then notify("TP", "sin objetivos vivos") return end
		local ok, err = Zone:teleportTo(list[1])
		notify(ok and "TP" or "TP falló", ok and list[1].name or tostring(err), 4)
	end,
})

tpTab:CreateButton({
	name = "TP al que se mueve más rápido",
	-- apunta al que más rápido se desplaza: el que suele estar rotando
	callback = function()
		local list = Entities:enemies()
		local best, bestSpeed = nil, -1
		for i = 1, #list do
			local s = list[i].speedMeasured or list[i].speed
			if s > bestSpeed then best, bestSpeed = list[i], s end
		end
		if not best then notify("TP", "sin objetivos vivos") return end
		local ok, err = Zone:teleportTo(best)
		notify(ok and "TP" or "TP falló",
			ok and string.format("%s · %d st/s", best.name, math.floor(bestSpeed + 0.5)) or tostring(err), 4)
	end,
})

tpTab:CreateButton({
	name = "Marcar seleccionado para seguimiento",
	callback = function()
		local name = ui.picked
		for _, e in ipairs(Entities:enemies()) do
			if e.name == name then
				Zone.followKey = e.key
				cfg.tp.follow = true
				pcall(function() ui.followToggle:Set(true, true) end)
				notify("Seguimiento", e.name, 4)
				return
			end
		end
		notify("Seguimiento", "elegí un objetivo primero", 5)
	end,
})

tpTab:CreateSection({ name = "Comportamiento" })

local offsetDrop = tpTab:CreateDropdown({
	name = "Punto de llegada",
	options = { "Detrás", "Encima", "Delante", "Centro" },
	value = "Detrás",
	callback = function(c) cfg.tp.offset = c end,
})

tpTab:CreateToggle({
	name = "Auto-TP al rival más cercano",
	description = "Se engancha solo al más cercano, y cambia de objetivo cuando aparece uno más cerca o el actual muere",
	value = false,
	callback = function(v)
		cfg.tp.autoFollow = v
		if v then
			local list = Entities:enemies()
			if #list > 0 then Zone.followKey = list[1].key end
			cfg.tp.follow = true
		end
	end,
})

ui.followToggle = tpTab:CreateToggle({
	name = "Seguir al objetivo (se autoactualiza)",
	value = false,
	callback = function(v)
		cfg.tp.follow = v
		if v and not Zone.followKey then
			local list = Entities:enemies()
			if #list > 0 then Zone.followKey = list[1].key end
		end
	end,
})

tpTab:CreateToggle({
	name = "Ciclo por todos",
	description = "Salta al siguiente objetivo cada N segundos",
	value = false,
	callback = function(v) cfg.tp.cycle = v end,
})

tpTab:CreateSlider({
	name = "Ritmo del seguimiento",
	range = { 0.1, 2 },
	increment = 0.05,
	value = 0.35,
	suffix = " s",
	callback = function(v) cfg.tp.followRate = v end,
})

tpTab:CreateSlider({
	name = "Ritmo del ciclo",
	range = { 0.5, 10 },
	increment = 0.5,
	value = 2,
	suffix = " s",
	callback = function(v) cfg.tp.cycleRate = v end,
})

tpTab:CreateToggle({
	name = "Anular velocidad al llegar",
	value = true,
	callback = function(v) cfg.tp.freeze = v end,
})

tpTab:CreateToggle({
	name = "Anti-caída",
	value = true,
	callback = function(v) cfg.tp.antiFall = v end,
})

tpTab:CreateToggle({
	name = "Incluir NPCs",
	value = true,
	callback = function(v) cfg.tp.includeNpcs = v end,
})

tpTab:CreateSlider({
	name = "Alcance máximo (0 = todo)",
	range = { 0, 5000 },
	increment = 100,
	value = 0,
	suffix = " st",
	callback = function(v) cfg.tp.rangeMax = v end,
})

tpTab:CreateDropdown({
	name = "Hitbox del TP",
	options = { "Root", "Head" },
	value = "Root",
	callback = function(c) cfg.tp.hitboxOnly = c end,
})

-- ---------------------------- ESP ----------------------------

local espTab = window:CreateTab({ name = "ESP" })
espTab:CreateSection({ name = "Render" })

local espToggle = espTab:CreateToggle({
	name = "ESP activo",
	value = false,
	callback = function(v)
		cfg.esp.enabled = v
		if not v then ESP:hideAll() end
	end,
})

espTab:CreateToggle({
	name = "Caja",
	value = true,
	callback = function(v) cfg.esp.box = v end,
})
espTab:CreateToggle({
	name = "Color si está visible",
	description = "Raycast de línea de vista: amarillo = a la vista, azul = tapado",
	value = true,
	callback = function(v) cfg.esp.outline = v end,
})

espTab:CreateSection({ name = "Datos por jugador" })
espTab:CreateToggle({
	name = "Nombre",
	value = true, callback = function(v) cfg.esp.name = v end,
})
espTab:CreateToggle({
	name = "Distancia",
	value = true, callback = function(v) cfg.esp.distance = v end,
})
espTab:CreateToggle({
	name = "Vida",
	value = true, callback = function(v) cfg.esp.health = v end,
})
espTab:CreateToggle({
	name = "Velocidad en vivo (st/s)",
	value = true, callback = function(v) cfg.esp.speed = v end,
})
espTab:CreateToggle({
	name = "Flecha de movimiento",
	description = "Hacia dónde va, rotada en pantalla",
	value = true, callback = function(v) cfg.esp.moveArrow = v end,
})
espTab:CreateToggle({
	name = "Tracer",
	value = false, callback = function(v) cfg.esp.tracer = v end,
})
espTab:CreateToggle({
	name = "Punto de cabeza",
	value = false, callback = function(v) cfg.esp.headDot = v end,
})

espTab:CreateSection({ name = "Filtros" })
espTab:CreateToggle({
	name = "Ignorar compañeros",
	value = true, callback = function(v) cfg.esp.teamCheck = v end,
})
espTab:CreateSlider({
	name = "Distancia máxima (0 = sin límite)",
	range = { 0, 3000 },
	increment = 100,
	value = 0,
	suffix = " st",
	callback = function(v) cfg.esp.maxDistance = v end,
})
espTab:CreateSlider({
	name = "Tamaño de texto",
	range = { 10, 20 },
	increment = 1,
	value = 13,
	callback = function(v) cfg.esp.textSize = v end,
})

-- ---------------------------- AIM ----------------------------

local aimTab = window:CreateTab({ name = "Aim" })
aimTab:CreateSection({ name = "Aimbot (mueve la cámara)" })

aimTab:CreateToggle({
	name = "Aimbot",
	value = false,
	callback = function(v) cfg.aim.enabled = v end,
})

aimTab:CreateDropdown({
	name = "Activación",
	options = { "hold", "always" },
	value = "hold",
	callback = function(c) cfg.aim.key = c end,
})

aimTab:CreateKeybind({
	name = "Tecla de aim (mantener)",
	value = Enum.KeyCode.Q,
	callback = function(held)
		Aim.held = held
	end,
})

aimTab:CreateDropdown({
	name = "Parte",
	options = { "Head", "HumanoidRootPart" },
	value = "Head",
	callback = function(c) cfg.aim.part = c end,
})

aimTab:CreateSlider({
	name = "FOV",
	range = { 20, 800 },
	increment = 10,
	value = 220,
	suffix = " px",
	callback = function(v) cfg.aim.fov = v end,
})

aimTab:CreateSlider({
	name = "Suavizado",
	description = "0 = instantáneo, 0.9 = muy lento",
	range = { 0, 0.9 },
	increment = 0.05,
	value = 0.35,
	callback = function(v) cfg.aim.smooth = v end,
})

aimTab:CreateSlider({
	name = "Predicción (s de adelanto)",
	range = { 0, 0.5 },
	increment = 0.02,
	value = 0.12,
	suffix = " s",
	callback = function(v) cfg.aim.predict = v end,
})

aimTab:CreateToggle({
	name = "Sólo visibles",
	value = true, callback = function(v) cfg.aim.visibleOnly = v end,
})
aimTab:CreateToggle({
	name = "Ignorar compañeros",
	value = true, callback = function(v) cfg.aim.teamCheck = v end,
})
aimTab:CreateToggle({
	name = "Chequeo de pared",
	value = true, callback = function(v) cfg.aim.wallCheck = v end,
})
aimTab:CreateSlider({
	name = "Alcance (0 = todo)",
	range = { 0, 3000 },
	increment = 100,
	value = 0,
	suffix = " st",
	callback = function(v) cfg.aim.maxDist = v end,
})

aimTab:CreateSection({ name = "Silent aim (no mueve la cámara)" })

aimTab:CreateToggle({
	name = "Silent aim",
	description = "Hook de Workspace:Raycast: el rayo del arma apunta al hitbox sin girar la cámara. Sólo funciona en juegos con hitreg de cliente",
	value = false,
	callback = function(v)
		cfg.silent.enabled = v
		if v then
			local ok = Silent:install()
			if not ok then
				cfg.silent.enabled = false
				notify("Silent aim", "este executor no expone hookmetamethod/getnamecallmethod", 8)
			end
		end
	end,
})

aimTab:CreateDropdown({
	name = "Silent · parte",
	options = { "Head", "HumanoidRootPart" },
	value = "Head",
	callback = function(c) cfg.silent.part = c end,
})

aimTab:CreateSlider({
	name = "Silent · cono",
	description = "Grados alrededor del rayo original",
	range = { 1, 90 },
	increment = 1,
	value = 35,
	suffix = "°",
	callback = function(v) cfg.silent.fovDeg = v end,
})

aimTab:CreateSlider({
	name = "Silent · alcance",
	range = { 10, 1000 },
	increment = 10,
	value = 250,
	suffix = " st",
	callback = function(v) cfg.silent.maxDist = v end,
})

-- ---------------------------- HITBOX ----------------------------

local hbTab = window:CreateTab({ name = "Hitbox" })
hbTab:CreateSection({ name = "Expander" })

local function restartHitbox()
	Hitbox:reset()
end

hbTab:CreateToggle({
	name = "Hitbox expander",
	value = false,
	callback = function(v)
		cfg.hitbox.enabled = v
		if not v then restartHitbox() end
	end,
})

hbTab:CreateDropdown({
	name = "Qué agrandar",
	options = { "Auto", "Head", "HumanoidRootPart", "Torso", "Limbs", "Todo", "Nombre" },
	value = "Auto",
	callback = function(c)
		cfg.hitbox.mode = c
		restartHitbox()
	end,
})

hbTab:CreateInput({
	name = "Part por nombre (modo Nombre)",
	value = "",
	placeholder = "HumanoidRootPart",
	callback = function(text)
		cfg.hitbox.partName = text
		if cfg.hitbox.mode == "Nombre" then restartHitbox() end
	end,
})

hbTab:CreateSlider({
	name = "Multiplicador",
	range = { 1, 8 },
	increment = 0.1,
	value = 1.6,
	suffix = "x",
	callback = function(v)
		cfg.hitbox.multiplier = v
		if cfg.hitbox.enabled then restartHitbox() end
	end,
})

hbTab:CreateToggle({
	name = "Quitar colisión",
	value = true, callback = function(v) cfg.hitbox.noCollide = v end,
})
hbTab:CreateToggle({
	name = "Mostrar cajas",
	value = false,
	callback = function(v)
		cfg.hitbox.visual = v
		if not v then Hitbox:clearVisual() end
	end,
})
hbTab:CreateToggle({
	name = "Incluir compañeros",
	value = false, callback = function(v) cfg.hitbox.teammates = v end,
})

hbTab:CreateButton({
	name = "Listar parts de los jugadores",
	callback = function()
		local names = Hitbox:partNames()
		if #names == 0 then
			notify("Sin jugadores", "No hay objetivos con personaje cargado.", 6)
			return
		end
		notify("Parts disponibles (" .. #names .. ")", table.concat(names, ", "), 12)
	end,
})

hbTab:CreateButton({
	name = "Probar si el juego revierte el Size",
	callback = function()
		local ok, msg = Hitbox:diagnose()
		notify(ok and "Diagnóstico de hitbox" or "Diagnóstico falló", msg, 10)
	end,
})

ui.hbStats = hbTab:CreateText({ name = "Estado", text = "builds 0 · escrituras 0/s" })

-- ---------------------------- MOVILIDAD ----------------------------

local mvTab = window:CreateTab({ name = "Movilidad" })
mvTab:CreateSection({ name = "Humanoide" })

mvTab:CreateToggle({
	name = "Velocidad",
	value = false,
	callback = function(v)
		cfg.move.walk = v
		Move:apply()
	end,
})
mvTab:CreateSlider({
	name = "WalkSpeed",
	range = { 16, 300 },
	increment = 1,
	value = 32,
	callback = function(v)
		cfg.move.walkSpeed = v
		if cfg.move.walk then Move:apply() end
	end,
})
mvTab:CreateToggle({
	name = "Salto",
	value = false,
	callback = function(v)
		cfg.move.jump = v
		Move:apply()
	end,
})
mvTab:CreateSlider({
	name = "JumpPower",
	range = { 50, 300 },
	increment = 5,
	value = 70,
	callback = function(v)
		cfg.move.jumpPower = v
		if cfg.move.jump then Move:apply() end
	end,
})

mvTab:CreateSection({ name = "Noclip / fly" })
mvTab:CreateToggle({
	name = "Noclip",
	value = false,
	callback = function(v)
		cfg.move.noclip = v
		if v then Move:installNoclip() end
	end,
})
mvTab:CreateToggle({
	name = "Fly (WASD, Space/Ctrl)",
	value = false,
	callback = function(v)
		cfg.move.fly = v
		if not v then
			local hum = myHum()
			if hum then pcall(function() hum.PlatformStand = false end) end
		end
	end,
})
mvTab:CreateSlider({
	name = "Velocidad de vuelo",
	range = { 10, 300 },
	increment = 5,
	value = 60,
	callback = function(v) cfg.move.flySpeed = v end,
})

-- ---------------------------- CONFIG ----------------------------

local cfgTab = window:CreateTab({ name = "Config" })
cfgTab:CreateSection({ name = "Teclas" })

cfgTab:CreateKeybind({
	name = "ESP on/off",
	value = Enum.KeyCode.RightShift,
	callback = function() espToggle:Set(not cfg.esp.enabled) end,
})

cfgTab:CreateSection({ name = "Sesión" })

cfgTab:CreateDropdown({
	name = "Tema",
	options = { "cobalt", "default", "ember", "amethyst", "frost", "rose" },
	value = cfg.ui.theme,
	callback = function(c) window:ChangeTheme(c) end,
})

cfgTab:CreateButton({
	name = "Desactivar y cerrar",
	callback = function()
		if genv.VANTA_COMBAT then genv.VANTA_COMBAT.destroy() end
	end,
})

-- =====================================================================
-- Runtime
-- =====================================================================

ESP:mount()

local conns = {}

local function track(conn)
	conns[#conns + 1] = conn
	return conn
end

local lastEntity = 0
local lastUi = 0
local lastZone = 0
local lastMove = 0
local lastHbStats = 0
local hbWrites = 0

local function zoneRows()
	local list = Entities:enemies()
	if cfg.tp.rangeMax > 0 then
		local f = {}
		for i = 1, #list do
			if list[i].dist <= cfg.tp.rangeMax then f[#f + 1] = list[i] end
		end
		list = f
	end
	local rows = {}

	for i = 1, math.min(#list, 8) do
		local t = list[i]
		local sp = t.speedMeasured or t.speed
		local tag = t.kind == "npc" and "NPC" or (t.moving and "mov" or "quieto")
		rows[#rows + 1] = string.format("%d. %s · %s · %d st/s · %s",
			i, t.name, string.format("%d st", math.floor(t.dist)),
			math.floor(sp + 0.5), tag)
	end
	if #rows == 0 then
		rows[1] = "sin objetivos vivos"
	end
	-- health / estado de seguimiento
	local extra = {}
	if Zone.followKey then
		local t = Entities:get(Zone.followKey)
		extra[#extra + 1] = "siguiendo: " .. (t and t.name or "(perdido)")
	end
	if Zone.lastError then
		extra[#extra + 1] = "último TP falló: " .. Zone.lastError:sub(1, 80)
	elseif Zone.lastMethod then
		extra[#extra + 1] = "TP ok vía " .. Zone.lastMethod
	end
	if Zone.pendingVerify then
		extra[#extra + 1] = "verificando TP…"
	end
	if cfg.tp.autoFollow then
		extra[#extra + 1] = "auto-TP activo · " .. tostring(Zone.count) .. " en rango"
	end
	if #extra > 0 then
		rows[#rows + 1] = ""
		for i = 1, #extra do rows[#rows + 1] = extra[i] end
	end
	return rows, list
end

local function refreshZoneUi()
	local rows, list = zoneRows()
	pcall(function() ui.zoneText:Set(table.concat(rows, "\n")) end)

	-- nombres únicos, en el orden de la lista viva
	local seen, names = {}, {}
	for i = 1, #list do
		local n = list[i].name
		if not seen[n] then
			seen[n] = true
			names[#names + 1] = n
		end
	end
	if #names == 0 then names[1] = "(sin objetivos)" end

	local sig = table.concat(names, "\1")
	if sig ~= ui.lastSig then
		ui.lastSig = sig
		pcall(function() ui.zoneDrop:Set(names[1]) end)
		ui.picked = names[1]
	end
end

-- bucle principal: 20 Hz de entidades, render por frame
task.spawn(function()
	while true do
		task.wait(0.05)
		local now = os.clock()

		if now - lastEntity > 0.05 then
			lastEntity = now
			pcall(function() Entities:update() end)
		end

		pcall(function() Zone:update() end)
		pcall(function() Hitbox:tick() end)
		pcall(function() Move:apply() end)

		if now - lastZone > 0.2 then
			lastZone = now
			pcall(refreshZoneUi)
		end

		if now - lastHbStats > 1 then
			lastHbStats = now
			local rate = Hitbox.writes - hbWrites
			hbWrites = Hitbox.writes
			pcall(function()
				ui.hbStats:Set(string.format("builds %d · escrituras %d/s%s",
					Hitbox.builds, rate,
					rate > 10 and " · el juego revierte el Size" or ""))
			end)
		end

		if now - lastMove > 1 then
			lastMove = now
			-- antikaída se mide contra la altura actual
			local hrp = myHrp()
			if hrp then Zone.fallBase = Zone.fallBase or hrp.Position.Y end
		end
	end
end)

local lastFrame = os.clock()
track(RunService.RenderStepped:Connect(function(stepDt)
	local now = os.clock()
	local dt = now - lastFrame
	lastFrame = now
	-- dt por reloj (os.clock) o por el argumento del motor; si ninguno sirve,
	-- un frame a 60 Hz. Un dt de 0 congela el suavizado y el aim no llega.
	if dt <= 0 or dt > 0.5 then dt = stepDt end
	if type(dt) ~= "number" or dt <= 0 or dt > 0.5 then dt = 1 / 60 end

	pcall(function() Aim:tick(dt) end)
	pcall(function() Move:flyTick(dt) end)
	pcall(function() ESP:render() end)
end))

-- entrada para el aim por tecla
task.spawn(function()
	local uis = game:GetService("UserInputService")
	local aimKey = Enum.KeyCode.Q
	local bind
	bind = uis.InputBegan:Connect(function(input, gp)
		if gp then return end
		if input.KeyCode == aimKey then Aim.held = true end
	end)
	track(bind)
	local stop
	stop = uis.InputEnded:Connect(function(input)
		if input.KeyCode == aimKey then Aim.held = false end
	end)
	track(stop)
end)

track(Players.PlayerRemoving:Connect(function(plr)
	pcall(function()
		Hitbox:restore(plr.Character)
	end)
	for key, o in pairs(ESP.objs) do
		if key == plr then
			for _, v in pairs(o) do pcall(function() v:Destroy() end) end
			ESP.objs[key] = nil
		end
	end
	if Zone.followKey == plr then Zone.followKey = nil end
end))

genv.VANTA_COMBAT = {
	version = "1.0",
	config = cfg,          -- todo el estado vivo, leible y escribible
	entities = Entities,
	zone = Zone,
	esp = ESP,
	hitbox = Hitbox,
	silent = Silent,
	aim = Aim,
	tp = function(nameOrIndex)
		local list = Entities:enemies()
		local t = list[nameOrIndex]
		if not t and type(nameOrIndex) == "string" then
			for i = 1, #list do
				if list[i].name == nameOrIndex then t = list[i] break end
			end
		end
		return Zone:teleportTo(t)
	end,
	list = function()
		local out = {}
		for i, t in ipairs(Entities:enemies()) do
			out[i] = string.format("%d. %s · %d st · %d st/s · %s", i, t.name,
				math.floor(t.dist), math.floor((t.speedMeasured or t.speed) + 0.5), t.state)
		end
		return out
	end,
	follow = function(name)
		for _, t in ipairs(Entities:enemies()) do
			if t.name == name then
				Zone.followKey = t.key
				cfg.tp.follow = true
				return true
			end
		end
		return false
	end,
	destroy = function()
		cfg.esp.enabled = false
		cfg.aim.enabled = false
		cfg.silent.enabled = false
		cfg.hitbox.enabled = false
		cfg.tp.follow = false
		cfg.tp.cycle = false
		cfg.move.fly = false
		cfg.move.noclip = false
		for i = 1, #conns do pcall(function() conns[i]:Disconnect() end) end
		Hitbox:reset()
		ESP:destroy()
		local hum = myHum()
		if hum then
			pcall(function()
				hum.PlatformStand = false
				if Move.saved.walk then hum.WalkSpeed = Move.saved.walk end
				if Move.saved.jump then hum.JumpPower = Move.saved.jump end
			end)
		end
		if window and not window.unloaded then
			pcall(function() window:Unload() end)
		end
		genv.VANTA_COMBAT = nil
	end,
}

notify("vanta · combat",
	string.format("entidades %d · ESP RightShift · zona TP activa", #Entities.list), 7)
