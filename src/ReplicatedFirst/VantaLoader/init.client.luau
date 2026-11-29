--!strict
-- VantaLoader — boot screen (ReplicatedFirst / LocalScript).
-- Owns the screen from the first frame until the game says it's ready.

local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local ContentProvider = game:GetService("ContentProvider")

-- Kill Roblox's default screen before anything else, then paint the floor
-- immediately so there is never a white flash.
ReplicatedFirst:RemoveDefaultLoadingScreen()

local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")

local gui = Instance.new("ScreenGui")
gui.Name = "VantaBoot"
gui.IgnoreGuiInset = true
gui.ResetOnSpawn = false
gui.DisplayOrder = 100
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = playerGui

local bg = Instance.new("Frame")
bg.Name = "Background"
bg.Size = UDim2.fromScale(1, 1)
bg.BackgroundColor3 = Color3.fromRGB(6, 6, 8)
bg.BorderSizePixel = 0
bg.Parent = gui

local function waitCamera(): Camera
	local cam = workspace.CurrentCamera
	while not cam do
		task.wait()
		cam = workspace.CurrentCamera
	end
	return cam
end

-- ReplicatedStorage may still be replicating this early; the black frame is
-- already up, so waiting here costs nothing visually.
local Theme = require(ReplicatedStorage:WaitForChild("Vanta"):WaitForChild("Theme"))

bg.BackgroundColor3 = Theme.Black

local camera = waitCamera()
camera.CameraType = Enum.CameraType.Scriptable
camera.CFrame = Theme.CameraStart

local function tween(instance: Instance, props: { [string]: any }, seconds: number, style: Enum.EasingStyle?): Tween
	local t = TweenService:Create(
		instance,
		TweenInfo.new(seconds, style or Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
		props
	)
	t:Play()
	return t
end

------------------------------------------------------------------------
-- tree
------------------------------------------------------------------------

local glow: GuiObject
if Theme.GlowTexture ~= "" then
	local img = Instance.new("ImageLabel")
	img.Name = "Glow"
	img.AnchorPoint = Vector2.new(0.5, 0.5)
	img.Position = UDim2.fromScale(0.5, 0.62)
	img.Size = UDim2.fromScale(1.4, 1.4)
	img.BackgroundTransparency = 1
	img.Image = Theme.GlowTexture
	img.ImageColor3 = Theme.Accent
	img.ImageTransparency = 1
	img.Parent = bg
	glow = img
else
	local fx = Instance.new("Frame")
	fx.Name = "Glow"
	fx.AnchorPoint = Vector2.new(0.5, 0.5)
	fx.Position = UDim2.fromScale(0.5, 0.66)
	fx.Size = UDim2.fromScale(0.9, 0.5)
	fx.BackgroundColor3 = Theme.Accent
	fx.BackgroundTransparency = 1
	fx.BorderSizePixel = 0
	fx.Parent = bg
	glow = fx

	local bloom = Instance.new("UIGradient")
	bloom.Rotation = 90
	bloom.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.5, 0),
		NumberSequenceKeypoint.new(1, 1),
	})
	bloom.Parent = fx
end

local markRow = Instance.new("Frame")
markRow.Name = "MarkRow"
markRow.AnchorPoint = Vector2.new(0.5, 0.5)
markRow.Position = UDim2.fromScale(0.5, 0.46)
markRow.Size = UDim2.fromScale(0, 0)
markRow.AutomaticSize = Enum.AutomaticSize.XY
markRow.BackgroundTransparency = 1
markRow.Parent = bg

local markLayout = Instance.new("UIListLayout")
markLayout.FillDirection = Enum.FillDirection.Horizontal
markLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
markLayout.VerticalAlignment = Enum.VerticalAlignment.Center
markLayout.SortOrder = Enum.SortOrder.LayoutOrder
markLayout.Padding = UDim.new(0, Theme.Tracking)
markLayout.Parent = markRow

