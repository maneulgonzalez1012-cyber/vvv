--[[
	vanta_loader.lua — single-file loader, loadstring-ready.

		local Vanta = loadstring(game:HttpGet(
			"https://raw.githubusercontent.com/maneulgonzalez1012-cyber/vvv/<COMMIT>/roblox/vanta_loader.lua"
		))()

		Vanta.Loader.run({ wordmark = "VVV", tagline = "vanta creation" })
		-- or build one and drive it:
		local l = Vanta.Loader.new({ style = "comet", dps = 240 })
		l:Show()
		Vanta.Loader.preload(l, workspace:GetDescendants(), "cargando")
		l:Ready()

	Self-contained on purpose: no require, no ModuleScript, no asset id.
	Nothing here can 404 except the script itself.

	The ring is geometry, not a bitmap. Lumen spins 4965945816 at 240 dps,
	FriseX spins 10262657333 at 550 dps — both are 40px textures upscaled
	blurry. This draws the disc, the gradient tail and the hole.
]]

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local TweenInfoNew = TweenInfo.new

local Vanta = {}
Vanta.__index = Vanta
Vanta.VERSION = "1.0.0"

Vanta.Theme = {
	Black = Color3.fromRGB(6, 6, 8),
	Panel = Color3.fromRGB(13, 13, 17),
	Stroke = Color3.fromRGB(34, 32, 42),
	Text = Color3.fromRGB(240, 240, 244),
	Muted = Color3.fromRGB(122, 122, 132),
	Accent = Color3.fromRGB(176, 132, 255),
}

local DEFAULTS = {
	wordmark = "VVV",
	tagline = "vanta creation",
	status = "conectando",
	steps = { "preparando interfaz", "cargando assets", "casi listo" },
	style = "comet",
	ringSize = 46,
	ringThickness = 3,
	dps = 240,
	card = true,
	autoSteps = true,
	duration = 1.6,
	blockInput = true,
}

local function lerp(a, b, t)
	return a + (b - a) * t
end

local function tween(inst, props, secs, style)
	local t =
		TweenService:Create(inst, TweenInfoNew(secs, style or Enum.EasingStyle.Quart, Enum.EasingDirection.Out), props)
	t:Play()
	return t
end

local function pick(cfg, key, fallback)
	local v = cfg[key]
	if v == nil then
		return fallback
	end
	return v
end

------------------------------------------------------------------------
-- geometría del anillo
--
-- Disco lleno + UIGradient con transparencia que barre 0 -> 1, más un disco
-- interior del color del fondo. Al girarlo, el degradado se lee como cola
-- de cometa. Sin assets, nítido a cualquier tamaño.
------------------------------------------------------------------------

local function buildRing(parent, size, thickness, accent, holeColor)
	local ring = Instance.new("Frame")
	ring.Name = "Ring"
	ring.AnchorPoint = Vector2.new(0.5, 0.5)
	ring.Position = UDim2.fromScale(0.5, 0.5)
	ring.Size = UDim2.fromOffset(size, size)
	ring.BackgroundColor3 = accent
	ring.BorderSizePixel = 0
	ring.Parent = parent

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = ring

	local gradient = Instance.new("UIGradient")
	gradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.45, 0.15),
		NumberSequenceKeypoint.new(0.75, 0.9),
		NumberSequenceKeypoint.new(1, 1),
	})
	gradient.Parent = ring

	local hole = Instance.new("Frame")
	hole.Name = "Hole"
	hole.AnchorPoint = Vector2.new(0.5, 0.5)
	hole.Position = UDim2.fromScale(0.5, 0.5)
	hole.Size = UDim2.new(1, -thickness * 2, 1, -thickness * 2)
	hole.BackgroundColor3 = holeColor
	hole.BorderSizePixel = 0
	hole.ZIndex = 2
	hole.Parent = ring

	local holeCorner = Instance.new("UICorner")
	holeCorner.CornerRadius = UDim.new(1, 0)
	holeCorner.Parent = hole

	return ring, gradient
end

