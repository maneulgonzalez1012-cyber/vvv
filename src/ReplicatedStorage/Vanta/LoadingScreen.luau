--!strict
-- LoadingScreen — reusable ring loader for anything after boot:
-- teleports, streaming waits, asset grabs, scene swaps.
--
--	local ring = Vanta.LoadingScreen.new({ status = "teleporting" })
--	ring:SetProgress(0.4)
--	ring:Ready()

local TweenService = game:GetService("TweenService")
local Players = game:GetService("Players")
local Theme = require(script.Parent.Theme)

local LoadingScreen = {}
LoadingScreen.__index = LoadingScreen

export type Config = {
	status: string?,
	blockInput: boolean?,
	autoSpin: boolean?,
	parent: Instance?,
}

local function makeRing(parent: Instance): (Frame, Tween)
	local ring = Instance.new("Frame")
	ring.Name = "Ring"
	ring.AnchorPoint = Vector2.new(0.5, 0.5)
	ring.Position = UDim2.fromScale(0.5, 0.5)
	ring.Size = UDim2.fromOffset(Theme.RingSize, Theme.RingSize)
	ring.BackgroundColor3 = Theme.Accent
	ring.BorderSizePixel = 0
	ring.Parent = parent

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = ring

	-- trailing gradient turns the dot into a comet
	local gradient = Instance.new("UIGradient")
	gradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.55, 0.35),
		NumberSequenceKeypoint.new(1, 1),
	})
	gradient.Parent = ring

	local hole = Instance.new("Frame")
	hole.AnchorPoint = Vector2.new(0.5, 0.5)
	hole.Position = UDim2.fromScale(0.5, 0.5)
	hole.Size = UDim2.new(1, -Theme.RingThickness * 2, 1, -Theme.RingThickness * 2)
	hole.BackgroundColor3 = Theme.Black
	hole.BorderSizePixel = 0
	hole.Parent = ring

	local holeCorner = Instance.new("UICorner")
	holeCorner.CornerRadius = UDim.new(1, 0)
	holeCorner.Parent = hole

	local spin = TweenService:Create(
		ring,
		TweenInfo.new(1.1, Enum.EasingStyle.Linear, Enum.EasingDirection.In, -1),
		{ Rotation = 360 }
	)

	return ring, spin
end

function LoadingScreen.new(config: Config?): any
	local cfg: Config = config or {}
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")

	local gui = Instance.new("ScreenGui")
	gui.Name = "VantaLoadingRing"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 120
	gui.Enabled = false
	gui.Parent = cfg.parent or playerGui

	local veil = Instance.new("Frame")
	veil.Name = "Veil"
	veil.Size = UDim2.fromScale(1, 1)
	veil.BackgroundColor3 = Theme.Black
	veil.BackgroundTransparency = 1
	veil.BorderSizePixel = 0
	veil.Parent = gui

	if cfg.blockInput ~= false then
		local blocker = Instance.new("TextButton")
		blocker.Name = "InputBlocker"
		blocker.Size = UDim2.fromScale(1, 1)
		blocker.BackgroundTransparency = 1
		blocker.Text = ""
		blocker.AutoButtonColor = false
		blocker.Modal = true
		blocker.Parent = veil
	end

	local ring, spin = makeRing(veil)
	local scale = Instance.new("UIScale")
	scale.Scale = 0.6
	scale.Parent = ring

	local status = Instance.new("TextLabel")
	status.Name = "Status"
	status.AnchorPoint = Vector2.new(0.5, 0)
	status.Position = UDim2.new(0.5, 0, 0.5, Theme.RingSize / 2 + 18)
	status.Size = UDim2.fromOffset(360, 30)
	status.BackgroundTransparency = 1
	status.Font = Theme.Font
	status.Text = cfg.status or ""
	status.TextColor3 = Theme.Muted
	status.TextSize = Theme.MutedSize
	status.TextTransparency = 1
	status.Parent = veil

	local self = setmetatable({
		_gui = gui,
		_veil = veil,
		_ring = ring,
		_scale = scale,
		_status = status,
		_spin = spin,
		_autoSpin = cfg.autoSpin ~= false,
		_open = false,
		_destroyed = false,
	}, LoadingScreen)

	task.defer(function()
		self:Open()
	end)

	return self
end

function LoadingScreen:Open(): ()
	if self._destroyed or self._open then
		return
	end
	self._open = true

	self._gui.Enabled = true

	local out = Enum.EasingDirection.Out
	TweenService:Create(self._veil, TweenInfo.new(0.28, Enum.EasingStyle.Quad, out), {
		BackgroundTransparency = 0.15,
	}):Play()

	TweenService:Create(self._scale, TweenInfo.new(0.36, Enum.EasingStyle.Back, out), { Scale = 1 }):Play()

	local status: TextLabel = self._status
	if status.Text ~= "" then
		TweenService:Create(status, TweenInfo.new(0.4, Enum.EasingStyle.Quad, out), { TextTransparency = 0 }):Play()
	end

	if self._autoSpin then
		self._spin:Play()
	end
end

function LoadingScreen:SetStatus(text: string): ()
	if self._destroyed then
		return
	end

	self._status.Text = text
	if self._open and text ~= "" then
		TweenService:Create(self._status, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			TextTransparency = 0,
		}):Play()
	end
end

-- heavier load => darker veil
function LoadingScreen:SetProgress(alpha: number): ()
	if self._destroyed then
		return
	end
	local v = math.clamp(alpha, 0, 1)
	self._veil.BackgroundTransparency = 1 - 0.85 * v
end

function LoadingScreen:Ready(): ()
	if self._destroyed then
		return
	end
	self._destroyed = true
	self._spin:Cancel()

	local closing = TweenInfo.new(0.45, Enum.EasingStyle.Quint, Enum.EasingDirection.In)
	TweenService:Create(self._veil, closing, { BackgroundTransparency = 1 }):Play()
	TweenService:Create(self._status, closing, { TextTransparency = 1 }):Play()
	TweenService:Create(self._ring, closing, { BackgroundTransparency = 1 }):Play()
	for _, d in self._ring:GetDescendants() do
		if d:IsA("GuiObject") then
			TweenService:Create(d, closing, { BackgroundTransparency = 1 }):Play()
		end
	end

	task.delay(0.45, function()
		self:Destroy()
	end)
end

function LoadingScreen:Destroy(): ()
	self._destroyed = true
	local gui = self._gui
	if gui then
		gui:Destroy()
	end
end

return LoadingScreen
