--[[
	NovaUI.Window — gestor de ventanas.

	Responsabilidades:
	  - construir el chrome (topbar, sidebar, contenido)
	  - arrastrar, minimizar, maximizar, cerrar
	  - pestañas con transición
	  - responsive: escala según viewport, colapsa sidebar en pantallas chicas
	  - repintar todo cuando cambia el tema
	  - destruir sin fugas

	No sabe qué es un toggle. Los tabs le piden crear elementos y se los pasa
	al Component Manager.
]]

local UserInputService = game:GetService("UserInputService")

local Util = require(script.Parent.Core.Util)
local Theme = require(script.Parent.Core.Theme)
local Anim = require(script.Parent.Core.Animation)
local Input = require(script.Parent.Core.Input)
local Notify = require(script.Parent.Core.Notify)
local State = require(script.Parent.Core.State)
local Config = require(script.Parent.Core.Config)
local Palette = require(script.Parent.Core.CommandPalette)
local Plugins = require(script.Parent.Core.Plugins)
local History = require(script.Parent.Core.History)
local Components = require(script.Parent.Components)

local Window = {}
Window.__index = Window

local Tab = {}
Tab.__index = Tab

Window.open = {}

local function paintRegistry(win)
	return {
		chrome = {},
		components = {},
	}
end

