--[[
	vanta_ui.lua — GUI estilo Rayfield Gen2, sin dependencias.

		local UI = loadstring(game:HttpGet(
			"https://raw.githubusercontent.com/maneulgonzalez1012-cyber/vvv/<COMMIT>/roblox/vanta_ui.lua"
		))()

		local win = UI:CreateWindow({
			name = "VVV",
			subtitle = "vanta creation",
			sidebarLayout = true,
		})

		local tab = win:CreateTab({ name = "Main" })
		tab:CreateSection({ name = "Movement" })
		tab:CreateToggle({
			name = "Auto Sprint",
			value = false,
			callback = function(on) print(on) end,
		})

	Cero assets. Todo sale de Frame, UICorner, UIStroke, UIGradient y
	Enum.Font. Los iconos son glifos de texto, no rbxassetid.

	API tomada de la documentación real de Gen2 (docs.sirius.menu/rayfield-gen2):
		CreateWindow{ name, subtitle, sidebarLayout }
		CreateTab{ name, icon }
		CreateSection / CreateButton / CreateToggle / CreateSlider
		CreateDropdown / CreateInput / CreateKeybind / CreateParagraph
		CreateDivider / CreateProgress / CreateStat / CreateLabel
		Notify{ title, content, duration }

	Cada elemento devuelve un handle con Set, Lock, Unlock, IsLocked.
	Acepta tabla o string en CreateTab ("Main" == {name="Main"}).
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local TweenInfoNew = TweenInfo.new

local UI = {}
UI.__index = UI
UI.VERSION = "1.0.0"

------------------------------------------------------------------------
-- tema
--
-- Rayfield Gen1 medía así: fondo 25,25,25 / topbar 34,34,34 / elemento
-- 35,35,35 / stroke 50,50,50. Esto es la misma jerarquía, corrida al frío
-- violeta de vanta.
------------------------------------------------------------------------

UI.Theme = {
	Background = Color3.fromRGB(10, 10, 14),
	Topbar = Color3.fromRGB(14, 14, 19),
	Surface = Color3.fromRGB(20, 20, 27),
	SurfaceHover = Color3.fromRGB(27, 27, 36),
	Stroke = Color3.fromRGB(34, 32, 42),
	Text = Color3.fromRGB(240, 240, 244),
	Subtext = Color3.fromRGB(138, 138, 150),
	Accent = Color3.fromRGB(176, 132, 255),
	AccentDim = Color3.fromRGB(98, 72, 148),
	Track = Color3.fromRGB(30, 28, 38),
	Danger = Color3.fromRGB(226, 92, 92),
}

local FONT = Enum.Font.Gotham
local FONT_BOLD = Enum.Font.GothamBold

------------------------------------------------------------------------
-- utilidades
------------------------------------------------------------------------

local function new(class, props, parent)
	local inst = Instance.new(class)
	for k, v in pairs(props) do
		inst[k] = v
	end
	inst.Parent = parent
	return inst
end

local function corner(parent, radius)
	return new("UICorner", { CornerRadius = UDim.new(0, radius or 8) }, parent)
end

local function stroke(parent, color, thickness)
	return new("UIStroke", {
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Color = color or UI.Theme.Stroke,
		Thickness = thickness or 1,
	}, parent)
end

local function tween(inst, props, secs, style)
	local t =
		TweenService:Create(inst, TweenInfoNew(secs, style or Enum.EasingStyle.Quint, Enum.EasingDirection.Out), props)
	t:Play()
	return t
end

local function round(x, step)
	step = step or 1
	return math.floor(x / step + 0.5) * step
end

-- TextLabel no tiene AnchorPoint. Cualquier alineación vertical se resuelve
-- con un Frame contenedor: el Frame lleva el anchor y el TextLabel lo llena.
-- Devuelve el frame; el label real queda como hijo.
local function label(parent, text, size, color, order, bold)
	local frame = new("Frame", {
		Name = "Label",
		BackgroundTransparency = 1,
		AutomaticSize = Enum.AutomaticSize.XY,
		Size = UDim2.fromOffset(0, 0),
		LayoutOrder = order or 0,
	}, parent)

	local lbl = new("TextLabel", {
		BackgroundTransparency = 1,
		Font = bold and FONT_BOLD or FONT,
		Text = text,
		TextColor3 = color or UI.Theme.Text,
		TextSize = size or 13,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
		AutomaticSize = Enum.AutomaticSize.XY,
		Size = UDim2.fromOffset(0, 0),
	}, frame)

	return frame, lbl
end

------------------------------------------------------------------------
-- notificaciones
------------------------------------------------------------------------

local function buildNotify(screenGui)
	local holder = new("Frame", {
		Name = "Notifications",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -16, 0, 16),
		Size = UDim2.fromOffset(280, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		ZIndex = 50,
	}, screenGui)

	new("UIListLayout", {
		SortOrder = Enum.SortOrder.LayoutOrder,
		VerticalAlignment = Enum.VerticalAlignment.Top,
		HorizontalAlignment = Enum.HorizontalAlignment.Right,
		Padding = UDim.new(0, 8),
	}, holder)

	local count = 0

	local function notify(opts)
		count = count + 1
		local lifetime = opts.duration or 4
		local accent = opts.color or UI.Theme.Accent

		local card = new("Frame", {
			Name = "Toast",
			Size = UDim2.fromOffset(280, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundColor3 = UI.Theme.Surface,
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			LayoutOrder = -count,
			ClipsDescendants = true,
		}, holder)
		corner(card, 10)

		-- barra de acento a la izquierda, con margen vertical para que no se
		-- coma las esquinas redondeadas del toast
		local edge = new("Frame", {
			Name = "Edge",
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 10, 0.5, 0),
			Size = UDim2.new(0, 2, 1, -16),
			BackgroundColor3 = accent,
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
		}, card)
		new("UICorner", { CornerRadius = UDim.new(1, 0) }, edge)

		local st = stroke(card, UI.Theme.Stroke, 1)
		st.Transparency = 1

		local body = new("Frame", {
			Size = UDim2.new(1, -34, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			Position = UDim2.fromOffset(22, 0),
			BackgroundTransparency = 1,
		}, card)

		local pad = new("UIPadding", {
			PaddingTop = UDim.new(0, 12),
			PaddingBottom = UDim.new(0, 12),
		}, body)

		local col = new("UIListLayout", {
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 3),
		}, body)

		local titleHost, title = label(body, opts.title or "Notice", 13, UI.Theme.Text, 1, true)
		titleHost.Size = UDim2.new(1, 0, 0, 0)
		title.Size = UDim2.new(1, 0, 0, 0)
		title.AutomaticSize = Enum.AutomaticSize.Y
		title.TextWrapped = true
		title.TextTransparency = 1

		local contentHost, contentLabel = label(body, opts.content or "", 12, UI.Theme.Subtext, 2, false)
		contentHost.Size = UDim2.new(1, 0, 0, 0)
		contentLabel.Size = UDim2.new(1, 0, 0, 0)
		contentLabel.AutomaticSize = Enum.AutomaticSize.Y
		contentLabel.TextWrapped = true
		contentLabel.TextTransparency = 1

		-- entra deslizando desde la derecha, como el toast de AirFlow
		card.Position = UDim2.fromOffset(40, 0)
		TweenService:Create(card, TweenInfoNew(0.32, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
			BackgroundTransparency = 0,
			Position = UDim2.fromOffset(0, 0),
		}):Play()
		TweenService:Create(st, TweenInfoNew(0.32), { Transparency = 0 }):Play()
		tween(edge, { BackgroundTransparency = 0 }, 0.32)
		tween(title, { TextTransparency = 0 }, 0.3)
		tween(contentLabel, { TextTransparency = 0 }, 0.3)

		task.delay(lifetime, function()
			if not card.Parent then
				return
			end
			TweenService:Create(card, TweenInfoNew(0.28, Enum.EasingStyle.Quint, Enum.EasingDirection.In), {
				BackgroundTransparency = 1,
				Position = UDim2.fromOffset(30, 0),
			}):Play()
			tween(title, { TextTransparency = 1 }, 0.2)
			tween(contentLabel, { TextTransparency = 1 }, 0.2)
			tween(edge, { BackgroundTransparency = 1 }, 0.2)
			TweenService:Create(st, TweenInfoNew(0.2), { Transparency = 1 }):Play()
			task.delay(0.3, function()
				card:Destroy()
			end)
		end)
	end

	return notify
end

------------------------------------------------------------------------
-- elementos
------------------------------------------------------------------------

-- tarjeta base: alto automático, padding interno, sin layout propio para
-- que cada elemento ponga lo que necesite encima
local function card(parent, height)
	local frame = new("Frame", {
		Name = "Row",
		Size = UDim2.new(1, 0, 0, height or 44),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = UI.Theme.Surface,
		BorderSizePixel = 0,
	}, parent)
	corner(frame, 8)
	local st = stroke(frame, UI.Theme.Stroke, 1)
	return frame, st
end

local function header(frame, text, order)
	local row = new("Frame", {
		Name = "Header",
		Size = UDim2.new(1, -28, 0, 44),
		Position = UDim2.fromOffset(14, 0),
		BackgroundTransparency = 1,
		LayoutOrder = order or 1,
	}, frame)

	local lblHost = label(row, text, 13, UI.Theme.Text, 1, false)
	lblHost.AnchorPoint = Vector2.new(0, 0.5)
	lblHost.Position = UDim2.new(0, 0, 0.5, 0)

	return row, lblHost
end

local Elements = {}

function Elements.toggle(tab, opts)
	local frame = card(tab.container)
	local row = header(frame, opts.name or "Toggle", 1)

	local trackW, trackH = 36, 20
	local track = new("Frame", {
		Name = "Track",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, 0, 0.5, 0),
		Size = UDim2.fromOffset(trackW, trackH),
		BackgroundColor3 = UI.Theme.Track,
		BorderSizePixel = 0,
		ZIndex = 2,
	}, row)
	corner(track, trackH / 2)
	local trackStroke = stroke(track, UI.Theme.Stroke, 1)

	local knob = new("Frame", {
		Name = "Knob",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 2, 0.5, 0),
		Size = UDim2.fromOffset(trackH - 4, trackH - 4),
		BackgroundColor3 = UI.Theme.Subtext,
		BorderSizePixel = 0,
		ZIndex = 3,
	}, track)
	new("UICorner", { CornerRadius = UDim.new(1, 0) }, knob)

	local hit = new("TextButton", {
		Name = "Hit",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Text = "",
		ZIndex = 4,
	}, row)

	local value = opts.value == true
	local locked = false
	local api = {}

	local function paint(animate)
		local targetPos = value and UDim2.new(1, -(trackH - 4) - 2, 0.5, 0) or UDim2.new(0, 2, 0.5, 0)
		local targetColor = value and UI.Theme.Accent or UI.Theme.Subtext
		if animate then
			tween(knob, { Position = targetPos, BackgroundColor3 = targetColor }, 0.18)
			tween(track, { BackgroundColor3 = value and UI.Theme.AccentDim or UI.Theme.Track }, 0.18)
		else
			knob.Position = targetPos
			knob.BackgroundColor3 = targetColor
			track.BackgroundColor3 = value and UI.Theme.AccentDim or UI.Theme.Track
		end
	end

	paint(false)

	hit.MouseEnter:Connect(function()
		tween(frame, { BackgroundColor3 = UI.Theme.SurfaceHover }, 0.15)
	end)
	hit.MouseLeave:Connect(function()
		tween(frame, { BackgroundColor3 = UI.Theme.Surface }, 0.15)
	end)

	hit.Activated:Connect(function()
		if locked then
			return
		end
		value = not value
		paint(true)
		if opts.callback then
			task.spawn(opts.callback, value)
		end
	end)

	function api.Set(v)
		value = v == true
		paint(true)
	end
	function api.Get()
		return value
	end
	function api.Lock()
		locked = true
		hit.AutoButtonColor = false
		tween(row, { BackgroundTransparency = 0.55 }, 0.2)
	end
	function api.Unlock()
		locked = false
		tween(row, { BackgroundTransparency = 0 }, 0.2)
	end
	function api.IsLocked()
		return locked
	end
	function api.Remove()
		frame:Destroy()
	end

	api.set = api.Set
	return api
