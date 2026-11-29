--[[
	NovaUI.Components.Display — Section, Label, Paragraph, Divider,
	ProgressBar, Image, SearchBar, Tooltip.

	Son los componentes "pasivos": muestran, no capturan estado propio, salvo
	ProgressBar y SearchBar que sí lo tienen.
]]

local Util = require(script.Parent.Parent.Core.Util)
local Theme = require(script.Parent.Parent.Core.Theme)
local Palette = require(script.Parent.Parent.Core.CommandPalette)
local Controls = require(script.Parent.Controls)
local Tooltip = require(script.Parent.Tooltip)

local Display = {}

------------------------------------------------------------------------
-- SECTION
------------------------------------------------------------------------

function Display.section(tab, opts)
	if type(opts) == "string" then
		opts = { Name = opts }
	end
	opts = opts or {}

	local t = Theme.All()

	local frame = Util.new("Frame", {
		Name = "Section",
		Size = UDim2.new(1, 0, 0, 34),
		BackgroundTransparency = 1,
	}, tab.list)

	local lbl = Util.new("TextLabel", {
		BackgroundTransparency = 1,
		Font = t.FontHeading,
		Size = UDim2.new(1, 0, 1, 0),
		Position = UDim2.fromOffset(2, 0),
		Text = string.upper(opts.Name or "Section"),
		TextColor3 = t.TextMuted,
		TextSize = 10,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Bottom,
	}, frame)

	local pad = Util.new("UIPadding", { PaddingBottom = UDim.new(0, 6) }, frame)

	local handle = {}
	function handle:Set(name: string)
		lbl.Text = string.upper(name)
	end
	function handle:Get()
		return lbl.Text
	end
	function handle:SetEnabled()
		-- section es pasivo: no hay nada que deshabilitar
	end
	function handle:IsEnabled()
		return true
	end
	function handle:Destroy()
		frame:Destroy()
	end

	tab.window:OnRepaint(function(nt)
		t = nt
		lbl.Font = nt.FontHeading
		lbl.TextColor3 = nt.TextMuted
	end)

	table.insert(tab.elements, handle)
	return handle
end

------------------------------------------------------------------------
-- LABEL
------------------------------------------------------------------------