local chars: { TextLabel } = {}
for i = 1, #Theme.Wordmark do
	local label = Instance.new("TextLabel")
	label.Name = "Char" .. i
	label.AutomaticSize = Enum.AutomaticSize.XY
	label.BackgroundTransparency = 1
	label.Font = Theme.Font
	label.Text = string.sub(Theme.Wordmark, i, i)
	label.TextColor3 = Theme.Text
	label.TextSize = Theme.WordmarkSize
	label.TextTransparency = 1
	label.LayoutOrder = i
	label.Parent = markRow

	-- layout owns position, so the pop animates scale instead of fighting it
	local scale = Instance.new("UIScale")
	scale.Scale = 0.6
	scale.Parent = label

	chars[#chars + 1] = label
end

local tagline = Instance.new("TextLabel")
tagline.Name = "Tagline"
tagline.AnchorPoint = Vector2.new(0.5, 0)
tagline.Position = UDim2.new(0.5, 0, 0.46, Theme.WordmarkSize + 18)
tagline.Size = UDim2.fromOffset(480, 24)
tagline.BackgroundTransparency = 1
tagline.Font = Theme.Font
tagline.Text = Theme.Tagline
tagline.TextColor3 = Theme.Muted
tagline.TextSize = Theme.MutedSize
tagline.TextTransparency = 1
tagline.Parent = bg

local track = Instance.new("Frame")
track.Name = "Track"
track.AnchorPoint = Vector2.new(0.5, 0.5)
track.Position = UDim2.fromScale(0.5, 0.72)
track.Size = UDim2.fromOffset(0, Theme.BarHeight)
track.BackgroundColor3 = Theme.BarTrack
track.BorderSizePixel = 0
track.Parent = bg

local trackCorner = Instance.new("UICorner")
trackCorner.CornerRadius = UDim.new(1, 0)
trackCorner.Parent = track

local fill = Instance.new("Frame")
fill.Name = "Fill"
fill.Size = UDim2.fromScale(0, 1)
fill.BackgroundColor3 = Theme.Accent
fill.BorderSizePixel = 0
fill.Parent = track

local fillCorner = Instance.new("UICorner")
fillCorner.CornerRadius = UDim.new(1, 0)
fillCorner.Parent = fill

local fillGlow = Instance.new("Frame")
fillGlow.Name = "FillGlow"
fillGlow.AnchorPoint = Vector2.new(0, 0.5)
fillGlow.Position = UDim2.fromScale(0, 0.5)
fillGlow.Size = UDim2.fromScale(1, 2.5)
fillGlow.BackgroundColor3 = Theme.Accent
fillGlow.BackgroundTransparency = 0.65
fillGlow.BorderSizePixel = 0
fillGlow.ZIndex = 0
fillGlow.Parent = fill

local fillGlowCorner = Instance.new("UICorner")
fillGlowCorner.CornerRadius = UDim.new(1, 0)
fillGlowCorner.Parent = fillGlow

local status = Instance.new("TextLabel")
status.Name = "Status"
status.AnchorPoint = Vector2.new(0.5, 0)
status.Position = UDim2.new(0.5, 0, 0.72, 14)
status.Size = UDim2.fromOffset(480, 20)
status.BackgroundTransparency = 1
status.Font = Theme.Font
status.Text = ""
status.TextColor3 = Theme.Muted
status.TextSize = Theme.TextSize
status.TextTransparency = 1
status.Parent = bg

local counter = Instance.new("TextLabel")
counter.Name = "Counter"
counter.AnchorPoint = Vector2.new(0.5, 0)
counter.Position = UDim2.new(0.5, 0, 0.72, 36)
counter.Size = UDim2.fromOffset(480, 18)
counter.BackgroundTransparency = 1
counter.Font = Theme.Font
counter.Text = "000"
counter.TextColor3 = Theme.Accent
counter.TextTransparency = 1
counter.TextSize = Theme.MutedSize
counter.Parent = bg

------------------------------------------------------------------------
-- boot sequence
------------------------------------------------------------------------

task.defer(function()
	for i, label in chars do
		task.delay((i - 1) * 0.06, function()
			if not label.Parent then
				return
			end
			tween(label, { TextTransparency = 0 }, 0.5)
			local scale = label:FindFirstChildOfClass("UIScale")
			if scale then
				tween(scale, { Scale = 1 }, 0.45, Enum.EasingStyle.Back)
			end
		end)
	end

	if glow:IsA("ImageLabel") then
		tween(glow, { ImageTransparency = 0.85 }, 2.2, Enum.EasingStyle.Sine)
	else
		tween(glow, { BackgroundTransparency = 0.9 }, 2.2, Enum.EasingStyle.Sine)
	end

	tween(tagline, { TextTransparency = 0.15 }, 1, Enum.EasingStyle.Sine)
	tween(track, { Size = UDim2.fromOffset(Theme.BarWidth, Theme.BarHeight) }, 0.9)
	tween(status, { TextTransparency = 0 }, 0.8, Enum.EasingStyle.Sine)
	tween(counter, { TextTransparency = 0 }, 0.8, Enum.EasingStyle.Sine)

	task.wait(0.2)
	status.Text = "connecting"
end)

local progress = 0
local finished = false

local function setProgress(alpha: number): ()
	alpha = math.clamp(alpha, 0, 1)
	progress = math.max(progress, alpha)

	TweenService:Create(
		fill,
		TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Size = UDim2.fromScale(progress, 1) }
	):Play()

	counter.Text = string.format("%03d", math.floor(progress * 100))
