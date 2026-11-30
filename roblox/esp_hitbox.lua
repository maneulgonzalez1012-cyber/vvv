--[[
	ESP + Hitbox expander — para Roblox.
	Generado por tools/build_esp.py — NO EDITAR A MANO.
	Fuente: src/ESP/ (8 módulos)

	Cargar:
		local ESP = loadstring(game:HttpGet("<URL>/roblox/esp_hitbox.lua"))()

	Autostart activo. getgenv().ESP_AUTOSTART = false lo desactiva.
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
	La lógica (ESP, Hitbox, Panel) nunca escribe un valor por defecto en
	su propio código: siempre pasa por esta tabla.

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
		"Body"    -> root + torso + cabeza + extremidades (R6 y R15).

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
		visibleCheck = false,
		visibleColor = Color3.fromRGB(90, 255, 130),
		hiddenColor = Color3.fromRGB(255, 90, 90),
		nameColor = Color3.fromRGB(255, 255, 255),
		distanceColor = Color3.fromRGB(190, 190, 190),
		outlineText = true,
	},

	hitbox = {
		enabled = false,
		scope = "Enemies",
		partMode = "Root",
		scale = 4,
		invisible = true,
		hideBody = false,
		keepCollision = true,
		cameraHitbox = false,
		cameraHitboxSize = 8,
		cameraHitboxOffset = 0,
	},
	-- hitbox.invisible oculta la parte raíz (no se ve igual, es invisible de
	-- fábrica). hitbox.hideBody además oculta torso, cabeza y extremidades:
	-- eso SÍ se replica al server cuando el scope es "Local", o sea que tu
	-- avatar queda invisible para los demás.
	-- hitbox.keepCollision conserva el CanCollide original: en tu propio
	-- personaje ponerlo false te hace caer al vacío.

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
	partMode = { "Root", "Body" },
	renderMode = { "Auto", "Drawing", "Gui" },
}

--[[
	Copia profunda. Las tablas con Color3 se copian por referencia (son
	objetos inmutables en la práctica), el resto se clona a mano para no
	depender de deepcopy de Luau.
]]
function Config.clone(value)
	if type(value) ~= "table" then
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
	Escribe una ruta con puntos. Devuelve true si se escribió.
]]
function Config.set(root, path, value)
	local parts = {}
	for part in string.gmatch(path, "[^%.]+") do
		table.insert(parts, part)
	end
	if #parts == 0 then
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

	local function fixNumber(path, minValue, maxValue)
		local value = Config.get(cfg, path)
		local normalized = clampNumber(value, minValue, maxValue, value)
		if normalized ~= value then
			Config.set(cfg, path, normalized)
			table.insert(fixes, path .. " fuera de rango -> " .. tostring(normalized))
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

	fixNumber("esp.maxDistance", 0, 5000, 400)
	fixNumber("esp.maxFOV", 0, 2000, 0)
	fixNumber("esp.thickness", 1, 6, 1)
	fixNumber("esp.cornerSize", 2, 80, 12)
	fixNumber("hitbox.scale", 0.25, 20, 4)
	fixNumber("hitbox.cameraHitboxSize", 1, 100, 8)
	fixNumber("hitbox.cameraHitboxOffset", -50, 50, 0)

	fixEnum("esp.boxStyle", Config.VALID.boxStyle)
	fixEnum("esp.renderMode", Config.VALID.renderMode)
	fixEnum("hitbox.scope", Config.VALID.scope)
	fixEnum("hitbox.partMode", Config.VALID.partMode)

	local espEnabled = Config.get(cfg, "esp.enabled")
	if espEnabled ~= true and espEnabled ~= false then
		Config.set(cfg, "esp.enabled", false)
		table.insert(fixes, "esp.enabled no es booleano -> false")
	end

	local hitboxEnabled = Config.get(cfg, "hitbox.enabled")
	if hitboxEnabled ~= true and hitboxEnabled ~= false then
		Config.set(cfg, "hitbox.enabled", false)
		table.insert(fixes, "hitbox.enabled no es booleano -> false")
	end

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

return Util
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
		target:hideAll()
		target:destroy()

	rect = { x, y, w, h } en píxeles de viewport.
]]

local Players = game:GetService("Players")

local Render = {}
Render.__index = Render

-- forward declaration: los backends arman sus targets con decorate()
local decorate