local function buildDots(parent, size, accent)
	local holder = Instance.new("Frame")
	holder.Name = "Dots"
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = UDim2.fromScale(0.5, 0.5)
	holder.Size = UDim2.fromOffset(size, size)
	holder.BackgroundTransparency = 1
	holder.Parent = parent

	local dotSize = math.max(4, math.floor(size / 7))
	local radius = size / 2 - dotSize / 2
	local dots = {}

	for i = 1, 5 do
		local angle = math.rad((i - 1) * (360 / 5))
		local dot = Instance.new("Frame")
		dot.Name = "Dot" .. i
		dot.AnchorPoint = Vector2.new(0.5, 0.5)
		dot.Position = UDim2.new(0.5, math.cos(angle) * radius, 0.5, math.sin(angle) * radius)
		dot.Size = UDim2.fromOffset(dotSize, dotSize)
		dot.BackgroundColor3 = accent
		dot.BackgroundTransparency = 0.75
		dot.BorderSizePixel = 0
		dot.Parent = holder

		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(1, 0)
		c.Parent = dot

		dots[i] = dot
	end

	return dots, holder
end

------------------------------------------------------------------------

function Vanta.new(config)
	local cfg = config or {}

	local wordmark = pick(cfg, "wordmark", DEFAULTS.wordmark)
	local tagline = pick(cfg, "tagline", DEFAULTS.tagline)
	local statusText = pick(cfg, "status", DEFAULTS.status)
	local steps = pick(cfg, "steps", DEFAULTS.steps)
	local style = pick(cfg, "style", DEFAULTS.style)
	local ringSize = pick(cfg, "ringSize", DEFAULTS.ringSize)
	local ringThickness = pick(cfg, "ringThickness", DEFAULTS.ringThickness)
	local dps = pick(cfg, "dps", DEFAULTS.dps)
	local useCard = pick(cfg, "card", DEFAULTS.card)
	local duration = pick(cfg, "duration", DEFAULTS.duration)

	local theme = Vanta.Theme
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")

	local gui = Instance.new("ScreenGui")
	gui.Name = "VantaLoader"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 9999
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Enabled = false
	gui.Parent = pick(cfg, "parent", playerGui)

	local scrim = Instance.new("Frame")
	scrim.Name = "Scrim"
	scrim.Size = UDim2.fromScale(1, 1)
	scrim.BackgroundColor3 = theme.Black
	scrim.BackgroundTransparency = 1
	scrim.BorderSizePixel = 0
	scrim.Parent = gui

	if pick(cfg, "blockInput", DEFAULTS.blockInput) then
		local blocker = Instance.new("TextButton")
		blocker.Name = "InputBlocker"
		blocker.Size = UDim2.fromScale(1, 1)
		blocker.BackgroundTransparency = 1
		blocker.Text = ""
		blocker.AutoButtonColor = false
		blocker.Modal = true
		blocker.Parent = scrim
	end

	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.BackgroundColor3 = useCard and theme.Panel or theme.Black
	panel.BackgroundTransparency = useCard and 0 or 1
	panel.BorderSizePixel = 0
	panel.AutomaticSize = Enum.AutomaticSize.XY
	panel.Size = UDim2.fromOffset(0, 0)
	panel.Parent = scrim

	if useCard then
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 12)
		corner.Parent = panel

		local stroke = Instance.new("UIStroke")
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		stroke.Color = theme.Stroke
		stroke.Thickness = 1
		stroke.Transparency = 1
		stroke.Parent = panel
	end

	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 22)
	pad.PaddingBottom = UDim.new(0, 22)
	pad.PaddingLeft = UDim.new(0, 26)
	pad.PaddingRight = UDim.new(0, 26)
	pad.Parent = panel

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Vertical
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 9)
	layout.Parent = panel

	local panelScale = Instance.new("UIScale")
	panelScale.Scale = 0.94
	panelScale.Parent = panel

	local holeColor = useCard and theme.Panel or theme.Black

	local ringHolder = Instance.new("Frame")
	ringHolder.Name = "RingSlot"
	ringHolder.Size = UDim2.fromOffset(ringSize + 8, ringSize + 8)
	ringHolder.BackgroundTransparency = 1
	ringHolder.LayoutOrder = 1
	ringHolder.Parent = panel

	local ringScale = Instance.new("UIScale")
	ringScale.Scale = 0.7
	ringScale.Parent = ringHolder

	local dots = nil
	local ring

	if style == "dots" or style == "orbit" then
		local d, holder = buildDots(ringHolder, ringSize, theme.Accent)
		dots = d
		ring = holder
	else
		local r, g = buildRing(ringHolder, ringSize, ringThickness, theme.Accent, holeColor)
		ring = r

		if style == "arc" then
			-- arco: cola corta y corte duro; de 0.35 en adelante todo
			-- transparente, que es lo que deja la C abierta
			g.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0),
				NumberSequenceKeypoint.new(0.12, 0),
				NumberSequenceKeypoint.new(0.35, 1),
				NumberSequenceKeypoint.new(1, 1),
			})
		end
	end

	local function makeLabel(text, px, color, order, bold)
		local label = Instance.new("TextLabel")
		label.AutomaticSize = Enum.AutomaticSize.XY
		label.BackgroundTransparency = 1
		label.Font = bold and Enum.Font.GothamBold or Enum.Font.Gotham
		label.Text = text
		label.TextColor3 = color
		label.TextSize = px
		label.TextTransparency = 1
		label.LayoutOrder = order
		label.Parent = panel
		return label
	end

	local word = makeLabel(wordmark, 20, theme.Text, 2, true)
	local tag = makeLabel(tagline, 12, theme.Muted, 3, false)

	local statusRow = Instance.new("Frame")
	statusRow.Name = "StatusRow"
	statusRow.AutomaticSize = Enum.AutomaticSize.XY
	statusRow.BackgroundTransparency = 1
	statusRow.LayoutOrder = 4
	statusRow.Parent = panel

	local statusLayout = Instance.new("UIListLayout")
	statusLayout.FillDirection = Enum.FillDirection.Horizontal
	statusLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	statusLayout.SortOrder = Enum.SortOrder.LayoutOrder
	statusLayout.Padding = UDim.new(0, 6)
	statusLayout.Parent = statusRow

	local statusLabel = Instance.new("TextLabel")
	statusLabel.Name = "Status"
	statusLabel.AutomaticSize = Enum.AutomaticSize.XY
	statusLabel.BackgroundTransparency = 1
	statusLabel.Font = Enum.Font.Gotham
	statusLabel.TextSize = 12
	statusLabel.TextColor3 = theme.Muted
	statusLabel.Text = statusText
	statusLabel.TextTransparency = 1
	statusLabel.LayoutOrder = 1
	statusLabel.Parent = statusRow

	local pctLabel = Instance.new("TextLabel")
	pctLabel.Name = "Percent"
	pctLabel.AutomaticSize = Enum.AutomaticSize.XY
	pctLabel.BackgroundTransparency = 1
	pctLabel.Font = Enum.Font.GothamBold
	pctLabel.TextSize = 12
	pctLabel.TextColor3 = theme.Accent
	pctLabel.Text = "000"
	pctLabel.TextTransparency = 1
	pctLabel.LayoutOrder = 2
	pctLabel.Parent = statusRow

	local barWidth = useCard and 220 or 260

	local barTrack = Instance.new("Frame")
	barTrack.Name = "BarTrack"
	barTrack.Size = UDim2.fromOffset(barWidth, 4)
	barTrack.BackgroundColor3 = theme.Stroke
	barTrack.BorderSizePixel = 0
	barTrack.LayoutOrder = 5
	barTrack.ClipsDescendants = true
	barTrack.Parent = panel

	local trackCorner = Instance.new("UICorner")
	trackCorner.CornerRadius = UDim.new(1, 0)
	trackCorner.Parent = barTrack

	local barFill = Instance.new("Frame")
	barFill.Name = "BarFill"
	barFill.Size = UDim2.fromScale(0, 1)
	barFill.BackgroundColor3 = theme.Accent
	barFill.BorderSizePixel = 0
	barFill.Parent = barTrack

	local fillCorner = Instance.new("UICorner")
	fillCorner.CornerRadius = UDim.new(1, 0)
	fillCorner.Parent = barFill

	-- brillo que barre, estilo AirFlow: 1.1s Sine/InOut en loop
	local sheen = Instance.new("Frame")
	sheen.Name = "Sheen"
	sheen.Size = UDim2.fromScale(0.4, 1)
	sheen.Position = UDim2.fromScale(-0.4, 0)
	sheen.BackgroundColor3 = Color3.new(1, 1, 1)
	sheen.BackgroundTransparency = 0.55
	sheen.BorderSizePixel = 0
	sheen.ZIndex = 2
	sheen.Parent = barTrack

	local sheenGradient = Instance.new("UIGradient")
	sheenGradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.5, 0),
		NumberSequenceKeypoint.new(1, 1),
	})
	sheenGradient.Parent = sheen

	local state = {
		gui = gui,
		scrim = scrim,
		panel = panel,
		panelScale = panelScale,
		ring = ring,
		dots = dots,
		ringScale = ringScale,
		word = word,
		tag = tag,
		status = statusLabel,
		pct = pctLabel,
		bar = barFill,
		track = barTrack,
		sheen = sheen,
		theme = theme,
		steps = steps,
		duration = duration,
		style = style,
		dps = dps,
		autoSteps = pick(cfg, "autoSteps", DEFAULTS.autoSteps),
		open = false,
		closing = false,
		destroyed = false,
		progress = 0,
		real = nil,
		angle = 0,
		elapsed = 0,
		connections = {},
	}

	return setmetatable(state, Vanta)
