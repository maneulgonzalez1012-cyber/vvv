--!strict
-- Drop into StarterPlayerScripts. Runs every ring style in sequence so you can
-- see them side by side against the numbers in RESEARCH.md.
--
--	dps = 240  -> Lumen-Modified (dot/s)
--	dps = 550  -> FriseX
--	style = "arc"  -> half-disc, reads like the classic CSS arc
--	style = "dots" -> five dots breathing, no rotation
--	style = "orbit" -> dots on a turning holder

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Vanta = require(ReplicatedStorage:WaitForChild("Vanta"))
local Loader = Vanta.Loader

local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")

local function waitForClick(): ()
	local gui = Instance.new("ScreenGui")
	gui.Name = "LoaderDemoAdvance"
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 200
	gui.Parent = playerGui

	local btn = Instance.new("TextButton")
	btn.Size = UDim2.fromScale(1, 1)
	btn.BackgroundTransparency = 1
	btn.Text = ""
	btn.Modal = false
	btn.Parent = gui

	local hint = Instance.new("TextLabel")
	hint.AnchorPoint = Vector2.new(0.5, 1)
	hint.Position = UDim2.new(0.5, 0, 1, -24)
	hint.AutomaticSize = Enum.AutomaticSize.XY
	hint.BackgroundTransparency = 1
	hint.Font = Enum.Font.GothamBold
	hint.Text = "click for the next style"
	hint.TextColor3 = Color3.fromRGB(122, 122, 132)
	hint.TextSize = 12
	hint.Parent = gui

	btn.Activated:Wait()
	gui:Destroy()
end

-- 1. the default: comet ring at Lumen's 240 dps
local a = Loader.new({
	wordmark = "VVV",
	tagline = "vanta creation",
	style = "comet",
	dps = 240,
	steps = { "preparing interface", "loading assets", "almost there" },
	duration = 1.8,
})
a:Show()
task.wait(1.8)
a:Ready()
task.wait(0.7)
waitForClick()

-- 2. FriseX speed on the same geometry
local b = Loader.new({
	wordmark = "VVV",
	tagline = "frisex speed — 550 dps",
	style = "comet",
	dps = 550,
	steps = { "clock-driven", "no tween", "no asset" },
	duration = 1.4,
})
b:Show()
task.wait(1.4)
b:Ready()
task.wait(0.7)
waitForClick()

-- 3. arc: half the disc solid, turning
local c = Loader.new({
	wordmark = "VVV",
	tagline = "arc",
	style = "arc",
	dps = 240,
	card = false,
	steps = { "no panel", "text on black" },
	duration = 1.4,
})
c:Show()
task.wait(1.4)
c:Ready()
task.wait(0.7)
waitForClick()

-- 4. dots, no rotation
local d = Loader.new({
	wordmark = "VVV",
	tagline = "dots",
	style = "dots",
	steps = { "breathing", "in sequence" },
	duration = 1.4,
})
d:Show()
task.wait(1.4)
d:Ready()
task.wait(0.7)
waitForClick()

-- 5. orbit: holder turns, dots ride it
local e = Loader.new({
	wordmark = "VVV",
	tagline = "orbit",
	style = "orbit",
	dps = 240,
	duration = 1.4,
})
e:Show()
task.wait(1.4)
e:Ready()
task.wait(0.7)

-- 6. the honest path: real ContentProvider progress, no fake climb
local f = Loader.new({
	wordmark = "VVV",
	tagline = "real progress from ContentProvider",
	style = "comet",
	steps = nil,
	autoSteps = false,
	duration = 6,
})
f:Show()

local targets: { Instance | string } = {}
for _, obj in workspace:GetDescendants() do
	if #targets >= 40 then
		break
	end
	if obj:IsA("Decal") or obj:IsA("Texture") or obj:IsA("Sound") or obj:IsA("MeshPart") then
		table.insert(targets, obj)
	end
end

if #targets == 0 then
	-- nothing to preload in an empty baseplate; simulate a real queue
	for i = 1, 12 do
		task.wait(0.12)
		f:SetRealProgress(i, 12, "preloading " .. i .. "/12")
	end
else
	Loader.preload(f, targets, "preloading world")
end

f:SetProgress(1, "join")
task.wait(0.4)
f:Ready()
