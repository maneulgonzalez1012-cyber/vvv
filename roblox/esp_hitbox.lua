--[[
	ESP + Hitbox expander — para Roblox.
	Generado por tools/build_esp.py — NO EDITAR A MANO.
	Fuente: src/ESP/ (10 módulos)

	Cargar:
		local ESP = loadstring(game:HttpGet("<URL>/roblox/esp_hitbox.lua"))()

	Autostart activo. getgenv().ESP_AUTOSTART = false lo desactiva.
	La GUI es Rayfield Gen2 (examples/esp_rayfield.lua): este
	artefacto no trae panel propio.
]]

local __esp_modules = {}
local __esp_cache = {}

local function __esp_require(key)
	local cached = __esp_cache[key]
	if cached ~= nil then
		return cached
	end
	local factory = __esp_modules[key]
	if not factory then
		error("[ESP] módulo inexistente: " .. tostring(key), 2)
	end
	local result = factory()
	__esp_cache[key] = result
	return result
end

-- =====================================================
-- Config
-- =====================================================
__esp_modules["Config"] = function()
--[[
	ESP.Config — valores por defecto y validación.

	Todo lo que dependa del juego, del executor o del build vive acá.
	La lógica (ESP, Hitbox) nunca escribe un valor por defecto en su
	propio código: siempre pasa por esta tabla.

	Rutas: "esp.boxStyle", "hitbox.scale", "keys.esp".
]]

local Config = {}

--[[
	Valores por defecto.

	hitbox.scope:
		"Local"   -> agranda las partes de TU personaje. El cliente es dueño
		             del character, así que el cambio REPLICA al servidor:
		             pasás a ser un blanco más fácil de acertar.
		"Enemies" -> agranda las partes de los OTROS jugadores SOLO en tu
		             cliente (no replica al server). Sirve en juegos con hit
		             detection del lado del cliente.
		"All"     -> las dos cosas.

	hitbox.partMode:
		"Root"    -> solo HumanoidRootPart.
		"Body"    -> raíz + torso + cabeza + extremidades.
		"Custom"  -> decide cada grupo con useRoot/useHead/useTorso/useLimb.

	esp.renderMode:
		"Auto"    -> Drawing si el executor lo expone, si no GUI (Frames).
		"Drawing" -> fuerza la librería Drawing del executor.
		"Gui"     -> fuerza overlays con instancias de Roblox (sin Drawing).
]]
Config.DEFAULTS = {
	esp = {
		enabled = true,
		renderMode = "Auto",
		boxStyle = "Full",
		boxColor = Color3.fromRGB(255, 255, 255),
		cornerSize = 12,
		thickness = 1,
		maxDistance = 400,
		maxFOV = 0,
		teamCheck = false,
		showName = true,
		showDistance = true,
		showHealth = true,
		showTracer = false,
		tracerColor = Color3.fromRGB(255, 255, 255),
		showTool = false,
		showPing = false,
		outlineText = true,

		-- esqueleto
		bones = false,
		boneColor = Color3.fromRGB(255, 255, 255),

		-- chams: Highlight de Roblox, se ve a través de las paredes
		chams = false,
		chamsColor = Color3.fromRGB(255, 90, 90),
		chamsTransparency = 0.65,
		chamsOutline = true,
		chamsOutlineColor = Color3.fromRGB(255, 255, 255),
		chamsOutlineTransparency = 0.15,

		-- indicador fuera de pantalla
		offscreen = false,
		offscreenColor = Color3.fromRGB(255, 200, 60),

		-- círculo de FOV
		fovCircle = false,
		fovCircleColor = Color3.fromRGB(255, 255, 255),

		-- punto en la cabeza
		headDot = false,
		headDotSize = 3,
		headDotColor = Color3.fromRGB(255, 80, 80),

		-- objetos tirados en el mundo (tools sueltos)
		items = false,
		itemsMaxDistance = 250,
		itemColor = Color3.fromRGB(120, 220, 255),

		-- línea que arranca en los pies del objetivo
		snapLine = false,

		-- check de visibilidad
		visibleCheck = false,
		visibleColor = Color3.fromRGB(90, 255, 130),
		hiddenColor = Color3.fromRGB(255, 90, 90),
		nameColor = Color3.fromRGB(255, 255, 255),
		distanceColor = Color3.fromRGB(190, 190, 190),
	},

	hitbox = {
		enabled = false,
		scope = "Enemies",
		partMode = "Root",
		scale = 4,

		-- grupos (solo se usan con partMode = "Custom")
		useRoot = true,
		useHead = true,
		useTorso = true,
		useLimb = true,

		-- multiplicadores extra por grupo
		headBoost = 1,
		torsoBoost = 1,
		limbBoost = 1,

		-- 0 = instantáneo, 0.9 = interpolación lenta
		smooth = 0,

		invisible = true,
		hideBody = false,
		keepCollision = true,

		-- hitbox anclada a la cámara
		cameraHitbox = false,
		cameraHitboxSize = 8,
		cameraHitboxOffset = 0,

		-- hitbox en el punto de mira (sigue la cámara a distancia fija)
		lookHitbox = false,
		lookHitboxSize = 4,
		lookHitboxDistance = 30,
	},

	keys = {
		esp = Enum.KeyCode.F,
		hitbox = Enum.KeyCode.G,
		panel = Enum.KeyCode.RightShift,
	},
}

--[[
	Datos que dependen del juego. Todo lo que no se haya verificado queda
	marcado como "Unknown": no se inventa ni se da por hecho.
]]
Config.GAME = {
	gameName = "Unknown",
	-- "Client" | "Server" | "Unknown" — quién decide el impacto de un disparo.
	hitAuthority = "Unknown",
}

Config.VALID = {
	boxStyle = { "Full", "Corners" },
	scope = { "Local", "Enemies", "All" },
	partMode = { "Root", "Body", "Custom" },
	renderMode = { "Auto", "Drawing", "Gui" },
}

--[[
	¿El valor es un tipo de Roblox (Color3, EnumItem, Vector3...)?

	Esos valores se copian por referencia: son inmutables en la práctica
	y clonarlos a mano perdería el tipo (un Color3 clonado deja de ser
	un Color3).

	En Roblox `typeof` los distingue sin problema. En los mocks de
	prueba no existe `typeof`, así que se cae al chequeo por forma:
	metatable (Color3, Vector3, CFrame) o Name+Value (EnumItem).
]]
local function isRobloxValue(value)
	if type(value) ~= "table" then
		return false
	end

	if type(typeof) == "function" then
		local ok, kind = pcall(typeof, value)
		if ok and kind ~= nil then
			return kind ~= "table"
		end
	end

	-- Color3, Vector3, CFrame: tienen metatable
	if getmetatable(value) ~= nil then
		return true
	end

	-- EnumItem: en Roblox es userdata, en los mocks es una tabla con
	-- Name. Ninguna tabla de configuración tiene un campo Name, así que
	-- la regla es segura y mantiene la identidad de las teclas.
	if type(value.Name) == "string" and value.Value ~= nil then
		return true
	end

	return false
end

--[[
	Copia profunda de la configuración.

	Las sub-tablas (esp, hitbox, keys) se clonan a mano para no depender
	de deepcopy de Luau. Los valores de Roblox (Color3, EnumItem) se
	copian por referencia: son inmutables en la práctica y clonarlos
	perdería el tipo.
]]
function Config.clone(value)
	if type(value) ~= "table" then
		return value
	end
	if isRobloxValue(value) then
		return value
	end
	local out = {}
	for k, v in pairs(value) do
		out[k] = Config.clone(v)
	end
	return out
end

--[[
	Lee una ruta con puntos: Config.get(cfg, "esp.maxDistance").
	Devuelve nil si la ruta no existe.
]]
function Config.get(root, path)
	local node = root
	for part in string.gmatch(path, "[^%.]+") do
		if type(node) ~= "table" then
			return nil
		end
		node = node[part]
		if node == nil then
			return nil
		end
	end
	return node
end

--[[
	¿La ruta existe en DEFAULTS?

	Las rutas se validan contra la forma de la configuración: si una
	ruta no existe, escribir en ella crearía una clave fantasma que
	nadie lee (y que ni siquiera se puede guardar bien).
]]
function Config.exists(path)
	local node = Config.DEFAULTS
	for part in string.gmatch(path, "[^%.]+") do
		if type(node) ~= "table" then
			return false
		end
		local ok, value = pcall(function()
			return node[part]
		end)
		if not ok or value == nil then
			return false
		end
		node = value
	end
	return true
end