end

local function setStatus(text: string): ()
	status.Text = text
end

local function preloadCapped(targets: { Instance }): ()
	local done = false

	task.spawn(function()
		pcall(function()
			ContentProvider:PreloadAsync(targets)
		end)
		done = true
	end)

	local t0 = os.clock()
	while not done and os.clock() - t0 < Theme.PreloadCapSeconds do
		task.wait(0.05)
	end
end

local closing = TweenInfo.new(0.55, Enum.EasingStyle.Quint, Enum.EasingDirection.In)
local fadeOut = TweenInfo.new(1, Enum.EasingStyle.Quint, Enum.EasingDirection.InOut)

local function finish(): ()
	if finished then
		return
	end
	finished = true

	task.spawn(function()
		task.wait(Theme.MinBootSeconds)

		setStatus("loading assets")
		preloadCapped(workspace:GetDescendants())

		setStatus("join")
		setProgress(1)
		task.wait(0.5)

		for _, el in gui:GetDescendants() do
			if el:IsA("TextLabel") then
				TweenService:Create(el, closing, { TextTransparency = 1 }):Play()
			end
		end
		TweenService:Create(glow, closing, { BackgroundTransparency = 1 }):Play()
		if glow:IsA("ImageLabel") then
			TweenService:Create(glow, closing, { ImageTransparency = 1 }):Play()
		end
		TweenService:Create(track, closing, { BackgroundTransparency = 1 }):Play()
		TweenService:Create(fill, closing, { BackgroundTransparency = 1 }):Play()
		TweenService:Create(fillGlow, closing, { BackgroundTransparency = 1 }):Play()

		TweenService:Create(bg, fadeOut, { BackgroundTransparency = 1 }):Play()

		task.wait(Theme.FadeSeconds)
		camera.CameraType = Enum.CameraType.Custom
		gui:Destroy()
	end)
end

-- Handoff signal: ReplicatedStorage attribute "VantaReady". State, not an
-- event — a fire that lands before this script subscribes is still readable,
-- so early servers can't miss the client. Ceiling still backs it up.
if ReplicatedStorage:GetAttribute("VantaReady") == true then
	finish()
else
	ReplicatedStorage:GetAttributeChangedSignal("VantaReady"):Connect(function()
		if ReplicatedStorage:GetAttribute("VantaReady") == true then
			finish()
		end
	end)
end

task.delay(Theme.MaxBootSeconds, finish)