end

function Vanta:Show()
	if self.open or self.destroyed then
		return self
	end
	self.open = true
	self.gui.Enabled = true

	tween(self.scrim, { BackgroundTransparency = 0 }, 0.35)
	tween(self.panelScale, { Scale = 1 }, 0.45, Enum.EasingStyle.Back)

	local stroke = self.panel:FindFirstChildOfClass("UIStroke")
	if stroke then
		tween(stroke, { Transparency = 0 }, 0.4)
	end

	-- mismo orden que Rayfield: marca, etiquetas, luego el resto. 0.05s
	-- entre cada una, igual que su title/subtitle/version.
	task.spawn(function()
		tween(self.ringScale, { Scale = 1 }, 0.5, Enum.EasingStyle.Back)
		task.wait(0.05)
		tween(self.word, { TextTransparency = 0 }, 0.55)
		task.wait(0.05)
		tween(self.tag, { TextTransparency = 0.2 }, 0.5)
		task.wait(0.05)
		tween(self.status, { TextTransparency = 0 }, 0.4)
		tween(self.pct, { TextTransparency = 0.25 }, 0.4)
	end)

	local sweep = TweenService:Create(
		self.sheen,
		TweenInfoNew(1.1, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1),
		{ Position = UDim2.fromScale(1, 0) }
	)
	sweep:Play()
	self.sweep = sweep

	if self.autoSteps ~= false then
		self:_rotateSteps()
	end

	self:_loop()
	return self
