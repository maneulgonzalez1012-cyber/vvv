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
