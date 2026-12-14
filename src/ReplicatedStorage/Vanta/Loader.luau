--[[
	Vanta.Loader — one-screen boot/loading kit for Roblox.

	RESEARCH.md carries the sources. Short version of what the cheat UIs
	actually do, all of it reproduced here:

		Rayfield (sirius.menu)   loading card morphs 420x100 -> 500x475 on
		                         Exponential tweens; title/subtitle/version
		                         stagger in 0.05s apart; hand-off 1.1s+0.3s.
		Lumen-Modified           image spinner 4965945816, 40x40, accent tint,
		                         RenderStepped Rotation += dt*240.
		FriseX                   image spinner 10262657333 in a 17x17 box with
		                         UIAspectRatioConstraint, clock-driven
		                         Rotation = (os.clock()*550)%360.
		AirFlow                  4px bar, sheen sweep 1.1s Sine/InOut loop,
		                         step text every duration/#steps.

	None of them ship a ring — they ship a bitmap and add degrees per second.
	This builds the ring from geometry so there is no asset to 404.
]]

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local TweenInfoNew = TweenInfo.new

local Loader = {}
Loader.__index = Loader

Loader.Theme = {
	Black = Color3.fromRGB(6, 6, 8),
	Panel = Color3.fromRGB(13, 13, 17),
	Stroke = Color3.fromRGB(34, 32, 42),
	Text = Color3.fromRGB(240, 240, 244),
	Muted = Color3.fromRGB(122, 122, 132),
	Accent = Color3.fromRGB(176, 132, 255),
}

export type RingStyle = "comet" | "arc" | "dots" | "orbit"

export type Config = {
	wordmark: string?,
	tagline: string?,
	status: string?,
	steps: { string }?,
	style: RingStyle?,
	ringSize: number?,
	ringThickness: number?,
	dps: number?,
	card: boolean?,
	autoSteps: boolean?,
	duration: number?,
	blockInput: boolean?,
	parent: Instance?,
}

local DEFAULTS = {
	wordmark = "VVV",
	tagline = "vanta creation",
	status = "connecting",
	steps = { "preparing interface", "loading assets", "almost there" },
	style = "comet" :: RingStyle,
	ringSize = 46,
	ringThickness = 3,
	dps = 240,
	card = true,
	autoSteps = true,
	duration = 1.6,
	blockInput = true,
}

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

local function tween(inst: Instance, props: { [string]: any }, secs: number, style: Enum.EasingStyle?): Tween
	local t =
		TweenService:Create(inst, TweenInfoNew(secs, style or Enum.EasingStyle.Quart, Enum.EasingDirection.Out), props)
	t:Play()
	return t
end

------------------------------------------------------------------------
-- geometry
------------------------------------------------------------------------

-- The trick the bitmaps stand in for: a filled disc with a UIGradient whose
-- transparency sweeps 0 -> 1, plus an inner disc in the background colour.
-- Rotating it turns the fade into a comet tail. No asset, any size, crisp.
local function buildRing(
	parent: GuiObject,
	size: number,
	thickness: number,
	accent: Color3,
	holeColor: Color3
): (Frame, UIGradient)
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

-- five dots on a circle, each fading on its own phase
local function buildDots(parent: GuiObject, size: number, accent: Color3): ({ Frame }, Frame)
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