end

function Elements.slider(tab, opts)
	local frame = card(tab.container)
	local range = opts.range or { 0, 100 }
	local minV, maxV = range[1], range[2]
	local increment = opts.increment or 1
	local value = math.clamp(opts.value or minV, minV, maxV)
	local locked = false

	local row = header(frame, opts.name or "Slider", 1)

	local valueLabel, valueText = label(row, "", 12, UI.Theme.Accent, 2, true)
	valueLabel.AnchorPoint = Vector2.new(1, 0.5)
	valueLabel.Position = UDim2.new(1, 0, 0.5, 0)

	local function fmt(v)
		local s = tostring(v)
		if increment < 1 then
			s = string.format("%.2f", v):gsub("0+$", ""):gsub("%.$", "")
		end
		return s .. (opts.suffix and (" " .. opts.suffix) or "")
	end
	valueText.Text = fmt(value)

	-- el track se posiciona a mano con 14px de margen; la tarjeta crece 16px
	-- abajo para que el knob no toque el borde
	local track = new("Frame", {
		Name = "SliderTrack",
		Position = UDim2.fromOffset(14, 52),
		Size = UDim2.new(1, -28, 0, 4),
		BackgroundColor3 = UI.Theme.Track,
		BorderSizePixel = 0,
		ZIndex = 2,
	}, frame)
	new("UIPadding", { PaddingBottom = UDim.new(0, 18) }, frame)
	corner(track, 2)

	local fill = new("Frame", {
		Name = "Fill",
		Size = UDim2.fromScale((value - minV) / (maxV - minV), 1),
		BackgroundColor3 = UI.Theme.Accent,
		BorderSizePixel = 0,
	}, track)
	corner(fill, 2)

	local knob = new("Frame", {
		Name = "Knob",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new((value - minV) / (maxV - minV), 0, 0.5, 0),
		Size = UDim2.fromOffset(12, 12),
		BackgroundColor3 = UI.Theme.Text,
		BorderSizePixel = 0,
		ZIndex = 3,
	}, track)
	new("UICorner", { CornerRadius = UDim.new(1, 0) }, knob)

	-- zona de arrastre ancha: el track de 4px es imposible de agarrar
	local hit = new("TextButton", {
		Size = UDim2.new(1, 0, 0, 22),
		Position = UDim2.new(0, 0, 0.5, 0),
		AnchorPoint = Vector2.new(0, 0.5),
		BackgroundTransparency = 1,
		Text = "",
		ZIndex = 4,
	}, track)

	local api = {}
	local dragging = false

	local function apply(v, fire)
		value = math.clamp(round(v, increment), minV, maxV)
		local alpha = (value - minV) / (maxV - minV)
		fill.Size = UDim2.fromScale(alpha, 1)
		knob.Position = UDim2.new(alpha, 0, 0.5, 0)
		valueText.Text = fmt(value)
		if fire and opts.callback then
			task.spawn(opts.callback, value, dragging)
		end
	end

	local function fromInput(posX)
		local abs = track.AbsolutePosition.X
		local width = track.AbsoluteSize.X
		if width <= 0 then
			return
		end
		local alpha = math.clamp((posX - abs) / width, 0, 1)
		apply(minV + (maxV - minV) * alpha, true)
	end

	hit.InputBegan:Connect(function(input)
		if locked then
			return
		end
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			dragging = true
			fromInput(input.Position.X)
		end
	end)

	hit.InputEnded:Connect(function()
		dragging = false
	end)

	-- el arrastre se sigue fuera del control; si no, se suelta al salir
	UserInputService.InputChanged:Connect(function(input)
		if not dragging or locked then
			return
		end
		if
			input.UserInputType == Enum.UserInputType.MouseMovement
			or input.UserInputType == Enum.UserInputType.Touch
		then
			fromInput(input.Position.X)
		end
	end)

	UserInputService.InputEnded:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			dragging = false
		end
	end)

	function api.Set(v)
		apply(v, false)
	end
	function api.Get()
		return value
	end
	function api.Lock()
		locked = true
		tween(row, { BackgroundTransparency = 0.55 }, 0.2)
	end
	function api.Unlock()
		locked = false
		tween(row, { BackgroundTransparency = 0 }, 0.2)
	end
	function api.IsLocked()
		return locked
	end
	function api.Remove()
		frame:Destroy()
	end

	api.set = api.Set
	return api
