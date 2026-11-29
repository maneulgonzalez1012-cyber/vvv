--[[
	NovaUI.Components.Controls — Button, Toggle, Slider, Keybind.

	Contrato común de cada componente:
	  build(tab, opts) -> handle
	  handle: Set(v) / Get() / SetEnabled(b) / IsEnabled() / Destroy()

	Cada uno se registra en tab.elements y en window:OnRepaint para que el
	cambio de tema lo repinte sin reconstruirlo.
]]

local Util = require(script.Parent.Parent.Core.Util)
local Theme = require(script.Parent.Parent.Core.Theme)
local Anim = require(script.Parent.Parent.Core.Animation)
local State = require(script.Parent.Parent.Core.State)
local Palette = require(script.Parent.Parent.Core.CommandPalette)

local Controls = {}

------------------------------------------------------------------------
-- helpers compartidos
------------------------------------------------------------------------

-- tarjeta base: fondo Surface, borde 1px, radio del tema
function Controls.card(tab, height: number?)
	local t = Theme.All()
	local card = Util.new("Frame", {
		Name = "Card",
		Size = UDim2.new(1, 0, 0, height or 46),
		AutomaticSize = height and Enum.AutomaticSize.None or Enum.AutomaticSize.Y,
		BackgroundColor3 = t.Surface,
		BorderSizePixel = 0,
	}, tab.list)
	Util.corner(card, t.Radius)
	local st = Util.stroke(card, t.Stroke, 1)
	return card, st
end

function Controls.titleRow(card, text: string, order: number?)
	local t = Theme.All()
	local row = Util.new("Frame", {
		Name = "TitleRow",
		Size = UDim2.new(1, -28, 0, 46),
		Position = UDim2.fromOffset(14, 0),
		BackgroundTransparency = 1,
		LayoutOrder = order or 1,
	}, card)

	local lbl = Util.new("TextLabel", {
		BackgroundTransparency = 1,
		Font = t.FontBody,
		Size = UDim2.new(1, -90, 1, 0),
		Text = text,
		TextColor3 = t.Text,
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	}, row)

	return row, lbl
end

-- registra el repintado; devuelve el limpiador
local function registerPaint(tab, fn)
	if tab.window.OnRepaint then
		tab.window:OnRepaint(fn)
	end
end

-- registra la entrada del command palette; se limpia al destruir
local function registerPalette(tab, label: string, run)
	local entry = Palette.Register({ label = label, hint = tab.name, run = run })
	return entry
end

-- Tooltip opt-in por componente: opts.Tooltip = "texto". Si no viene, no se
-- crea nada (ni ScreenGui ni conexiones). Se cuelga de la fila del título
-- para no tapar el control.
local Tooltip = require(script.Parent.Tooltip)

local function attachTooltip(tab, target, opts)
	if not opts or not opts.Tooltip or opts.Tooltip == "" then
		return nil
	end
	local tip = Tooltip.attach(target, opts.Tooltip)
	-- el tooltip muere con el componente
	table.insert(tab.elements, {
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
		_tooltip = true,
	})
	return tip
end

-- Envuelve un cambio de estado para que aparezca en History con su undo.
-- Se usa SOLO en interacción del usuario: cargar config no ensucia el historial.
local function recordHistory(state, label: string, before, after)
	local History = require(script.Parent.Parent.Core.History)
	History.Push({
		label = label,
		undo = function()
			state:Set(before, true)
		end,
		redo = function()
			state:Set(after, true)
		end,
	})
end

------------------------------------------------------------------------
-- BUTTON
------------------------------------------------------------------------