local COLOR_KEYS = { "box", "health", "name", "distance", "tracer" }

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

	target.healthBg = makeDrawing("Square")
	target.health = makeDrawing("Square")
	target.name = makeDrawing("Text")
	target.distance = makeDrawing("Text")
	target.tracer = makeDrawing("Line")

	if target.healthBg then
		target.healthBg.Filled = true
		target.healthBg.Color = Color3.fromRGB(0, 0, 0)
		target.healthBg.Transparency = 0.35
	end
	if target.health then
		target.health.Filled = true
	end
	if target.name then
		target.name.Center = true
		target.name.Outline = true
		target.name.Size = Vector2.new(0, 13)
	end
	if target.distance then
		target.distance.Center = true
		target.distance.Outline = true
		target.distance.Size = Vector2.new(0, 12)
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
	instance.Parent = parent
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

	target.name = new("TextLabel", {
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

	target.distance = new("TextLabel", {
		BackgroundTransparency = 1,
		Font = Enum.Font.Gotham,
		TextSize = 12,
		TextColor3 = Color3.fromRGB(190, 190, 190),
		TextStrokeTransparency = 0.6,
		TextStrokeColor3 = Color3.fromRGB(0, 0, 0),
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.fromOffset(240, 14),
		Position = UDim2.fromOffset(-120, 0),
	}, root)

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
-- interfaz común de targets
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
	local drawing = target[kind]
	if not drawing then
		return
	end
	drawing.Text = text
	drawing.Color = color
	drawing.Size = Vector2.new(0, size)
	drawing.Center = centered and true or false
	drawing.Outline = outline and true or false
	if centered then
		drawing.Position = Vector2.new(position.X, position.Y)
	else
		drawing.Position = Vector2.new(position.X, position.Y)
	end
	drawing.Visible = true
end

local function applyTextToGui(target, kind, text, position, color, size, centered, outline)
	local label = target[kind]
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
	local angle = math.deg(math.atan2(dy, dx))

	target.tracer.BackgroundColor3 = color
	target.tracer.Position = UDim2.fromOffset((from.X + to.X) * 0.5, (from.Y + to.Y) * 0.5)
	target.tracer.Size = UDim2.fromOffset(length, thickness)
	target.tracer.Rotation = angle
	target.tracer.Visible = true
end

local function hideDrawing(target)
	for _, drawing in ipairs(target.box) do
		drawing.Visible = false
	end
	for _, drawing in ipairs(target.corners) do
		drawing.Visible = false
	end
	for _, key in ipairs(COLOR_KEYS) do
		local element = target[key]
		if element and element.Visible ~= nil then
			element.Visible = false
		end
	end
	if target.healthBg then
		target.healthBg.Visible = false
	end
	if target.tracer then
		target.tracer.Visible = false
	end
end

local function hideGui(target)
	target.box.Visible = false
	target.healthBg.Visible = false
	target.health.Visible = false
	target.name.Visible = false
	target.distance.Visible = false
	target.tracer.Visible = false
	for _, frame in ipairs(target.corners) do
		frame.Visible = false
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
			if self.healthBg then
				self.healthBg:Remove()
			end
			if self.health then
				self.health:Remove()
			end
			if self.name then
				self.name:Remove()
			end
			if self.distance then
				self.distance:Remove()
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
		- nombre y distancia
		- tracer desde el centro inferior de la pantalla
		- color distinto cuando el objetivo está tapado por geometría

	La caja se calcula con el AABB del personaje en espacio mundo y se
	proyecta a mano (ver Util.project). Los accessories no entran en el
	cálculo.
]]

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local Util = __esp_require("Util")
local Render = __esp_require("Render")

local Esp = {}
Esp.__index = Esp

function Esp.new(ctx)
	local self = setmetatable({}, Esp)

	self.ctx = ctx
	self.config = ctx.config
	self.backend = Render.new(ctx.config.esp.renderMode)
	self.targets = {}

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
	if self.backend and self.backend.destroy then
		self.backend:destroy()
	end
	self.backend = Render.new(self.config.esp.renderMode)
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
	-- dejarlo explícito no depende de esa Implementación
	local result = Workspace:Raycast(origin, direction.Unit, self.rayParams)
	if result == nil then
		return true
	end
	return result.Instance:IsDescendantOf(character)
end

function Esp:getTarget(player)
	local target = self.targets[player]
	if not target then
		target = self.backend:newTarget()
		self.targets[player] = target
	end
	return target
end

--[[
	Dibuja un objetivo. Primero se oculta todo lo del target y después se
	activan solo los elementos que la configuración pide: así apagar un
	elemento no deja restos del frame anterior.
]]
function Esp:drawTarget(player, character, humanoid, rect, distance, camera, viewport)
	local cfg = self.config.esp
	local target = self:getTarget(player)

	target:hideAll()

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

	if cfg.showName then
		target:setText(
			"name",
			Util.playerLabel(player),
			Vector2.new(rect.x + rect.w * 0.5, rect.y - 16),
			cfg.nameColor,
			13,
			true,
			cfg.outlineText
		)
	end

	if cfg.showDistance then
		target:setText(
			"distance",
			Util.distanceText(distance),
			Vector2.new(rect.x + rect.w * 0.5, rect.y + rect.h + 8),
			cfg.distanceColor,
			12,
			true,
			cfg.outlineText
		)
	end

	if cfg.showTracer then
		local origin = Vector2.new(viewport.X * 0.5, viewport.Y)
		target:setTracer(
			origin,
			Vector2.new(rect.x + rect.w * 0.5, rect.y + rect.h * 0.5),
			cfg.tracerColor,
			cfg.thickness
		)
	end
end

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

local NOTHING = {}