function Display.label(tab, opts)
	if type(opts) == "string" then
		opts = { Text = opts }
	end
	opts = opts or {}
	local t = Theme.All()

	local lbl = Util.new("TextLabel", {
		Name = "Label",
		BackgroundTransparency = 1,
		Font = t.FontBody,
		Size = UDim2.new(1, 0, 0, 22),
		Text = opts.Text or opts.Name or "",
		TextColor3 = opts.Color or t.Text,
		TextSize = opts.Size or 12,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, tab.list)

	local handle = {}
	function handle:Set(text: string)
		lbl.Text = text
	end
	function handle:SetEnabled()
		-- paragraph es pasivo: no hay nada que deshabilitar
	end
	function handle:IsEnabled()
		return true
	end
	function handle:SetEnabled()
		-- label es pasivo: no hay nada que deshabilitar
	end
	function handle:IsEnabled()
		return true
	end
	function handle:Get()
		return lbl.Text
	end
	function handle:Destroy()
		lbl:Destroy()
	end

	tab.window:OnRepaint(function(nt)
		t = nt
		if not opts.Color then
			lbl.TextColor3 = nt.Text
		end
		lbl.Font = nt.FontBody
	end)

	table.insert(tab.elements, handle)
	return handle
end

------------------------------------------------------------------------
-- PARAGRAPH
------------------------------------------------------------------------

function Display.paragraph(tab, opts)
	if type(opts) == "string" then
		opts = { Text = opts }
	end
	opts = opts or {}
	local t = Theme.All()

	local card, st = Controls.card(tab)
	card.Size = UDim2.new(1, 0, 0, 0)
	card.AutomaticSize = Enum.AutomaticSize.Y

	Util.new("UIPadding", {
		PaddingTop = UDim.new(0, 12),
		PaddingBottom = UDim.new(0, 12),
		PaddingLeft = UDim.new(0, 14),
		PaddingRight = UDim.new(0, 14),
	}, card)

	local lbl = Util.new("TextLabel", {
		BackgroundTransparency = 1,
		Font = t.FontBody,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Text = opts.Text or opts.Name or "",
		TextColor3 = t.TextDim,
		TextSize = 12,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
	}, card)

	local handle = {}
	function handle:Set(text: string)
		lbl.Text = text
	end
	function handle:Get()
		return lbl.Text
	end
	function handle:SetEnabled() end
	function handle:IsEnabled()
		return true
	end
	function handle:Destroy()
		card:Destroy()
	end

	tab.window:OnRepaint(function(nt)
		t = nt
		lbl.TextColor3 = nt.TextDim
		lbl.Font = nt.FontBody
		card.BackgroundColor3 = nt.Surface
		st.Color = nt.Stroke
	end)

	table.insert(tab.elements, handle)
	return handle
end

------------------------------------------------------------------------
-- DIVIDER
------------------------------------------------------------------------

function Display.divider(tab, opts)
	opts = opts or {}
	local t = Theme.All()
	local hasText = opts.Text ~= nil and opts.Text ~= ""

	local holder = Util.new("Frame", {
		Name = "Divider",
		Size = UDim2.new(1, 0, 0, hasText and 24 or 10),
		BackgroundTransparency = 1,
	}, tab.list)

	local line = Util.new("Frame", {
		Size = UDim2.new(1, 0, 0, 1),
		Position = UDim2.new(0, 0, 0.5, 0),
		BackgroundColor3 = t.Stroke,
		BorderSizePixel = 0,
	}, holder)

	local textLbl
	if hasText then
		-- el texto tapa la línea: un frame con el color de fondo detrás
		local chip = Util.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(0, 16),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundColor3 = t.Background,
			BorderSizePixel = 0,
		}, holder)
		Util.new("UIPadding", {
			PaddingLeft = UDim.new(0, 8),
			PaddingRight = UDim.new(0, 8),
		}, chip)

		textLbl = Util.new("TextLabel", {
			BackgroundTransparency = 1,
			Font = t.FontBody,
			Size = UDim2.fromOffset(0, 16),
			AutomaticSize = Enum.AutomaticSize.X,
			Text = opts.Text,
			TextColor3 = t.TextMuted,
			TextSize = 10,
		}, chip)
	end

	local handle = {}
	function handle:Set(text: string)
		if textLbl then
			textLbl.Text = text
		end
	end
	function handle:Get()
		return textLbl and textLbl.Text or ""
	end
	function handle:SetEnabled()
		-- divider es pasivo: no hay nada que deshabilitar
	end
	function handle:IsEnabled()
		return true
	end
	function handle:Destroy()
		holder:Destroy()
	end

	tab.window:OnRepaint(function(nt)
		t = nt
		line.BackgroundColor3 = nt.Stroke
		if textLbl then
			textLbl.TextColor3 = nt.TextMuted
		end
	end)

	table.insert(tab.elements, handle)
	return handle
end

------------------------------------------------------------------------
-- PROGRESS BAR
------------------------------------------------------------------------

function Display.progressBar(tab, opts)
	opts = opts or {}
	local t = Theme.All()

	local card, st = Controls.card(tab)
	card.Size = UDim2.new(1, 0, 0, 66)

	local row = Util.new("Frame", {
		Size = UDim2.new(1, -28, 0, 40),
		Position = UDim2.fromOffset(14, 0),
		BackgroundTransparency = 1,
	}, card)

	local lbl = Util.new("TextLabel", {
		BackgroundTransparency = 1,
		Font = t.FontBody,
		Size = UDim2.new(1, -60, 1, 0),
		Text = opts.Name or "Progress",
		TextColor3 = t.Text,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, row)

	local pct = Util.new("TextLabel", {
		BackgroundTransparency = 1,
		Font = t.FontHeading,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, 0, 0.5, 0),
		Size = UDim2.fromOffset(50, 16),
		Text = "0%",
		TextColor3 = t.Accent,
		TextSize = 11,
		TextXAlignment = Enum.TextXAlignment.Right,
	}, row)

	local track = Util.new("Frame", {
		Position = UDim2.fromOffset(14, 46),
		Size = UDim2.new(1, -28, 0, 5),
		BackgroundColor3 = t.SurfaceActive,
		BorderSizePixel = 0,
	}, card)
	Util.corner(track, 3)

	local fill = Util.new("Frame", {
		Name = "Fill",
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = t.Accent,
		BorderSizePixel = 0,
	}, track)
	Util.corner(fill, 3)

	local value = 0
	local handle = {}

	local function paint(v: number, animate: boolean?)
		value = Util.clamp(v, 0, 1)
		if animate ~= false then
			Util.tween(fill, { Size = UDim2.fromScale(value, 1) }, 0.28)
		else
			fill.Size = UDim2.fromScale(value, 1)
		end
		pct.Text = string.format("%d%%", math.floor(value * 100))
	end

	paint(0, false)

	function handle:Set(v: number)
		paint(v)
	end
	function handle:Get()
		return value
	end
	function handle:SetEnabled() end
	function handle:IsEnabled()
		return true
	end
	function handle:Destroy()
		card:Destroy()
	end

	tab.window:OnRepaint(function(nt)
		t = nt
		pct.TextColor3 = nt.Accent
		fill.BackgroundColor3 = nt.Accent
		track.BackgroundColor3 = nt.SurfaceActive
		card.BackgroundColor3 = nt.Surface
	end)

	table.insert(tab.elements, handle)
	return handle