function Window.new(nova, config)
	config = config or {}
	local t = Theme.All()

	local self = setmetatable({}, Window)

	self._nova = nova
	self._config = config
	self.title = config.Title or config.name or "NOVA"
	self.subtitle = config.Subtitle or config.subtitle
	self.resizable = config.Resizable ~= false
	self.draggable = config.Draggable ~= false
	self.store = State.Store.new()
	self.tabs = {}
	self.current = nil
	self._painters = {}
	self._connections = {}
	self._destroyed = false
	self._minimized = false
	self._maximized = false

	if config.Theme and Theme.Themes[config.Theme] then
		Theme.Use(config.Theme)
		t = Theme.All()
	end

	local playerGui = game:GetService("Players").LocalPlayer:WaitForChild("PlayerGui")

	local gui = Util.new("ScreenGui", {
		Name = "Nova_" .. self.title,
		IgnoreGuiInset = true,
		ResetOnSpawn = false,
		DisplayOrder = 150,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, playerGui)
	self.gui = gui

	Notify.Init(gui)
	Palette.Init(gui)

	table.insert(
		self._connections,
		Theme.OnChanged:Connect(function()
			self:Repaint()
		end)
	)

	local requested = config.Size or UDim2.fromOffset(850, 560)
	local vp = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720)
	local reqW = requested.X.Offset > 0 and requested.X.Offset or 850
	local reqH = requested.Y.Offset > 0 and requested.Y.Offset or 560
	-- móvil: usar casi todo el ancho y una altura cómoda
	local isMobile = vp.X < 700 or vp.Y < 500
	if isMobile then
		reqW = math.min(reqW, vp.X - 24)
		reqH = math.min(reqH, math.floor(vp.Y * 0.72))
	end
	local width = math.min(reqW, vp.X - 24)
	local height = math.min(reqH, vp.Y - 24)

	self.baseSize = Vector2.new(width, height)

	local root = Util.new("Frame", {
		Name = "Root",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(width, height),
		BackgroundColor3 = t.Background,
		BorderSizePixel = 0,
		ClipsDescendants = true,
	}, gui)
	Util.corner(root, t.Radius + 2)
	self.root = root
	self.rootStroke = Util.stroke(root, t.Stroke, 1)

	local shadow = Util.new("Frame", {
		Name = "Shadow",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, 12, 1, 12),
		BackgroundColor3 = t.Shadow,
		BackgroundTransparency = 0.6,
		BorderSizePixel = 0,
		ZIndex = -1,
	}, gui)
	Util.corner(shadow, t.Radius + 4)
	self.shadow = shadow

	local glass = Util.new("Frame", {
		Name = "Glass",
		Size = UDim2.new(1, 0, 0, 92),
		BackgroundColor3 = t.Glass,
		BackgroundTransparency = 1 - t.GlassAlpha,
		BorderSizePixel = 0,
		ZIndex = 1,
	}, root)
	Util.corner(glass, t.Radius + 2)
	Util.gradient(glass, {
		Rotation = 90,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(1, 1),
		}),
	})
	self.glass = glass

	local topbar = Util.new("Frame", {
		Name = "Topbar",
		Size = UDim2.new(1, 0, 0, 54),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ZIndex = 2,
	}, root)
	self.topbar = topbar

	local titleLbl = Util.new("TextLabel", {
		Name = "Title",
		BackgroundTransparency = 1,
		Font = t.FontHeading,
		Position = UDim2.fromOffset(20, self.subtitle and 12 or 18),
		Size = UDim2.fromOffset(0, 18),
		AutomaticSize = Enum.AutomaticSize.X,
		Text = self.title,
		TextColor3 = t.Text,
		TextSize = 15,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 3,
	}, topbar)
	self.titleLbl = titleLbl

	local subLbl
	if self.subtitle then
		subLbl = Util.new("TextLabel", {
			Name = "Subtitle",
			BackgroundTransparency = 1,
			Font = t.FontBody,
			Position = UDim2.fromOffset(20, 30),
			Size = UDim2.fromOffset(0, 12),
			AutomaticSize = Enum.AutomaticSize.X,
			Text = self.subtitle,
			TextColor3 = t.TextMuted,
			TextSize = 10,
			TextXAlignment = Enum.TextXAlignment.Left,
			ZIndex = 3,
		}, topbar)
	end
	self.subLbl = subLbl

	local function windowButton(name, xOffset, glyph, onClick)
		local btn = Util.new("TextButton", {
			Name = name,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, xOffset, 0.5, 0),
			Size = UDim2.fromOffset(26, 26),
			BackgroundColor3 = t.Surface,
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Text = "",
			AutoButtonColor = false,
			ZIndex = 3,
		}, topbar)
		Util.corner(btn, 7)

		local lbl = Util.new("TextLabel", {
			BackgroundTransparency = 1,
			Font = t.FontHeading,
			Size = UDim2.fromScale(1, 1),
			Text = glyph,
			TextColor3 = t.TextDim,
			TextSize = 13,
		}, btn)

		btn.MouseEnter:Connect(function()
			Util.tween(btn, { BackgroundTransparency = 0 }, 0.12)
			Util.tween(lbl, { TextColor3 = t.Text }, 0.12)
		end)
		btn.MouseLeave:Connect(function()
			Util.tween(btn, { BackgroundTransparency = 1 }, 0.12)
			Util.tween(lbl, { TextColor3 = t.TextDim }, 0.12)
		end)
		btn.Activated:Connect(onClick)

		return btn
	end

	self.btnClose = windowButton("Close", -14, "×", function()
		self:Destroy()
	end)
	self.btnMin = windowButton("Minimize", -46, "–", function()
		self:Minimize()
	end)
	self.btnMax = windowButton("Maximize", -78, "□", function()
		self:Maximize()
	end)

	local body = Util.new("Frame", {
		Name = "Body",
		Position = UDim2.fromOffset(0, 54),
		Size = UDim2.new(1, 0, 1, -54),
		BackgroundTransparency = 1,
		ZIndex = 2,
	}, root)
	self.body = body

	-- FIX CRÍTICO: altura 1 → full height del body
	local sidebar = Util.new("Frame", {
		Name = "Sidebar",
		Size = UDim2.new(0, 168, 1, 0),
		BackgroundColor3 = t.Sidebar,
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
	}, body)
	self.sidebar = sidebar

	local sidebarLine = Util.new("Frame", {
		Name = "Divider",
		Size = UDim2.new(0, 1, 1, 0),
		Position = UDim2.new(1, -1, 0, 0),
		BackgroundColor3 = t.Stroke,
		BorderSizePixel = 0,
	}, sidebar)
	self.sidebarLine = sidebarLine

	local sidebarList = Util.new("UIListLayout", {
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 4),
	}, sidebar)
	self.sidebarList = sidebarList

	Util.new("UIPadding", {
		PaddingTop = UDim.new(0, 10),
		PaddingLeft = UDim.new(0, 10),
		PaddingRight = UDim.new(0, 10),
	}, sidebar)

	local footer = Util.new("Frame", {
		Name = "Footer",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 10, 1, -10),
		Size = UDim2.new(1, -20, 0, 26),
		BackgroundColor3 = t.Surface,
		BackgroundTransparency = 0.4,
		BorderSizePixel = 0,
	}, sidebar)
	Util.corner(footer, 7)
	self.footer = footer

	local footerLbl = Util.new("TextLabel", {
		BackgroundTransparency = 1,
		Font = t.FontBody,
		Size = UDim2.fromScale(1, 1),
		Text = "ctrl + k",
		TextColor3 = t.TextMuted,
		TextSize = 10,
	}, footer)
	self.footerLbl = footerLbl

	local content = Util.new("Frame", {
		Name = "Content",
		Position = UDim2.fromOffset(169, 0),
		Size = UDim2.new(1, -169, 1, 0),
		BackgroundTransparency = 1,
	}, body)
	self.content = content

	self._resizeHandles = {}
	if self.resizable then
		local corners = { "BottomRight", "BottomLeft", "TopRight", "TopLeft" }
		for _, c in ipairs(corners) do
			local h = Util.new("TextButton", {
				Name = "Resize_" .. c,
				Size = UDim2.fromOffset(14, 14),
				Position = UDim2.new(
					(c:find("Right")) and 1 or 0,
					(c:find("Right")) and -14 or 0,
					(c:find("Bottom")) and 1 or 0,
					(c:find("Bottom")) and -14 or 0
				),
				BackgroundTransparency = 1,
				Text = "",
				ZIndex = 5,
			}, root)

			local handle = Input.Resize(h, root, c, function(size: Vector2)
				self:SetSize(Vector2.new(math.floor(size.X), math.floor(size.Y)))
			end)
			table.insert(self._resizeHandles, handle)
		end
	end

	if self.draggable then
		self._drag = Input.Drag(topbar, root)
	end

	self._viewportConn = workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
		self:ApplyResponsive()
	end)
	self:ApplyResponsive()

	self._binds = {
		Input.Bind(Enum.KeyCode.RightShift, function()
			self:Toggle()
		end),
	}

	Anim.Play(root, Anim.Preset.WindowOpen)
	table.insert(Window.open, self)

	Config.Attach(self.store)

	return self
