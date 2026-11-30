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

local Config = require(script.Parent.Config)
local Util = require(script.Parent.Util)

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