end

------------------------------------------------------------------------
-- IMAGE
--

-- Con carga desde URL: se usa rbxthumb si viene un asset id numérico, y el
-- cliente decide. NOVA no depende de ningún asset propio.
------------------------------------------------------------------------

function Display.image(tab, opts)
	opts = opts or {}
	local t = Theme.All()

	local holder = Util.new("Frame", {
		Name = "ImageHolder",
		Size = UDim2.new(1, 0, 0, opts.Height or 120),
		BackgroundColor3 = t.Surface,
		BorderSizePixel = 0,
		ClipsDescendants = true,
	}, tab.list)
	Util.corner(holder, t.Radius)
	Util.stroke(holder, t.Stroke, 1)

	local img = Util.new("ImageLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Image = opts.Image or "",
		ScaleType = Enum.ScaleType.Crop,
	}, holder)

	local handle = {}
	function handle:Set(asset: string)
		img.Image = asset
	end
	function handle:Get()
		return img.Image
	end
	function handle:SetEnabled()
		-- image es pasivo: no hay nada que deshabilitar
	end
	function handle:IsEnabled()
		return true
	end
	function handle:Destroy()
		holder:Destroy()
	end

	tab.window:OnRepaint(function(nt)
		t = nt
		holder.BackgroundColor3 = nt.Surface
	end)

	table.insert(tab.elements, handle)
	return handle
end

------------------------------------------------------------------------
-- SEARCH BAR
--

-- Filtra un listado de nombres. No se conecta sola a la UI: expone
-- OnChanged y el llamador decide qué hacer con el filtro.
------------------------------------------------------------------------

function Display.searchBar(tab, opts)
	opts = opts or {}
	local t = Theme.All()

	local holder = Util.new("Frame", {
		Name = "SearchBar",
		Size = UDim2.new(1, 0, 0, 36),
		BackgroundColor3 = t.Surface,
		BorderSizePixel = 0,
	}, tab.list)
	Util.corner(holder, t.Radius)
	local st = Util.stroke(holder, t.Stroke, 1)

	local icon = Util.new("TextLabel", {
		BackgroundTransparency = 1,
		Font = t.FontHeading,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 12, 0.5, 0),
		Size = UDim2.fromOffset(16, 16),
		Text = "/",
		TextColor3 = t.TextMuted,
		TextSize = 13,
	}, holder)

	local box = Util.new("TextBox", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -40, 1, 0),
		Position = UDim2.fromOffset(32, 0),
		Font = t.FontBody,
		PlaceholderText = opts.Placeholder or "buscar...",
		PlaceholderColor3 = t.TextMuted,
		Text = "",
		TextColor3 = t.Text,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
		ClearTextOnFocus = false,
	}, holder)

	local debounce = opts.Debounce or 0.18
	local lastFire = 0

	local handle = {
		OnChanged = require(script.Parent.Parent.Core.Signal).new(),
		_connections = {},
	}

	box:GetPropertyChangedSignal("Text"):Connect(function()
		local now = os.clock()
		if now - lastFire < debounce then
			return
		end
		lastFire = now
		handle.OnChanged:Fire(box.Text)
	end)

	local enabled = true

	box.Focused:Connect(function()
		if enabled then
			Util.tween(st, { Color = t.Accent }, 0.14)
		end
	end)
	box.FocusLost:Connect(function()
		Util.tween(st, { Color = t.Stroke }, 0.14)
	end)

	function handle:SetEnabled(v: boolean)
		enabled = v
		box.TextEditable = v
		box.TextColor3 = v and t.Text or t.TextMuted
		box.PlaceholderText = v and (opts.Placeholder or "buscar...") or "deshabilitado"
		Util.tween(st, { Color = v and t.Stroke or t.StrokeFocus }, 0.14)
	end
	function handle:IsEnabled()
		return enabled
	end
	function handle:Get()
		return box.Text
	end
	function handle:Set(v: string)
		box.Text = v
	end
	function handle:Clear()
		box.Text = ""
		handle.OnChanged:Fire("")
	end
	function handle:Destroy()
		handle.OnChanged:DisconnectAll()
		holder:Destroy()
	end

	tab.window:OnRepaint(function(nt)
		t = nt
		holder.BackgroundColor3 = nt.Surface
		box.TextColor3 = nt.Text
		box.PlaceholderColor3 = nt.TextMuted
		icon.TextColor3 = nt.TextMuted
	end)

	table.insert(tab.elements, handle)
	return handle