function Controls.button(tab, opts)
	opts = opts or {}
	local t = Theme.All()

	local card, st = Controls.card(tab, 44)
	Util.new("UIPadding", { PaddingBottom = UDim.new(0, 0) }, card)

	local row = Util.new("Frame", {
		Size = UDim2.new(1, 0, 0, 44),
		BackgroundTransparency = 1,
	}, card)

	local lbl = Util.new("TextLabel", {
		BackgroundTransparency = 1,
		Font = t.FontHeading,
		Size = UDim2.fromScale(1, 1),
		Text = opts.Name or "Button",
		TextColor3 = t.Text,
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Center,
	}, row)

	local enabled = opts.Enabled ~= false
	local handle = { _name = opts.Name }

	card.MouseEnter:Connect(function()
		if not enabled then
			return
		end
		Util.tween(card, { BackgroundColor3 = Util.lighten(t.Surface, 0.05) }, 0.12)
		Util.tween(st, { Color = t.AccentGlow }, 0.12)
	end)
	card.MouseLeave:Connect(function()
		Util.tween(card, { BackgroundColor3 = t.Surface }, 0.12)
		Util.tween(st, { Color = t.Stroke }, 0.12)
	end)

	-- el MouseButton1Click de un Frame no existe; se usa InputBegan.
	card.InputBegan:Connect(function(input)
		if not enabled then
			return
		end
		if
			input.UserInputType ~= Enum.UserInputType.MouseButton1
			and input.UserInputType ~= Enum.UserInputType.Touch
		then
			return
		end

		-- feedback de presión: 96% y vuelve
		Util.tween(row, { Size = UDim2.new(0.96, 0, 0, 44) }, 0.08)
		Util.tween(row, { Size = UDim2.new(1, 0, 0, 44) }, 0.16)
		Util.tween(lbl, { TextColor3 = t.Accent }, 0.1)

		task.delay(0.16, function()
			Util.tween(lbl, { TextColor3 = t.Text }, 0.2)
			if opts.Callback then
				local ok, err = pcall(opts.Callback)
				if not ok then
					warn("[NOVA] Callback de botón falló:", err)
					tab.window:Notify({
						title = "Error",
						content = "El botón " .. tostring(opts.Name) .. " lanzó un error",
						kind = "error",
					})
				end
			end
		end)
	end)

	function handle:Get()
		-- un botón no guarda valor; Get devuelve si está habilitado, que es
		-- el único estado que tiene. Contrato uniforme sin mentir.
		return enabled
	end
	function handle:SetEnabled(v: boolean)
		enabled = v
		Util.tween(lbl, { TextTransparency = v and 0 or 0.5 }, 0.16)
	end
	function handle:IsEnabled()
		return enabled
	end
	function handle:Destroy()
		card:Destroy()
	end

	table.insert(tab.elements, handle)
	local entry = registerPalette(tab, "Botón: " .. tostring(opts.Name), opts.Callback or function() end)
	handle._palette = entry
	return handle
end

------------------------------------------------------------------------
-- TOGGLE
------------------------------------------------------------------------