end

function Elements.button(tab, opts)
	local frame, frameStroke = card(tab.container, 40)
	local row = new("Frame", {
		Size = UDim2.new(1, 0, 0, 40),
		BackgroundTransparency = 1,
	}, frame)
	frame.Size = UDim2.fromOffset(0, 40)
	frame.AutomaticSize = Enum.AutomaticSize.X

	local lbl, lblText = label(row, opts.name or "Button", 13, UI.Theme.Text, 1, true)
	lbl.AnchorPoint = Vector2.new(0.5, 0.5)
	lbl.Position = UDim2.new(0.5, 0, 0.5, 0)
	lblText.TextXAlignment = Enum.TextXAlignment.Center

	local hit = new("TextButton", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Text = "",
	}, row)

	local locked = false

	hit.MouseEnter:Connect(function()
		tween(frame, { BackgroundColor3 = UI.Theme.SurfaceHover }, 0.15)
		TweenService:Create(frameStroke, TweenInfoNew(0.15), { Color = UI.Theme.AccentDim }):Play()
	end)
	hit.MouseLeave:Connect(function()
		tween(frame, { BackgroundColor3 = UI.Theme.Surface }, 0.15)
		TweenService:Create(frameStroke, TweenInfoNew(0.15), { Color = UI.Theme.Stroke }):Play()
	end)

	hit.Activated:Connect(function()
		if locked then
			return
		end
		-- micro feedback: la fila baja 1px y vuelve
		local orig = frame.Position
		frame.Position = orig + UDim2.fromOffset(0, 1)
		task.delay(0.08, function()
			if frame.Parent then
				frame.Position = orig
			end
		end)
		if opts.callback then
			task.spawn(opts.callback)
		end
	end)

	local api = {}
	function api.Lock()
		locked = true
		tween(lbl, { TextTransparency = 0.5 }, 0.2)
	end
	function api.Unlock()
		locked = false
		tween(lbl, { TextTransparency = 0 }, 0.2)
	end
	function api.IsLocked()
		return locked
	end
	function api.Remove()
		frame:Destroy()
	end
	return api