end

function Window:SetSize(size: Vector2)
	self.baseSize = size
	self.root.Size = UDim2.fromOffset(size.X, size.Y)
	self.shadow.Size = UDim2.new(1, 12, 1, 12)
end

function Window:ApplyResponsive()
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	local vp = cam.ViewportSize
	local maxW = math.max(320, vp.X - 40)
	local maxH = math.max(240, vp.Y - 40)

	local w = math.min(self.baseSize.X, maxW)
	local h = math.min(self.baseSize.Y, maxH)

	self.root.Size = UDim2.fromOffset(w, h)
	self.shadow.Size = UDim2.new(1, 12, 1, 12)

	local compact = self._compactForced == true or (self._compactForced ~= false and w < 640)
	self._compact = compact
	local sidebarW = compact and 62 or 168
	-- FIX: full height
	self.sidebar.Size = UDim2.new(0, sidebarW, 1, 0)
	self.content.Position = UDim2.fromOffset(sidebarW + 1, 0)
	self.content.Size = UDim2.new(1, -(sidebarW + 1), 1, 0)

	for _, tab in ipairs(self.tabs) do
		if tab.button then
			local lbl = tab.button:FindFirstChildOfClass("TextLabel")
			if lbl then
				lbl.Text = compact and tab.name:sub(1, 1):upper() or tab.name
			end
		end
	end
end

function Window:Minimize()
	self._minimized = not self._minimized
	local targetH = self._minimized and 54 or math.min(self.baseSize.Y, (workspace.CurrentCamera.ViewportSize.Y - 40))
	Util.tween(self.root, { Size = UDim2.fromOffset(self.root.AbsoluteSize.X, targetH) }, 0.26)
	Util.tween(self.body, { BackgroundTransparency = 1 }, 0.2)
	self.body.Visible = not self._minimized