function Controls.toggle(tab, opts)
	opts = opts or {}
	local t = Theme.All()

	local card, st = Controls.card(tab, 46)
	local row, lbl = Controls.titleRow(card, opts.Name or "Toggle", 1)
	local _tip = attachTooltip(tab, row, opts)

	local state = tab.window.store:Create(tab.name, opts.Name or ("toggle" .. #tab.elements), opts.Default == true)

	local trackW, trackH = 38, 21
	local track = Util.new("Frame", {
		Name = "Track",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, 0, 0.5, 0),
		Size = UDim2.fromOffset(trackW, trackH),
		BackgroundColor3 = t.SurfaceActive,
		BorderSizePixel = 0,
	}, row)
	Util.corner(track, trackH / 2)
	local trackStroke = Util.stroke(track, t.Stroke, 1)

	-- un solo UDim2 para posición: sumar dos desplaza en Y fuera del track
	local knob = Util.new("Frame", {
		Name = "Knob",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 3, 0.5, 0),
		Size = UDim2.fromOffset(trackH - 6, trackH - 6),
		BackgroundColor3 = t.TextMuted,
		BorderSizePixel = 0,
		ZIndex = 2,
	}, track)
	Util.new("UICorner", { CornerRadius = UDim.new(1, 0) }, knob)

	local enabled = true
	local handle = { _name = opts.Name }

	local function paint(v, animate: boolean?)
		local targetPos = v and UDim2.new(1, -(trackH - 6) - 3, 0.5, 0) or UDim2.new(0, 3, 0.5, 0)
		local knobColor = v and t.Accent or t.TextMuted
		local trackColor = v and Util.darken(t.Accent, 0.55) or t.SurfaceActive

		if animate ~= false then
			Util.tween(knob, { Position = targetPos, BackgroundColor3 = knobColor }, 0.18)
			Util.tween(track, { BackgroundColor3 = trackColor }, 0.18)
			Util.tween(trackStroke, { Color = v and t.Accent or t.Stroke }, 0.18)
		else
			knob.Position = targetPos
			knob.BackgroundColor3 = knobColor
			track.BackgroundColor3 = trackColor
			trackStroke.Color = v and t.Accent or t.Stroke
		end
		Util.tween(lbl, { TextColor3 = enabled and t.Text or t.TextMuted }, 0.16)
	end

	paint(state:Get(), false)

	local hit = Util.new("TextButton", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Text = "",
		ZIndex = 3,
	}, row)

	card.MouseEnter:Connect(function()
		Util.tween(card, { BackgroundColor3 = Util.lighten(t.Surface, 0.04) }, 0.12)
	end)
	card.MouseLeave:Connect(function()
		Util.tween(card, { BackgroundColor3 = t.Surface }, 0.12)
	end)

	hit.Activated:Connect(function()
		if not enabled then
			return
		end
		local before = state:Get()
		local v = not before
		state:Set(v)
		paint(v)
		recordHistory(state, "Alternar: " .. tostring(opts.Name or "toggle"), before, v)
		if opts.Callback then
			local ok, err = pcall(opts.Callback, v)
			if not ok then
				warn("[NOVA] Callback de toggle falló:", err)
			end
		end
	end)

	-- si alguien mueve el estado desde fuera (config importado), la UI sigue
	local conn = state.OnChanged:Connect(function(v)
		paint(v)
	end)

	function handle:Set(v: boolean)
		state:Set(v)
	end
	function handle:Get()
		return state:Get()
	end
	function handle:SetEnabled(v: boolean)
		enabled = v
		paint(state:Get(), false)
	end
	function handle:IsEnabled()
		return enabled
	end
	function handle:OnChanged(fn)
		return state.OnChanged:Connect(fn)
	end
	function handle:Destroy()
		conn:Disconnect()
		if handle._palette then
			handle._palette.Unregister()
		end
		card:Destroy()
	end

	local entry = registerPalette(tab, "Alternar: " .. tostring(opts.Name), function()
		hit:Activate()
	end)
	handle._palette = entry

	registerPaint(tab, function(nt)
		t = nt
		paint(state:Get(), false)
		lbl.Font = nt.FontBody
	end)

	table.insert(tab.elements, handle)
	return handle
end

------------------------------------------------------------------------
-- SLIDER
------------------------------------------------------------------------