end

function Elements.dropdown(tab, opts)
	local options = opts.options or {}
	local value = opts.value
	local open = false
	local locked = false

	local frame = card(tab.container)
	local row = header(frame, opts.name or "Dropdown", 1)

	local chevron, chevronText = label(row, "v", 12, UI.Theme.Subtext, 2, true)
	chevronText.TextXAlignment = Enum.TextXAlignment.Center
	chevron.AnchorPoint = Vector2.new(1, 0.5)
	chevron.Position = UDim2.new(1, 0, 0.5, 0)

	local valueLabel, valueText = label(row, value and tostring(value) or "none", 12, UI.Theme.Accent, 3, false)
	valueLabel.AnchorPoint = Vector2.new(1, 0.5)
	valueLabel.Position = UDim2.new(1, -18, 0.5, 0)

	local list = new("Frame", {
		Name = "Options",
		Size = UDim2.new(1, -28, 0, 0),
		Position = UDim2.fromOffset(14, 44),
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		LayoutOrder = 2,
	}, frame)

	local listLayout = new("UIListLayout", {
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 4),
	}, list)

	new("UIPadding", { PaddingBottom = UDim.new(0, 8) }, list)

	local buttons = {}

	local function close()
		open = false
		tween(list, { Size = UDim2.new(1, 0, 0, 0) }, 0.18)
		tween(chevron, { Rotation = 0 }, 0.18)
	end

	local function openList()
		open = true
		-- 26px por fila + 4 de padding: se sabe sin esperar a AbsoluteSize
		local total = #buttons * 30
		tween(list, { Size = UDim2.new(1, 0, 0, total) }, 0.2)
		tween(chevron, { Rotation = 180 }, 0.18)
	end

	-- una fila de la lista. Se factoriza porque SetOptions tiene que poder
	-- reconstruir la lista sin duplicar este bloque.
	local function makeOption(opt, i)
		local optBtn = new("TextButton", {
			Name = "Opt",
			Size = UDim2.new(1, 0, 0, 26),
			BackgroundColor3 = UI.Theme.Track,
			BorderSizePixel = 0,
			Text = "",
			LayoutOrder = i,
		}, list)
		corner(optBtn, 6)

		local optLabel = label(optBtn, tostring(opt), 12, UI.Theme.Text, 1, false)
		optLabel.AnchorPoint = Vector2.new(0, 0.5)
		optLabel.Position = UDim2.new(0, 10, 0.5, 0)

		optBtn.MouseEnter:Connect(function()
			tween(optBtn, { BackgroundColor3 = UI.Theme.SurfaceHover }, 0.12)
		end)
		optBtn.MouseLeave:Connect(function()
			tween(optBtn, { BackgroundColor3 = UI.Theme.Track }, 0.12)
		end)
		optBtn.Activated:Connect(function()
			if locked then
				return
			end
			value = opt
			valueText.Text = tostring(opt)
			close()
			if opts.callback then
				task.spawn(opts.callback, opt)
			end
		end)

		return optBtn
	end

	for i, opt in ipairs(options) do
		buttons[i] = makeOption(opt, i)
	end

	local hit = new("TextButton", {
		Size = UDim2.new(1, 0, 0, 44),
		BackgroundTransparency = 1,
		Text = "",
		ZIndex = 3,
	}, row)

	hit.Activated:Connect(function()
		if locked then
			return
		end
		if open then
			close()
		else
			openList()
		end
	end)

	local api = {}
	function api.Set(v)
		value = v
		valueText.Text = tostring(v)
	end
	-- reconstruye la lista en caliente (lista de jugadores, etc.)
	function api.SetOptions(newOptions)
		options = newOptions or {}
		for _, b in ipairs(buttons) do
			b:Destroy()
		end
		table.clear(buttons)
		for i, opt in ipairs(options) do
			buttons[i] = makeOption(opt, i)
		end
		if open then
			tween(list, { Size = UDim2.new(1, 0, 0, #buttons * 30) }, 0.18)
		end
	end
	function api.Get()
		return value
	end
	function api.Lock()
		locked = true
		close()
		tween(row, { BackgroundTransparency = 0.55 }, 0.2)
	end
	function api.Unlock()
		locked = false
		tween(row, { BackgroundTransparency = 0 }, 0.2)
	end
	function api.IsLocked()
		return locked
	end
	function api.Remove()
		frame:Destroy()
	end
	api.set = api.Set
	return api
end

function Elements.input(tab, opts)
	local frame = card(tab.container, 62)

	local row = new("Frame", {
		Size = UDim2.new(1, -28, 0, 24),
		Position = UDim2.fromOffset(14, 12),
		BackgroundTransparency = 1,
	}, frame)

	local lbl = label(row, opts.name or "Input", 13, UI.Theme.Text, 1, false)
	lbl.AnchorPoint = Vector2.new(0, 0.5)
	lbl.Position = UDim2.new(0, 0, 0.5, 0)

	local box = new("TextBox", {
		Name = "Box",
		Size = UDim2.new(1, -28, 0, 28),
		Position = UDim2.fromOffset(14, 36),
		BackgroundColor3 = UI.Theme.Track,
		BorderSizePixel = 0,
		Font = FONT,
		PlaceholderText = opts.placeholder or "type...",
		PlaceholderColor3 = UI.Theme.Subtext,
		Text = opts.value or "",
		TextColor3 = UI.Theme.Text,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
		ClearTextOnFocus = false,
	}, frame)
	corner(box, 6)
	local boxStroke = stroke(box, UI.Theme.Stroke, 1)

	new("UIPadding", {
		PaddingLeft = UDim.new(0, 10),
		PaddingRight = UDim.new(0, 10),
		PaddingBottom = UDim.new(0, 12),
	}, box)

	box.Focused:Connect(function()
		TweenService:Create(boxStroke, TweenInfoNew(0.15), { Color = UI.Theme.Accent }):Play()
	end)
	box.FocusLost:Connect(function(enterPressed)
		TweenService:Create(boxStroke, TweenInfoNew(0.15), { Color = UI.Theme.Stroke }):Play()
		if opts.callback then
			task.spawn(opts.callback, box.Text, enterPressed)
		end
		if opts.clearOnFocusLost then
			box.Text = ""
		end
	end)

	local api = {}
	function api.Set(v)
		box.Text = tostring(v)
	end
	function api.Get()
		return box.Text
	end
	function api.Lock()
		box.TextEditable = false
	end
	function api.Unlock()
		box.TextEditable = true
	end
	function api.IsLocked()
		return not box.TextEditable
	end
	function api.Remove()
		frame:Destroy()
	end
	return api
end

function Elements.keybind(tab, opts)
	local frame = card(tab.container, 44)
	local row = header(frame, opts.name or "Keybind", 1)

	local listening = false
	local key = opts.value or Enum.KeyCode.RightShift

	local btn = new("TextButton", {
		Name = "Bind",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, 0, 0.5, 0),
		Size = UDim2.fromOffset(88, 26),
		BackgroundColor3 = UI.Theme.Track,
		BorderSizePixel = 0,
		Text = "",
		AutoButtonColor = false,
	}, row)
	corner(btn, 6)
	local btnStroke = stroke(btn, UI.Theme.Stroke, 1)

	local keyLabel, keyText = label(btn, key.Name, 11, UI.Theme.Text, 1, true)
	keyLabel.AnchorPoint = Vector2.new(0.5, 0.5)
	keyLabel.Position = UDim2.fromScale(0.5, 0.5)
	keyText.TextXAlignment = Enum.TextXAlignment.Center

	local api = {}

	local function paint()
		keyText.Text = listening and "..." or key.Name
	end

	btn.Activated:Connect(function()
		listening = not listening
		if listening then
			TweenService:Create(btnStroke, TweenInfoNew(0.15), { Color = UI.Theme.Accent }):Play()
		else
			TweenService:Create(btnStroke, TweenInfoNew(0.15), { Color = UI.Theme.Stroke }):Play()
		end
		paint()
	end)

	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed then
			return
		end
		if listening then
			if input.UserInputType == Enum.UserInputType.Keyboard then
				key = input.KeyCode
				listening = false
				TweenService:Create(btnStroke, TweenInfoNew(0.15), { Color = UI.Theme.Stroke }):Play()
				paint()
				if opts.callback then
					task.spawn(opts.callback, key)
				end
			end
			return
		end
		if input.KeyCode == key and opts.pressed then
			task.spawn(opts.pressed)
		end
	end)

	UserInputService.InputEnded:Connect(function(input)
		if input.KeyCode == key and opts.released then
			task.spawn(opts.released)
		end
	end)

	function api.Set(v)
		key = v
		paint()
	end
	function api.Get()
		return key
	end
	function api.Lock()
		btn.Active = false
	end
	function api.Unlock()
		btn.Active = true
	end
	function api.IsLocked()
		return not btn.Active
	end
	function api.Remove()
		frame:Destroy()
	end
	return api
end

function Elements.paragraph(tab, opts)
	local frame, _ = card(tab.container, 0)
	frame.AutomaticSize = Enum.AutomaticSize.Y
	local pad = new("UIPadding", {
		PaddingTop = UDim.new(0, 12),
		PaddingBottom = UDim.new(0, 12),
		PaddingLeft = UDim.new(0, 14),
		PaddingRight = UDim.new(0, 14),
	}, frame)

	local lbl = new("TextLabel", {
		BackgroundTransparency = 1,
		Font = FONT,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Text = opts.text or opts.content or "",
		TextColor3 = UI.Theme.Subtext,
		TextSize = 12,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
	}, frame)

	local api = {}
	function api.Set(t)
		lbl.Text = t
	end
	function api.Remove()
		frame:Destroy()
	end
	return api
end

function Elements.section(tab, opts)
	local title = new("TextLabel", {
		Name = "SectionTitle",
		BackgroundTransparency = 1,
		Font = FONT_BOLD,
		Size = UDim2.new(1, -8, 0, 30),
		Text = string.upper(opts.name or "Section"),
		TextColor3 = UI.Theme.Subtext,
		TextSize = 11,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Bottom,
	}, tab.container)

	local api = {}
	function api.Set(t)
		title.Text = string.upper(t)
	end
	function api.Remove()
		title:Destroy()
	end
	return api
end

function Elements.divider(tab, opts)
	local holder = new("Frame", {
		Name = "Divider",
		Size = UDim2.new(1, 0, 0, (opts and opts.text) and 24 or 12),
		BackgroundTransparency = 1,
	}, tab.container)

	local line = new("Frame", {
		Size = UDim2.new(1, -28, 0, 1),
		Position = UDim2.new(0, 14, 0.5, 0),
		BackgroundColor3 = UI.Theme.Stroke,
		BorderSizePixel = 0,
	}, holder)

	if opts and opts.text then
		local lbl = label(holder, opts.text, 11, UI.Theme.Subtext, 1, false)
		lbl.AnchorPoint = Vector2.new(0.5, 0.5)
		lbl.Position = UDim2.new(0.5, 0, 0.5, 0)
	end

	local api = {}
	function api.Remove()
		holder:Destroy()
	end
	return api
end

function Elements.progress(tab, opts)
	local frame = card(tab.container, 44)
	local row = header(frame, opts.name or "Progress", 1)

	local valueLabel, valueText = label(row, "0%", 12, UI.Theme.Accent, 2, true)
	valueLabel.AnchorPoint = Vector2.new(1, 0.5)
	valueLabel.Position = UDim2.new(1, 0, 0.5, 0)

	local track = new("Frame", {
		Position = UDim2.fromOffset(14, 50),
		Size = UDim2.new(1, -28, 0, 4),
		BackgroundColor3 = UI.Theme.Track,
		BorderSizePixel = 0,
	}, frame)
	corner(track, 2)
	new("UIPadding", { PaddingBottom = UDim.new(0, 14) }, frame)

	local fill = new("Frame", {
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = UI.Theme.Accent,
		BorderSizePixel = 0,
	}, track)
	corner(fill, 2)

	local value = 0

	local api = {}
	function api.Set(v)
		value = math.clamp(v, 0, 1)
		tween(fill, { Size = UDim2.fromScale(value, 1) }, 0.25)
		valueText.Text = string.format("%d%%", math.floor(value * 100))
	end
	function api.Get()
		return value
	end
	function api.Remove()
		frame:Destroy()
	end
	api.set = api.Set
	api.Set(0)
	return api
end

function Elements.stat(tab, opts)
	local frame = card(tab.container, 44)
	local row = header(frame, opts.name or "Stat", 1)

	local v, vText = label(row, (opts.prefix or "") .. tostring(opts.value or 0), 13, UI.Theme.Text, 2, true)
	v.AnchorPoint = Vector2.new(1, 0.5)
	v.Position = UDim2.new(1, 0, 0.5, 0)

	local api = {}
	function api.Set(val)
		vText.Text = (opts.prefix or "") .. tostring(val)
	end
	function api.Remove()
		frame:Destroy()
	end
	return api
end

function Elements.label(tab, opts)
	local lbl = new("TextLabel", {
		BackgroundTransparency = 1,
		Font = FONT_BOLD,
		Size = UDim2.new(1, -28, 0, 22),
		Position = UDim2.fromOffset(14, 0),
		Text = opts.text or "",
		TextColor3 = opts.color or UI.Theme.Text,
		TextSize = opts.size or 13,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, tab.container)

	local api = {}
	function api.Set(t)
		lbl.Text = t
	end
	function api.Remove()
		lbl:Destroy()
	end
	return api
end

------------------------------------------------------------------------
-- tab
------------------------------------------------------------------------

local Tab = {}
Tab.__index = Tab

local function makeTab(window, opts)
	local tab = setmetatable({}, Tab)
	tab.window = window
	tab.name = opts.name or "Tab"
	tab.elements = {}

	tab.page = new("ScrollingFrame", {
		Name = "Page_" .. tab.name,
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		CanvasSize = UDim2.fromOffset(0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 3,
		ScrollBarImageColor3 = UI.Theme.Stroke,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		Visible = false,
	}, window.content)

	local pad = new("UIPadding", {
		PaddingTop = UDim.new(0, 12),
		PaddingRight = UDim.new(0, 14),
		PaddingBottom = UDim.new(0, 12),
		PaddingLeft = UDim.new(0, 14),
	}, tab.page)

	local list = new("UIListLayout", {
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 8),
	}, tab.page)

	tab.container = tab.page
	tab.list = list

	return tab
end

function Tab:CreateSection(opts)
	opts = type(opts) == "string" and { name = opts } or opts
	return Elements.section(self, opts)
end
function Tab:CreateButton(opts)
	opts = type(opts) == "string" and { name = opts } or opts
	return Elements.button(self, opts)
end
function Tab:CreateToggle(opts)
	return Elements.toggle(self, opts or {})
end
function Tab:CreateSlider(opts)
	return Elements.slider(self, opts or {})
end
function Tab:CreateDropdown(opts)
	return Elements.dropdown(self, opts or {})
end
function Tab:CreateInput(opts)
	return Elements.input(self, opts or {})
end
function Tab:CreateKeybind(opts)
	return Elements.keybind(self, opts or {})
end
function Tab:CreateParagraph(opts)
	opts = type(opts) == "string" and { text = opts } or opts
	return Elements.paragraph(self, opts)
end
function Tab:CreateDivider(opts)
	return Elements.divider(self, opts)
end
function Tab:CreateProgress(opts)
	return Elements.progress(self, opts or {})
end
function Tab:CreateStat(opts)
	return Elements.stat(self, opts or {})
end
function Tab:CreateLabel(opts)
	opts = type(opts) == "string" and { text = opts } or opts
	return Elements.label(self, opts)
end

------------------------------------------------------------------------
-- ventana
------------------------------------------------------------------------

local Window = {}
Window.__index = Window

function UI:CreateWindow(config)
	config = config or {}
	local theme = UI.Theme
	local sidebar = config.sidebarLayout == true

	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")

	local gui = new("ScreenGui", {
		Name = "VantaUI",
		IgnoreGuiInset = true,
		ResetOnSpawn = false,
		DisplayOrder = 200,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, playerGui)

	local notify = buildNotify(gui)

	local root = new("Frame", {
		Name = "Root",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(sidebar and 560 or 500, sidebar and 400 or 380),
		BackgroundColor3 = theme.Background,
		BorderSizePixel = 0,
		ClipsDescendants = true,
	}, gui)
	corner(root, 12)
	local rootStroke = stroke(root, theme.Stroke, 1)

	local scale = new("UIScale", { Scale = 0.94 }, root)

	-- sombra falsa: marco negro detrás con transparencia
	local shadow = new("Frame", {
		Name = "Shadow",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, 10, 1, 10),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.55,
		BorderSizePixel = 0,
		ZIndex = -1,
	}, gui)
	corner(shadow, 16)
	shadow.Position = UDim2.fromScale(0.5, 0.5)

	local topbar = new("Frame", {
		Name = "Topbar",
		Size = UDim2.new(1, 0, 0, 46),
		BackgroundColor3 = theme.Topbar,
		BorderSizePixel = 0,
	}, root)

	local divider = new("Frame", {
		Size = UDim2.new(1, 0, 0, 1),
		Position = UDim2.new(0, 0, 1, -1),
		BackgroundColor3 = theme.Stroke,
		BorderSizePixel = 0,
	}, topbar)

	-- TextLabel no tiene AnchorPoint: el centrado vertical se calcula con el
	-- alto en píxeles, no con posiciones relativas
	local title = label(topbar, config.name or "Vanta", 14, theme.Text, 1, true)
	local titleY = config.subtitle and 14 or 23
	title.Position = UDim2.fromOffset(16, titleY)

	if config.subtitle then
		local sub = label(topbar, config.subtitle, 10, theme.Subtext, 2, false)
		sub.Position = UDim2.fromOffset(16, 28)
	end

	-- botones de topbar dibujados, no sprite sheets
	local closeBtn = new("TextButton", {
		Name = "Close",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -12, 0.5, 0),
		Size = UDim2.fromOffset(22, 22),
		BackgroundColor3 = theme.Surface,
		BorderSizePixel = 0,
		Text = "",
		AutoButtonColor = false,
	}, topbar)
	corner(closeBtn, 6)
	local closeLabel, closeText = label(closeBtn, "x", 12, theme.Subtext, 1, true)
	closeLabel.AnchorPoint = Vector2.new(0.5, 0.5)
	closeLabel.Position = UDim2.fromScale(0.5, 0.5)
	closeText.TextXAlignment = Enum.TextXAlignment.Center

	local minBtn = new("TextButton", {
		Name = "Minimize",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -40, 0.5, 0),
		Size = UDim2.fromOffset(22, 22),
		BackgroundColor3 = theme.Surface,
		BorderSizePixel = 0,
		Text = "",
		AutoButtonColor = false,
	}, topbar)
	corner(minBtn, 6)
	local minLabel, minText = label(minBtn, "-", 12, theme.Subtext, 1, true)
	minLabel.AnchorPoint = Vector2.new(0.5, 0.5)
	minLabel.Position = UDim2.fromScale(0.5, 0.5)
	minText.TextXAlignment = Enum.TextXAlignment.Center

	-- contenido
	local content = new("Frame", {
		Name = "Content",
		Position = UDim2.new(0, 0, 0, 47),
		Size = UDim2.new(1, 0, 1, -47),
		BackgroundTransparency = 1,
	}, root)

	local tabRail
	local tabStrip
	if sidebar then
		tabRail = new("Frame", {
			Name = "Rail",
			Size = UDim2.new(0, 140, 1, 0),
			BackgroundColor3 = theme.Topbar,
			BorderSizePixel = 0,
		}, content)

		new("Frame", {
			Size = UDim2.new(1, 0, 1, 0),
			BackgroundTransparency = 1,
		}, tabRail)

		local railList = new("UIListLayout", {
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 4),
		}, tabRail)
		new("UIPadding", {
			PaddingTop = UDim.new(0, 8),
			PaddingLeft = UDim.new(0, 8),
			PaddingRight = UDim.new(0, 8),
		}, tabRail)

		local railLine = new("Frame", {
			Size = UDim2.new(0, 1, 1, 0),
			Position = UDim2.new(1, -1, 0, 0),
			BackgroundColor3 = theme.Stroke,
			BorderSizePixel = 0,
		}, tabRail)

		local pageHolder = new("Frame", {
			Name = "Pages",
			Position = UDim2.fromOffset(141, 0),
			Size = UDim2.new(1, -141, 1, 0),
			BackgroundTransparency = 1,
		}, content)
		content = pageHolder
	else
		tabStrip = new("Frame", {
			Name = "Strip",
			Size = UDim2.new(1, 0, 0, 38),
			BackgroundColor3 = theme.Topbar,
			BorderSizePixel = 0,
		}, content)

		new("Frame", {
			Size = UDim2.new(1, 0, 0, 1),
			Position = UDim2.new(0, 0, 1, -1),
			BackgroundColor3 = theme.Stroke,
			BorderSizePixel = 0,
		}, tabStrip)

		local stripList = new("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 6),
			VerticalAlignment = Enum.VerticalAlignment.Center,
		}, tabStrip)
		new("UIPadding", {
			PaddingLeft = UDim.new(0, 10),
			PaddingRight = UDim.new(0, 10),
		}, tabStrip)

		local pageHolder = new("Frame", {
			Name = "Pages",
			Position = UDim2.fromOffset(0, 38),
			Size = UDim2.new(1, 0, 1, -38),
			BackgroundTransparency = 1,
		}, content)
		content = pageHolder
	end

	local win = setmetatable({
		gui = gui,
		root = root,
		content = content,
		tabs = {},
		current = nil,
		notify = notify,
		_sidebar = sidebar,
		_railLayout = tabRail and tabRail:FindFirstChildOfClass("UIListLayout") or nil,
		_stripLayout = tabStrip and tabStrip:FindFirstChildOfClass("UIListLayout") or nil,
		_minimized = false,
		_destroyed = false,
		_config = config,
	}, Window)

	win._tabHolder = tabRail or tabStrip
	win._notify = notify

	------------------------------------------------------------------------
	-- arrastrar
	------------------------------------------------------------------------

	local dragging = false
	local dragStart, startPos

	topbar.InputBegan:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			dragging = true
			dragStart = input.Position
			startPos = Vector2.new(root.AbsolutePosition.X, root.AbsolutePosition.Y)
		end
	end)

	UserInputService.InputChanged:Connect(function(input)
		if not dragging then
			return
		end
		if
			input.UserInputType == Enum.UserInputType.MouseMovement
			or input.UserInputType == Enum.UserInputType.Touch
		then
			local delta = Vector2.new(input.Position.X - dragStart.X, input.Position.Y - dragStart.Y)
			local newX = startPos.X + delta.X
			local newY = startPos.Y + delta.Y
			local vp = workspace.CurrentCamera.ViewportSize
			newX = math.clamp(newX, 0, math.max(0, vp.X - root.AbsoluteSize.X))
			newY = math.clamp(newY, 0, math.max(0, vp.Y - root.AbsoluteSize.Y))
			root.Position = UDim2.fromOffset(newX, newY)
		end
	end)

	UserInputService.InputEnded:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			dragging = false
		end
	end)

	------------------------------------------------------------------------
	-- topbar
	------------------------------------------------------------------------

	local function hoverBtn(btn, lbl, danger)
		btn.MouseEnter:Connect(function()
			tween(btn, { BackgroundColor3 = danger and theme.Danger or theme.SurfaceHover }, 0.15)
			tween(lbl, { TextColor3 = theme.Text }, 0.15)
		end)
		btn.MouseLeave:Connect(function()
			tween(btn, { BackgroundColor3 = theme.Surface }, 0.15)
			tween(lbl, { TextColor3 = theme.Subtext }, 0.15)
		end)
	end

	hoverBtn(closeBtn, closeLabel, true)
	hoverBtn(minBtn, minLabel, false)

	closeBtn.Activated:Connect(function()
		win:Destroy()
	end)

	minBtn.Activated:Connect(function()
		win:Minimize()
	end)

	------------------------------------------------------------------------
	-- entrada
	------------------------------------------------------------------------

	tween(scale, { Scale = 1 }, 0.4, Enum.EasingStyle.Back)
	root.BackgroundTransparency = 0
	TweenService:Create(rootStroke, TweenInfoNew(0.4), { Transparency = 0 }):Play()

	-- RightShift abre/cierra, igual que Rayfield
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.KeyCode == Enum.KeyCode.RightShift then
			win:ToggleVisibility()
		end
	end)

	return win