end

------------------------------------------------------------------------
-- TOOLTIP
--

-- Se cuelga de cualquier GuiObject. Aparece a 0.4s de hover y sigue al mouse.
------------------------------------------------------------------------

------------------------------------------------------------------------
-- TABS anidados (pestañas dentro de una pestaña)
--

-- No es un Tab completo de la ventana: es un segmentado que cambia de panel.
-- Sin arrastre, sin sidebar; es para agrupar secciones dentro de un tab.
------------------------------------------------------------------------

function Display.nestedTabs(tab, opts)
	opts = opts or {}
	local t = Theme.All()

	local items = opts.Items or {}
	if #items == 0 then
		return nil
	end

	local holder = Util.new("Frame", {
		Name = "SegmentedTabs",
		Size = UDim2.new(1, 0, 0, 34),
		BackgroundColor3 = t.Surface,
		BorderSizePixel = 0,
	}, tab.list)
	Util.corner(holder, t.Radius)
	local st = Util.stroke(holder, t.Stroke, 1)

	local row = Util.new("Frame", {
		Size = UDim2.new(1, -8, 1, -8),
		Position = UDim2.fromOffset(4, 4),
		BackgroundTransparency = 1,
	}, holder)
	Util.new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 4),
	}, row)

	local buttons = {}
	local currentIndex = 1
	local enabled = true
	local handle = { OnChanged = require(script.Parent.Parent.Core.Signal).new() }

	local function select(i)
		currentIndex = i
		for idx, b in ipairs(buttons) do
			local on = idx == i
			Util.tween(b.frame, { BackgroundTransparency = on and 0 or 1 }, 0.16)
			Util.tween(b.label, { TextColor3 = on and t.Text or t.TextDim }, 0.16)
		end
		handle.OnChanged:Fire(items[i])
	end

	for i, item in ipairs(items) do
		local name = type(item) == "table" and (item.Name or item[1]) or tostring(item)

		local b = Util.new("TextButton", {
			Size = UDim2.fromOffset(0, 26),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundColor3 = t.SurfaceActive,
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Text = "",
			AutoButtonColor = false,
			LayoutOrder = i,
		}, row)
		Util.corner(b, 6)
		Util.new("UIPadding", {
			PaddingLeft = UDim.new(0, 12),
			PaddingRight = UDim.new(0, 12),
		}, b)

		local lbl = Util.new("TextLabel", {
			BackgroundTransparency = 1,
			Font = t.FontBody,
			Size = UDim2.fromOffset(0, 26),
			AutomaticSize = Enum.AutomaticSize.X,
			Text = name,
			TextColor3 = t.TextDim,
			TextSize = 11,
		}, b)

		b.Activated:Connect(function()
			if enabled then
				select(i)
			end
		end)

		buttons[i] = { frame = b, label = lbl }
	end

	select(opts.Default or 1)

	function handle:SetEnabled(v: boolean)
		enabled = v
		for _, b in ipairs(buttons) do
			b.frame.Active = v
		end
		holder.BackgroundTransparency = v and 0 or 0.5
	end
	function handle:IsEnabled()
		return enabled
	end
	function handle:Get()
		return items[currentIndex]
	end
	function handle:Set(i: number)
		select(i)
	end
	function handle:Destroy()
		handle.OnChanged:DisconnectAll()
		holder:Destroy()
	end

	tab.window:OnRepaint(function(nt)
		t = nt
		holder.BackgroundColor3 = nt.Surface
		st.Color = nt.Stroke
	end)

	table.insert(tab.elements, handle)
	return handle
end

-- compatibilidad: Display.tooltip sigue existiendo, pero implementado en su
-- propio archivo para no cerrar un ciclo Controls <-> Display.
Display.tooltip = Tooltip.attach

return Display