function Controls.slider(tab, opts)
	opts = opts or {}
	local t = Theme.All()

	-- acepta Min/Max sueltos (estilo NOVA) y Range = {min, max} (estilo Rayfield)
	local range = opts.Range
	local minV = opts.Min or (range and range[1]) or 0
	local maxV = opts.Max or (range and range[2]) or 100
	local step = opts.Step or opts.Increment or 1
	local decimals = opts.Decimals or (step < 1 and 2 or 0)

	local card, st = Controls.card(tab)
	card.Size = UDim2.new(1, 0, 0, 74)

	local row, lbl = Controls.titleRow(card, opts.Name or "Slider", 1)
	local _tip = attachTooltip(tab, row, opts)

	local valueLbl = Util.new("TextLabel", {
		BackgroundTransparency = 1,
		Font = t.FontHeading,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, 0, 0.5, 0),
		Size = UDim2.fromOffset(80, 16),
		Text = "",
		TextColor3 = t.Accent,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Right,
	}, row)

	local track = Util.new("Frame", {
		Name = "Track",
		Position = UDim2.fromOffset(14, 54),
		Size = UDim2.new(1, -28, 0, 4),
		BackgroundColor3 = t.SurfaceActive,
		BorderSizePixel = 0,
	}, card)
	Util.corner(track, 2)

	local fill = Util.new("Frame", {
		Name = "Fill",
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = t.Accent,
		BorderSizePixel = 0,
	}, track)
	Util.corner(fill, 2)

	local knob = Util.new("Frame", {
		Name = "Knob",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0, 0, 0.5, 0),
		Size = UDim2.fromOffset(13, 13),
		BackgroundColor3 = t.Text,
		BorderSizePixel = 0,
		ZIndex = 3,
	}, track)
	Util.new("UICorner", { CornerRadius = UDim.new(1, 0) }, knob)

	local state = tab.window.store:Create(tab.name, opts.Name or ("slider" .. #tab.elements), opts.Default or minV)

	local hit = Util.new("TextButton", {
		Size = UDim2.new(1, 0, 0, 26),
		Position = UDim2.new(0, 0, 0.5, 0),
		AnchorPoint = Vector2.new(0, 0.5),
		BackgroundTransparency = 1,
		Text = "",
		ZIndex = 4,
	}, track)

	local enabled = true
	local dragging = false
	local handle = { _name = opts.Name }

	local function paint(v, fire: boolean?)
		-- un valor importado puede caer fuera de [Min, Max]; sin clamp el knob
		-- se dibuja fuera de la barra
		v = Util.clamp(v, minV, maxV)
		local alpha = Util.invLerp(minV, maxV, v)
		fill.Size = UDim2.fromScale(alpha, 1)
		knob.Position = UDim2.new(alpha, 0, 0.5, 0)
		valueLbl.Text = Util.formatNumber(v, decimals) .. (opts.Suffix and (" " .. opts.Suffix) or "")
		if fire and opts.Callback then
			local ok, err = pcall(opts.Callback, v, dragging)
			if not ok then
				warn("[NOVA] Callback de slider falló:", err)
			end
		end
	end

	local function fromX(x: number)
		local absX = track.AbsolutePosition.X
		local width = track.AbsoluteSize.X
		if width <= 0 then
			return
		end
		local alpha = Util.clamp((x - absX) / width, 0, 1)
		local raw = minV + (maxV - minV) * alpha
		state:Set(Util.roundTo(raw, step))
	end

	paint(state:Get())

	hit.InputBegan:Connect(function(input)
		if not enabled then
			return
		end
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			dragging = true
			dragStart = state:Get()
			fromX(input.Position.X)
		end
	end)

	-- el arrastre continúa fuera del hitbox; se escucha global y se filtra
	local moveConn = game:GetService("UserInputService").InputChanged:Connect(function(input)
		if not dragging or not enabled then
			return
		end
		if
			input.UserInputType == Enum.UserInputType.MouseMovement
			or input.UserInputType == Enum.UserInputType.Touch
		then
			fromX(input.Position.X)
		end
	end)

	local dragStart = nil

	local endConn = game:GetService("UserInputService").InputEnded:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			-- una entrada de historial por arrastre, no una por frame
			if dragging and dragStart ~= nil and dragStart ~= state:Get() then
				recordHistory(state, "Ajustar: " .. tostring(opts.Name or "slider"), dragStart, state:Get())
			end
			dragging = false
			dragStart = nil
		end
	end)

	local conn = state.OnChanged:Connect(function(v)
		paint(v, true)
	end)

	function handle:Set(v: number)
		state:Set(Util.clamp(v, minV, maxV))
	end
	function handle:Get()
		return state:Get()
	end
	function handle:SetEnabled(v: boolean)
		enabled = v
		Util.tween(lbl, { TextTransparency = v and 0 or 0.5 }, 0.16)
	end
	function handle:IsEnabled()
		return enabled
	end
	function handle:OnChanged(fn)
		return state.OnChanged:Connect(fn)
	end
	function handle:Destroy()
		conn:Disconnect()
		moveConn:Disconnect()
		endConn:Disconnect()
		if handle._palette then
			handle._palette.Unregister()
		end
		card:Destroy()
	end

	registerPaint(tab, function(nt)
		t = nt
		valueLbl.TextColor3 = nt.Accent
		fill.BackgroundColor3 = nt.Accent
		knob.BackgroundColor3 = nt.Text
		track.BackgroundColor3 = nt.SurfaceActive
		paint(state:Get())
	end)

	local entry = registerPalette(tab, "Slider: " .. tostring(opts.Name), function()
		tab.window:Notify({
			title = opts.Name or "Slider",
			content = "valor actual: " .. tostring(state:Get()),
		})
	end)
	handle._palette = entry

	table.insert(tab.elements, handle)
	return handle
end

------------------------------------------------------------------------
-- KEYBIND
------------------------------------------------------------------------

function Controls.keybind(tab, opts)
	opts = opts or {}
	local t = Theme.All()
	local UserInputService = game:GetService("UserInputService")

	local card, st = Controls.card(tab, 46)
	local row, lbl = Controls.titleRow(card, opts.Name or "Keybind", 1)
	local _tip = attachTooltip(tab, row, opts)

	-- el atajo es estado: se persiste como Enum.KeyCode y se restaura del store
	-- (un EnumItem serializa como e:Enum.KeyCode.X y vuelve como EnumItem)
	local state = tab.window.store:Create(tab.name, opts.Name or ("keybind" .. #tab.elements), nil)
	local savedKey = state:Get()
	local current = (typeof(savedKey) == "EnumItem" and savedKey) or opts.Default or Enum.KeyCode.RightShift
	local listening = false
	local enabled = true
	local handle = { _name = opts.Name }

	local btn = Util.new("TextButton", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, 0, 0.5, 0),
		Size = UDim2.fromOffset(90, 26),
		BackgroundColor3 = t.SurfaceActive,
		BorderSizePixel = 0,
		Text = "",
		AutoButtonColor = false,
	}, row)
	Util.corner(btn, 7)
	local btnStroke = Util.stroke(btn, t.Stroke, 1)

	local keyLbl = Util.new("TextLabel", {
		BackgroundTransparency = 1,
		Font = t.FontHeading,
		Size = UDim2.fromScale(1, 1),
		Text = current.Name,
		TextColor3 = t.Text,
		TextSize = 11,
	}, btn)

	local function paint()
		keyLbl.Text = listening and "..." or current.Name
	end

	btn.Activated:Connect(function()
		if not enabled then
			return
		end
		listening = not listening
		Util.tween(btnStroke, { Color = listening and t.Accent or t.Stroke }, 0.14)
		paint()
	end)

	-- captura de la tecla: solo cuenta si se está escuchando
	local capture = UserInputService.InputBegan:Connect(function(input, processed)
		if not listening then
			return
		end
		if input.UserInputType == Enum.UserInputType.Keyboard then
			current = input.KeyCode
			state:Set(current)
			listening = false
			Util.tween(btnStroke, { Color = t.Stroke }, 0.14)
			paint()
			if opts.Callback then
				pcall(opts.Callback, current)
			end
		end
	end)

	-- disparo del atajo, fuera del modo escucha
	local trigger = UserInputService.InputBegan:Connect(function(input, processed)
		if processed or listening or not enabled then
			return
		end
		if input.KeyCode == current and opts.Pressed then
			pcall(opts.Pressed)
		end
	end)

	local release = UserInputService.InputEnded:Connect(function(input)
		if not listening and enabled and input.KeyCode == current and opts.Released then
			pcall(opts.Released)
		end
	end)

	function handle:Set(key: Enum.KeyCode)
		current = key
		state:Set(key)
		paint()
	end
	function handle:Get()
		return current
	end
	function handle:SetEnabled(v: boolean)
		enabled = v
	end
	function handle:IsEnabled()
		return enabled
	end
	function handle:Destroy()
		capture:Disconnect()
		trigger:Disconnect()
		release:Disconnect()
		if handle._palette then
			handle._palette.Unregister()
		end
		card:Destroy()
	end

	registerPaint(tab, function(nt)
		t = nt
		btn.BackgroundColor3 = nt.SurfaceActive
		keyLbl.TextColor3 = nt.Text
		btnStroke.Color = nt.Stroke
	end)

	local entry = registerPalette(tab, "Keybind: " .. tostring(opts.Name), function()
		btn:Activate()
	end)
	handle._palette = entry

	table.insert(tab.elements, handle)
	return handle
end

return Controls