function Loader.new(config: Config?): any
	local cfg = config or {}
	local function pick(key: string, fallback: any): any
		local v = (cfg :: any)[key]
		if v == nil then
			return fallback
		end
		return v
	end

	local wordmark: string = pick("wordmark", DEFAULTS.wordmark)
	local tagline: string = pick("tagline", DEFAULTS.tagline)
	local statusText: string = pick("status", DEFAULTS.status)
	local steps: { string } = pick("steps", DEFAULTS.steps)
	local style: RingStyle = pick("style", DEFAULTS.style)
	local ringSize: number = pick("ringSize", DEFAULTS.ringSize)
	local ringThickness: number = pick("ringThickness", DEFAULTS.ringThickness)
	local dps: number = pick("dps", DEFAULTS.dps)
	local useCard: boolean = pick("card", DEFAULTS.card)
	local duration: number = pick("duration", DEFAULTS.duration)

	local theme = Loader.Theme
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")

	local gui = Instance.new("ScreenGui")
	gui.Name = "VantaLoader"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 100
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Enabled = false
	gui.Parent = pick("parent", playerGui) :: Instance

	local scrim = Instance.new("Frame")
	scrim.Name = "Scrim"
	scrim.Size = UDim2.fromScale(1, 1)
	scrim.BackgroundColor3 = theme.Black
	scrim.BackgroundTransparency = 1
	scrim.BorderSizePixel = 0
	scrim.Parent = gui

	if pick("blockInput", DEFAULTS.blockInput) then
		local blocker = Instance.new("TextButton")
		blocker.Name = "InputBlocker"
		blocker.Size = UDim2.fromScale(1, 1)
		blocker.BackgroundTransparency = 1
		blocker.Text = ""
		blocker.AutoButtonColor = false
		blocker.Modal = true
		blocker.Parent = scrim
	end

	-- panel: one container for both modes. Empty config => the text and ring
	-- float on black; card = true => wrapped in a surface with a stroke.
	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.BackgroundColor3 = if useCard then theme.Panel else theme.Black
	panel.BackgroundTransparency = if useCard then 0 else 1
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

	local holeColor = if useCard then theme.Panel else theme.Black

	------------------------------------------------------------------------
	-- ring slot
	------------------------------------------------------------------------

	local ringHolder = Instance.new("Frame")
	ringHolder.Name = "RingSlot"
	ringHolder.Size = UDim2.fromOffset(ringSize + 8, ringSize + 8)
	ringHolder.BackgroundTransparency = 1
	ringHolder.LayoutOrder = 1
	ringHolder.Parent = panel

	local ringScale = Instance.new("UIScale")
	ringScale.Scale = 0.7
	ringScale.Parent = ringHolder

	local dots: { Frame }? = nil
	local ring: Frame

	if style == "dots" or style == "orbit" then
		local d, holder = buildDots(ringHolder, ringSize, theme.Accent)
		dots = d
		ring = holder
	else
		local r, g = buildRing(ringHolder, ringSize, ringThickness, theme.Accent, holeColor)
		ring = r

		if style == "arc" then
			-- arc: a short tail plus one hard edge, so the gap reads as a gap.
			-- A gradient can only fade along one axis; anything past 0.35 stays
			-- fully transparent, which is what leaves the C open.
			g.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0),
				NumberSequenceKeypoint.new(0.12, 0),
				NumberSequenceKeypoint.new(0.35, 1),
				NumberSequenceKeypoint.new(1, 1),
			})
		end
	end

	------------------------------------------------------------------------
	-- text
	------------------------------------------------------------------------

	local function makeLabel(text: string, px: number, color: Color3, order: number, bold: boolean?): TextLabel
		local label = Instance.new("TextLabel")
		label.AutomaticSize = Enum.AutomaticSize.XY
		label.BackgroundTransparency = 1
		label.Font = if bold then Enum.Font.GothamBold else Enum.Font.Gotham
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

	-- status row: Rayfield stacks title/subtitle/version; this stacks
	-- status text and a live counter on one baseline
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

	------------------------------------------------------------------------
	-- bar — AirFlow: 4px track, sheen sweep 1.1s Sine/InOut
	------------------------------------------------------------------------

	local barWidth = if useCard then 220 else 260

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

	------------------------------------------------------------------------
	-- state
	------------------------------------------------------------------------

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
		autoSteps = pick("autoSteps", DEFAULTS.autoSteps),
		open = false,
		closing = false,
		destroyed = false,
		progress = 0,
		real = nil :: number?,
		angle = 0,
		elapsed = 0,
		connections = {} :: { RBXScriptConnection },
	}

	return setmetatable(state, Loader)
end

function Loader:Show(): ()
	if self.open or self.destroyed then
		return
	end
	self.open = true
	self.gui.Enabled = true

	tween(self.scrim, { BackgroundTransparency = 0 }, 0.35)
	tween(self.panelScale, { Scale = 1 }, 0.45, Enum.EasingStyle.Back)

	local stroke: UIStroke? = self.panel:FindFirstChildOfClass("UIStroke")
	if stroke then
		tween(stroke, { Transparency = 0 }, 0.4)
	end

	-- entrance order copied from the reference: mark first, then labels,
	-- then the chrome. 0.05s stagger, same as Rayfield's title/subtitle/version.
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
end