function Esp:Update()
	local cfg = self.config.esp
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end

	if not cfg.enabled then
		self:hideStale(NOTHING)
		return
	end

	local localPlayer = Players.LocalPlayer
	local viewport = camera.ViewportSize
	local seen = {}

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
							local minPosition, maxPosition = Util.characterBounds(character)

							if minPosition then
								local rect, inFront = Util.projectBounds(camera, minPosition, maxPosition)

								if inFront and Util.rectVisible(rect, viewport) then
									self:drawTarget(player, character, humanoid, rect, distance, camera, viewport)
									seen[player] = true
								end
							end
						end
					end
				end
			end
		end
	end

	self:hideStale(seen)
end

function Esp:Start()
	self.running = true
end

function Esp:Stop()
	self.running = false
	for player, target in pairs(self.targets) do
		target:destroy()
		self.targets[player] = nil
	end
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
			Las dos cosas a la vez.

	Cámara:
		hitbox.cameraHitbox crea una parte invisible anclada a la cámara.
		Es una instancia creada desde el cliente, así que tampoco replica
		al servidor: solo sirve con hit detection del lado del cliente.

	Las partes se guardan antes de tocarse, así que Stop() deja el
	personaje exactamente como estaba.
]]

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local Hitbox = {}
Hitbox.__index = Hitbox

local ROOT_PART = "HumanoidRootPart"

--[[
	Partes del cuerpo: funcionan en R6 y R15 (las que no existen en el
	rig actual se ignoran).
]]
local BODY_PARTS = {
	ROOT_PART,
	"Head",
	"Torso",
	"UpperTorso",
	"LowerTorso",
	"Left Arm",
	"Right Arm",
	"Left Leg",
	"Right Leg",
	"LeftUpperArm",
	"LeftLowerArm",
	"LeftHand",
	"LeftUpperLeg",
	"LeftLowerLeg",
	"LeftFoot",
	"RightUpperArm",
	"RightLowerArm",
	"RightHand",
	"RightUpperLeg",
	"RightLowerLeg",
	"RightFoot",
}

function Hitbox.new(ctx)
	local self = setmetatable({}, Hitbox)

	self.ctx = ctx
	self.config = ctx.config

	-- part -> estado original
	self.saved = setmetatable({}, { __mode = "k" })
	-- character -> { parts = {...}, scale = ... }
	self.records = setmetatable({}, { __mode = "k" })

	self.cameraPart = nil
	self.enabled = false
	self.playerLeaving = nil

	return self
end

--------------------------------------------------------------------------
-- estado original
--------------------------------------------------------------------------

function Hitbox:savePart(part)
	local saved = self.saved[part]
	if not saved then
		saved = {
			size = part.Size,
			transparency = part.Transparency,
			canCollide = part.CanCollide,
			canTouch = part.CanTouch,
			canQuery = part.CanQuery,
			massless = part.Massless,
		}
		self.saved[part] = saved
	end
	return saved
end

function Hitbox:restorePart(part)
	local saved = self.saved[part]
	if not saved then
		return
	end
	if part.Parent then
		part.Size = saved.size
		part.Transparency = saved.transparency
		part.CanCollide = saved.canCollide
		part.CanTouch = saved.canTouch
		part.CanQuery = saved.canQuery
		part.Massless = saved.massless
	end
	self.saved[part] = nil
end

--------------------------------------------------------------------------
-- aplicación
--------------------------------------------------------------------------

--[[
	Escala una parte y deja el personaje en un estado coherente:

		- CanQuery queda true para que el raycast siga impactando
		- Massless evita que el peso de una hitbox gigante empuje al
		  personaje (o lo hunda en el piso)
		- CanCollide se respeta si keepCollision está activo: en el
		  personaje LOCAL poner CanCollide=false en torso y piernas te
		  hace caer al vacío
]]
function Hitbox:expandPart(part, isLocal)
	local cfg = self.config.hitbox
	local saved = self:savePart(part)

	if math.abs(cfg.scale - 1) < 0.0001 then
		return
	end

	part.Size = saved.size * cfg.scale
	part.Massless = true
	part.CanQuery = true

	local isRoot = part.Name == ROOT_PART
	local hide = isRoot and cfg.invisible or (cfg.hideBody and cfg.invisible)
	if hide then
		part.Transparency = 1
	end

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

function Hitbox:restoreCharacter(character)
	local record = self.records[character]
	if not record then
		return
	end
	for _, part in ipairs(record.parts) do
		self:restorePart(part)
	end
	self.records[character] = nil
end

function Hitbox:restoreAll()
	for character in pairs(self.records) do
		self:restoreCharacter(character)
	end
	-- las partes que no estaban en ningún record (por ejemplo, si el
	-- personaje murió en medio) se restauran igual
	for part in pairs(self.saved) do
		self:restorePart(part)
	end
end