--[[
	Escribe una ruta con puntos. Devuelve true si se escribió.

	Las rutas que no existen en DEFAULTS se rechazan: una configuración
	con claves inventadas rompe la validación y la persistencia.
]]
function Config.set(root, path, value)
	local parts = {}
	for part in string.gmatch(path, "[^%.]+") do
		table.insert(parts, part)
	end
	if #parts == 0 then
		return false
	end
	if not Config.exists(path) then
		return false
	end
	local node = root
	for i = 1, #parts - 1 do
		local key = parts[i]
		if type(node[key]) ~= "table" then
			return false
		end
		node = node[key]
	end
	node[parts[#parts]] = value
	return true
end

local function clampNumber(value, minValue, maxValue, fallback)
	local n = tonumber(value)
	if n == nil then
		return fallback
	end
	if n < minValue then
		return minValue
	end
	if n > maxValue then
		return maxValue
	end
	return n
end

--[[
	Valida y normaliza una configuración completa.

	Devuelve la tabla normalizada y una lista de correcciones aplicadas
	("hitbox.scale fuera de rango -> 4"), para poder avisar en consola sin
	mentir sobre lo que se cambió.
]]
function Config.validate(cfg)
	local fixes = {}

	local function fixNumber(path, minValue, maxValue, fallback)
		local value = Config.get(cfg, path)
		-- sin fallback, un valor que no es número (un archivo de config
		-- editado a mano, por ejemplo) queda como está y rompe el motor
		local normalized = clampNumber(value, minValue, maxValue, fallback)
		if normalized ~= value then
			Config.set(cfg, path, normalized)
			local reason = "fuera de rango"
			if tonumber(value) == nil then
				reason = "no es un numero"
			end
			table.insert(fixes, path .. " " .. reason .. " -> " .. tostring(normalized))
		end
	end

	local function fixEnum(path, allowed)
		local value = Config.get(cfg, path)
		for _, option in ipairs(allowed) do
			if value == option then
				return
			end
		end
		Config.set(cfg, path, allowed[1])
		table.insert(fixes, path .. " invalido -> " .. tostring(allowed[1]))
	end

	local function fixBoolean(path)
		local value = Config.get(cfg, path)
		if value ~= true and value ~= false then
			Config.set(cfg, path, false)
			table.insert(fixes, path .. " no es booleano -> false")
		end
	end

	fixNumber("esp.maxDistance", 0, 5000, 400)
	fixNumber("esp.maxFOV", 0, 2000, 0)
	fixNumber("esp.thickness", 1, 6, 1)
	fixNumber("esp.cornerSize", 2, 80, 12)
	fixNumber("esp.headDotSize", 1, 30, 3)
	fixNumber("esp.chamsTransparency", 0, 1, 0.65)
	fixNumber("esp.chamsOutlineTransparency", 0, 1, 0.15)
	fixNumber("esp.itemsMaxDistance", 0, 2000, 250)

	fixNumber("hitbox.scale", 0.25, 20, 4)
	fixNumber("hitbox.headBoost", 0.25, 10, 1)
	fixNumber("hitbox.torsoBoost", 0.25, 10, 1)
	fixNumber("hitbox.limbBoost", 0.25, 10, 1)
	fixNumber("hitbox.smooth", 0, 0.95, 0)
	fixNumber("hitbox.cameraHitboxSize", 1, 100, 8)
	fixNumber("hitbox.cameraHitboxOffset", -50, 50, 0)
	fixNumber("hitbox.lookHitboxSize", 0.5, 50, 4)
	fixNumber("hitbox.lookHitboxDistance", 1, 500, 30)

	fixEnum("esp.boxStyle", Config.VALID.boxStyle)
	fixEnum("esp.renderMode", Config.VALID.renderMode)
	fixEnum("hitbox.scope", Config.VALID.scope)
	fixEnum("hitbox.partMode", Config.VALID.partMode)

	fixBoolean("esp.enabled")
	fixBoolean("esp.bones")
	fixBoolean("esp.chams")
	fixBoolean("esp.chamsOutline")
	fixBoolean("esp.offscreen")
	fixBoolean("esp.fovCircle")
	fixBoolean("esp.headDot")
	fixBoolean("esp.items")
	fixBoolean("esp.snapLine")
	fixBoolean("esp.showName")
	fixBoolean("esp.showDistance")
	fixBoolean("esp.showHealth")
	fixBoolean("esp.showTracer")
	fixBoolean("esp.showTool")
	fixBoolean("esp.showPing")
	fixBoolean("esp.teamCheck")
	fixBoolean("esp.visibleCheck")
	fixBoolean("esp.outlineText")

	fixBoolean("hitbox.enabled")
	fixBoolean("hitbox.useRoot")
	fixBoolean("hitbox.useHead")
	fixBoolean("hitbox.useTorso")
	fixBoolean("hitbox.useLimb")
	fixBoolean("hitbox.invisible")
	fixBoolean("hitbox.hideBody")
	fixBoolean("hitbox.keepCollision")
	fixBoolean("hitbox.cameraHitbox")
	fixBoolean("hitbox.lookHitbox")

	return cfg, fixes
end

--[[
	Construye una configuración nueva desde DEFAULTS y la valida.
]]
function Config.new()
	local cfg = Config.clone(Config.DEFAULTS)
	local _, fixes = Config.validate(cfg)
	return cfg, fixes
end

return Config
end

-- =====================================================
-- Util
-- =====================================================
__esp_modules["Util"] = function()
--[[
	ESP.Util — matemática de proyección y helpers de escena.

	La proyección NO usa WorldToViewportPoint: se hace a mano con la matriz
	de la cámara para poder manejar esquinas que quedan detrás del near
	plane (un box que atraviesa la cámara se dibuja recortado, no saltando
	al lado contrario de la pantalla).

	Todo lo que devuelve son números o Vector3: nada de instancias, para
	poder testearlo sin Roblox.
]]

local Util = {}

function Util.clamp(value, minValue, maxValue)
	if value < minValue then
		return minValue
	end
	if value > maxValue then
		return maxValue
	end
	return value
end

function Util.round(value)
	if value >= 0 then
		return math.floor(value + 0.5)
	end
	return -math.floor(-value + 0.5)
end

--[[
	Proyecta un punto del mundo a píxeles de viewport.

	Devuelve x, y, depth, inFront.
	depth es la distancia a lo largo del eje forward de la cámara.
	inFront es false si el punto quedó detrás del near plane.
]]
function Util.project(camera, world)
	local relative = camera.CFrame:Inverse() * world
	local depth = -relative.Z

	local viewport = camera.ViewportSize
	local focal = (viewport.Y * 0.5) / math.tan(math.rad(camera.FieldOfView) * 0.5)

	-- las esquinas detrás de la cámara se proyectan con una profundidad
	-- mínima: el box queda gigante y después se recorta al viewport.
	local safeDepth = depth
	if safeDepth < 0.05 then
		safeDepth = 0.05
	end

	local x = viewport.X * 0.5 + (relative.X * focal) / safeDepth
	local y = viewport.Y * 0.5 - (relative.Y * focal) / safeDepth

	return x, y, depth, depth > 0.001
end

--[[
	AABB en espacio mundo de una BasePart (caja orientada, no AABB local).
]]
function Util.partBounds(part)
	local cframe = part.CFrame
	local half = part.Size * 0.5
	local axisX = cframe.RightVector * half.X
	local axisY = cframe.UpVector * half.Y
	local axisZ = cframe.LookVector * half.Z

	local extent = Vector3.new(
		math.abs(axisX.X) + math.abs(axisY.X) + math.abs(axisZ.X),
		math.abs(axisX.Y) + math.abs(axisY.Y) + math.abs(axisZ.Y),
		math.abs(axisX.Z) + math.abs(axisY.Z) + math.abs(axisZ.Z)
	)

	local position = cframe.Position
	return position - extent, position + extent
end

--[[
	AABB del personaje: unión de las BaseParts que son hijas directas del
	Model. Los accessories no se cuelan (una gorra gigante deformaría el
	box).
]]
function Util.characterBounds(character)
	local minPosition = nil
	local maxPosition = nil

	for _, child in ipairs(character:GetChildren()) do
		if child:IsA("BasePart") then
			local partMin, partMax = Util.partBounds(child)
			if minPosition == nil then
				minPosition = partMin
				maxPosition = partMax
			else
				minPosition = Vector3.new(
					math.min(minPosition.X, partMin.X),
					math.min(minPosition.Y, partMin.Y),
					math.min(minPosition.Z, partMin.Z)
				)
				maxPosition = Vector3.new(
					math.max(maxPosition.X, partMax.X),
					math.max(maxPosition.Y, partMax.Y),
					math.max(maxPosition.Z, partMax.Z)
				)
			end
		end
	end

	return minPosition, maxPosition
end

--[[
	Proyecta un AABB del mundo a un rectángulo de pantalla.

	Devuelve rect, depth, inFront donde rect = { x, y, w, h }.
	Si el centro del box está detrás de la cámara, inFront = false y el
	rect se descarta del lado del render.
]]
function Util.projectBounds(camera, minPosition, maxPosition)
	local minX = nil
	local minY = nil
	local maxX = nil
	local maxY = nil

	local function include(x, y)
		if minX == nil or x < minX then
			minX = x
		end
		if maxX == nil or x > maxX then
			maxX = x
		end
		if minY == nil or y < minY then
			minY = y
		end
		if maxY == nil or y > maxY then
			maxY = y
		end
	end

	for _, sx in ipairs({ -1, 1 }) do
		for _, sy in ipairs({ -1, 1 }) do
			for _, sz in ipairs({ -1, 1 }) do
				local corner = Vector3.new(
					sx > 0 and maxPosition.X or minPosition.X,
					sy > 0 and maxPosition.Y or minPosition.Y,
					sz > 0 and maxPosition.Z or minPosition.Z
				)
				local x, y = Util.project(camera, corner)
				include(x, y)
			end
		end
	end

	local center = (minPosition + maxPosition) * 0.5
	local _, _, _, inFront = Util.project(camera, center)

	local rect = {
		x = minX,
		y = minY,
		w = maxX - minX,
		h = maxY - minY,
	}

	return rect, inFront
end

--[[
	¿El rectángulo toca el viewport? Sirve para no dibujar cajas que
	están totalmente fuera de pantalla.
]]
function Util.rectVisible(rect, viewport)
	if rect.w <= 0 or rect.h <= 0 then
		return false
	end
	if rect.x > viewport.X or rect.y > viewport.Y then
		return false
	end
	if rect.x + rect.w < 0 or rect.y + rect.h < 0 then
		return false
	end
	return true
end

--[[
	¿Mismo equipo? Los jugadores Neutral no cuentan como compañeros: en
	mostrar todos los neutrales se ven.
]]
function Util.sameTeam(playerA, playerB)
	if not playerA.Team or not playerB.Team then
		return false
	end
	if playerA.Neutral or playerB.Neutral then
		return false
	end
	return playerA.Team == playerB.Team
end

--[[
	Etiqueta del jugador: nombre visible + @usuario.
]]
function Util.playerLabel(player)
	if player.DisplayName and player.DisplayName ~= "" then
		return string.format("%s (@%s)", player.DisplayName, player.Name)
	end
	return "@" .. tostring(player.Name)
end

--[[
	Fracción de vida (0..1). Un humanoide sin vida marcada cuenta como 0.
]]
function Util.healthFraction(humanoid)
	if not humanoid then
		return 0
	end
	local maxHealth = humanoid.MaxHealth
	if maxHealth == nil or maxHealth <= 0 then
		return 0
	end
	return Util.clamp(humanoid.Health / maxHealth, 0, 1)
end

--[[
	Color de vida: verde -> amarillo -> rojo.
]]
function Util.healthColor(fraction)
	if fraction > 0.6 then
		return Color3.fromRGB(90, 220, 120)
	end
	if fraction > 0.3 then
		return Color3.fromRGB(240, 200, 80)
	end
	return Color3.fromRGB(240, 90, 90)
end

--[[
	Nombre legible de una tecla.
]]
function Util.keyName(keyCode)
	if keyCode == nil then
		return "None"
	end
	if type(keyCode) == "string" then
		return keyCode
	end
	if keyCode.Name then
		return keyCode.Name
	end
	return tostring(keyCode)
end

--[[
	Convierte un texto de distancia a un string compacto.
]]
function Util.distanceText(studs)
	return string.format("%d studs", Util.round(studs))
end

--[[
	Distancia focal de la cámara en píxeles: sirve para traducir un radio
	en studs a píxeles a una distancia dada.
]]
function Util.focal(camera)
	local viewport = camera.ViewportSize
	return (viewport.Y * 0.5) / math.tan(math.rad(camera.FieldOfView) * 0.5)
end

--[[
	Ping del jugador en ms. La API no existe en todos los clientes, así
	que va con pcall y devuelve nil si no está.
]]
function Util.ping(player)
	local ok, value = pcall(function()
		return player:GetNetworkPing()
	end)
	if ok and type(value) == "number" then
		return Util.round(value)
	end
	return nil
end

--[[
	Nombre del equipo/equipo en la mano del personaje, o nil.
]]
function Util.toolName(character)
	if not character then
		return nil
	end
	for _, child in ipairs(character:GetChildren()) do
		if child:IsA("Tool") then
			return child.Name
		end
	end
	return nil
end

return Util
end

-- =====================================================
-- Bones
-- =====================================================
__esp_modules["Bones"] = function()
--[[
	ESP.Bones — esqueleto de los rigs de Roblox.

	No hay un "bone" en Roblox: el esqueleto son las partes del personaje y
	las líneas que las unen. Hay dos rigs estándar:

		R6  -> Head, Torso, Left/Right Arm, Left/Right Leg
		R15 -> Head, UpperTorso, LowerTorso, UpperArm/LowerArm/Hand,
		      UpperLeg/LowerLeg/Foot

	El módulo devuelve solo los pares que existen en el personaje, así que
	el mismo código sirve para rigs viejos, R15 y avatares custom.
]]

local Bones = {}

Bones.R6 = {
	{ "Head", "Torso" },
	{ "Torso", "Left Arm" },
	{ "Torso", "Right Arm" },
	{ "Torso", "Left Leg" },
	{ "Torso", "Right Leg" },
}

Bones.R15 = {
	{ "Head", "UpperTorso" },
	{ "UpperTorso", "LowerTorso" },
	{ "LowerTorso", "LeftUpperArm" },
	{ "LowerTorso", "RightUpperArm" },
	{ "LowerTorso", "LeftUpperLeg" },
	{ "LowerTorso", "RightUpperLeg" },
	{ "LeftUpperArm", "LeftLowerArm" },
	{ "LeftLowerArm", "LeftHand" },
	{ "RightUpperArm", "RightLowerArm" },
	{ "RightLowerArm", "RightHand" },
	{ "LeftUpperLeg", "LeftLowerLeg" },
	{ "LeftLowerLeg", "LeftFoot" },
	{ "RightUpperLeg", "RightLowerLeg" },
	{ "RightLowerLeg", "RightFoot" },
}

--[[
	¿El personaje usa R15?
]]
function Bones.isR15(character)
	return character ~= nil and character:FindFirstChild("UpperTorso") ~= nil
end

--[[
	Devuelve el mapa de links que corresponde al rig del personaje.
]]
function Bones.map(character)
	if Bones.isR15(character) then
		return Bones.R15
	end
	return Bones.R6
end

--[[
	Links reales del personaje: pares {parteA, parteB} que existen.

	Devuelve una tabla vacía si el personaje no tiene partes válidas.
]]
function Bones.links(character)
	local links = {}
	if not character then
		return links
	end

	for _, pair in ipairs(Bones.map(character)) do
		local from = character:FindFirstChild(pair[1])
		local to = character:FindFirstChild(pair[2])
		if from and to and from:IsA("BasePart") and to:IsA("BasePart") then
			table.insert(links, { from, to })
		end
	end

	return links
end

--[[
	Parte de la cabeza, o nil.
]]
function Bones.head(character)
	if not character then
		return nil
	end
	return character:FindFirstChild("Head")
end

return Bones
end

-- =====================================================
-- Chams
-- =====================================================
__esp_modules["Chams"] = function()
--[[
	ESP.Chams — resaltado de personajes a través de la geometría.

	Se apoya en la instancia Highlight de Roblox: no dibuja nada, le dice
	al motor que resalte el modelo. Con DepthMode = AlwaysOnTop el
	resaltado se ve a través de las paredes, que es justo lo que hace un
	chams.

	El Highlight se parentiza en el PlayerGui: si se deja en el workspace
	el motor lo trata como pieza del mundo y puede borrarlo.
]]

local Players = game:GetService("Players")

local Chams = {}
Chams.__index = Chams

local HIGHLIGHT_NAME = "VVV_Chams"

function Chams.new(ctx)
	local self = setmetatable({}, Chams)

	self.ctx = ctx
	self.config = ctx.config
	self.highlights = {} -- character -> Highlight

	return self
end

function Chams:parent()
	local player = Players.LocalPlayer
	if not player then
		return nil
	end
	local playerGui = player:FindFirstChildOfClass("PlayerGui")
	if not playerGui then
		playerGui = player:WaitForChild("PlayerGui")
	end
	return playerGui
end

--[[
	Devuelve el Highlight del personaje, creándolo si hace falta.
]]
function Chams:get(character)
	local highlight = self.highlights[character]
	if highlight and highlight.Parent then
		return highlight
	end

	local parent = self:parent()
	if not parent then
		return nil
	end

	highlight = Instance.new("Highlight")
	highlight.Name = HIGHLIGHT_NAME
	highlight.Adornee = character
	highlight.FillTransparency = 0.65
	highlight.OutlineTransparency = 0.15
	highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	highlight.Parent = parent

	self.highlights[character] = highlight
	return highlight
end

--[[
	Aplica la configuración a un personaje. Devuelve true si el chams
	quedó activo.
]]
function Chams:apply(character)
	local cfg = self.config.esp

	if not cfg.chams then
		self:remove(character)
		return false
	end

	local highlight = self:get(character)
	if not highlight then
		return false
	end

	highlight.Adornee = character
	highlight.FillColor = cfg.chamsColor
	highlight.FillTransparency = cfg.chamsTransparency
	highlight.OutlineColor = cfg.chamsOutlineColor
	highlight.OutlineTransparency = cfg.chamsOutline and cfg.chamsOutlineTransparency or 1
	highlight.Enabled = true
	return true
end

function Chams:remove(character)
	local highlight = self.highlights[character]
	if not highlight then
		return
	end
	if highlight.Parent then
		highlight:Destroy()
	end
	self.highlights[character] = nil
end

--[[
	Sincroniza los chams con la lista de personajes visibles.
]]
function Chams:sync(characters)
	local seen = {}

	for _, character in ipairs(characters) do
		seen[character] = true
		self:apply(character)
	end

	for character, _ in pairs(self.highlights) do
		if not seen[character] then
			self:remove(character)
		end
	end
end

function Chams:Stop()
	for character, _ in pairs(self.highlights) do
		self:remove(character)
	end
end

return Chams
end

-- =====================================================
-- Render
-- =====================================================
__esp_modules["Render"] = function()
--[[
	ESP.Render — dos backends de overlay y una interfaz común.

	Drawing : usa la librería del executor (Drawing.new). Es lo más barato
	          y lo que se ve en la mayoría de ESP.
	Gui     : dibuja todo con instancias de Roblox (Frames + UIStroke +
	          TextLabel) dentro de un ScreenGui. Sirve cuando el executor no
	          expone Drawing, o cuando se quiere evitar la librería.

	Ambos backends exponen la misma API por target:

		target:setBox(rect, color, thickness, style, cornerSize)
		target:setHealth(rect, color)
		target:setText(kind, text, position, color, size, centered, outline)
		target:setTracer(from, to, color, thickness)
		target:setCircle(kind, x, y, radius, color, thickness, filled)
		target:setLine(index, fromX, fromY, toX, toY, color, thickness)
		target:setLineCount(count)
		target:hideAll()
		target:destroy()

	rect = { x, y, w, h } en píxeles de viewport.
]]

local Players = game:GetService("Players")

local Render = {}
Render.__index = Render

--[[
	Cuántas líneas libres tiene cada target. Cubren el esqueleto (14 en
	R15), el indicador fuera de pantalla (3) y margen.
]]
local LINE_POOL = 24

-- kinds de texto y de círculo que existen en cada target
local TEXT_KINDS = { "name", "distance", "item", "offscreen" }
local CIRCLE_KINDS = { "head", "fov" }

-- forward declaration: los backends arman sus targets con decorate()
local decorate

--------------------------------------------------------------------------
-- backend Drawing
--------------------------------------------------------------------------

local DrawingBackend = {}
DrawingBackend.__index = DrawingBackend

local function makeDrawing(kind)
	if type(Drawing) ~= "table" or type(Drawing.new) ~= "function" then
		return nil
	end
	local ok, drawing = pcall(Drawing.new, kind)
	if not ok or not drawing then
		return nil
	end
	drawing.Visible = false
	drawing.ZIndex = 6
	return drawing
end

local function newDrawingTarget()
	local target = {}

	target.box = {}
	for _ = 1, 4 do
		table.insert(target.box, makeDrawing("Line"))
	end

	target.corners = {}
	for _ = 1, 8 do
		table.insert(target.corners, makeDrawing("Line"))
	end

	target.pool = {}
	for _ = 1, LINE_POOL do
		table.insert(target.pool, makeDrawing("Line"))
	end

	target.healthBg = makeDrawing("Square")
	target.health = makeDrawing("Square")
	target.tracer = makeDrawing("Line")

	target.circles = {}
	for _, kind in ipairs(CIRCLE_KINDS) do
		local circle = makeDrawing("Circle")
		if circle then
			circle.Filled = false
		end
		target.circles[kind] = circle
	end

	target.texts = {}
	for _, kind in ipairs(TEXT_KINDS) do
		local text = makeDrawing("Text")
		if text then
			text.Center = true
			text.Outline = true
			text.Size = Vector2.new(0, 13)
		end
		target.texts[kind] = text
	end

	if target.healthBg then
		target.healthBg.Filled = true
		target.healthBg.Color = Color3.fromRGB(0, 0, 0)
		target.healthBg.Transparency = 0.35
	end
	if target.health then
		target.health.Filled = true
	end

	return target
end

local function setLine(drawing, fromX, fromY, toX, toY, color, thickness)
	if not drawing then
		return
	end
	drawing.From = Vector2.new(fromX, fromY)
	drawing.To = Vector2.new(toX, toY)
	drawing.Color = color
	drawing.Thickness = thickness
	drawing.Visible = true
end

function DrawingBackend:newTarget()
	return decorate(newDrawingTarget(), "drawing")
end

function DrawingBackend:destroy()
	-- los drawings se borran uno por uno en target:destroy()
end

--------------------------------------------------------------------------
-- backend GUI (instancias de Roblox)
--------------------------------------------------------------------------

local GuiBackend = {}
GuiBackend.__index = GuiBackend

local function new(className, properties, parent)
	local instance = Instance.new(className)
	for key, value in pairs(properties or {}) do
		instance[key] = value
	end
	if parent then
		instance.Parent = parent
	end
	return instance
end

function GuiBackend.new()
	local self = setmetatable({}, GuiBackend)

	local player = Players.LocalPlayer
	local playerGui = player and player:FindFirstChildOfClass("PlayerGui")
	if not playerGui then
		playerGui = player and player:WaitForChild("PlayerGui")
	end

	self.gui = new("ScreenGui", {
		Name = "VVV_ESP_Overlay",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = 200,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, playerGui)

	self.counter = 0
	return self
end

function GuiBackend:newTarget()
	self.counter = self.counter + 1
	local root = new("Frame", {
		Name = "Target_" .. self.counter,
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(1, 1),
		Position = UDim2.fromOffset(0, 0),
		Active = false,
	}, self.gui)

	local target = { root = root }

	target.box = new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(1, 1),
		Position = UDim2.fromOffset(0, 0),
	}, root)
	target.boxStroke = new("UIStroke", {
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Thickness = 1,
		Color = Color3.fromRGB(255, 255, 255),
	}, target.box)

	target.corners = {}
	for i = 1, 8 do
		target.corners[i] = new("Frame", {
			BackgroundColor3 = Color3.fromRGB(255, 255, 255),
			BorderSizePixel = 0,
			Size = UDim2.fromOffset(1, 1),
			Position = UDim2.fromOffset(0, 0),
		}, root)
	end

	target.pool = {}
	for i = 1, LINE_POOL do
		target.pool[i] = new("Frame", {
			BackgroundColor3 = Color3.fromRGB(255, 255, 255),
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(1, 1),
			Position = UDim2.fromOffset(0, 0),
		}, root)
	end

	target.healthBg = new("Frame", {
		BackgroundColor3 = Color3.fromRGB(0, 0, 0),
		BackgroundTransparency = 0.35,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(1, 1),
	}, root)

	target.health = new("Frame", {
		BackgroundColor3 = Color3.fromRGB(90, 220, 120),
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(1, 1),
	}, root)

	target.circles = {}
	for _, kind in ipairs(CIRCLE_KINDS) do
		local circle = new("Frame", {
			BackgroundColor3 = Color3.fromRGB(255, 255, 255),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Size = UDim2.fromOffset(10, 10),
			Position = UDim2.fromOffset(0, 0),
		}, root)
		new("UICorner", { CornerRadius = UDim.new(1, 0) }, circle)
		local stroke = new("UIStroke", {
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Thickness = 1,
			Color = Color3.fromRGB(255, 255, 255),
			Transparency = 0,
		}, circle)
		target.circles[kind] = { frame = circle, stroke = stroke }
	end

	target.texts = {}
	for _, kind in ipairs(TEXT_KINDS) do
		target.texts[kind] = new("TextLabel", {
			BackgroundTransparency = 1,
			Font = Enum.Font.GothamMedium,
			TextSize = 13,
			TextColor3 = Color3.fromRGB(255, 255, 255),
			TextStrokeTransparency = 0.6,
			TextStrokeColor3 = Color3.fromRGB(0, 0, 0),
			TextXAlignment = Enum.TextXAlignment.Center,
			Size = UDim2.fromOffset(240, 16),
			Position = UDim2.fromOffset(-120, 0),
		}, root)
	end

	target.tracer = new("Frame", {
		BackgroundColor3 = Color3.fromRGB(255, 255, 255),
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(1, 1),
		Position = UDim2.fromOffset(0, 0),
	}, root)

	return decorate(target, "gui")
end

function GuiBackend:destroy()
	if self.gui then
		self.gui:Destroy()
		self.gui = nil
	end
end

--------------------------------------------------------------------------
-- aplicación por backend
--------------------------------------------------------------------------

local function applyBoxToDrawing(target, rect, color, thickness, style, cornerSize)
	local x, y, w, h = rect.x, rect.y, rect.w, rect.h

	for _, drawing in ipairs(target.box) do
		drawing.Visible = false
	end
	for _, drawing in ipairs(target.corners) do
		drawing.Visible = false
	end

	if style == "Corners" then
		local length = math.min(cornerSize, math.floor(math.min(w, h) / 2))
		local points = {
			{ x, y, x + length, y },
			{ x, y + length, x, y },
			{ x + w, y, x + w - length, y },
			{ x + w, y, x + w, y + length },
			{ x, y + h, x + length, y + h },
			{ x, y + h - length, x, y + h },
			{ x + w, y + h, x + w - length, y + h },
			{ x + w, y + h - length, x + w, y + h },
		}
		for index, point in ipairs(points) do
			setLine(target.corners[index], point[1], point[2], point[3], point[4], color, thickness)
		end
		return
	end

	setLine(target.box[1], x, y, x + w, y, color, thickness)
	setLine(target.box[2], x + w, y, x + w, y + h, color, thickness)
	setLine(target.box[3], x + w, y + h, x, y + h, color, thickness)
	setLine(target.box[4], x, y + h, x, y, color, thickness)
end

local function applyBoxToGui(target, rect, color, thickness, style, cornerSize)
	local x, y, w, h = rect.x, rect.y, rect.w, rect.h

	if style == "Corners" then
		target.box.Visible = false
		target.boxStroke.Transparency = 1
		local length = math.min(cornerSize, math.floor(math.min(w, h) / 2))
		local points = {
			{ x, y, length, 1 },
			{ x, y, 1, length },
			{ x + w - length, y, length, 1 },
			{ x + w, y, 1, length },
			{ x, y + h - 1, length, 1 },
			{ x, y + h - length, 1, length },
			{ x + w - length, y + h - 1, length, 1 },
			{ x + w, y + h - length, 1, length },
		}
		for index, point in ipairs(points) do
			local frame = target.corners[index]
			frame.BackgroundColor3 = color
			frame.Position = UDim2.fromOffset(point[1], point[2])
			frame.Size = UDim2.fromOffset(point[3], point[4])
			frame.Visible = true
		end
		return
	end

	for _, frame in ipairs(target.corners) do
		frame.Visible = false
	end
	target.box.Visible = true
	target.boxStroke.Transparency = 0
	target.boxStroke.Color = color
	target.boxStroke.Thickness = thickness
	target.box.Position = UDim2.fromOffset(x, y)
	target.box.Size = UDim2.fromOffset(w, h)
end

local function applyHealthToDrawing(target, rect, color)
	if target.healthBg then
		target.healthBg.Size = Vector2.new(rect.w, rect.h)
		target.healthBg.Position = Vector2.new(rect.x, rect.y)
		target.healthBg.Visible = true
	end
	if target.health then
		target.health.Size = Vector2.new(rect.w, rect.h)
		target.health.Position = Vector2.new(rect.x, rect.y)
		target.health.Color = color
		target.health.Visible = true
	end
end

local function applyHealthToGui(target, rect, color)
	target.healthBg.Position = UDim2.fromOffset(rect.x, rect.y)
	target.healthBg.Size = UDim2.fromOffset(rect.w, rect.h)
	target.healthBg.Visible = true
	target.health.Position = UDim2.fromOffset(rect.x, rect.y)
	target.health.Size = UDim2.fromOffset(rect.w, rect.h)
	target.health.BackgroundColor3 = color
	target.health.Visible = true
end

local function applyTextToDrawing(target, kind, text, position, color, size, centered, outline)
	local drawing = target.texts[kind]
	if not drawing then
		return
	end
	drawing.Text = text
	drawing.Color = color
	drawing.Size = Vector2.new(0, size)
	drawing.Center = centered and true or false
	drawing.Outline = outline and true or false
	drawing.Position = Vector2.new(position.X, position.Y)
	drawing.Visible = true
end

local function applyTextToGui(target, kind, text, position, color, size, centered, outline)
	local label = target.texts[kind]
	if not label then
		return
	end
	label.Text = text
	label.TextColor3 = color
	label.TextSize = size
	label.TextStrokeTransparency = outline and 0.6 or 1
	label.Position = UDim2.fromOffset(position.X - 120, position.Y)
	label.Visible = true
end

local function applyTracerToDrawing(target, from, to, color, thickness)
	if not target.tracer then
		return
	end
	target.tracer.From = from
	target.tracer.To = to
	target.tracer.Color = color
	target.tracer.Thickness = thickness
	target.tracer.Visible = true
end

local function applyTracerToGui(target, from, to, color, thickness)
	local dx = to.X - from.X
	local dy = to.Y - from.Y
	local length = math.sqrt(dx * dx + dy * dy)
	local angle = math.deg(math.atan(dy, dx))

	target.tracer.BackgroundColor3 = color
	target.tracer.Position = UDim2.fromOffset((from.X + to.X) * 0.5, (from.Y + to.Y) * 0.5)
	target.tracer.Size = UDim2.fromOffset(length, thickness)
	target.tracer.Rotation = angle
	target.tracer.Visible = true
end

local function applyCircleToDrawing(target, kind, x, y, radius, color, thickness, filled)
	local circle = target.circles[kind]
	if not circle then
		return
	end

	-- radio 0 = el círculo está apagado: se oculta en vez de dibujar
	-- un punto invisible
	if radius <= 0 then
		circle.Visible = false
		return
	end

	circle.Position = Vector2.new(x, y)
	circle.Radius = radius
	circle.Color = color
	circle.Thickness = thickness
	circle.Filled = filled and true or false
	circle.Visible = true
end

local function applyCircleToGui(target, kind, x, y, radius, color, thickness, filled)
	local entry = target.circles[kind]
	if not entry then
		return
	end

	-- radio 0 = el círculo está apagado
	if radius <= 0 then
		entry.frame.Visible = false
		return
	end

	entry.frame.Position = UDim2.fromOffset(x - radius, y - radius)
	entry.frame.Size = UDim2.fromOffset(radius * 2, radius * 2)
	entry.frame.BackgroundColor3 = color
	entry.frame.BackgroundTransparency = filled and 0 or 1
	entry.stroke.Color = color
	entry.stroke.Thickness = thickness
	entry.stroke.Transparency = filled and 1 or 0
	entry.frame.Visible = true
end

local function applyLineToDrawing(target, index, fromX, fromY, toX, toY, color, thickness)
	local drawing = target.pool[index]
	if not drawing then
		return
	end
	setLine(drawing, fromX, fromY, toX, toY, color, thickness)
end

local function applyLineToGui(target, index, fromX, fromY, toX, toY, color, thickness)
	local frame = target.pool[index]
	if not frame then
		return
	end
	local dx = toX - fromX
	local dy = toY - fromY
	local length = math.sqrt(dx * dx + dy * dy)
	local angle = math.deg(math.atan(dy, dx))

	frame.BackgroundColor3 = color
	frame.Position = UDim2.fromOffset((fromX + toX) * 0.5, (fromY + toY) * 0.5)
	frame.Size = UDim2.fromOffset(length, thickness)
	frame.Rotation = angle
	frame.Visible = true
end

local function hideDrawing(target)
	for _, drawing in ipairs(target.box) do
		drawing.Visible = false
	end
	for _, drawing in ipairs(target.corners) do
		drawing.Visible = false
	end
	for _, drawing in ipairs(target.pool) do
		drawing.Visible = false
	end
	for _, drawing in pairs(target.texts) do
		if drawing then
			drawing.Visible = false
		end
	end
	for _, drawing in pairs(target.circles) do
		if drawing then
			drawing.Visible = false
		end
	end
	if target.healthBg then
		target.healthBg.Visible = false
	end
	if target.health then
		target.health.Visible = false
	end
	if target.tracer then
		target.tracer.Visible = false
	end
end

local function hideGui(target)
	target.box.Visible = false
	target.healthBg.Visible = false
	target.health.Visible = false
	target.tracer.Visible = false
	for _, frame in ipairs(target.corners) do
		frame.Visible = false
	end
	for _, frame in ipairs(target.pool) do
		frame.Visible = false
	end
	for _, label in pairs(target.texts) do
		label.Visible = false
	end
	for _, entry in pairs(target.circles) do
		entry.frame.Visible = false
	end
end

--[[
	Envuelve un target del backend con la interfaz común.
]]
decorate = function(target, kind)
	if kind == "drawing" then
		function target:setBox(rect, color, thickness, style, cornerSize)
			applyBoxToDrawing(self, rect, color, thickness, style, cornerSize)
		end
		function target:setHealth(rect, color)
			applyHealthToDrawing(self, rect, color)
		end
		function target:setText(textKind, text, position, color, size, centered, outline)
			applyTextToDrawing(self, textKind, text, position, color, size, centered, outline)
		end
		function target:setTracer(from, to, color, thickness)
			applyTracerToDrawing(self, from, to, color, thickness)
		end
		function target:setCircle(circleKind, x, y, radius, color, thickness, filled)
			applyCircleToDrawing(self, circleKind, x, y, radius, color, thickness, filled)
		end
		function target:setLine(index, fromX, fromY, toX, toY, color, thickness)
			applyLineToDrawing(self, index, fromX, fromY, toX, toY, color, thickness)
		end
		function target:setLineCount(count)
			for index = count + 1, #self.pool do
				self.pool[index].Visible = false
			end
		end
		function target:hideAll()
			hideDrawing(self)
		end
		function target:destroy()
			for _, drawing in ipairs(self.box) do
				drawing:Remove()
			end
			for _, drawing in ipairs(self.corners) do
				drawing:Remove()
			end
			for _, drawing in ipairs(self.pool) do
				drawing:Remove()
			end
			for _, drawing in pairs(self.texts) do
				drawing:Remove()
			end
			for _, drawing in pairs(self.circles) do
				drawing:Remove()
			end
			if self.healthBg then
				self.healthBg:Remove()
			end
			if self.health then
				self.health:Remove()
			end
			if self.tracer then
				self.tracer:Remove()
			end
		end
	else
		function target:setBox(rect, color, thickness, style, cornerSize)
			applyBoxToGui(self, rect, color, thickness, style, cornerSize)
		end
		function target:setHealth(rect, color)
			applyHealthToGui(self, rect, color)
		end
		function target:setText(textKind, text, position, color, size, centered, outline)
			applyTextToGui(self, textKind, text, position, color, size, centered, outline)
		end
		function target:setTracer(from, to, color, thickness)
			applyTracerToGui(self, from, to, color, thickness)
		end
		function target:setCircle(circleKind, x, y, radius, color, thickness, filled)
			applyCircleToGui(self, circleKind, x, y, radius, color, thickness, filled)
		end
		function target:setLine(index, fromX, fromY, toX, toY, color, thickness)
			applyLineToGui(self, index, fromX, fromY, toX, toY, color, thickness)
		end
		function target:setLineCount(count)
			for index = count + 1, #self.pool do
				self.pool[index].Visible = false
			end
		end
		function target:hideAll()
			hideGui(self)
		end
		function target:destroy()
			self.root:Destroy()
		end
	end

	return target
end

--[[
	Render.new(mode) — mode: "Auto" | "Drawing" | "Gui".

	"Auto" cae a Gui si el executor no expone Drawing usable.
]]
function Render.new(mode)
	local kind = mode or "Auto"

	if kind == "Auto" or kind == "Drawing" then
		if type(Drawing) == "table" and type(Drawing.new) == "function" then
			local probe = makeDrawing("Line")
			if probe then
				probe:Remove()
				return setmetatable({ kind = "drawing" }, DrawingBackend)
			end
		end
		if kind == "Drawing" then
			warn("[ESP] Drawing no disponible en este executor, se usa el backend GUI")
		end
	end

	return GuiBackend.new()
end

return Render
end

-- =====================================================
-- Esp
-- =====================================================
__esp_modules["Esp"] = function()
--[[
	ESP.Esp — overlay de jugadores.

	Recorre Players:GetPlayers() una vez por frame, filtra y dibuja:

		- caja (completa o de esquinas) alrededor del personaje
		- barra de vida pegada a la izquierda de la caja
		- esqueleto (huesos) entre las partes del rig
		- punto sobre la cabeza
		- tracer / snap line
		- nombre, distancia, equipo en la mano y ping
		- indicador en el borde cuando el objetivo está fuera de pantalla
		- chams (Highlight de Roblox, se ve a través de las paredes)
		- círculo de FOV y ESP de objetos tirados en el mundo

	La caja se calcula con el AABB del personaje en espacio mundo y se
	proyecta a mano (ver Util.project). Los accessories no entran en el
	cálculo.
]]

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local Bones = __esp_require("Bones")
local Chams = __esp_require("Chams")
local Render = __esp_require("Render")
local Util = __esp_require("Util")

local Esp = {}
Esp.__index = Esp

local NOTHING = {}

-- cada cuánto se refresca la lista de objetos sueltos (segundos)
local ITEM_SCAN_INTERVAL = 1

-- tope de objetos dibujados por frame
local ITEM_DRAW_LIMIT = 40

function Esp.new(ctx)
	local self = setmetatable({}, Esp)

	self.ctx = ctx
	self.config = ctx.config
	self.backend = Render.new(ctx.config.esp.renderMode)
	self.chams = Chams.new(ctx)

	self.targets = {}
	self.itemTargets = {}
	self.overlayTarget = nil

	self.items = {}
	-- nil = todavía no se escaneó: el primer frame escanea siempre
	self.lastScan = nil
	self.nearestDistance = nil

	self.rayParams = RaycastParams.new()
	self.rayParams.FilterType = Enum.RaycastFilterType.Exclude

	return self
end

--[[
	Recrea el backend cuando cambia el modo de render.
]]
function Esp:ResetRenderer()
	for player, target in pairs(self.targets) do
		target:destroy()
		self.targets[player] = nil
	end
	for tool, target in pairs(self.itemTargets) do
		target:destroy()
		self.itemTargets[tool] = nil
	end
	if self.overlayTarget then
		self.overlayTarget:destroy()
		self.overlayTarget = nil
	end
	if self.backend and self.backend.destroy then
		self.backend:destroy()
	end
	self.backend = Render.new(self.config.esp.renderMode)
end

function Esp:getTarget(player)
	local target = self.targets[player]
	if not target then
		target = self.backend:newTarget()
		self.targets[player] = target
	end
	return target
end

function Esp:getOverlayTarget()
	if not self.overlayTarget then
		self.overlayTarget = self.backend:newTarget()
	end
	return self.overlayTarget
end

--[[
	¿El objetivo está a la vista? Un raycast desde la cámara hasta la
	cabeza: si golpea geometría que no es del objetivo, está tapado.
]]
function Esp:isVisible(character, camera)
	local localPlayer = Players.LocalPlayer
	local filter = {}

	if localPlayer and localPlayer.Character then
		table.insert(filter, localPlayer.Character)
	end
	table.insert(filter, camera)
	self.rayParams.FilterDescendantsInstances = filter

	local anchor = character:FindFirstChild("Head") or character:FindFirstChild("HumanoidRootPart")
	if not anchor then
		return true
	end

	local origin = camera.CFrame.Position
	local direction = anchor.Position - origin
	if direction.Magnitude < 0.001 then
		return true
	end

	-- dirección normalizada: el raycast de Roblox la normaliza, pero
	-- dejarlo explícito no depende de esa implementación
	local result = Workspace:Raycast(origin, direction.Unit, self.rayParams)
	if result == nil then
		return true
	end
	return result.Instance:IsDescendantOf(character)
end

--------------------------------------------------------------------------
-- dibujo
--------------------------------------------------------------------------

--[[
	Huesos del personaje. Devuelve el índice de la última línea usada.
]]
function Esp:drawBones(target, character, camera, startIndex)
	local cfg = self.config.esp
	local links = Bones.links(character)
	local index = startIndex

	for _, link in ipairs(links) do
		local ax, ay, _, aFront = Util.project(camera, link[1].Position)
		local bx, by, _, bFront = Util.project(camera, link[2].Position)
		if aFront and bFront then
			index = index + 1
			target:setLine(index, ax, ay, bx, by, cfg.boneColor, cfg.thickness)
		end
	end

	return index
end

--[[
	Flecha en el borde de la pantalla cuando el objetivo no se ve.
]]
function Esp:drawOffscreen(player, character, camera, viewport, distance)
	local cfg = self.config.esp
	local target = self:getTarget(player)

	local anchor = character:FindFirstChild("HumanoidRootPart") or Bones.head(character)
	if not anchor then
		return
	end

	local x, y, depth = Util.project(camera, anchor.Position)
	local centerX = viewport.X * 0.5
	local centerY = viewport.Y * 0.5

	local dirX = x - centerX
	local dirY = y - centerY
	if depth <= 0 then
		-- detrás de la cámara: la flecha apunta al revés
		dirX = -dirX
		dirY = -dirY
	end

	local length = math.sqrt(dirX * dirX + dirY * dirY)
	if length < 0.001 then
		return
	end
	dirX = dirX / length
	dirY = dirY / length

	-- intersección del rayo con el rectángulo útil (viewport menos margen)
	local margin = 46
	local limitX = math.abs(dirX) > 1e-6 and ((centerX - margin) / math.abs(dirX)) or math.huge
	local limitY = math.abs(dirY) > 1e-6 and ((centerY - margin) / math.abs(dirY)) or math.huge
	local reach = math.min(limitX, limitY)
	local pointX = centerX + dirX * reach
	local pointY = centerY + dirY * reach

	-- triángulo: dos lados que salen del vértice y la base
	local size = 9
	local backX = pointX - dirX * size
	local backY = pointY - dirY * size
	local perpX = -dirY * size * 0.6
	local perpY = dirX * size * 0.6

	target:setLine(1, pointX, pointY, backX + perpX, backY + perpY, cfg.offscreenColor, cfg.thickness)
	target:setLine(2, pointX, pointY, backX - perpX, backY - perpY, cfg.offscreenColor, cfg.thickness)
	target:setLine(3, backX + perpX, backY + perpY, backX - perpX, backY - perpY, cfg.offscreenColor, cfg.thickness)

	target:setText(
		"offscreen",
		Util.distanceText(distance),
		Vector2.new(pointX, pointY + 14),
		cfg.offscreenColor,
		11,
		true,
		cfg.outlineText
	)
end

--[[
	Dibuja un jugador completo.
]]
function Esp:drawPlayer(player, character, humanoid, camera, viewport, distance)
	local cfg = self.config.esp
	local target = self:getTarget(player)

	target:hideAll()

	local minPosition, maxPosition = Util.characterBounds(character)
	if not minPosition then
		return
	end

	local rect, inFront = Util.projectBounds(camera, minPosition, maxPosition)
	if not inFront or not Util.rectVisible(rect, viewport) then
		if cfg.offscreen then
			self:drawOffscreen(player, character, camera, viewport, distance)
		end
		return
	end

	local boxColor = cfg.boxColor
	if cfg.visibleCheck then
		local visible = self:isVisible(character, camera)
		boxColor = visible and cfg.visibleColor or cfg.hiddenColor
	end

	target:setBox(rect, boxColor, cfg.thickness, cfg.boxStyle, cfg.cornerSize)

	if cfg.showHealth then
		local fraction = Util.healthFraction(humanoid)
		local barHeight = math.max(1, rect.h * fraction)
		target:setHealth({
			x = rect.x - 5,
			y = rect.y + (rect.h - barHeight),
			w = 3,
			h = barHeight,
		}, Util.healthColor(fraction))
	end

	local lineIndex = 0
	if cfg.bones then
		lineIndex = self:drawBones(target, character, camera, lineIndex)
	end

	if cfg.headDot then
		local head = Bones.head(character)
		if head then
			local headX, headY, _, headFront = Util.project(camera, head.Position)
			if headFront then
				target:setCircle("head", headX, headY, cfg.headDotSize, cfg.headDotColor, 1, true)
			end
		end
	end

	if cfg.showTracer then
		local root = character:FindFirstChild("HumanoidRootPart")
		local chest = root and root.Position + Vector3.new(0, 1.5, 0) or character:GetPivot().Position
		local chestX, chestY, _, chestFront = Util.project(camera, chest)
		if chestFront then
			target:setTracer(
				Vector2.new(viewport.X * 0.5, viewport.Y),
				Vector2.new(chestX, chestY),
				cfg.tracerColor,
				cfg.thickness
			)
		end
	end

	if cfg.snapLine then
		local root = character:FindFirstChild("HumanoidRootPart")
		if root then
			local footX, footY, _, footFront = Util.project(camera, root.Position)
			if footFront then
				lineIndex = lineIndex + 1
				target:setLine(
					lineIndex,
					viewport.X * 0.5,
					viewport.Y,
					footX,
					footY,
					cfg.tracerColor,
					cfg.thickness
				)
			end
		end
	end

	if cfg.showName then
		local label = Util.playerLabel(player)
		if cfg.showTool then
			local tool = Util.toolName(character)
			if tool then
				label = label .. "  [" .. tool .. "]"
			end
		end
		target:setText(
			"name",
			label,
			Vector2.new(rect.x + rect.w * 0.5, rect.y - 16),
			cfg.nameColor,
			13,
			true,
			cfg.outlineText
		)
	end

	if cfg.showDistance then
		local text = Util.distanceText(distance)
		if cfg.showPing then
			local ping = Util.ping(player)
			if ping then
				text = string.format("%s · %d ms", text, ping)
			end
		end
		target:setText(
			"distance",
			text,
			Vector2.new(rect.x + rect.w * 0.5, rect.y + rect.h + 8),
			cfg.distanceColor,
			12,
			true,
			cfg.outlineText
		)
	end
end

--------------------------------------------------------------------------
-- objetos sueltos en el mundo
--------------------------------------------------------------------------

--[[
	Escanea el workspace buscando tools tirados. Se refresca cada
	ITEM_SCAN_INTERVAL segundos: recorrer todos los descendientes cada
	frame es caro.
]]
function Esp:scanItems()
	local items = {}

	for _, descendant in ipairs(Workspace:GetDescendants()) do
		if descendant:IsA("Tool") and descendant.Parent == Workspace then
			local handle = descendant:FindFirstChild("Handle") or descendant:FindFirstChild("handle")
			if handle and handle:IsA("BasePart") then
				table.insert(items, { tool = descendant, part = handle })
			end
		end
	end

	self.items = items
	self.lastScan = os.clock()
end

function Esp:drawItems(camera, viewport)
	local cfg = self.config.esp
	local target = self:getOverlayTarget()
	target:hideAll()

	if not cfg.items then
		for tool, itemTarget in pairs(self.itemTargets) do
			itemTarget:destroy()
			self.itemTargets[tool] = nil
		end
		return
	end

	if self.lastScan == nil or os.clock() - self.lastScan >= ITEM_SCAN_INTERVAL then
		self:scanItems()
	end

	local origin = camera.CFrame.Position
	local drawn = 0
	local seen = {}

	for _, entry in ipairs(self.items) do
		if drawn >= ITEM_DRAW_LIMIT then
			break
		end

		local distance = (entry.part.Position - origin).Magnitude
		if cfg.itemsMaxDistance <= 0 or distance <= cfg.itemsMaxDistance then
			local x, y, _, inFront = Util.project(camera, entry.part.Position)
			if inFront and Util.rectVisible({ x = x - 6, y = y - 6, w = 12, h = 12 }, viewport) then
				local itemTarget = self.itemTargets[entry.tool]
				if not itemTarget then
					itemTarget = self.backend:newTarget()
					self.itemTargets[entry.tool] = itemTarget
				end
				itemTarget:hideAll()
				itemTarget:setHealth({ x = x - 6, y = y - 6, w = 12, h = 12 }, cfg.itemColor)
				itemTarget:setText(
					"item",
					string.format("%s · %d", entry.tool.Name, Util.round(distance)),
					Vector2.new(x, y - 14),
					cfg.itemColor,
					11,
					true,
					cfg.outlineText
				)
				seen[entry.tool] = true
				drawn = drawn + 1
			end
		end
	end

	for tool, itemTarget in pairs(self.itemTargets) do
		if not seen[tool] then
			itemTarget:destroy()
			self.itemTargets[tool] = nil
		end
	end
end

--[[
	Círculo de FOV: el radio en studs se traduce a píxeles con la
	distancia del objetivo más cercano.
]]
function Esp:drawFovCircle(camera, viewport)
	local cfg = self.config.esp
	local target = self:getOverlayTarget()

	if not cfg.fovCircle or cfg.maxFOV <= 0 or not self.nearestDistance then
		-- radio 0: el backend oculta el círculo
		target:setCircle("fov", 0, 0, 0, cfg.fovCircleColor, 1, false)
		return
	end

	local radius = cfg.maxFOV * Util.focal(camera) / self.nearestDistance
	target:setCircle("fov", viewport.X * 0.5, viewport.Y * 0.5, radius, cfg.fovCircleColor, 1, false)
end

--------------------------------------------------------------------------
-- ciclo
--------------------------------------------------------------------------

--[[
	Limpia los targets de jugadores que ya no están (salieron, murieron o
	quedaron fuera de los filtros).
]]
function Esp:hideStale(seen)
	for player, target in pairs(self.targets) do
		if not seen[player] then
			target:hideAll()
		end
	end
end

function Esp:Update()
	local cfg = self.config.esp
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end

	if not cfg.enabled then
		self:hideStale(NOTHING)
		self.chams:sync({})
		self.nearestDistance = nil
		return
	end

	local localPlayer = Players.LocalPlayer
	local viewport = camera.ViewportSize
	local seen = {}
	local characters = {}
	local nearest = nil

	for _, player in ipairs(Players:GetPlayers()) do
		if player ~= localPlayer then
			local character = player.Character
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")

			if character and humanoid and humanoid.Health > 0 then
				local teammate = false
				if cfg.teamCheck and localPlayer then
					teammate = Util.sameTeam(player, localPlayer)
				end

				if not teammate then
					local anchor = character:FindFirstChild("HumanoidRootPart")
						or character:FindFirstChild("Head")

					if anchor then
						local distance = (anchor.Position - camera.CFrame.Position).Magnitude
						local withinDistance = cfg.maxDistance <= 0 or distance <= cfg.maxDistance
						local withinFov = cfg.maxFOV <= 0 or distance <= cfg.maxFOV

						if withinDistance and withinFov then
							table.insert(characters, character)
							self:drawPlayer(player, character, humanoid, camera, viewport, distance)
							seen[player] = true

							if not nearest or distance < nearest then
								nearest = distance
							end
						end
					end
				end
			end
		end
	end

	self.nearestDistance = nearest
	self:hideStale(seen)
	self.chams:sync(characters)
	self:drawItems(camera, viewport)
	self:drawFovCircle(camera, viewport)
end

function Esp:Start()
	self.running = true

	-- Stop() destruye el backend (la GUI borra el ScreenGui): si el motor
	-- vuelve a arrancar hay que reconstruirlo, o los overlays se dibujan
	-- dentro de una interfaz que ya no existe
	self:ResetRenderer()
end

function Esp:Stop()
	self.running = false
	for player, target in pairs(self.targets) do
		target:destroy()
		self.targets[player] = nil
	end
	for tool, target in pairs(self.itemTargets) do
		target:destroy()
		self.itemTargets[tool] = nil
	end
	if self.overlayTarget then
		self.overlayTarget:destroy()
		self.overlayTarget = nil
	end
	self.chams:Stop()
	if self.backend and self.backend.destroy then
		self.backend:destroy()
	end
end

return Esp
end

-- =====================================================
-- Hitbox
-- =====================================================
__esp_modules["Hitbox"] = function()
--[[
	ESP.Hitbox — expansor de hitbox.

	Qué hace y qué NO hace, en detalle:

		scope = "Local"
			Modifica las partes de TU personaje. Como el cliente es dueño
			del character, los cambios REPLICAN al servidor: el servidor ve
			una hitbox más grande. Sirve para ser un blanco más fácil de
			acertar (y para que los disparos que apuntan a tu torso impacten
			antes de llegar a la cabeza).

		scope = "Enemies"
			Modifica las partes de los OTROS jugadores SOLO en tu cliente.
			NO replica al servidor. Sirve en juegos donde el hit detection
			se hace en el cliente (raycast local contra los personajes).

		scope = "All"
			Las dos cosas.

	Cámara:
		hitbox.cameraHitbox crea una parte invisible anclada a la cámara.
		hitbox.lookHitbox crea una parte invisible en el punto de mira
		(cámara + forward * distancia). Ambas son instancias creadas desde
		el cliente, así que NO replican al servidor: solo sirven con hit
	 detection del lado del cliente.

	Las partes se guardan antes de tocarse, así que Stop() deja el
	personaje exactamente como estaba.
]]

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local Hitbox = {}
Hitbox.__index = Hitbox

--[[
	Partes del cuerpo por grupo. El grupo define el multiplicador extra y
	si la parte se usa en modo "Custom".
]]
local PARTS = {
	{ name = "HumanoidRootPart", category = "root" },

	{ name = "Head", category = "head" },

	{ name = "Torso", category = "torso" },
	{ name = "UpperTorso", category = "torso" },
	{ name = "LowerTorso", category = "torso" },

	{ name = "Left Arm", category = "limb" },
	{ name = "Right Arm", category = "limb" },
	{ name = "Left Leg", category = "limb" },
	{ name = "Right Leg", category = "limb" },

	{ name = "LeftUpperArm", category = "limb" },
	{ name = "LeftLowerArm", category = "limb" },
	{ name = "LeftHand", category = "limb" },
	{ name = "RightUpperArm", category = "limb" },
	{ name = "RightLowerArm", category = "limb" },
	{ name = "RightHand", category = "limb" },

	{ name = "LeftUpperLeg", category = "limb" },
	{ name = "LeftLowerLeg", category = "limb" },
	{ name = "LeftFoot", category = "limb" },
	{ name = "RightUpperLeg", category = "limb" },
	{ name = "RightLowerLeg", category = "limb" },
	{ name = "RightFoot", category = "limb" },
}

local function boostFor(cfg, category)
	if category == "head" then
		return cfg.headBoost
	end
	if category == "torso" then
		return cfg.torsoBoost
	end
	if category == "limb" then
		return cfg.limbBoost
	end
	return 1
end

local function categoryEnabled(cfg, category)
	if cfg.partMode == "Root" then
		return category == "root"
	end
	if cfg.partMode == "Body" then
		return true
	end
	-- Custom
	if category == "root" then
		return cfg.useRoot == true
	end
	if category == "head" then
		return cfg.useHead == true
	end
	if category == "torso" then
		return cfg.useTorso == true
	end
	return cfg.useLimb == true
end

function Hitbox.new(ctx)
	local self = setmetatable({}, Hitbox)

	self.ctx = ctx
	self.config = ctx.config

	-- part -> { saved = {...}, target = escala, current = escala aplicada }
	self.state = setmetatable({}, { __mode = "k" })
	-- character -> { parts = { { part, category }, ... } }
	self.records = setmetatable({}, { __mode = "k" })

	self.cameraPart = nil
	self.lookPart = nil
	self.enabled = false
	self.playerLeaving = nil

	return self
end

--------------------------------------------------------------------------
-- estado original
--------------------------------------------------------------------------

function Hitbox:stateFor(part)
	local state = self.state[part]
	if not state then
		state = {
			saved = {
				size = part.Size,
				transparency = part.Transparency,
				canCollide = part.CanCollide,
				canTouch = part.CanTouch,
				canQuery = part.CanQuery,
				massless = part.Massless,
			},
			target = 1,
			current = nil,
			props = nil,
		}
		self.state[part] = state
	end
	return state
end

function Hitbox:restorePart(part)
	local state = self.state[part]
	if not state then
		return
	end
	if part.Parent then
		local saved = state.saved
		part.Size = saved.size
		part.Transparency = saved.transparency
		part.CanCollide = saved.canCollide
		part.CanTouch = saved.canTouch
		part.CanQuery = saved.canQuery
		part.Massless = saved.massless
	end
	self.state[part] = nil
end

--------------------------------------------------------------------------
-- aplicación
--------------------------------------------------------------------------

--[[
	Propiedades de la parte, además del tamaño:

		- CanQuery queda true para que el raycast siga impactando
		- Massless evita que el peso de una hitbox gigante empuje al
		  personaje (o lo hunda en el piso)
		- CanCollide se respeta si keepCollision está activo: en el
		  personaje LOCAL poner CanCollide=false en torso y piernas te
		  hace caer al vacío
]]
function Hitbox:applyProps(part, state, isLocal)
	local cfg = self.config.hitbox
	local saved = state.saved

	local isRoot = part.Name == "HumanoidRootPart"

	-- invisible y hideBody son independientes:
	--	invisible -> oculta la raíz (ya es invisible de fábrica)
	--	hideBody -> oculta torso, cabeza y extremidades
	local hide = isRoot and cfg.invisible or (not isRoot and cfg.hideBody)

	local signature = table.concat({
		tostring(hide),
		tostring(cfg.keepCollision),
		tostring(isLocal),
	}, "|")

	if state.props == signature then
		return
	end
	state.props = signature

	part.Massless = true
	part.CanQuery = true
	part.Transparency = hide and 1 or saved.transparency

	if cfg.keepCollision then
		part.CanCollide = saved.canCollide
	else
		part.CanCollide = false
	end

	if not isLocal then
		-- en enemigos la colisión se apaga siempre: no querés empujar
		-- a nadie desde tu cliente
		part.CanCollide = false
	end

	part.CanTouch = false
end

--[[
	Escala una parte. Con smooth = 0 el cambio es instantáneo; con smooth
	alto la hitbox crece (o se achica) de a poco.
]]
function Hitbox:applyScale(part, state)
	local cfg = self.config.hitbox

	local current = state.current
	if current == nil then
		current = state.target
	end

	local nextScale
	if cfg.smooth <= 0 then
		nextScale = state.target
	else
		nextScale = current + (state.target - current) * (1 - cfg.smooth)
	end

	if state.current == nil or math.abs(nextScale - current) > 0.0005 then
		state.current = nextScale
		part.Size = state.saved.size * nextScale
	end
end

function Hitbox:restoreCharacter(character)
	local record = self.records[character]
	if not record then
		return
	end
	for _, entry in ipairs(record.parts) do
		self:restorePart(entry.part)
	end
	self.records[character] = nil
end

function Hitbox:restoreAll()
	for character in pairs(self.records) do
		self:restoreCharacter(character)
	end
	-- las partes que no estaban en ningún record (por ejemplo, si el
	-- personaje murió en medio) se restauran igual
	for part in pairs(self.state) do
		self:restorePart(part)
	end
end

--[[
	Aplica (o re-aplica) la expansión sobre un personaje.
]]
function Hitbox:applyCharacter(character, isLocal)
	local cfg = self.config.hitbox
	local record = self.records[character]

	local parts = {}
	for _, definition in ipairs(PARTS) do
		if categoryEnabled(cfg, definition.category) then
			local part = character:FindFirstChild(definition.name)
			if part and part:IsA("BasePart") then
				table.insert(parts, { part = part, category = definition.category })
			end
		end
	end

	-- si la lista de partes cambió (modo o grupos), se restaura lo anterior
	if record then
		local changed = #record.parts ~= #parts
		if not changed then
			for index, entry in ipairs(parts) do
				if record.parts[index].part ~= entry.part then
					changed = true
					break
				end
			end
		end
		if changed then
			self:restoreCharacter(character)
			record = nil
		end
	end

	for _, entry in ipairs(parts) do
		local state = self:stateFor(entry.part)
		state.target = cfg.scale * boostFor(cfg, entry.category)
		self:applyProps(entry.part, state, isLocal)
		self:applyScale(entry.part, state)
	end

	self.records[character] = { parts = parts }
end

--[[
	¿Este personaje entra en el scope configurado?
]]
function Hitbox:inScope(player, localPlayer)
	local scope = self.config.hitbox.scope
	if scope == "All" then
		return true
	end
	if scope == "Local" then
		return player == localPlayer
	end
	return player ~= localPlayer
end

function Hitbox:applyAll()
	local localPlayer = Players.LocalPlayer
	local active = {}

	for _, player in ipairs(Players:GetPlayers()) do
		if self:inScope(player, localPlayer) then
			local character = player.Character
			if character then
				active[character] = true
				self:applyCharacter(character, player == localPlayer)
			end
		end
	end

	-- los personajes que quedaron fuera del scope (o que ya no tienen
	-- personaje) recuperan su tamaño original: si no, cambian de scope
	-- y se quedan con la hitbox expandida para siempre
	for character in pairs(self.records) do
		if not active[character] then
			self:restoreCharacter(character)
		end
	end
end

--------------------------------------------------------------------------
-- hitboxes auxiliares
--------------------------------------------------------------------------

function Hitbox:destroyCameraHitbox()
	if self.cameraPart then
		self.cameraPart:Destroy()
		self.cameraPart = nil
	end
end

function Hitbox:destroyLookHitbox()
	if self.lookPart then
		self.lookPart:Destroy()
		self.lookPart = nil
	end
end

local function newInvisiblePart(name, size)
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = true
	part.CastShadow = false
	part.Transparency = 1
	part.Massless = true
	part.Size = size
	part.Parent = Workspace
	return part
end

function Hitbox:updateAuxParts()
	local cfg = self.config.hitbox
	local camera = Workspace.CurrentCamera

	-- hitbox anclada a la cámara
	if cfg.enabled and cfg.cameraHitbox then
		if not self.cameraPart then
			self.cameraPart = newInvisiblePart(
				"VVV_CameraHitbox",
				Vector3.new(cfg.cameraHitboxSize, cfg.cameraHitboxSize, cfg.cameraHitboxSize)
			)
		end
		local size = cfg.cameraHitboxSize
		self.cameraPart.Size = Vector3.new(size, size, size)
		if camera then
			self.cameraPart.CFrame = camera.CFrame * CFrame.new(0, 0, -cfg.cameraHitboxOffset)
		end
	else
		self:destroyCameraHitbox()
	end

	-- hitbox en el punto de mira
	if cfg.enabled and cfg.lookHitbox then
		if not self.lookPart then
			self.lookPart = newInvisiblePart(
				"VVV_LookHitbox",
				Vector3.new(cfg.lookHitboxSize, cfg.lookHitboxSize, cfg.lookHitboxSize)
			)
		end
		local size = cfg.lookHitboxSize
		self.lookPart.Size = Vector3.new(size, size, size)
		if camera then
			self.lookPart.CFrame = camera.CFrame * CFrame.new(0, 0, -cfg.lookHitboxDistance)
		end
	else
		self:destroyLookHitbox()
	end
end

--------------------------------------------------------------------------
-- ciclo de vida
--------------------------------------------------------------------------

--[[
	Cuando un jugador se va, sus partes se restauran y se sueltan: el
	record y el estado original se limpian de una.
]]
function Hitbox:onPlayerLeaving(player)
	local character = player and player.Character
	if not character then
		return
	end
	local record = self.records[character]
	if record then
		for _, entry in ipairs(record.parts) do
			self:restorePart(entry.part)
		end
		self.records[character] = nil
	end
end

function Hitbox:Start()
	self.enabled = true
	if not self.playerLeaving then
		self.playerLeaving = Players.PlayerRemoving:Connect(function(player)
			self:onPlayerLeaving(player)
		end)
	end
end

function Hitbox:Stop()
	self.enabled = false
	if self.playerLeaving then
		self.playerLeaving:Disconnect()
		self.playerLeaving = nil
	end
	self:restoreAll()
	self:destroyCameraHitbox()
	self:destroyLookHitbox()
end

function Hitbox:Update()
	local cfg = self.config.hitbox

	if not cfg.enabled then
		if self.enabled then
			self:restoreAll()
		end
		self:destroyCameraHitbox()
		self:destroyLookHitbox()
		return
	end

	-- applyCharacter aplica el tamaño una vez por parte y por frame:
	-- el suavizado avanza un paso por frame, no dos
	self:applyAll()

	self:updateAuxParts()
end

return Hitbox
end

-- =====================================================
-- Input
-- =====================================================
__esp_modules["Input"] = function()
--[[
	ESP.Input — keybinds globales.

	Un solo dispatcher: escucha InputBegan y reparte a los binds registrados.
	También sirve para capturar la próxima tecla (rebind en el panel).

	No dispara si hay un TextBox focalizado o si el evento ya fue
	consumido por la GUI (gameProcessedEvent).
]]

local UserInputService = game:GetService("UserInputService")

local Input = {}
Input.__index = Input

function Input.new(ctx)
	local self = setmetatable({}, Input)

	self.ctx = ctx
	self.config = ctx.config
	self.binds = {}
	self.capturing = nil
	self.connection = nil

	return self
end

function Input:Bind(keyCode, callback)
	if keyCode == nil then
		return
	end
	self.binds[keyCode] = callback
end

function Input:Unbind(keyCode)
	if keyCode == nil then
		return
	end
	self.binds[keyCode] = nil
end

--[[
	Captura la próxima tecla y la pasa a callback(keyCode).
	Mientras está capturando no se disparan los binds.
]]
function Input:Capture(callback)
	self.capturing = callback
end

function Input:IsCapturing()
	return self.capturing ~= nil
end

function Input:onInputBegan(input, processed)
	if self.capturing then
		local capture = self.capturing
		self.capturing = nil
		if not processed then
			capture(input.KeyCode)
		end
		return
	end

	if processed then
		return
	end
	if UserInputService:GetFocusedTextBox() then
		return
	end

	local callback = self.binds[input.KeyCode]
	if callback then
		callback()
	end
end

function Input:Start()
	if self.connection then
		return
	end
	self.connection = UserInputService.InputBegan:Connect(function(input, processed)
		self:onInputBegan(input, processed)
	end)
end

function Input:Stop()
	if self.connection then
		self.connection:Disconnect()
		self.connection = nil
	end
end

return Input
end

-- =====================================================
-- Store
-- =====================================================
__esp_modules["Store"] = function()
--[[
	ESP.Store — persistencia de la configuración.

	Mismo formato que el Core/Config de NOVA: texto plano por líneas, no
	JSON (HttpService no está disponible en todos los clientes y el motor
	corre dentro del executor).

		key=tipo:valor
			"esp.maxDistance=n:400"
			"esp.enabled=b:true"
			"esp.boxColor=c:FFFFFF"
			"esp.boxStyle=s:Full"
			"keys.esp=e:F"

	writefile/readfile son APIs de ejecutor: si no están, el motor funciona
	igual y solo no persiste.
]]

local Config = __esp_require("Config")

local Store = {}

Store.FILE_NAME = "vvv_esp.cfg"

local function hasFileApi()
	return type(writefile) == "function" and type(readfile) == "function"
end

--[[
	Lee un campo de un valor sin que la lectura reviente.

	En Roblox, indexar un campo que no existe en un userdata puede
	elevar un error: esto lo envuelve en pcall y devuelve nil.
]]
local function field(value, name)
	local ok, result = pcall(function()
		return value[name]
	end)
	if not ok then
		return nil
	end
	return result
end

--[[
	Detecta el tipo de un valor.

	typeof() no existe fuera de Roblox, así que el chequeo se hace por
	forma: los Color3 tienen R/G/B y los EnumItem tienen Name. En Roblox
	estos tipos son "userdata" para type(), por eso el orden importa:
	primero se pregunta por number/boolean/string, y recién después se
	mira si la cosa es un Color3 o un EnumItem.
]]
local function encodeValue(value)
	local kind = type(value)

	if kind == "number" then
		return "n", tostring(value)
	end
	if kind == "boolean" then
		return "b", tostring(value)
	end
	if kind == "string" then
		-- sin saltos de línea dentro de un valor
		return "s", (value:gsub("\n", "\\n"))
	end

	-- Color3: tres componentes 0..1
	local red = field(value, "R")
	local green = field(value, "G")
	local blue = field(value, "B")
	if type(red) == "number" and type(green) == "number" and type(blue) == "number" then
		return "c", string.format(
			"%02X%02X%02X",
			math.floor(red * 255),
			math.floor(green * 255),
			math.floor(blue * 255)
		)
	end

	-- EnumItem (KeyCode): tiene Name
	local name = field(value, "Name")
	if type(name) == "string" then
		return "e", name
	end

	return nil
end

local function decodeColor(hex)
	if type(hex) ~= "string" or #hex ~= 6 then
		return nil
	end
	local r = tonumber(hex:sub(1, 2), 16)
	local g = tonumber(hex:sub(3, 4), 16)
	local b = tonumber(hex:sub(5, 6), 16)
	if not r or not g or not b then
		return nil
	end
	return Color3.fromRGB(r, g, b)
end

--[[
	Busca un KeyCode por nombre. Enum.KeyCode no se puede indexar con
	strings, así que se recorre la enum.
]]
local function keyCodeFromName(name)
	local enum = Enum and Enum.KeyCode
	if not enum then
		return nil
	end

	if type(enum.GetEnumItems) == "function" then
		for _, item in ipairs(enum:GetEnumItems()) do
			if field(item, "Name") == name then
				return item
			end
		end
		return nil
	end

	for _, item in pairs(enum) do
		if field(item, "Name") == name then
			return item
		end
	end

	return nil
end

local function decodeValue(kind, payload)
	if kind == "n" then
		return tonumber(payload)
	end
	if kind == "b" then
		return payload == "true"
	end
	if kind == "s" then
		return (payload:gsub("\\n", "\n"))
	end
	if kind == "c" then
		return decodeColor(payload)
	end
	if kind == "e" then
		return keyCodeFromName(payload)
	end
	return nil
end

--[[
	Aplana la configuración a rutas con puntos.

	Una hoja es cualquier valor que no sea una tabla de configuración:
	los Color3, los EnumItem y los escalares. En Roblox type() devuelve
	"userdata" para Color3 y EnumItem, así que el chequeo de "tabla"
	no alcanza: se usa la misma detección que en encodeValue.
]]
local function isLeaf(value)
	if type(value) ~= "table" then
		return true
	end

	local red = field(value, "R")
	local green = field(value, "G")
	local blue = field(value, "B")
	if type(red) == "number" and type(green) == "number" and type(blue) == "number" then
		return true
	end

	if type(field(value, "Name")) == "string" then
		return true
	end

	return false
end

local function flatten(node, prefix, out)
	for key, value in pairs(node) do
		local path = prefix and (prefix .. "." .. key) or tostring(key)
		if isLeaf(value) then
			out[path] = value
		else
			flatten(value, path, out)
		end
	end
	return out
end

--[[
	Serializa la configuración completa.
]]
function Store.encode(config)
	local flat = flatten(config, nil, {})
	local lines = {}

	-- orden estable: las claves ordenadas dan un archivo comparable
	local keys = {}
	for path in pairs(flat) do
		table.insert(keys, path)
	end
	table.sort(keys)

	for _, path in ipairs(keys) do
		local kind, payload = encodeValue(flat[path])
		if kind then
			table.insert(lines, path .. "=" .. kind .. ":" .. payload)
		end
	end

	return table.concat(lines, "\n")
end

--[[
	Deserializa un texto en una tabla { ruta = valor }.
]]
function Store.decode(text)
	local values = {}

	for line in string.gmatch(text or "", "[^\n]+") do
		local path, payload = string.match(line, "^([^=]+)=(.-)$")
		if path and payload then
			local kind, body = string.match(payload, "^(.):(.*)$")
			if kind then
				local value = decodeValue(kind, body)
				if value ~= nil then
					values[path] = value
				end
			end
		end
	end

	return values
end

--[[
	Escribe la configuración a disco. Devuelve true/false.
]]
function Store.write(config)
	if not hasFileApi() then
		return false
	end

	local ok, err = pcall(writefile, Store.FILE_NAME, Store.encode(config))
	if not ok then
		warn("[ESP] no se pudo guardar la config:", err)
		return false
	end
	return true
end

--[[
	Lee la configuración de disco. Devuelve una tabla de valores o nil.
]]
function Store.read()
	if not hasFileApi() then
		return nil
	end

	if type(isfile) == "function" and not isfile(Store.FILE_NAME) then
		return nil
	end

	local ok, data = pcall(readfile, Store.FILE_NAME)
	if not ok or type(data) ~= "string" then
		return nil
	end

	return Store.decode(data)
end

--[[
	Aplica los valores leídos sobre la configuración viva.

	El setter se pasa por parámetro para que el motor lo use: escribir
	por el motor dispara los listeners (la GUI se actualiza) y reasigna
	los atajos cuando cambia una tecla. Con un setter propio, la carga
	sería silenciosa.

	Devuelve la cantidad de claves aplicadas.
]]
function Store.apply(values, setter)
	if not values then
		return 0
	end

	local applied = 0
	for path, value in pairs(values) do
		if setter(path, value) then
			applied = applied + 1
		end
	end

	return applied
end

return Store
end

-- =====================================================
-- ESP
-- =====================================================
__esp_modules["ESP"] = function()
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

local Config = __esp_require("Config")
local Esp = __esp_require("Esp")
local Hitbox = __esp_require("Hitbox")
local Input = __esp_require("Input")
local Store = __esp_require("Store")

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
end

-- =====================================================
-- entrada
-- =====================================================

return __esp_require("ESP")