function Loader:_rotateSteps(): ()
	task.spawn(function()
		local n = #self.steps
		if n == 0 then
			return
		end
		for i, step in self.steps do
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

function Loader:_renderRing(dt: number): ()
	if self.dots then
		if self.style == "dots" then
			self.elapsed += dt
			for i, dot in self.dots do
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

-- The fake climb: asymptotic toward 0.92, so it moves every frame but never
-- reaches full on its own and never stalls. Real numbers override it.
function Loader:_fakeClimb(dt: number): ()
	if self.real then
		return
	end
	local target = 0.92
	self.progress = self.progress + (target - self.progress) * (1 - math.exp(-dt * 2.2))
	self:_paint()
end

function Loader:_paint(): ()
	local v = math.clamp(self.progress, 0, 1)
	self.bar.Size = UDim2.fromScale(v, 1)
	self.pct.Text = string.format("%03d", math.floor(v * 100))
end

function Loader:_loop(): ()
	local conn = RunService.RenderStepped:Connect(function(dt)
		if self.destroyed or self.closing or not self.open then
			return
		end
		self:_renderRing(dt)
		self:_fakeClimb(dt)
	end)
	table.insert(self.connections, conn)
end

function Loader:SetStatus(text: string): ()
	if self.destroyed then
		return
	end
	self.status.Text = text
	if self.open then
		TweenService:Create(self.status, TweenInfoNew(0.25), { TextTransparency = 0 }):Play()
	end
end

-- Real progress. First call kills the fake climb for good, which is the only
-- honest way to keep a bar from lying after real numbers exist.
function Loader:SetProgress(alpha: number, statusText: string?): ()
	if self.destroyed or self.closing then
		return
	end
	local v = math.clamp(alpha, 0, 1)
	if self.real and v < self.real then
		return
	end
	self.real = v
	self.progress = v
	self:_paint()
	if statusText then
		self:SetStatus(statusText)
	end
end

function Loader:SetRealProgress(loaded: number, total: number, statusText: string?): ()
	if total <= 0 then
		return
	end
	self:SetProgress(loaded / total, statusText)
end

function Loader:Ready(): ()
	if self.destroyed or self.closing then
		return
	end
	self.closing = true

	-- snap to full so the bar never disappears mid-way
	self.progress = 1
	self:_paint()

	if self.sweep then
		self.sweep:Cancel()
	end

	local dir = Enum.EasingDirection.In
	local ease = Enum.EasingStyle.Quint

	TweenService:Create(self.panelScale, TweenInfoNew(0.4, ease, dir), { Scale = 0.97 }):Play()

	for _, el in self.gui:GetDescendants() do
		if el:IsA("TextLabel") then
			TweenService:Create(el, TweenInfoNew(0.25, ease, dir), { TextTransparency = 1 }):Play()
		elseif el:IsA("Frame") and el ~= self.scrim then
			TweenService:Create(el, TweenInfoNew(0.3, ease, dir), { BackgroundTransparency = 1 }):Play()
		elseif el:IsA("UIStroke") then
			TweenService:Create(el, TweenInfoNew(0.25, ease, dir), { Transparency = 1 }):Play()
		end
	end

	-- exponential out on the scrim: dark holds, then drops. Same easing family
	-- Rayfield uses for its hand-off, at this kit's own duration.
	TweenService
		:Create(self.scrim, TweenInfoNew(0.55, Enum.EasingStyle.Exponential, dir), { BackgroundTransparency = 1 })
		:Play()

	task.delay(0.6, function()
		self:Destroy()
	end)
end

function Loader:Destroy(): ()
	if self.destroyed then
		return
	end
	self.destroyed = true
	for _, c in self.connections do
		c:Disconnect()
	end
	table.clear(self.connections)
	if self.gui then
		self.gui:Destroy()
	end
end

------------------------------------------------------------------------
-- one-shots
------------------------------------------------------------------------

-- fire-and-forget: show, run the fake climb, close after `seconds`
function Loader.run(config: Config?, seconds: number?): any
	local cfg = config or {}
	local d = seconds or cfg.duration or DEFAULTS.duration

	local loader = Loader.new(cfg)
	loader:Show()

	task.delay(d, function()
		loader:Ready()
	end)

	return loader
end

-- honest path: preload a list, report the truth into the bar
function Loader.preload(loader: any, assets: { Instance | string }, statusText: string?): ()
	local total = #assets
	if total == 0 then
		return
	end

	local done = 0
	ContentProvider:PreloadAsync(assets, function(_, _)
		done += 1
		loader:SetRealProgress(done, total, statusText)
	end)
end

return Loader