--[[
	Aplica (o re-aplica) la expansión sobre un personaje.
	Se re-aplica solo si cambió la configuración o el personaje es nuevo.
]]
function Hitbox:applyCharacter(character, isLocal)
	local cfg = self.config.hitbox
	local record = self.records[character]

	if record then
		local same = record.scale == cfg.scale
			and record.invisible == cfg.invisible
			and record.hideBody == cfg.hideBody
			and record.keepCollision == cfg.keepCollision
			and record.partMode == cfg.partMode
			and record.scope == cfg.scope
		if same then
			return
		end
		self:restoreCharacter(character)
	end

	local names = cfg.partMode == "Body" and BODY_PARTS or { ROOT_PART }
	local parts = {}

	for _, name in ipairs(names) do
		local part = character:FindFirstChild(name)
		if part and part:IsA("BasePart") then
			self:expandPart(part, isLocal)
			table.insert(parts, part)
		end
	end

	self.records[character] = {
		parts = parts,
		scale = cfg.scale,
		invisible = cfg.invisible,
		hideBody = cfg.hideBody,
		keepCollision = cfg.keepCollision,
		partMode = cfg.partMode,
		scope = cfg.scope,
	}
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
	local cfg = self.config.hitbox
	local localPlayer = Players.LocalPlayer

	for _, player in ipairs(Players:GetPlayers()) do
		if self:inScope(player, localPlayer) then
			local character = player.Character
			if character then
				self:applyCharacter(character, player == localPlayer)
			end
		end
	end
end

--------------------------------------------------------------------------
-- hitbox de cámara
--------------------------------------------------------------------------

function Hitbox:destroyCameraHitbox()
	if self.cameraPart then
		self.cameraPart:Destroy()
		self.cameraPart = nil
	end
end

function Hitbox:updateCameraHitbox()
	local cfg = self.config.hitbox

	if not cfg.enabled or not cfg.cameraHitbox then
		self:destroyCameraHitbox()
		return
	end

	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end

	if not self.cameraPart then
		local part = Instance.new("Part")
		part.Name = "VVV_CameraHitbox"
		part.Anchored = true
		part.CanCollide = false
		part.CanTouch = false
		part.CanQuery = true
		part.CastShadow = false
		part.Transparency = 1
		part.Massless = true
		part.Size = Vector3.new(cfg.cameraHitboxSize, cfg.cameraHitboxSize, cfg.cameraHitboxSize)
		part.Parent = Workspace
		self.cameraPart = part
	end

	local size = cfg.cameraHitboxSize
	self.cameraPart.Size = Vector3.new(size, size, size)
	self.cameraPart.CFrame = camera.CFrame * CFrame.new(0, 0, -cfg.cameraHitboxOffset)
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
		for _, part in ipairs(record.parts) do
			self:restorePart(part)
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
end

function Hitbox:Update()
	local cfg = self.config.hitbox

	if not cfg.enabled then
		if self.enabled then
			self:restoreAll()
		end
		self:destroyCameraHitbox()
		return
	end

	self:applyAll()
	self:updateCameraHitbox()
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
-- Panel
-- =====================================================
__esp_modules["Panel"] = function()
--[[
	ESP.Panel — panel de control propio (fallback sin NOVA).

	Si el executor ya tiene NOVA UI cargado, el panel lo arma examples/
	esp_nova_demo.lua con los componentes del framework. Este módulo es
	el plan B: una ventana autocontenida, sin assets externos, con el mismo
	set de controles (toggle, slider, dropdown, color, keybind, botón).

	Estética: fondo oscuro, esquinas redondeadas, bordes de 1px, todo con
	instancias de Roblox.
]]

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local Config = __esp_require("Config")
local Util = __esp_require("Util")

local Panel = {}
Panel.__index = Panel

local THEME = {
	background = Color3.fromRGB(11, 14, 20),
	surface = Color3.fromRGB(18, 23, 34),
	surfaceActive = Color3.fromRGB(26, 34, 50),
	stroke = Color3.fromRGB(38, 46, 64),
	text = Color3.fromRGB(232, 238, 248),
	textDim = Color3.fromRGB(150, 162, 184),
	accent = Color3.fromRGB(76, 141, 255),
	success = Color3.fromRGB(90, 220, 120),
}

local PALETTE = {
	Color3.fromRGB(255, 255, 255),
	Color3.fromRGB(90, 255, 130),
	Color3.fromRGB(255, 90, 90),
	Color3.fromRGB(255, 200, 60),
	Color3.fromRGB(76, 141, 255),
	Color3.fromRGB(190, 90, 255),
	Color3.fromRGB(255, 140, 60),
	Color3.fromRGB(120, 120, 120),
}

local function make(className, properties, parent)
	local instance = Instance.new(className)
	for key, value in pairs(properties or {}) do
		instance[key] = value
	end
	if parent then
		instance.Parent = parent
	end
	return instance
end

local function round(instance, radius)
	make("UICorner", { CornerRadius = UDim.new(0, radius) }, instance)
end

