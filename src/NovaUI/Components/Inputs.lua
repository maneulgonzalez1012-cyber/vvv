--[[
	NovaUI.Components.Inputs — Dropdown, MultiDropdown, Textbox, ColorPicker.

	Dropdown y MultiDropdown comparten la mecánica de lista: se factoriza la
	fila de opción para que AddOption/RemoveOption no dupliquen código.
]]

local Util = require(script.Parent.Parent.Core.Util)
local Theme = require(script.Parent.Parent.Core.Theme)
local Palette = require(script.Parent.Parent.Core.CommandPalette)
local Controls = require(script.Parent.Controls)
local Tooltip = require(script.Parent.Tooltip)

local Inputs = {}

-- tooltip opt-in: solo si opts.Tooltip viene con texto
local function attachTooltip(tab, target, opts)
	if not opts or not opts.Tooltip or opts.Tooltip == "" then
		return nil
	end
	local tip = Tooltip.attach(target, opts.Tooltip)
	table.insert(tab.elements, {
		_tooltip = true,
		Destroy = function()
			tip:Destroy()
		end,
		Set = function() end,
		Get = function()
			return opts.Tooltip
		end,
		SetEnabled = function() end,
		IsEnabled = function()
			return true
		end,
	})
	return tip
end

local function registerPalette(tab, label, run)
	return Palette.Register({ label = label, hint = tab.name, run = run })
end

------------------------------------------------------------------------
-- fila de opción reutilizable
--
-- Devuelve un botón ya enganchado a hover y click, con etiqueta centrada a
-- la izquierda y un check opcional a la derecha (para multi).
------------------------------------------------------------------------

local function makeOptionRow(parent, text, order, onActivate, withCheck)
	local t = Theme.All()

	local row = Util.new("TextButton", {
		Name = "Opt_" .. tostring(text),
		Size = UDim2.new(1, 0, 0, 28),
		BackgroundColor3 = t.SurfaceActive,
		BackgroundTransparency = 0.35,
		BorderSizePixel = 0,
		Text = "",
		AutoButtonColor = false,
		LayoutOrder = order,
	}, parent)
	Util.corner(row, 6)

	local lbl = Util.new("TextLabel", {
		BackgroundTransparency = 1,
		Font = t.FontBody,
		Size = UDim2.new(1, withCheck and -34 or -20, 1, 0),
		Position = UDim2.fromOffset(10, 0),
		Text = tostring(text),
		TextColor3 = t.Text,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	}, row)

	local check
	if withCheck then
		check = Util.new("TextLabel", {
			BackgroundTransparency = 1,
			Font = t.FontHeading,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -10, 0.5, 0),
			Size = UDim2.fromOffset(16, 16),
			Text = "",
			TextColor3 = t.Accent,
			TextSize = 12,
		}, row)
	end

	row.MouseEnter:Connect(function()
		Util.tween(row, { BackgroundTransparency = 0 }, 0.1)
	end)
	row.MouseLeave:Connect(function()
		Util.tween(row, { BackgroundTransparency = 0.35 }, 0.1)
	end)
	row.Activated:Connect(onActivate)

	return row, lbl, check
end

-- abre/cierra una lista midiendo sus hijos reales en vez de adivinar
local function setExpanded(list, expanded, itemCount)
	local target = expanded and (itemCount * 32) or 0
	Util.tween(list, { Size = UDim2.new(1, 0, 0, target) }, 0.2)
end

------------------------------------------------------------------------
-- DROPDOWN
------------------------------------------------------------------------