end

function Vanta:_rotateSteps()
	task.spawn(function()
		local n = #self.steps
		if n == 0 then
			return
		end
		for i, step in ipairs(self.steps) do
			if self.destroyed or self.closing then
				return
			end
			self.status.Text = step
			if i < n then
				task.wait(math.max(0.15, self.duration / n))
			end
		end
	end)
end

function Vanta:_renderRing(dt)
	if self.dots then
		if self.style == "dots" then
			self.elapsed = self.elapsed + dt
			for i, dot in ipairs(self.dots) do
				local phase = (self.elapsed * 2.2 - i * 0.18) % 1
				local alpha = math.clamp(1 - math.abs(phase * 2 - 1), 0, 1)
				dot.BackgroundTransparency = lerp(0.8, 0.05, alpha)
			end
		else
			self.angle = (self.angle + dt * self.dps * 0.5) % 360
			self.ring.Rotation = self.angle
		end
		return
	end

	self.angle = (self.angle + dt * self.dps) % 360
	self.ring.Rotation = self.angle
end

-- subida falsa: asintótica hacia 0.92, se mueve cada frame pero nunca
-- llega sola al 100% ni se estanca
function Vanta:_fakeClimb(dt)
	if self.real then
		return
	end
	local target = 0.92
	self.progress = self.progress + (target - self.progress) * (1 - math.exp(-dt * 2.2))
	self:_paint()
end

function Vanta:_paint()
	local v = math.clamp(self.progress, 0, 1)
	self.bar.Size = UDim2.fromScale(v, 1)
	self.pct.Text = string.format("%03d", math.floor(v * 100))
end

function Vanta:_loop()
	local conn = RunService.RenderStepped:Connect(function(dt)
		if self.destroyed or self.closing or not self.open then
			return
		end
		self:_renderRing(dt)
		self:_fakeClimb(dt)
	end)
	table.insert(self.connections, conn)