end

function Window:CreateTab(opts)
	if type(opts) == "string" then
		opts = { name = opts }
	end
	opts = opts or {}

	local tab = makeTab(self, opts)
	tab.handle = nil
	table.insert(self.tabs, tab)

	local btn = new("TextButton", {
		Name = "Tab_" .. tab.name,
		Size = self._sidebar and UDim2.new(1, 0, 0, 32) or UDim2.fromOffset(0, 30),
		AutomaticSize = self._sidebar and Enum.AutomaticSize.None or Enum.AutomaticSize.X,
		BackgroundColor3 = UI.Theme.Surface,
		BackgroundTransparency = 0.6,
		BorderSizePixel = 0,
		Text = "",
		AutoButtonColor = false,
		LayoutOrder = #self.tabs,
	}, self._tabHolder)
	corner(btn, 7)

	local btnLabel, btnText = label(btn, tab.name, 12, UI.Theme.Subtext, 1, false)
	if self._sidebar then
		btnLabel.AnchorPoint = Vector2.new(0, 0.5)
		btnLabel.Position = UDim2.new(0, 12, 0.5, 0)
		btn.Size = UDim2.new(1, 0, 0, 32)
	else
		btnLabel.AnchorPoint = Vector2.new(0.5, 0.5)
		btnLabel.Position = UDim2.fromScale(0.5, 0.5)
		btnText.TextXAlignment = Enum.TextXAlignment.Center
		-- TextBounds solo existe después de que el label se renderiza una vez;
		-- con la fuente Gotham y el alto fijo se aproxima y se ajusta al frame
		btn.Size = UDim2.fromOffset(math.max(44, #tab.name * 7 + 26), 30)
	end
	tab.text = btnText

	local function select()
		if self.current == tab then
			return
		end
		self.current = tab
		for _, t in ipairs(self.tabs) do
			t.page.Visible = (t == tab)
			if t.button then
				local on = t == tab
				tween(t.button, { BackgroundTransparency = on and 0 or 0.6 }, 0.18)
				if t.text then
					tween(t.text, { TextColor3 = on and UI.Theme.Text or UI.Theme.Subtext }, 0.18)
				end
			end
		end
	end

	btn.Activated:Connect(select)
	tab.button = btn
	tab.Select = function(_, noAnim)
		select()
	end

	if #self.tabs == 1 then
		select()
	end

	return tab
end

function Window:Notify(opts)
	opts = opts or {}
	self._notify({
		title = opts.title or opts.Title,
		content = opts.content or opts.Content,
		duration = opts.duration or opts.Duration,
		color = opts.color,
	})
end

function Window:Minimize()
	self._minimized = not self._minimized
	local target = self._minimized and UDim2.fromOffset(0, 46)
		or UDim2.fromOffset(self._config.sidebarLayout and 560 or 500, self._config.sidebarLayout and 400 or 380)
	tween(self.root, { Size = target }, 0.3)
	self.content.Visible = not self._minimized
end

function Window:ToggleVisibility()
	if self._destroyed then
		return
	end
	self.root.Visible = not self.root.Visible
end

function Window:Destroy()
	if self._destroyed then
		return
	end
	self._destroyed = true
	tween(self.root, { BackgroundTransparency = 1 }, 0.2)
	local s = self.root:FindFirstChildOfClass("UIScale")
	if s then
		tween(s, { Scale = 0.94 }, 0.2, Enum.EasingStyle.Quint)
	end
	task.delay(0.22, function()
		self.gui:Destroy()
	end)
end

Window.Unload = Window.Destroy

------------------------------------------------------------------------

getgenv = getgenv or function()
	return _G
end
getgenv().VantaUI = UI

return UI