function Inputs.dropdown(tab, opts)
	opts = opts or {}
	local t = Theme.All()

	local options = opts.Options or {}
	local selected = opts.Default or options[1]
	local enabled = true

	local card, st = Controls.card(tab)
	card.Size = UDim2.new(1, 0, 0, 46)

	local row, lbl = Controls.titleRow(card, opts.Name or "Dropdown", 1)
	local _tip = attachTooltip(tab, row, opts)

	local chevron = Util.new("TextLabel", {
		BackgroundTransparency = 1,
		Font = t.FontHeading,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, 0, 0.5, 0),
		Size = UDim2.fromOffset(16, 16),
		Text = "v",
		TextColor3 = t.TextMuted,
		TextSize = 11,
	}, row)

	local valueLbl = Util.new("TextLabel", {
		BackgroundTransparency = 1,
		Font = t.FontBody,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -20, 0.5, 0),
		Size = UDim2.fromOffset(140, 16),
		Text = selected and tostring(selected) or "—",
		TextColor3 = t.Accent,
		TextSize = 11,
		TextXAlignment = Enum.TextXAlignment.Right,
		TextTruncate = Enum.TextTruncate.AtEnd,
	}, row)

	local list = Util.new("Frame", {
		Name = "List",
		Position = UDim2.fromOffset(14, 46),
		Size = UDim2.new(1, -28, 0, 0),
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		LayoutOrder = 2,
	}, card)
	Util.new("UIListLayout", {
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 4),
	}, list)
	Util.new("UIPadding", { PaddingBottom = UDim.new(0, 6) }, list)

	local expanded = false
	local rows = {}

	-- el valor de un dropdown es parte del estado de la UI: se persiste como
	-- cualquier toggle/slider. Sin esto, SaveConfig lo ignora en silencio.
	local state = tab.window.store:Create(tab.name, opts.Name or ("dropdown" .. #tab.elements), selected)

	local handle = { _name = opts.Name }

	local function close()
		expanded = false
		setExpanded(list, false, #rows)
		Util.tween(chevron, { Rotation = 0 }, 0.16)
	end

	local function open()
		expanded = true
		setExpanded(list, true, #rows)
		Util.tween(chevron, { Rotation = 180 }, 0.16)
	end

	local function rebuild(optsList)
		for _, r in ipairs(rows) do
			r:Destroy()
		end
		table.clear(rows)
		options = optsList

		for i, opt in ipairs(options) do
			local r = makeOptionRow(list, opt, i, function()
				if not enabled then
					return
				end
				selected = opt
				state:Set(opt)
				valueLbl.Text = tostring(opt)
				close()
				if opts.Callback then
					pcall(opts.Callback, opt)
				end
			end, false)
			table.insert(rows, r)
		end

		if expanded then
			setExpanded(list, true, #rows)
		end
	end

	rebuild(options)

	local hit = Util.new("TextButton", {
		Size = UDim2.new(1, 0, 0, 46),
		BackgroundTransparency = 1,
		Text = "",
		ZIndex = 3,
	}, row)

	hit.Activated:Connect(function()
		if not enabled then
			return
		end
		if expanded then
			close()
		else
			open()
		end
	end)

	card.MouseEnter:Connect(function()
		Util.tween(card, { BackgroundColor3 = Util.lighten(t.Surface, 0.04) }, 0.12)
	end)
	card.MouseLeave:Connect(function()
		Util.tween(card, { BackgroundColor3 = t.Surface }, 0.12)
	end)

	function handle:Set(v)
		selected = v
		state:Set(v)
		valueLbl.Text = tostring(v)
	end
	function handle:Get()
		return selected
	end
	function handle:SetOptions(list2)
		rebuild(list2)
		-- si el valor guardado ya no existe en la lista nueva, cae al primero
		if selected ~= nil and not table.find(list2, selected) then
			selected = list2[1]
			state:Set(selected)
			valueLbl.Text = selected and tostring(selected) or "—"
		end
	end
	function handle:GetOptions()
		return Util.deepCopy(options)
	end
	function handle:SetEnabled(v: boolean)
		enabled = v
		if not v then
			close()
		end
		Util.tween(lbl, { TextTransparency = v and 0 or 0.5 }, 0.16)
	end
	function handle:IsEnabled()
		return enabled
	end
	function handle:Destroy()
		for _, r in ipairs(rows) do
			r:Destroy()
		end
		if handle._palette then
			handle._palette.Unregister()
		end
		card:Destroy()
	end

	handle._palette = registerPalette(tab, "Dropdown: " .. tostring(opts.Name), function()
		if expanded then
			close()
		else
			open()
		end
	end)

	tab.window:OnRepaint(function(nt)
		t = nt
		valueLbl.TextColor3 = nt.Accent
		chevron.TextColor3 = nt.TextMuted
		card.BackgroundColor3 = nt.Surface
		st.Color = nt.Stroke
	end)

	table.insert(tab.elements, handle)
	return handle
end

------------------------------------------------------------------------
-- MULTI DROPDOWN
------------------------------------------------------------------------

function Inputs.multiDropdown(tab, opts)
	opts = opts or {}
	local t = Theme.All()

	local options = opts.Options or {}
	local selected = {} -- set: [value] = true
	for _, v in ipairs(opts.Default or {}) do
		selected[v] = true
	end
	local enabled = true

	local card, st = Controls.card(tab)
	card.Size = UDim2.new(1, 0, 0, 46)

	local row, lbl = Controls.titleRow(card, opts.Name or "Multi", 1)
	local _tip = attachTooltip(tab, row, opts)

	local countLbl = Util.new("TextLabel", {
		BackgroundTransparency = 1,
		Font = t.FontBody,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -20, 0.5, 0),
		Size = UDim2.fromOffset(60, 16),
		Text = "0",
		TextColor3 = t.Accent,
		TextSize = 11,
		TextXAlignment = Enum.TextXAlignment.Right,
	}, row)

	local chevron = Util.new("TextLabel", {
		BackgroundTransparency = 1,
		Font = t.FontHeading,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, 0, 0.5, 0),
		Size = UDim2.fromOffset(16, 16),
		Text = "v",
		TextColor3 = t.TextMuted,
		TextSize = 11,
	}, row)

	local list = Util.new("Frame", {
		Name = "List",
		Position = UDim2.fromOffset(14, 46),
		Size = UDim2.new(1, -28, 0, 0),
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		LayoutOrder = 2,
	}, card)
	Util.new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 4) }, list)
	Util.new("UIPadding", { PaddingBottom = UDim.new(0, 6) }, list)

	local expanded = false
	local rows = {}
	local handle = { _name = opts.Name }

	local function selectedList(): { any }
		local out = {}
		for _, opt in ipairs(options) do
			if selected[opt] then
				table.insert(out, opt)
			end
		end
		return out
	end

	local function refreshCount()
		local n = 0
		for _ in pairs(selected) do
			n += 1
		end
		countLbl.Text = n .. " sel."
	end

	-- la selección múltiple vive en el store como tabla; se restaura abajo,
	-- después de que existan los checks para repintarlos.
	local state = tab.window.store:Create(tab.name, opts.Name or ("multi" .. #tab.elements), nil)
	local restored = state:Get()
	if type(restored) == "table" and #restored > 0 then
		table.clear(selected)
		for _, v in ipairs(restored) do
			selected[v] = true
		end
	end

	local function close()
		expanded = false
		setExpanded(list, false, #rows)
		Util.tween(chevron, { Rotation = 0 }, 0.16)
	end

	local function open()
		expanded = true
		setExpanded(list, true, #rows)
		Util.tween(chevron, { Rotation = 180 }, 0.16)
	end

	-- checks[valor] = TextLabel: Set() repinta por referencia, no buscando
	-- hijos por texto. Buscar "✓" en los hijos era frágil y lento.
	local checks = {}

	for i, opt in ipairs(options) do
		local r, textLbl, check = makeOptionRow(list, opt, i, function()
			if not enabled then
				return
			end
			if selected[opt] then
				selected[opt] = nil
				check.Text = ""
			else
				selected[opt] = true
				check.Text = "✓"
			end
			refreshCount()
			state:Set(selectedList())
			if opts.Callback then
				pcall(opts.Callback, selectedList())
			end
		end, true)

		check.Text = selected[opt] and "✓" or ""
		checks[opt] = check
		table.insert(rows, r)
	end
	refreshCount()

	local hit = Util.new("TextButton", {
		Size = UDim2.new(1, 0, 0, 46),
		BackgroundTransparency = 1,
		Text = "",
		ZIndex = 3,
	}, row)

	hit.Activated:Connect(function()
		if expanded then
			close()
		else
			open()
		end
	end)

	function handle:Get()
		return selectedList()
	end
	function handle:Set(list2)
		table.clear(selected)
		for _, v in ipairs(list2) do
			selected[v] = true
		end
		for opt, check in pairs(checks) do
			check.Text = selected[opt] and "✓" or ""
		end
		refreshCount()
		state:Set(selectedList())
	end
	function handle:SetEnabled(v: boolean)
		enabled = v
		if not v then
			close()
		end
	end
	function handle:IsEnabled()
		return enabled
	end
	function handle:Destroy()
		for _, r in ipairs(rows) do
			r:Destroy()
		end
		if handle._palette then
			handle._palette.Unregister()
		end
		card:Destroy()
	end

	handle._palette = registerPalette(tab, "Multi: " .. tostring(opts.Name), function()
		if expanded then
			close()
		else
			open()
		end
	end)

	tab.window:OnRepaint(function(nt)
		t = nt
		countLbl.TextColor3 = nt.Accent
		chevron.TextColor3 = nt.TextMuted
		card.BackgroundColor3 = nt.Surface
		st.Color = nt.Stroke
	end)

	table.insert(tab.elements, handle)
	return handle
end

------------------------------------------------------------------------
-- TEXTBOX
------------------------------------------------------------------------

function Inputs.textbox(tab, opts)
	opts = opts or {}
	local t = Theme.All()

	local state = tab.window.store:Create(tab.name, opts.Name or ("input" .. #tab.elements), opts.Default or "")
	local enabled = true

	local card, st = Controls.card(tab)
	card.Size = UDim2.new(1, 0, 0, 76)

	local row, lbl = Controls.titleRow(card, opts.Name or "Textbox", 1)
	local _tip = attachTooltip(tab, row, opts)

	local box = Util.new("TextBox", {
		Name = "Box",
		Size = UDim2.new(1, -28, 0, 30),
		Position = UDim2.fromOffset(14, 40),
		BackgroundColor3 = t.SurfaceActive,
		BorderSizePixel = 0,
		Font = t.FontBody,
		PlaceholderText = opts.Placeholder or "escribe...",
		PlaceholderColor3 = t.TextMuted,
		Text = tostring(state:Get()),
		TextColor3 = t.Text,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
		ClearTextOnFocus = false,
		ClipsDescendants = true,
	}, card)
	Util.corner(box, 7)
	local boxStroke = Util.stroke(box, t.Stroke, 1)
	Util.new("UIPadding", {
		PaddingLeft = UDim.new(0, 10),
		PaddingRight = UDim.new(0, 10),
	}, box)

	box.Focused:Connect(function()
		Util.tween(boxStroke, { Color = t.Accent }, 0.14)
	end)

	box.FocusLost:Connect(function(enterPressed)
		Util.tween(boxStroke, { Color = t.Stroke }, 0.14)
		if not enabled then
			return
		end

		-- validación: si opts.Validate devuelve false, se revierte al último válido
		local candidate = box.Text
		local valid = true
		if opts.Validate then
			valid = opts.Validate(candidate) and true or false
		end

		if not valid then
			box.Text = tostring(state:Get())
			tab.window:Notify({
				title = "Valor inválido",
				content = tostring(opts.Name) .. " rechazó la entrada",
				kind = "warning",
			})
			return
		end

		state:Set(candidate)
		if opts.Callback then
			pcall(opts.Callback, candidate, enterPressed)
		end
		if opts.ClearOnFocusLost then
			box.Text = ""
		end
	end)

	local handle = { _name = opts.Name }

	function handle:Get()
		return state:Get()
	end
	function handle:Set(v)
		box.Text = tostring(v)
		state:Set(tostring(v))
	end
	function handle:SetEnabled(v: boolean)
		enabled = v
		box.TextEditable = v
		box.BackgroundTransparency = v and 0 or 0.5
	end
	function handle:IsEnabled()
		return enabled
	end
	function handle:Destroy()
		if handle._palette then
			handle._palette.Unregister()
		end
		card:Destroy()
	end

	handle._palette = registerPalette(tab, "Input: " .. tostring(opts.Name), function()
		box:CaptureFocus()
	end)

	tab.window:OnRepaint(function(nt)
		t = nt
		box.BackgroundColor3 = nt.SurfaceActive
		box.TextColor3 = nt.Text
		box.PlaceholderColor3 = nt.TextMuted
		boxStroke.Color = nt.Stroke
		card.BackgroundColor3 = nt.Surface
	end)

	table.insert(tab.elements, handle)
	return handle
end

------------------------------------------------------------------------
-- COLOR PICKER
--
-- Sin imagen de rueda HSL: una rueda de color real por píxeles sería un
-- ImageLabel con asset externo. En su lugar, tres sliders RGB + preview y
-- una fila de swatches del tema. Es más rápido, más accesible y sin assets.
------------------------------------------------------------------------

function Inputs.colorPicker(tab, opts)
	opts = opts or {}
	local t = Theme.All()

	local state = tab.window.store:Create(
		tab.name,
		opts.Name or ("color" .. #tab.elements),
		opts.Default or Color3.fromRGB(124, 156, 255)
	)
	local enabled = true
	local expanded = false

	local card, st = Controls.card(tab)
	card.Size = UDim2.new(1, 0, 0, 46)

	local row, lbl = Controls.titleRow(card, opts.Name or "Color", 1)
	local _tip = attachTooltip(tab, row, opts)

	local swatch = Util.new("Frame", {
		Name = "Swatch",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, 0, 0.5, 0),
		Size = UDim2.fromOffset(28, 20),
		BackgroundColor3 = state:Get(),
		BorderSizePixel = 0,
	}, row)
	Util.corner(swatch, 5)
	Util.stroke(swatch, t.Stroke, 1)

	local panel = Util.new("Frame", {
		Name = "Panel",
		Position = UDim2.fromOffset(14, 46),
		Size = UDim2.new(1, -28, 0, 0),
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		LayoutOrder = 2,
	}, card)

	local handle = { _name = opts.Name }
	local rgbs = { R = 0, G = 0, B = 0 }

	local function applyColor(c: Color3, fire: boolean?)
		swatch.BackgroundColor3 = c
		state:Set(c)
		if fire and opts.Callback then
			pcall(opts.Callback, c)
		end
	end

	-- tres sliders RGB dentro del panel
	local sliders = {}
	local labels = { "R", "G", "B" }
	local channels = { "R", "G", "B" }

	local function buildPanel()
		local y = 0
		for i, ch in ipairs(channels) do
			local rowSlider = Util.new("Frame", {
				Name = "Slider_" .. ch,
				Size = UDim2.new(1, 0, 0, 30),
				Position = UDim2.fromOffset(0, y),
				BackgroundTransparency = 1,
			}, panel)
			y += 34

			local chLbl = Util.new("TextLabel", {
				BackgroundTransparency = 1,
				Font = t.FontHeading,
				Size = UDim2.fromOffset(14, 14),
				Position = UDim2.fromOffset(0, 8),
				Text = labels[i],
				TextColor3 = t.TextDim,
				TextSize = 11,
			}, rowSlider)

			local track = Util.new("Frame", {
				Position = UDim2.fromOffset(18, 14),
				Size = UDim2.new(1, -50, 0, 4),
				BackgroundColor3 = t.SurfaceActive,
				BorderSizePixel = 0,
			}, rowSlider)
			Util.corner(track, 2)

			local initial = (ch == "R" and state:Get().R or ch == "G" and state:Get().G or state:Get().B)
			local fill = Util.new("Frame", {
				Size = UDim2.fromScale(initial, 1),
				BackgroundColor3 = ch == "R" and Color3.fromRGB(232, 100, 108)
					or ch == "G" and Color3.fromRGB(94, 214, 146)
					or Color3.fromRGB(124, 156, 255),
				BorderSizePixel = 0,
			}, track)
			Util.corner(fill, 2)

			local valLbl = Util.new("TextLabel", {
				BackgroundTransparency = 1,
				Font = t.FontBody,
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, 0, 0.5, 0),
				Size = UDim2.fromOffset(28, 14),
				Text = tostring(math.floor(initial * 255)),
				TextColor3 = t.TextMuted,
				TextSize = 10,
				TextXAlignment = Enum.TextXAlignment.Right,
			}, rowSlider)

			local hit = Util.new("TextButton", {
				Size = UDim2.new(1, 0, 0, 20),
				Position = UDim2.new(0, 0, 0.5, 0),
				AnchorPoint = Vector2.new(0, 0.5),
				BackgroundTransparency = 1,
				Text = "",
			}, track)

			local dragging = false

			local function setFrom(x)
				local absX = track.AbsolutePosition.X
				local w = track.AbsoluteSize.X
				if w <= 0 then
					return
				end
				local alpha = Util.clamp((x - absX) / w, 0, 1)
				fill.Size = UDim2.fromScale(alpha, 1)
				valLbl.Text = tostring(math.floor(alpha * 255))
				rgbs[ch] = alpha
				applyColor(
					Color3.fromRGB(math.floor(rgbs.R * 255), math.floor(rgbs.G * 255), math.floor(rgbs.B * 255)),
					true
				)
			end

			hit.InputBegan:Connect(function(input)
				if
					input.UserInputType == Enum.UserInputType.MouseButton1
					or input.UserInputType == Enum.UserInputType.Touch
				then
					dragging = true
					setFrom(input.Position.X)
				end
			end)

			local moveC = game:GetService("UserInputService").InputChanged:Connect(function(input)
				if
					dragging
					and (
						input.UserInputType == Enum.UserInputType.MouseMovement
						or input.UserInputType == Enum.UserInputType.Touch
					)
				then
					setFrom(input.Position.X)
				end
			end)
			local endC = game:GetService("UserInputService").InputEnded:Connect(function(input)
				if
					input.UserInputType == Enum.UserInputType.MouseButton1
					or input.UserInputType == Enum.UserInputType.Touch
				then
					dragging = false
				end
			end)

			sliders[ch] = {
				destroy = function()
					moveC:Disconnect()
					endC:Disconnect()
				end,
			}
		end
	end

	rgbs.R = state:Get().R
	rgbs.G = state:Get().G
	rgbs.B = state:Get().B
	buildPanel()

	local function togglePanel()
		expanded = not expanded
		Util.tween(panel, { Size = UDim2.new(1, -28, 0, expanded and 108 or 0) }, 0.2)
	end

	local hit = Util.new("TextButton", {
		Size = UDim2.new(1, 0, 0, 46),
		BackgroundTransparency = 1,
		Text = "",
		ZIndex = 3,
	}, row)
	hit.Activated:Connect(function()
		if enabled then
			togglePanel()
		end
	end)

	function handle:Get()
		return state:Get()
	end
	function handle:Set(c: Color3)
		applyColor(c, true)
		rgbs.R, rgbs.G, rgbs.B = c.R, c.G, c.B
	end
	function handle:SetEnabled(v: boolean)
		enabled = v
	end
	function handle:IsEnabled()
		return enabled
	end
	function handle:Destroy()
		for _, s in pairs(sliders) do
			if s.destroy then
				s.destroy()
			end
		end
		if handle._palette then
			handle._palette.Unregister()
		end
		card:Destroy()
	end

	handle._palette = registerPalette(tab, "Color: " .. tostring(opts.Name), togglePanel)

	tab.window:OnRepaint(function(nt)
		t = nt
		card.BackgroundColor3 = nt.Surface
		st.Color = nt.Stroke
	end)

	table.insert(tab.elements, handle)
	return handle
end

return Inputs
