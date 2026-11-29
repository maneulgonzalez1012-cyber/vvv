--[[
	NovaUI.Core.Notify — gestor de notificaciones.

	Una sola pila por ScreenGui. Las notificaciones viejas se apilan hacia
	abajo y se descartan si hay demasiadas: un toast no puede tapar la UI.

	local Notify = Nova.Notify
	Notify.Init(screenGui)
	Notify.Push({ title = "Listo", content = "cargado", duration = 4, kind = "success" })
	Notify.Clear()
]]

local Util = require(script.Parent.Util)
local Theme = require(script.Parent.Theme)
local Anim = require(script.Parent.Animation)

local Notify = {}

local MAX_VISIBLE = 4

local holder: Frame? = nil
local ownerGui: ScreenGui? = nil
local count = 0
local active: { Frame } = {}

local function ensureHolder(screenGui: ScreenGui)
	-- si la gui dueña murió (ventana cerrada), el holder se fue con ella y hay
	-- que rehacerlo en la gui que sí vive
	if holder and holder.Parent then
		return
	end
	ownerGui = screenGui
	holder = Util.new("Frame", {
		Name = "NovaNotifications",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -16, 0, 16),
		Size = UDim2.fromOffset(300, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		ZIndex = 100,
	}, screenGui)

	Util.new("UIListLayout", {
		SortOrder = Enum.SortOrder.LayoutOrder,
		VerticalAlignment = Enum.VerticalAlignment.Top,
		HorizontalAlignment = Enum.HorizontalAlignment.Right,
		Padding = UDim.new(0, 8),
	}, holder)
end

local function kindColor(kind: string?): Color3
	if kind == "success" then
		return Theme.Get("Success")
	elseif kind == "warning" then
		return Theme.Get("Warning")
	elseif kind == "error" then
		return Theme.Get("Danger")
	end
	return Theme.Get("Accent")
end

function Notify.Init(screenGui: ScreenGui)
	ensureHolder(screenGui)
end

function Notify.Push(opts)
	-- si la gui dueña se fue con su ventana, el holder murió con ella: se
	-- rehace en la gui viva que la ventana haya declarado
	if not (holder and holder.Parent) and ownerGui and ownerGui.Parent then
		ensureHolder(ownerGui)
	end
	if not holder then
		warn("[NOVA] Notify.Push antes de Notify.Init")
		return
	end

	count += 1

	local accent = opts.color or kindColor(opts.kind)
	local t = Theme.All()

	local card = Util.new("Frame", {
		Name = "Toast",
		Size = UDim2.fromOffset(300, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = t.Surface,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		LayoutOrder = -count,
		ClipsDescendants = true,
		ZIndex = 100,
	}, holder)
	Util.corner(card, t.Radius - 2)

	local st = Util.stroke(card, t.Stroke, 1)
	st.Transparency = 1

	-- barra de acento: no toca las esquinas porque va con margen vertical
	local edge = Util.new("Frame", {
		Name = "Edge",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 12, 0.5, 0),
		Size = UDim2.new(0, 2, 1, -16),
		BackgroundColor3 = accent,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
	}, card)
	Util.corner(edge, 1)

	local body = Util.new("Frame", {
		Size = UDim2.new(1, -34, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Position = UDim2.fromOffset(24, 0),
		BackgroundTransparency = 1,
	}, card)

	Util.new("UIPadding", {
		PaddingTop = UDim.new(0, 12),
		PaddingBottom = UDim.new(0, 12),
	}, body)

	Util.new("UIListLayout", {
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 3),
	}, body)

	local function addLine(text: string, size: number, color: Color3, bold: boolean, order: number)
		local lbl = Util.new("TextLabel", {
			BackgroundTransparency = 1,
			Font = bold and t.FontHeading or t.FontBody,
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			Text = text,
			TextColor3 = color,
			TextSize = size,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTransparency = 1,
			LayoutOrder = order,
		}, body)
		return lbl
	end

	local title = addLine(opts.title or "Notice", 13, t.Text, true, 1)
	local content = addLine(opts.content or "", 12, t.TextDim, false, 2)

	-- entrada: desliza y aparece. Uno solo, corto, no un circo.
	card.Position = UDim2.fromOffset(28, 0)
	Util.tween(card, { BackgroundTransparency = 0, Position = UDim2.fromOffset(0, 0) }, 0.3)
	Util.tween(st, { Transparency = 0 }, 0.3)
	Util.tween(edge, { BackgroundTransparency = 0 }, 0.3)
	Util.tween(title, { TextTransparency = 0 }, 0.28)
	Util.tween(content, { TextTransparency = 0 }, 0.28)

	table.insert(active, card)

	-- recorte: si hay demasiadas visibles, la más vieja se va de inmediato
	local function evict()
		while #active > MAX_VISIBLE do
			local oldest = table.remove(active, 1)
			if oldest and oldest.Parent then
				oldest:Destroy()
			end
		end
	end
	evict()

	local lifetime = opts.duration or 4
	task.delay(lifetime, function()
		if not card.Parent then
			return
		end
		local idx = table.find(active, card)
		if idx then
			table.remove(active, idx)
		end

		Util.tween(
			card,
			{ BackgroundTransparency = 1, Position = UDim2.fromOffset(24, 0) },
			0.26,
			Enum.EasingStyle.Quint,
			Enum.EasingDirection.In
		)
		Util.tween(title, { TextTransparency = 1 }, 0.2)
		Util.tween(content, { TextTransparency = 1 }, 0.2)
		Util.tween(edge, { BackgroundTransparency = 1 }, 0.2)
		Util.tween(st, { Transparency = 1 }, 0.2)
		task.delay(0.28, function()
			card:Destroy()
		end)
	end)

	return card
end

function Notify.Clear()
	for _, card in ipairs(active) do
		if card.Parent then
			card:Destroy()
		end
	end
	table.clear(active)
end

function Notify.Rebind(screenGui: ScreenGui?)
	ownerGui = screenGui
end

function Notify.Destroy()
	Notify.Clear()
	if holder then
		holder:Destroy()
		holder = nil
	end
end

return Notify