local function stroke(instance, color, thickness)
	return make("UIStroke", {
		Color = color,
		Thickness = thickness or 1,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, instance)
end

function Panel.new(ctx)
	local self = setmetatable({}, Panel)

	self.ctx = ctx
	self.config = ctx.config
	self.controls = {}
	self.pages = {}
	self.tabs = {}
	self.current = nil
	self.built = false

	return self
end

--------------------------------------------------------------------------
-- helpers de layout
--------------------------------------------------------------------------

function Panel:createRow(page, spec)
	local row = make("Frame", {
		Name = "Row",
		Size = UDim2.new(1, -8, 0, 30),
		BackgroundTransparency = 1,
	}, page)

	local label = make("TextLabel", {
		BackgroundTransparency = 1,
		Font = Enum.Font.Gotham,
		Size = UDim2.new(0.55, -4, 1, 0),
		Position = UDim2.fromOffset(4, 0),
		Text = spec.label or "",
		TextColor3 = THEME.textDim,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	}, row)

	local control = nil

	if spec.kind == "toggle" then
		control = make("TextButton", {
			Size = UDim2.fromOffset(52, 22),
			Position = UDim2.new(1, -56, 0.5, -11),
			BackgroundColor3 = THEME.surfaceActive,
			BorderSizePixel = 0,
			Text = "OFF",
			TextColor3 = THEME.textDim,
			TextSize = 11,
			Font = Enum.Font.GothamBold,
			AutoButtonColor = false,
		}, row)
		round(control, 6)
		stroke(control, THEME.stroke, 1)

		local function refresh()
			local value = self.ctx.get(spec.path)
			if value then
				control.BackgroundColor3 = THEME.success
				control.TextColor3 = Color3.fromRGB(8, 20, 12)
				control.Text = "ON"
			else
				control.BackgroundColor3 = THEME.surfaceActive
				control.TextColor3 = THEME.textDim
				control.Text = "OFF"
			end
		end

		control.Activated:Connect(function()
			local value = self.ctx.get(spec.path)
			self.ctx.set(spec.path, not value)
			refresh()
		end)

		self.controls[#self.controls + 1] = refresh
		refresh()
	elseif spec.kind == "slider" then
		local minValue = spec.min or 0
		local maxValue = spec.max or 100
		local step = spec.step or 1

		local track = make("Frame", {
			Size = UDim2.new(0.45, -6, 0, 14),
			Position = UDim2.new(0.55, 0, 0.5, -7),
			BackgroundColor3 = THEME.surfaceActive,
			BorderSizePixel = 0,
		}, row)
		round(track, 4)

		local fill = make("Frame", {
			Size = UDim2.fromScale(0, 1),
			BackgroundColor3 = THEME.accent,
			BorderSizePixel = 0,
		}, track)
		round(fill, 4)

		local valueLabel = make("TextLabel", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(64, 20),
			Position = UDim2.new(1, -68, 0.5, -10),
			Text = "0",
			TextColor3 = THEME.text,
			TextSize = 11,
			Font = Enum.Font.GothamBold,
			TextXAlignment = Enum.TextXAlignment.Right,
		}, row)

		local function refresh()
			local value = tonumber(self.ctx.get(spec.path)) or minValue
			local fraction = (value - minValue) / (maxValue - minValue)
			fraction = Util.clamp(fraction, 0, 1)
			fill.Size = UDim2.fromScale(fraction, 1)
			local suffix = spec.suffix or ""
			valueLabel.Text = tostring(value) .. suffix
		end

		local function applyFromPointer()
			local mouse = UserInputService:GetMouseLocation()
			local width = math.max(1, track.AbsoluteSize.X)
			local relative = mouse.X - track.AbsolutePosition.X
			local fraction = Util.clamp(relative / width, 0, 1)
			local raw = minValue + (maxValue - minValue) * fraction
			local snapped = math.floor(raw / step + 0.5) * step
			snapped = Util.clamp(snapped, minValue, maxValue)
			if math.abs(snapped - (tonumber(self.ctx.get(spec.path)) or 0)) > 0.0001 then
				self.ctx.set(spec.path, snapped)
			end
			refresh()
		end

		local dragging = false
		track.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1
				or input.UserInputType == Enum.UserInputType.Touch then
				dragging = true
				applyFromPointer()
			end
		end)
		UserInputService.InputChanged:Connect(function(input)
			if dragging then
				if input.UserInputType == Enum.UserInputType.MouseMovement
					or input.UserInputType == Enum.UserInputType.Touch then
					applyFromPointer()
				end
			end
		end)
		UserInputService.InputEnded:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1
				or input.UserInputType == Enum.UserInputType.Touch then
				dragging = false
			end
		end)

		self.controls[#self.controls + 1] = refresh
		refresh()
	elseif spec.kind == "dropdown" then
		control = make("TextButton", {
			Size = UDim2.new(0.45, -6, 0, 22),
			Position = UDim2.new(0.55, 0, 0.5, -11),
			BackgroundColor3 = THEME.surfaceActive,
			BorderSizePixel = 0,
			Text = "",
			TextColor3 = THEME.text,
			TextSize = 11,
			Font = Enum.Font.Gotham,
			AutoButtonColor = false,
		}, row)
		round(control, 6)
		stroke(control, THEME.stroke, 1)

		local function refresh()
			local value = self.ctx.get(spec.path)
			control.Text = tostring(value)
		end

		control.Activated:Connect(function()
			local options = spec.options or {}
			if #options == 0 then
				return
			end
			local current = self.ctx.get(spec.path)
			local index = 1
			for i, option in ipairs(options) do
				if option == current then
					index = i
					break
				end
			end
			local nextValue = options[(index % #options) + 1]
			self.ctx.set(spec.path, nextValue)
			refresh()
		end)

		self.controls[#self.controls + 1] = refresh
		refresh()
	elseif spec.kind == "color" then
		local holder = make("Frame", {
			Size = UDim2.new(0.45, -6, 0, 18),
			Position = UDim2.new(0.55, 0, 0.5, -9),
			BackgroundTransparency = 1,
		}, row)

		local swatches = {}
		for index, color in ipairs(PALETTE) do
			local swatch = make("TextButton", {
				Size = UDim2.fromOffset(14, 14),
				Position = UDim2.fromOffset((index - 1) * 17, 2),
				BackgroundColor3 = color,
				BorderSizePixel = 0,
				Text = "",
				AutoButtonColor = false,
			}, holder)
			round(swatch, 3)
			local outline = stroke(swatch, THEME.text, 1)
			outline.Transparency = 1
			table.insert(swatches, { button = swatch, outline = outline, color = color })
		end

		local function refresh()
			local value = self.ctx.get(spec.path)
			for _, entry in ipairs(swatches) do
				if value and entry.color.R == value.R and entry.color.G == value.G and entry.color.B == value.B then
					entry.outline.Transparency = 0
				else
					entry.outline.Transparency = 1
				end
			end
		end

		for _, entry in ipairs(swatches) do
			entry.button.Activated:Connect(function()
				self.ctx.set(spec.path, entry.color)
				refresh()
			end)
		end

		self.controls[#self.controls + 1] = refresh
		refresh()
	elseif spec.kind == "keybind" then
		control = make("TextButton", {
			Size = UDim2.new(0.45, -6, 0, 22),
			Position = UDim2.new(0.55, 0, 0.5, -11),
			BackgroundColor3 = THEME.surfaceActive,
			BorderSizePixel = 0,
			Text = "",
			TextColor3 = THEME.text,
			TextSize = 11,
			Font = Enum.Font.Gotham,
			AutoButtonColor = false,
		}, row)
		round(control, 6)
		stroke(control, THEME.stroke, 1)

		local function refresh()
			control.Text = Util.keyName(self.ctx.get(spec.path))
		end

		control.Activated:Connect(function()
			control.Text = "..."
			if self.ctx.input then
				self.ctx.input:Capture(function(keyCode)
					self.ctx.set(spec.path, keyCode)
					refresh()
				end)
			end
		end)

		self.controls[#self.controls + 1] = refresh
		refresh()
	elseif spec.kind == "button" then
		control = make("TextButton", {
			Size = UDim2.new(0.45, -6, 0, 22),
			Position = UDim2.new(0.55, 0, 0.5, -11),
			BackgroundColor3 = THEME.surfaceActive,
			BorderSizePixel = 0,
			Text = spec.label or "Acción",
			TextColor3 = THEME.text,
			TextSize = 11,
			Font = Enum.Font.Gotham,
			AutoButtonColor = false,
		}, row)
		round(control, 6)
		stroke(control, THEME.stroke, 1)

		control.Activated:Connect(function()
			if spec.action then
				spec.action()
			end
		end)
	elseif spec.kind == "label" then
		label.Text = spec.text or ""
		label.Size = UDim2.new(1, -8, 1, 0)
		label.TextColor3 = THEME.textDim
		label.TextWrapped = true
		label.TextSize = 11
	end

	return row
end

--------------------------------------------------------------------------
-- especificación de la interfaz
--------------------------------------------------------------------------

function Panel:buildSpec()
	local engine = self.ctx.engine

	return {
		{
			name = "ESP",
			rows = {
				{ kind = "toggle", path = "esp.enabled", label = "ESP" },
				{ kind = "toggle", path = "esp.showName", label = "Nombre" },
				{ kind = "toggle", path = "esp.showDistance", label = "Distancia" },
				{ kind = "toggle", path = "esp.showHealth", label = "Vida" },
				{ kind = "toggle", path = "esp.showTracer", label = "Tracer" },
				{ kind = "toggle", path = "esp.teamCheck", label = "Solo enemigos" },
				{ kind = "toggle", path = "esp.visibleCheck", label = "Check visible" },
				{ kind = "dropdown", path = "esp.boxStyle", label = "Estilo de caja", options = Config.VALID.boxStyle },
				{ kind = "dropdown", path = "esp.renderMode", label = "Render", options = Config.VALID.renderMode },
				{
					kind = "slider",
					path = "esp.maxDistance",
					label = "Distancia máx",
					min = 0,
					max = 5000,
					step = 25,
					suffix = " studs",
				},
				{
					kind = "slider",
					path = "esp.maxFOV",
					label = "FOV máx",
					min = 0,
					max = 2000,
					step = 5,
					suffix = " studs",
				},
				{
					kind = "slider",
					path = "esp.thickness",
					label = "Grosor",
					min = 1,
					max = 6,
					step = 1,
				},
				{
					kind = "slider",
					path = "esp.cornerSize",
					label = "Esquinas",
					min = 2,
					max = 80,
					step = 2,
					suffix = " px",
				},
				{ kind = "color", path = "esp.boxColor", label = "Color de caja" },
				{ kind = "color", path = "esp.tracerColor", label = "Color de tracer" },
			},
		},
		{
			name = "Hitbox",
			rows = {
				{ kind = "toggle", path = "hitbox.enabled", label = "Hitbox expander" },
				{ kind = "dropdown", path = "hitbox.scope", label = "Objetivo", options = Config.VALID.scope },
				{ kind = "dropdown", path = "hitbox.partMode", label = "Partes", options = Config.VALID.partMode },
				{
					kind = "slider",
					path = "hitbox.scale",
					label = "Escala",
					min = 0.25,
					max = 20,
					step = 0.25,
					suffix = "x",
				},
				{ kind = "toggle", path = "hitbox.invisible", label = "Ocultar hitbox" },
				{ kind = "toggle", path = "hitbox.hideBody", label = "Ocultar cuerpo" },
				{ kind = "toggle", path = "hitbox.keepCollision", label = "Mantener colisión" },
				{ kind = "toggle", path = "hitbox.cameraHitbox", label = "Hitbox de cámara" },
				{
					kind = "slider",
					path = "hitbox.cameraHitboxSize",
					label = "Tamaño cámara",
					min = 1,
					max = 100,
					step = 1,
					suffix = " studs",
				},
				{
					kind = "slider",
					path = "hitbox.cameraHitboxOffset",
					label = "Offset cámara",
					min = -50,
					max = 50,
					step = 1,
					suffix = " studs",
				},
				{
					kind = "button",
					label = "Restaurar ahora",
					action = function()
						if engine and engine.RestoreHitbox then
							engine.RestoreHitbox()
						end
					end,
				},
			},
		},
		{
			name = "Teclas",
			rows = {
				{ kind = "keybind", path = "keys.esp", label = "Toggle ESP" },
				{ kind = "keybind", path = "keys.hitbox", label = "Toggle hitbox" },
				{ kind = "keybind", path = "keys.panel", label = "Mostrar panel" },
				{
					kind = "button",
					label = "Defaults",
					action = function()
						if engine and engine.ResetConfig then
							engine.ResetConfig()
						end
					end,
				},
			},
		},
	}
end

--------------------------------------------------------------------------
-- construcción
--------------------------------------------------------------------------

function Panel:Build()
	if self.built then
		return self
	end

	local player = Players.LocalPlayer
	local playerGui = player and player:FindFirstChildOfClass("PlayerGui")
	if not playerGui then
		playerGui = player and player:WaitForChild("PlayerGui")
	end

	local gui = make("ScreenGui", {
		Name = "VVV_ESP_Panel",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = 220,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, playerGui)
	self.gui = gui

	local root = make("Frame", {
		Name = "Root",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(380, 470),
		BackgroundColor3 = THEME.background,
		BorderSizePixel = 0,
		Active = true,
	}, gui)
	round(root, 10)
	stroke(root, THEME.stroke, 1)
	self.root = root

	local titleBar = make("Frame", {
		Name = "TitleBar",
		Size = UDim2.new(1, 0, 0, 36),
		BackgroundColor3 = THEME.surface,
		BorderSizePixel = 0,
		Active = true,
	}, root)
	round(titleBar, 10)
	make("Frame", {
		Size = UDim2.new(1, 0, 0, 12),
		Position = UDim2.fromOffset(0, 24),
		BackgroundColor3 = THEME.surface,
		BorderSizePixel = 0,
	}, titleBar)

	make("TextLabel", {
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBold,
		Size = UDim2.new(1, -80, 1, 0),
		Position = UDim2.fromOffset(14, 0),
		Text = "ESP · HITBOX",
		TextColor3 = THEME.text,
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, titleBar)

	local function titleButton(text, offset, callback)
		local button = make("TextButton", {
			Size = UDim2.fromOffset(24, 24),
			Position = UDim2.new(1, offset, 0, 6),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Text = text,
			TextColor3 = THEME.textDim,
			TextSize = 14,
			Font = Enum.Font.GothamBold,
			AutoButtonColor = false,
		}, titleBar)
		button.Activated:Connect(callback)
		return button
	end

	titleButton("–", -30, function()
		self:Minimize()
	end)
	titleButton("×", -54, function()
		self:Close()
	end)

	local tabStrip = make("Frame", {
		Name = "Tabs",
		Size = UDim2.new(1, 0, 0, 30),
		Position = UDim2.fromOffset(0, 36),
		BackgroundTransparency = 1,
	}, root)
	make("UIListLayout", {
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 4),
		FillDirection = Enum.FillDirection.Horizontal,
	}, tabStrip)
	make("UIPadding", {
		PaddingLeft = UDim.new(0, 10),
		PaddingRight = UDim.new(0, 10),
		PaddingTop = UDim.new(0, 4),
	}, tabStrip)

	local content = make("ScrollingFrame", {
		Name = "Content",
		Size = UDim2.new(1, 0, 1, -66),
		Position = UDim2.fromOffset(0, 66),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		CanvasSize = UDim2.fromOffset(0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 3,
		ScrollBarImageColor3 = THEME.stroke,
	}, root)
	make("UIListLayout", {
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 6),
	}, content)
	make("UIPadding", {
		PaddingTop = UDim.new(0, 8),
		PaddingBottom = UDim.new(0, 8),
		PaddingLeft = UDim.new(0, 14),
		PaddingRight = UDim.new(0, 14),
	}, content)
	self.content = content

	local footer = make("TextLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -20, 0, 18),
		Position = UDim2.new(0, 10, 1, -24),
		Text = "",
		TextColor3 = THEME.textDim,
		TextSize = 10,
		Font = Enum.Font.Gotham,
		TextXAlignment = Enum.TextXAlignment.Center,
	}, root)
	self.footer = footer

	local spec = self:buildSpec()
	for index, tabSpec in ipairs(spec) do
		local page = make("Frame", {
			Name = "Page_" .. tabSpec.name,
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Visible = false,
		}, content)
		table.insert(self.pages, page)

		local button = make("TextButton", {
			Size = UDim2.fromOffset(90, 22),
			BackgroundColor3 = THEME.surface,
			BorderSizePixel = 0,
			Text = tabSpec.name,
			TextColor3 = THEME.textDim,
			TextSize = 11,
			Font = Enum.Font.Gotham,
			AutoButtonColor = false,
			LayoutOrder = index,
		}, tabStrip)
		round(button, 6)
		stroke(button, THEME.stroke, 1)
		table.insert(self.tabs, { button = button, page = page, name = tabSpec.name })

		for _, rowSpec in ipairs(tabSpec.rows) do
			self:createRow(page, rowSpec)
		end
	end

	self:SelectTab(self.tabs[1])

	self:setupDrag(titleBar)
	self:Refresh()
	self.built = true
	return self
end

function Panel:setupDrag(titleBar)
	local dragging = false
	local dragStart = Vector2.new(0, 0)
	local startPosition = UDim2.new(0, 0, 0, 0)

	titleBar.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			dragStart = UserInputService:GetMouseLocation()
			startPosition = self.root.Position
		end
	end)

	UserInputService.InputChanged:Connect(function(input)
		if not dragging then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseMovement
			or input.UserInputType == Enum.UserInputType.Touch then
			local mouse = UserInputService:GetMouseLocation()
			local delta = mouse - dragStart
			self.root.Position = UDim2.new(
				startPosition.X.Scale,
				startPosition.X.Offset + delta.X,
				startPosition.Y.Scale,
				startPosition.Y.Offset + delta.Y
			)
		end
	end)

	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			dragging = false
		end
	end)
end

function Panel:SelectTab(tab)
	if not tab then
		return
	end
	for _, entry in ipairs(self.tabs) do
		local active = entry == tab
		entry.page.Visible = active
		entry.button.BackgroundColor3 = active and THEME.surfaceActive or THEME.surface
		entry.button.TextColor3 = active and THEME.text or THEME.textDim
	end
	self.current = tab
end

function Panel:Refresh()
	for _, refresh in ipairs(self.controls) do
		local ok, err = pcall(refresh)
		if not ok then
			warn("[ESP] error refrescando control:", err)
		end
	end

	if self.footer then
		local espKey = Util.keyName(self.ctx.get("keys.esp"))
		local hitboxKey = Util.keyName(self.ctx.get("keys.hitbox"))
		local panelKey = Util.keyName(self.ctx.get("keys.panel"))
		self.footer.Text = string.format(
			"%s: ESP   %s: Hitbox   %s: panel",
			espKey,
			hitboxKey,
			panelKey
		)
	end
end

function Panel:Minimize()
	local collapsed = self.root.Size.Y.Offset < 100
	local target = collapsed and UDim2.fromOffset(380, 470) or UDim2.fromOffset(380, 40)
	self.root.Size = target
	self.content.Visible = collapsed
end

function Panel:Toggle()
	if not self.gui or not self.root then
		return
	end
	self.root.Visible = not self.root.Visible
end

function Panel:Show()
	self.root.Visible = true
end

function Panel:Close()
	if self.gui then
		self.gui:Destroy()
		self.gui = nil
		self.root = nil
		self.built = false
	end
end

return Panel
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

local Config = __esp_require("Config")
local Esp = __esp_require("Esp")
local Hitbox = __esp_require("Hitbox")
local Input = __esp_require("Input")
local Panel = __esp_require("Panel")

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
end

-- =====================================================
-- entrada
-- =====================================================

return __esp_require("ESP")