end

function Window:Maximize()
	self._maximized = not self._maximized
	if self._maximized then
		self._preMax = self.baseSize
		local vp = workspace.CurrentCamera.ViewportSize
		Util.tween(self.root, { Size = UDim2.fromOffset(vp.X - 24, vp.Y - 24) }, 0.26)
		self.root.Position = UDim2.fromScale(0.5, 0.5)
	elseif self._preMax then
		self:SetSize(self._preMax)
	end
end

function Window:Toggle()
	if self._destroyed then
		return
	end
	self.root.Visible = not self.root.Visible
	if self.root.Visible then
		Anim.Play(self.root, Anim.Preset.WindowOpen)
	end
end

function Window:Show()
	self.root.Visible = true
end

function Window:Repaint()
	local t = Theme.All()
	if self._destroyed then
		return
	end

	self.root.BackgroundColor3 = t.Background
	self.rootStroke.Color = t.Stroke
	self.shadow.BackgroundColor3 = t.Shadow
	self.glass.BackgroundColor3 = t.Glass
	self.glass.BackgroundTransparency = 1 - t.GlassAlpha
	self.topbar.BackgroundTransparency = 1
	self.sidebar.BackgroundColor3 = t.Sidebar
	self.sidebar.BackgroundTransparency = 0
	self.sidebarLine.BackgroundColor3 = t.Stroke
	self.titleLbl.Font = t.FontHeading
	self.titleLbl.TextColor3 = t.Text
	if self.subLbl then
		self.subLbl.Font = t.FontBody
		self.subLbl.TextColor3 = t.TextMuted
	end
	self.footer.BackgroundColor3 = t.Surface
	self.footerLbl.Font = t.FontBody
	self.footerLbl.TextColor3 = t.TextMuted

	for _, tab in ipairs(self.tabs) do
		if tab.button then
			tab.button.BackgroundColor3 = (tab == self.current) and t.SurfaceActive or t.Surface
		end
	end

	for _, paint in ipairs(self._painters) do
		local ok, err = pcall(paint, t)
		if not ok then
			warn("[NOVA] error repintando:", err)
		end
	end
end

function Window:OnRepaint(fn)
	table.insert(self._painters, fn)
end