end

function Vanta:SetStatus(text)
	if self.destroyed then
		return self
	end
	self.status.Text = text
	if self.open then
		TweenService:Create(self.status, TweenInfoNew(0.25), { TextTransparency = 0 }):Play()
	end
	return self
end

-- Progreso real. La primera llamada mata la subida falsa para siempre.
function Vanta:SetProgress(alpha, statusText)
	if self.destroyed or self.closing then
		return self
	end
	local v = math.clamp(alpha, 0, 1)
	if self.real and v < self.real then
		return self
	end
	self.real = v
	self.progress = v
	self:_paint()
	if statusText then
		self:SetStatus(statusText)
	end
	return self
end

function Vanta:SetRealProgress(loaded, total, statusText)
	if total <= 0 then
		return self
	end
	return self:SetProgress(loaded / total, statusText)
end

function Vanta:Ready()
	if self.destroyed or self.closing then
		return self
	end
	self.closing = true

	self.progress = 1
	self:_paint()

	if self.sweep then
		self.sweep:Cancel()
	end

	local dir = Enum.EasingDirection.In
	local ease = Enum.EasingStyle.Quint

	TweenService:Create(self.panelScale, TweenInfoNew(0.4, ease, dir), { Scale = 0.97 }):Play()

	for _, el in ipairs(self.gui:GetDescendants()) do
		if el:IsA("TextLabel") then
			TweenService:Create(el, TweenInfoNew(0.25, ease, dir), { TextTransparency = 1 }):Play()
		elseif el:IsA("Frame") and el ~= self.scrim then
			TweenService:Create(el, TweenInfoNew(0.3, ease, dir), { BackgroundTransparency = 1 }):Play()
		elseif el:IsA("UIStroke") then
			TweenService:Create(el, TweenInfoNew(0.25, ease, dir), { Transparency = 1 }):Play()
		end
	end

	TweenService
		:Create(self.scrim, TweenInfoNew(0.55, Enum.EasingStyle.Exponential, dir), { BackgroundTransparency = 1 })
		:Play()

	task.delay(0.6, function()
		self:Destroy()
	end)
	return self
end

function Vanta:Destroy()
	if self.destroyed then
		return
	end
	self.destroyed = true
	for _, c in ipairs(self.connections) do
		c:Disconnect()
	end
	table.clear(self.connections)
	if self.gui then
		self.gui:Destroy()
	end
end

------------------------------------------------------------------------
-- atajos
------------------------------------------------------------------------

-- show, fake climb, close after `seconds`
function Vanta.run(config, seconds)
	local cfg = config or {}
	local loader = Vanta.new(cfg)
	loader:Show()
	task.delay(seconds or cfg.duration or DEFAULTS.duration, function()
		loader:Ready()
	end)
	return loader
end

-- ruta honesta: precarga una lista y reporta la verdad a la barra
function Vanta.preload(loader, assets, statusText)
	local total = #assets
	if total == 0 then
		return
	end
	local done = 0
	ContentProvider:PreloadAsync(assets, function()
		done = done + 1
		loader:SetRealProgress(done, total, statusText)
	end)
end

-- quick splash: no card, just the mark on black for `seconds`
function Vanta.splash(seconds, config)
	local cfg = config or {}
	cfg.card = false
	cfg.duration = seconds or 1.2
	cfg.steps = cfg.steps or { "" }
	return Vanta.run(cfg, cfg.duration)
end

-- suelta la conexión de render sin destruir la UI; úsalo si otro script
-- se queda dueño de la pantalla
function Vanta.detach(loader)
	if loader.destroyed then
		return
	end
	for _, c in ipairs(loader.connections) do
		c:Disconnect()
	end
	table.clear(loader.connections)
end

------------------------------------------------------------------------
-- loadstring devuelve la tabla y la deja en getgenv().Vanta
-- (loadstring(...)() solo NO dibuja nada; hay que llamar Vanta.run{} o
--  Vanta.splash() — o usar la variante auto de abajo)
------------------------------------------------------------------------

getgenv = getgenv or function()
	return _G
end

local genv = getgenv()
genv.Vanta = Vanta

return Vanta