function Window:CreateTab(opts)
	if type(opts) == "string" then
		opts = { Name = opts }
	end
	opts = opts or {}

	local tab = setmetatable({}, Tab)
	tab.window = self
	tab.name = opts.Name or opts.name or "Tab"
	tab.icon = opts.Icon
	tab.elements = {}
	tab._painters = {}

	local t = Theme.All()

	local page = Util.new("Frame", {
		Name = "Page_" .. tab.name,
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Visible = false,
	}, self.content)
	tab.page = page

	local scroll = Util.new("ScrollingFrame", {
		Name = "Scroll",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		CanvasSize = UDim2.fromOffset(0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 3,
		ScrollBarImageColor3 = t.Stroke,
		ScrollingDirection = Enum.ScrollingDirection.Y,
	}, page)
	tab.scroll = scroll

	Util.new("UIPadding", {
		PaddingTop = UDim.new(0, 16),
		PaddingBottom = UDim.new(0, 16),
		PaddingLeft = UDim.new(0, 18),
		PaddingRight = UDim.new(0, 18),
	}, scroll)

	Util.new("UIListLayout", {
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, t.Spacing),
	}, scroll)
	tab.list = scroll

	local btn = Util.new("TextButton", {
		Name = "Tab_" .. tab.name,
		Size = UDim2.new(1, 0, 0, 34),
		BackgroundColor3 = t.Surface,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Text = "",
		AutoButtonColor = false,
		LayoutOrder = #self.tabs + 1,
	}, self.sidebar)
	Util.corner(btn, 8)
	tab.button = btn

	local lbl = Util.new("TextLabel", {
		BackgroundTransparency = 1,
		Font = t.FontBody,
		Size = UDim2.new(1, -20, 1, 0),
		Position = UDim2.fromOffset(12, 0),
		Text = tab.name,
		TextColor3 = t.TextDim,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, btn)
	tab.label = lbl

	btn.MouseEnter:Connect(function()
		if self.current ~= tab then
			Util.tween(btn, { BackgroundTransparency = 0.5 }, 0.14)
		end
	end)
	btn.MouseLeave:Connect(function()
		if self.current ~= tab then
			Util.tween(btn, { BackgroundTransparency = 1 }, 0.14)
		end
	end)
	btn.Activated:Connect(function()
		self:SelectTab(tab)
	end)

	table.insert(self.tabs, tab)
	if #self.tabs == 1 then
		self:SelectTab(tab)
	end

	tab._paletteEntry = Palette.Register({
		label = tab.name,
		hint = "pestaña",
		run = function()
			self:SelectTab(tab)
		end,
	})

	return tab
end

function Window:SelectTab(tab)
	if self.current == tab or self._destroyed then
		return
	end
	local t = Theme.All()
	local old = self.current

	self.current = tab

	if old then
		Util.tween(old.button, { BackgroundTransparency = 1 }, 0.16)
		Util.tween(old.label, { TextColor3 = t.TextDim }, 0.16)
	end

	Util.tween(tab.button, { BackgroundTransparency = 0 }, 0.18)
	Util.tween(tab.label, { TextColor3 = t.Text }, 0.18)

	Anim.TabTransition(old and old.page, tab.page, 1)
	self._nova.Events.TabChanged:Fire(tab.name, old and old.name)
end

function Window:Notify(opts)
	Notify.Push(opts)
end

function Window:SaveConfig()
	return Config.Save()
end

function Window:LoadConfig(str)
	return Config.Load(str)
end

-- Tab methods that forward to Components (CreateToggle, CreateSlider, etc.)
function Tab:Create(name, opts)
	local factory = Components[name] or Components[name:lower()]
	if not factory then
		error("[NOVA] componente desconocido: " .. tostring(name), 2)
	end
	return factory(self, opts or {})
end

function Tab:CreateToggle(opts) return self:Create("toggle", opts) end
function Tab:CreateSlider(opts) return self:Create("slider", opts) end
function Tab:CreateButton(opts) return self:Create("button", opts) end
function Tab:CreateKeybind(opts) return self:Create("keybind", opts) end
function Tab:CreateDropdown(opts) return self:Create("dropdown", opts) end
function Tab:CreateTextbox(opts) return self:Create("textbox", opts) end
function Tab:CreateColorPicker(opts) return self:Create("colorPicker", opts) end
function Tab:CreateSection(opts)
	if type(opts) == "string" then opts = { Name = opts } end
	return self:Create("section", opts)
end
function Tab:CreateLabel(opts) return self:Create("label", opts) end
function Tab:CreateParagraph(opts) return self:Create("paragraph", opts) end
function Tab:CreateDivider(opts) return self:Create("divider", opts or {}) end
function Tab:CreateProgressBar(opts) return self:Create("progressBar", opts) end
function Tab:CreateSearchBar(opts) return self:Create("searchBar", opts) end

function Window:Destroy()
	if self._destroyed then return end
	self._destroyed = true

	for i, w in ipairs(Window.open) do
		if w == self then
			table.remove(Window.open, i)
			break
		end
	end

	for _, tab in ipairs(self.tabs) do
		for _, el in ipairs(tab.elements) do
			pcall(function() el:Destroy() end)
		end
	end

	for _, conn in ipairs(self._connections) do
		pcall(function() conn:Disconnect() end)
	end
	if self._viewportConn then
		pcall(function() self._viewportConn:Disconnect() end)
	end
	if self._drag and self._drag.Disconnect then
		pcall(function() self._drag:Disconnect() end)
	end
	for _, h in ipairs(self._resizeHandles) do
		if h.Disconnect then pcall(function() h:Disconnect() end) end
	end

	if self.gui then
		self.gui:Destroy()
	end
end

return Window
