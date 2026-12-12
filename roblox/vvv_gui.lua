-- VVV | GUI propia v3 estilo Rayfield Gen2 (sin dependencias, sin ESP, sin Hitbox)
-- Copia el diseno de Rayfield Gen2 (sidebar, temas, elementos) con codigo propio.
-- Solo interfaz para probar. Funciona en Delta y en cualquier executor.
-- Loadstring:
-- loadstring(game:HttpGet("https://raw.githubusercontent.com/maneulgonzalez1012-cyber/vvv/arena/13c29f42-vvv/roblox/vvv_gui.lua"))()

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local LocalPlayer = Players.LocalPlayer

-- Temas copiados de Rayfield Gen2: Default, Cobalt, Ember, Amethyst, Frost, Rose.
local Themes = {
	Default = {
		Window = Color3.fromRGB(18, 18, 22),
		Topbar = Color3.fromRGB(24, 24, 32),
		Sidebar = Color3.fromRGB(20, 20, 28),
		Card = Color3.fromRGB(28, 28, 38),
		Track = Color3.fromRGB(50, 50, 65),
		TextMain = Color3.fromRGB(240, 240, 245),
		TextSub = Color3.fromRGB(150, 150, 165),
		Stroke = Color3.fromRGB(60, 60, 75),
	},
	Cobalt = {
		Window = Color3.fromRGB(10, 16, 30),
		Topbar = Color3.fromRGB(16, 26, 48),
		Sidebar = Color3.fromRGB(12, 20, 38),
		Card = Color3.fromRGB(18, 30, 55),
		Track = Color3.fromRGB(40, 60, 100),
		TextMain = Color3.fromRGB(230, 240, 255),
		TextSub = Color3.fromRGB(150, 175, 210),
		Stroke = Color3.fromRGB(55, 80, 125),
	},
	Ember = {
		Window = Color3.fromRGB(28, 18, 12),
		Topbar = Color3.fromRGB(44, 28, 18),
		Sidebar = Color3.fromRGB(36, 22, 14),
		Card = Color3.fromRGB(52, 34, 22),
		Track = Color3.fromRGB(100, 65, 40),
		TextMain = Color3.fromRGB(255, 240, 225),
		TextSub = Color3.fromRGB(210, 180, 150),
		Stroke = Color3.fromRGB(125, 85, 55),
	},
	Amethyst = {
		Window = Color3.fromRGB(18, 14, 28),
		Topbar = Color3.fromRGB(28, 20, 44),
		Sidebar = Color3.fromRGB(22, 16, 36),
		Card = Color3.fromRGB(30, 22, 50),
		Track = Color3.fromRGB(60, 48, 95),
		TextMain = Color3.fromRGB(240, 235, 255),
		TextSub = Color3.fromRGB(170, 160, 200),
		Stroke = Color3.fromRGB(80, 65, 120),
	},
	Frost = {
		Window = Color3.fromRGB(12, 20, 28),
		Topbar = Color3.fromRGB(18, 32, 44),
		Sidebar = Color3.fromRGB(14, 26, 36),
		Card = Color3.fromRGB(20, 38, 52),
		Track = Color3.fromRGB(45, 80, 105),
		TextMain = Color3.fromRGB(230, 248, 255),
		TextSub = Color3.fromRGB(150, 195, 215),
		Stroke = Color3.fromRGB(60, 105, 135),
	},
	Rose = {
		Window = Color3.fromRGB(28, 14, 22),
		Topbar = Color3.fromRGB(44, 20, 34),
		Sidebar = Color3.fromRGB(36, 16, 28),
		Card = Color3.fromRGB(50, 24, 40),
		Track = Color3.fromRGB(95, 50, 70),
		TextMain = Color3.fromRGB(255, 235, 245),
		TextSub = Color3.fromRGB(200, 160, 180),
		Stroke = Color3.fromRGB(120, 70, 95),
	},
}

local AccentPalette = {
	Color3.fromRGB(124, 58, 237),
	Color3.fromRGB(59, 130, 246),
	Color3.fromRGB(16, 185, 129),
	Color3.fromRGB(245, 158, 11),
	Color3.fromRGB(239, 68, 68),
	Color3.fromRGB(236, 72, 153),
	Color3.fromRGB(6, 182, 212),
	Color3.fromRGB(234, 179, 8),
}

local Settings = {
	Theme = "Default",
	Accent = AccentPalette[1],
	Animations = true,
	Opacity = 100,
	ToggleKey = Enum.KeyCode.K,
}

local AllCards = {}
local AllMainLabels = {}
local AllSubLabels = {}
local AccentGradients = {}
local AccentFills = {}
local AccentButtons = {}

if getgenv().VVV_GUI_LOADED then
	warn("[VVV] GUI ya esta cargada.")
	return
end
getgenv().VVV_GUI_LOADED = true

local function GetGuiParent()
	if gethui then
		local ok, result = pcall(gethui)
		if ok and result then
			return result
		end
	end
	local CoreGui = game:GetService("CoreGui")
	local ok = pcall(function()
		local test = Instance.new("ScreenGui")
		test.Parent = CoreGui
		test:Destroy()
	end)
	if ok then
		return CoreGui
	end
	return LocalPlayer:WaitForChild("PlayerGui")
end

local function ProtectGui(gui)
	if syn and syn.protect_gui then
		pcall(syn.protect_gui, gui)
	elseif protectgui then
		pcall(protectgui, gui)
	elseif protect_gui then
		pcall(protect_gui, gui)
	end
end

local function AddCorner(obj, radius)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = obj
	return corner
end

local function AddStroke(obj, color, thickness, transparency)
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = thickness
	stroke.Transparency = transparency
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = obj
	return stroke
end

local function AddGradient(obj, colorA, colorB, rotation)
	local gradient = Instance.new("UIGradient")
	gradient.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, colorA),
		ColorSequenceKeypoint.new(1, colorB),
	})
	gradient.Rotation = rotation or 45
	gradient.Parent = obj
	table.insert(AccentGradients, gradient)
	return gradient
end

local function AddPadding(obj, left, top, right, bottom)
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, left)
	padding.PaddingTop = UDim.new(0, top)
	padding.PaddingRight = UDim.new(0, right)
	padding.PaddingBottom = UDim.new(0, bottom)
	padding.Parent = obj
	return padding
end

local function Tween(obj, props, time)
	local info = TweenInfo.new(time or 0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	return TweenService:Create(obj, info, props)
end

local function Lighten(color, amount)
	return Color3.fromRGB(
		math.clamp(math.floor(color.R * 255) + amount, 0, 255),
		math.clamp(math.floor(color.G * 255) + amount, 0, 255),
		math.clamp(math.floor(color.B * 255) + amount, 0, 255)
	)
end

local function MakeDraggable(handle, target)
	local dragging = false
	local dragStart = Vector2.new()
	local frameStart = Vector2.new()
	handle.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			dragStart = Vector2.new(input.Position.X, input.Position.Y)
			frameStart = target.Position
			input.Changed:Connect(function()
				if input.UserInputState == Enum.UserInputState.End then
					dragging = false
				end
			end)
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			local delta = Vector2.new(input.Position.X, input.Position.Y) - dragStart
			target.Position = UDim2.new(frameStart.X.Scale, frameStart.X.Offset + delta.X, frameStart.Y.Scale, frameStart.Y.Offset + delta.Y)
		end
	end)
end

local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "VVV_GUI"
ScreenGui.ResetOnSpawn = false
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
ScreenGui.Parent = GetGuiParent()
ProtectGui(ScreenGui)

local Window = Instance.new("Frame")
Window.Name = "Window"
Window.AnchorPoint = Vector2.new(0.5, 0.5)
Window.Position = UDim2.new(0.5, 0, 0.5, 0)
Window.Size = UDim2.new(0.9, 0, 0.74, 0)
Window.BackgroundColor3 = Themes.Default.Window
Window.BorderSizePixel = 0
Window.ClipsDescendants = true
Window.Parent = ScreenGui
AddCorner(Window, 16)
AddStroke(Window, Themes.Default.Stroke, 1, 0.5)

local WindowScale = Instance.new("UIScale")
WindowScale.Scale = 0.95
WindowScale.Parent = Window
Tween(WindowScale, { Scale = 1 }, 0.22):Play()

local SizeConstraint = Instance.new("UISizeConstraint")
SizeConstraint.MinSize = Vector2.new(440, 340)
SizeConstraint.MaxSize = Vector2.new(640, 480)
SizeConstraint.Parent = Window

local Topbar = Instance.new("Frame")
Topbar.Name = "Topbar"
Topbar.Size = UDim2.new(1, 0, 0, 52)
Topbar.BackgroundColor3 = Themes.Default.Topbar
Topbar.BorderSizePixel = 0
Topbar.Parent = Window

local AccentDot = Instance.new("Frame")
AccentDot.Size = UDim2.new(0, 12, 0, 12)
AccentDot.Position = UDim2.new(0, 16, 0, 20)
AccentDot.BackgroundColor3 = Settings.Accent
AccentDot.BorderSizePixel = 0
AccentDot.Parent = Topbar
AddCorner(AccentDot, 6)
AddGradient(AccentDot, Lighten(Settings.Accent, 40), Settings.Accent, 45)

local TitleLabel = Instance.new("TextLabel")
TitleLabel.Size = UDim2.new(0, 220, 0, 22)
TitleLabel.Position = UDim2.new(0, 36, 0, 6)
TitleLabel.BackgroundTransparency = 1
TitleLabel.Font = Enum.Font.GothamBold
TitleLabel.TextSize = 17
TitleLabel.TextColor3 = Themes.Default.TextMain
TitleLabel.TextXAlignment = Enum.TextXAlignment.Left
TitleLabel.Text = "VVV  •  GUI"
TitleLabel.Parent = Topbar
table.insert(AllMainLabels, TitleLabel)

local SubtitleLabel = Instance.new("TextLabel")
SubtitleLabel.Size = UDim2.new(0, 220, 0, 14)
SubtitleLabel.Position = UDim2.new(0, 36, 0, 29)
SubtitleLabel.BackgroundTransparency = 1
SubtitleLabel.Font = Enum.Font.Gotham
SubtitleLabel.TextSize = 11
SubtitleLabel.TextColor3 = Themes.Default.TextSub
SubtitleLabel.TextXAlignment = Enum.TextXAlignment.Left
SubtitleLabel.Text = "Rayfield Gen2 style  •  v3.0"
SubtitleLabel.Parent = Topbar
table.insert(AllSubLabels, SubtitleLabel)

local VersionTag = Instance.new("Frame")
VersionTag.Size = UDim2.new(0, 44, 0, 20)
VersionTag.Position = UDim2.new(0, 150, 0, 16)
VersionTag.BackgroundColor3 = Settings.Accent
VersionTag.BorderSizePixel = 0
VersionTag.Parent = Topbar
AddCorner(VersionTag, 10)
AddGradient(VersionTag, Lighten(Settings.Accent, 40), Settings.Accent, 45)
local VersionLabel = Instance.new("TextLabel")
VersionLabel.Size = UDim2.new(1, 0, 1, 0)
VersionLabel.BackgroundTransparency = 1
VersionLabel.Font = Enum.Font.GothamBold
VersionLabel.TextSize = 10
VersionLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
VersionLabel.Text = "v3.0"
VersionLabel.Parent = VersionTag

local MinimizeButton = Instance.new("TextButton")
MinimizeButton.Size = UDim2.new(0, 34, 0, 34)
MinimizeButton.Position = UDim2.new(1, -80, 0, 9)
MinimizeButton.BackgroundColor3 = Color3.fromRGB(32, 32, 42)
MinimizeButton.BorderSizePixel = 0
MinimizeButton.Font = Enum.Font.GothamBold
MinimizeButton.TextSize = 16
MinimizeButton.TextColor3 = Color3.fromRGB(150, 150, 165)
MinimizeButton.Text = "—"
MinimizeButton.AutoButtonColor = false
MinimizeButton.Parent = Topbar
AddCorner(MinimizeButton, 9)
AddStroke(MinimizeButton, Themes.Default.Stroke, 1, 0.6)

local CloseButton = Instance.new("TextButton")
CloseButton.Size = UDim2.new(0, 34, 0, 34)
CloseButton.Position = UDim2.new(1, -42, 0, 9)
CloseButton.BackgroundColor3 = Color3.fromRGB(32, 32, 42)
CloseButton.BorderSizePixel = 0
CloseButton.Font = Enum.Font.GothamBold
CloseButton.TextSize = 13
CloseButton.TextColor3 = Color3.fromRGB(150, 150, 165)
CloseButton.Text = "✕"
CloseButton.AutoButtonColor = false
CloseButton.Parent = Topbar
AddCorner(CloseButton, 9)
AddStroke(CloseButton, Themes.Default.Stroke, 1, 0.6)

MinimizeButton.MouseEnter:Connect(function()
	MinimizeButton.BackgroundColor3 = Color3.fromRGB(42, 42, 55)
end)
MinimizeButton.MouseLeave:Connect(function()
	MinimizeButton.BackgroundColor3 = Color3.fromRGB(32, 32, 42)
end)
CloseButton.MouseEnter:Connect(function()
	CloseButton.BackgroundColor3 = Color3.fromRGB(180, 50, 60)
	CloseButton.TextColor3 = Color3.fromRGB(255, 255, 255)
end)
CloseButton.MouseLeave:Connect(function()
	CloseButton.BackgroundColor3 = Color3.fromRGB(32, 32, 42)
	CloseButton.TextColor3 = Color3.fromRGB(150, 150, 165)
end)

local Sidebar = Instance.new("Frame")
Sidebar.Name = "Sidebar"
Sidebar.Position = UDim2.new(0, 0, 0, 52)
Sidebar.Size = UDim2.new(0, 160, 1, -52)
Sidebar.BackgroundColor3 = Themes.Default.Sidebar
Sidebar.BorderSizePixel = 0
Sidebar.Parent = Window

local SidebarList = Instance.new("UIListLayout")
SidebarList.FillDirection = Enum.FillDirection.Vertical
SidebarList.HorizontalAlignment = Enum.HorizontalAlignment.Center
SidebarList.Padding = UDim.new(0, 8)
SidebarList.SortOrder = Enum.SortOrder.LayoutOrder
SidebarList.Parent = Sidebar
AddPadding(Sidebar, 12, 12, 12, 12)

local SearchBox = Instance.new("TextBox")
SearchBox.Size = UDim2.new(1, -8, 0, 34)
SearchBox.BackgroundColor3 = Color3.fromRGB(16, 16, 22)
SearchBox.BorderSizePixel = 0
SearchBox.Font = Enum.Font.Gotham
SearchBox.TextSize = 13
SearchBox.TextColor3 = Color3.fromRGB(240, 240, 245)
SearchBox.PlaceholderText = "Buscar..."
SearchBox.PlaceholderColor3 = Color3.fromRGB(150, 150, 165)
SearchBox.Text = ""
SearchBox.ClearTextOnFocus = false
SearchBox.TextXAlignment = Enum.TextXAlignment.Left
SearchBox.Parent = Sidebar
AddCorner(SearchBox, 9)
AddStroke(SearchBox, Themes.Default.Stroke, 1, 0.6)
AddPadding(SearchBox, 10, 0, 10, 0)

local Content = Instance.new("Frame")
Content.Name = "Content"
Content.Position = UDim2.new(0, 160, 0, 52)
Content.Size = UDim2.new(1, -160, 1, -52)
Content.BackgroundTransparency = 1
Content.Parent = Window

local FloatingButton = Instance.new("TextButton")
FloatingButton.Name = "FloatingButton"
FloatingButton.AnchorPoint = Vector2.new(0.5, 0.5)
FloatingButton.Position = UDim2.new(0.5, 0, 0.5, 0)
FloatingButton.Size = UDim2.new(0, 60, 0, 60)
FloatingButton.BackgroundColor3 = Settings.Accent
FloatingButton.BorderSizePixel = 0
FloatingButton.Font = Enum.Font.GothamBold
FloatingButton.TextSize = 17
FloatingButton.TextColor3 = Color3.fromRGB(255, 255, 255)
FloatingButton.Text = "VVV"
FloatingButton.Visible = false
FloatingButton.Parent = ScreenGui
AddCorner(FloatingButton, 18)
AddStroke(FloatingButton, Color3.fromRGB(255, 255, 255), 1, 0.7)
AddGradient(FloatingButton, Lighten(Settings.Accent, 40), Settings.Accent, 45)

local FloatingScale = Instance.new("UIScale")
FloatingScale.Scale = 1
FloatingScale.Parent = FloatingButton
task.spawn(function()
	while FloatingButton.Parent do
		Tween(FloatingScale, { Scale = 1.06 }, 0.8):Play()
		task.wait(0.9)
		Tween(FloatingScale, { Scale = 1 }, 0.8):Play()
		task.wait(0.9)
	end
end)

local Toast = Instance.new("Frame")
Toast.Name = "Toast"
Toast.AnchorPoint = Vector2.new(0.5, 1)
Toast.Position = UDim2.new(0.5, 0, 1, -20)
Toast.Size = UDim2.new(0, 280, 0, 44)
Toast.BackgroundColor3 = Themes.Default.Card
Toast.BorderSizePixel = 0
Toast.Visible = false
Toast.Parent = ScreenGui
AddCorner(Toast, 12)
AddStroke(Toast, Themes.Default.Stroke, 1, 0.5)

local ToastDot = Instance.new("Frame")
ToastDot.Size = UDim2.new(0, 8, 0, 8)
ToastDot.Position = UDim2.new(0, 14, 0, 18)
ToastDot.BackgroundColor3 = Settings.Accent
ToastDot.BorderSizePixel = 0
ToastDot.Parent = Toast
AddCorner(ToastDot, 4)
AddGradient(ToastDot, Lighten(Settings.Accent, 40), Settings.Accent, 45)

local ToastLabel = Instance.new("TextLabel")
ToastLabel.Size = UDim2.new(1, -36, 1, 0)
ToastLabel.Position = UDim2.new(0, 28, 0, 0)
ToastLabel.BackgroundTransparency = 1
ToastLabel.Font = Enum.Font.Gotham
ToastLabel.TextSize = 13
ToastLabel.TextColor3 = Themes.Default.TextMain
ToastLabel.TextXAlignment = Enum.TextXAlignment.Left
ToastLabel.TextYAlignment = Enum.TextYAlignment.Center
ToastLabel.TextWrapped = true
ToastLabel.Text = ""
ToastLabel.Parent = Toast
table.insert(AllMainLabels, ToastLabel)

local toastTween = nil
local function ShowToast(text)
	ToastLabel.Text = text
	Toast.Visible = true
	Toast.BackgroundTransparency = 1
	ToastLabel.TextTransparency = 1
	if toastTween then
		toastTween:Cancel()
	end
	toastTween = Tween(Toast, { BackgroundTransparency = 0 }, 0.15)
	toastTween:Play()
	Tween(ToastLabel, { TextTransparency = 0 }, 0.15):Play()
	task.delay(2, function()
		if not Toast.Visible then
			return
		end
		Tween(Toast, { BackgroundTransparency = 1 }, 0.2):Play()
		Tween(ToastLabel, { TextTransparency = 1 }, 0.2):Play()
		task.wait(0.25)
		Toast.Visible = false
	end)
end

local function ApplyTheme(themeName)
	local theme = Themes[themeName]
	if not theme then
		return
	end
	Settings.Theme = themeName
	Window.BackgroundColor3 = theme.Window
	Topbar.BackgroundColor3 = theme.Topbar
	Sidebar.BackgroundColor3 = theme.Sidebar
	for _, card in ipairs(AllCards) do
		card.BackgroundColor3 = theme.Card
	end
	for _, label in ipairs(AllMainLabels) do
		label.TextColor3 = theme.TextMain
	end
	for _, label in ipairs(AllSubLabels) do
		label.TextColor3 = theme.TextSub
	end
end

local function ApplyAccent(color)
	Settings.Accent = color
	for _, gradient in ipairs(AccentGradients) do
		gradient.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Lighten(color, 40)),
			ColorSequenceKeypoint.new(1, color),
		})
	end
	for _, fill in ipairs(AccentFills) do
		fill.BackgroundColor3 = color
	end
	for _, button in ipairs(AccentButtons) do
		button.BackgroundColor3 = color
	end
	AccentDot.BackgroundColor3 = color
	VersionTag.BackgroundColor3 = color
	FloatingButton.BackgroundColor3 = color
	ToastDot.BackgroundColor3 = color
end

local function CreateCard(parent, height, searchName)
	local card = Instance.new("Frame")
	card.Size = UDim2.new(1, 0, 0, height)
	card.BackgroundColor3 = Themes[Settings.Theme].Card
	card.BorderSizePixel = 0
	card.Parent = parent
	AddCorner(card, 12)
	local stroke = AddStroke(card, Themes[Settings.Theme].Stroke, 1, 0.75)
	card:SetAttribute("SearchName", string.lower(searchName or ""))
	table.insert(AllCards, card)
	card.MouseEnter:Connect(function()
		stroke.Transparency = 0.35
	end)
	card.MouseLeave:Connect(function()
		stroke.Transparency = 0.75
	end)
	return card
end

local function CreateSection(parent, text)
	local section = Instance.new("Frame")
	section.Size = UDim2.new(1, 0, 0, 26)
	section.BackgroundTransparency = 1
	section.Parent = parent
	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, -30, 1, 0)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextSize = 12
	label.TextColor3 = Lighten(Settings.Accent, 40)
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Text = string.upper(text)
	label.Parent = section
	table.insert(AllMainLabels, label)
	local line = Instance.new("Frame")
	line.Size = UDim2.new(0, 24, 0, 3)
	line.Position = UDim2.new(1, -24, 0, 11)
	line.BackgroundColor3 = Settings.Accent
	line.BorderSizePixel = 0
	line.Parent = section
	AddCorner(line, 2)
	AddGradient(line, Lighten(Settings.Accent, 40), Settings.Accent, 0)
	return section
end

local function CreateParagraph(parent, text)
	local paragraph = Instance.new("TextLabel")
	paragraph.Size = UDim2.new(1, 0, 0, 40)
	paragraph.BackgroundTransparency = 1
	paragraph.Font = Enum.Font.Gotham
	paragraph.TextSize = 12
	paragraph.TextColor3 = Themes[Settings.Theme].TextSub
	paragraph.TextXAlignment = Enum.TextXAlignment.Left
	paragraph.TextYAlignment = Enum.TextYAlignment.Top
	paragraph.TextWrapped = true
	paragraph.Text = text
	paragraph.Parent = parent
	table.insert(AllSubLabels, paragraph)
	return paragraph
end

local function CreateDivider(parent)
	local divider = Instance.new("Frame")
	divider.Size = UDim2.new(1, 0, 0, 1)
	divider.BackgroundColor3 = Color3.fromRGB(40, 40, 52)
	divider.BorderSizePixel = 0
	divider.Parent = parent
	return divider
end

local function CreateToggle(parent, name, description, defaultValue, callback)
	local card = CreateCard(parent, 58, name .. " " .. description)
	local nameLabel = Instance.new("TextLabel")
	nameLabel.Size = UDim2.new(1, -84, 0, 20)
	nameLabel.Position = UDim2.new(0, 14, 0, 10)
	nameLabel.BackgroundTransparency = 1
	nameLabel.Font = Enum.Font.GothamBold
	nameLabel.TextSize = 14
	nameLabel.TextColor3 = Themes[Settings.Theme].TextMain
	nameLabel.TextXAlignment = Enum.TextXAlignment.Left
	nameLabel.Text = name
	nameLabel.Parent = card
	table.insert(AllMainLabels, nameLabel)
	local descLabel = Instance.new("TextLabel")
	descLabel.Size = UDim2.new(1, -84, 0, 16)
	descLabel.Position = UDim2.new(0, 14, 0, 32)
	descLabel.BackgroundTransparency = 1
	descLabel.Font = Enum.Font.Gotham
	descLabel.TextSize = 11
	descLabel.TextColor3 = Themes[Settings.Theme].TextSub
	descLabel.TextXAlignment = Enum.TextXAlignment.Left
	descLabel.Text = description
	descLabel.Parent = card
	table.insert(AllSubLabels, descLabel)
	local track = Instance.new("TextButton")
	track.Size = UDim2.new(0, 48, 0, 27)
	track.Position = UDim2.new(1, -62, 0, 15)
	track.BackgroundColor3 = Themes[Settings.Theme].Track
	track.BorderSizePixel = 0
	track.Text = ""
	track.AutoButtonColor = false
	track.Parent = card
	AddCorner(track, 14)
	local knob = Instance.new("Frame")
	knob.Size = UDim2.new(0, 21, 0, 21)
	knob.Position = UDim2.new(0, 3, 0, 3)
	knob.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	knob.BorderSizePixel = 0
	knob.Parent = track
	AddCorner(knob, 11)
	AddStroke(knob, Color3.fromRGB(0, 0, 0), 1, 0.85)
	local state = defaultValue
	local function Refresh()
		if state then
			track.BackgroundColor3 = Settings.Accent
			Tween(knob, { Position = UDim2.new(0, 24, 0, 3) }, 0.15):Play()
		else
			track.BackgroundColor3 = Themes[Settings.Theme].Track
			Tween(knob, { Position = UDim2.new(0, 3, 0, 3) }, 0.15):Play()
		end
	end
	Refresh()
	track.MouseButton1Click:Connect(function()
		state = not state
		Refresh()
		if callback then
			callback(state)
		end
	end)
	return {
		Get = function()
			return state
		end,
		Set = function(value)
			state = value
			Refresh()
		end,
	}
end

local function CreateSlider(parent, name, minValue, maxValue, defaultValue, suffix, callback)
	local card = CreateCard(parent, 76, name)
	local nameLabel = Instance.new("TextLabel")
	nameLabel.Size = UDim2.new(1, -100, 0, 20)
	nameLabel.Position = UDim2.new(0, 14, 0, 10)
	nameLabel.BackgroundTransparency = 1
	nameLabel.Font = Enum.Font.GothamBold
	nameLabel.TextSize = 14
	nameLabel.TextColor3 = Themes[Settings.Theme].TextMain
	nameLabel.TextXAlignment = Enum.TextXAlignment.Left
	nameLabel.Text = name
	nameLabel.Parent = card
	table.insert(AllMainLabels, nameLabel)
	local minLabel = Instance.new("TextLabel")
	minLabel.Size = UDim2.new(0, 30, 0, 14)
	minLabel.Position = UDim2.new(0, 14, 0, 56)
	minLabel.BackgroundTransparency = 1
	minLabel.Font = Enum.Font.Gotham
	minLabel.TextSize = 10
	minLabel.TextColor3 = Themes[Settings.Theme].TextSub
	minLabel.TextXAlignment = Enum.TextXAlignment.Left
	minLabel.Text = tostring(minValue)
	minLabel.Parent = card
	table.insert(AllSubLabels, minLabel)
	local maxLabel = Instance.new("TextLabel")
	maxLabel.Size = UDim2.new(0, 30, 0, 14)
	maxLabel.Position = UDim2.new(1, -44, 0, 56)
	maxLabel.BackgroundTransparency = 1
	maxLabel.Font = Enum.Font.Gotham
	maxLabel.TextSize = 10
	maxLabel.TextColor3 = Themes[Settings.Theme].TextSub
	maxLabel.TextXAlignment = Enum.TextXAlignment.Right
	maxLabel.Text = tostring(maxValue)
	maxLabel.Parent = card
	table.insert(AllSubLabels, maxLabel)
	local valuePill = Instance.new("Frame")
	valuePill.Size = UDim2.new(0, 64, 0, 24)
	valuePill.Position = UDim2.new(1, -78, 0, 8)
	valuePill.BackgroundColor3 = Settings.Accent
	valuePill.BorderSizePixel = 0
	valuePill.Parent = card
	AddCorner(valuePill, 12)
	AddGradient(valuePill, Lighten(Settings.Accent, 40), Settings.Accent, 45)
	local valueLabel = Instance.new("TextLabel")
	valueLabel.Size = UDim2.new(1, 0, 1, 0)
	valueLabel.BackgroundTransparency = 1
	valueLabel.Font = Enum.Font.GothamBold
	valueLabel.TextSize = 12
	valueLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	valueLabel.TextXAlignment = Enum.TextXAlignment.Center
	valueLabel.Parent = valuePill
	local track = Instance.new("TextButton")
	track.Size = UDim2.new(1, -28, 0, 8)
	track.Position = UDim2.new(0, 14, 0, 40)
	track.BackgroundColor3 = Themes[Settings.Theme].Track
	track.BorderSizePixel = 0
	track.Text = ""
	track.AutoButtonColor = false
	track.Parent = card
	AddCorner(track, 4)
	local fill = Instance.new("Frame")
	fill.Size = UDim2.new(0.5, 0, 1, 0)
	fill.BackgroundColor3 = Settings.Accent
	fill.BorderSizePixel = 0
	fill.Parent = track
	AddCorner(fill, 4)
	AddGradient(fill, Lighten(Settings.Accent, 40), Settings.Accent, 0)
	table.insert(AccentFills, fill)
	local knob = Instance.new("Frame")
	knob.Size = UDim2.new(0, 18, 0, 18)
	knob.Position = UDim2.new(0.5, -9, 0, -5)
	knob.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	knob.BorderSizePixel = 0
	knob.Parent = track
	AddCorner(knob, 9)
	AddStroke(knob, Color3.fromRGB(0, 0, 0), 1, 0.85)
	local value = defaultValue
	local dragging = false
	local function Refresh()
		local fraction = (value - minValue) / (maxValue - minValue)
		fraction = math.clamp(fraction, 0, 1)
		fill.Size = UDim2.new(fraction, 0, 1, 0)
		knob.Position = UDim2.new(fraction, -9, 0, -5)
		valueLabel.Text = tostring(value) .. (suffix or "")
	end
	local function SetFromInput(inputPosX)
		local trackPos = track.AbsolutePosition
		local trackSize = track.AbsoluteSize.X
		if trackSize <= 0 then
			return
		end
		local fraction = math.clamp((inputPosX - trackPos.X) / trackSize, 0, 1)
		value = math.floor(minValue + fraction * (maxValue - minValue) + 0.5)
		Refresh()
		if callback then
			callback(value)
		end
	end
	track.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			SetFromInput(input.Position.X)
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			SetFromInput(input.Position.X)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = false
		end
	end)
	Refresh()
	return {
		Get = function()
			return value
		end,
		Set = function(newValue)
			value = math.clamp(newValue, minValue, maxValue)
			Refresh()
		end,
	}
end

local function CreateButton(parent, text, callback)
	local button = Instance.new("TextButton")
	button.Size = UDim2.new(1, 0, 0, 44)
	button.BackgroundColor3 = Settings.Accent
	button.BorderSizePixel = 0
	button.Font = Enum.Font.GothamBold
	button.TextSize = 14
	button.TextColor3 = Color3.fromRGB(255, 255, 255)
	button.Text = text
	button.AutoButtonColor = false
	button.Parent = parent
	AddCorner(button, 11)
	AddGradient(button, Lighten(Settings.Accent, 40), Settings.Accent, 45)
	table.insert(AccentButtons, button)
	local buttonScale = Instance.new("UIScale")
	buttonScale.Scale = 1
	buttonScale.Parent = button
	button.MouseEnter:Connect(function()
		Tween(button, { BackgroundColor3 = Lighten(Settings.Accent, 20) }, 0.12):Play()
	end)
	button.MouseLeave:Connect(function()
		Tween(button, { BackgroundColor3 = Settings.Accent }, 0.12):Play()
	end)
	button.MouseButton1Down:Connect(function()
		Tween(buttonScale, { Scale = 0.97 }, 0.08):Play()
	end)
	button.MouseButton1Up:Connect(function()
		Tween(buttonScale, { Scale = 1 }, 0.12):Play()
	end)
	button.MouseButton1Click:Connect(function()
		if callback then
			callback()
		end
	end)
	return button
end

local function CreateDropdown(parent, name, options, defaultIndex, callback)
	local card = CreateCard(parent, 58, name)
	local nameLabel = Instance.new("TextLabel")
	nameLabel.Size = UDim2.new(1, -84, 0, 20)
	nameLabel.Position = UDim2.new(0, 14, 0, 10)
	nameLabel.BackgroundTransparency = 1
	nameLabel.Font = Enum.Font.GothamBold
	nameLabel.TextSize = 14
	nameLabel.TextColor3 = Themes[Settings.Theme].TextMain
	nameLabel.TextXAlignment = Enum.TextXAlignment.Left
	nameLabel.Text = name
	nameLabel.Parent = card
	table.insert(AllMainLabels, nameLabel)
	local descLabel = Instance.new("TextLabel")
	descLabel.Size = UDim2.new(1, -84, 0, 16)
	descLabel.Position = UDim2.new(0, 14, 0, 32)
	descLabel.BackgroundTransparency = 1
	descLabel.Font = Enum.Font.Gotham
	descLabel.TextSize = 11
	descLabel.TextColor3 = Themes[Settings.Theme].TextSub
	descLabel.TextXAlignment = Enum.TextXAlignment.Left
	descLabel.Text = "Elige una opcion"
	descLabel.Parent = card
	table.insert(AllSubLabels, descLabel)
	local selected = options[defaultIndex] or options[1]
	local header = Instance.new("TextButton")
	header.Size = UDim2.new(0, 144, 0, 32)
	header.Position = UDim2.new(1, -158, 0, 13)
	header.BackgroundColor3 = Color3.fromRGB(16, 16, 22)
	header.BorderSizePixel = 0
	header.Font = Enum.Font.GothamBold
	header.TextSize = 13
	header.TextColor3 = Themes[Settings.Theme].TextMain
	header.Text = selected .. "  ▾"
	header.AutoButtonColor = false
	header.Parent = card
	AddCorner(header, 9)
	AddStroke(header, Themes[Settings.Theme].Stroke, 1, 0.6)
	local optionsFrame = Instance.new("Frame")
	optionsFrame.Size = UDim2.new(1, 0, 0, 0)
	optionsFrame.BackgroundTransparency = 1
	optionsFrame.Visible = false
	optionsFrame.Parent = card
	local optionsList = Instance.new("UIListLayout")
	optionsList.FillDirection = Enum.FillDirection.Vertical
	optionsList.Padding = UDim.new(0, 4)
	optionsList.Parent = optionsFrame
	local expanded = false
	header.MouseButton1Click:Connect(function()
		expanded = not expanded
		optionsFrame.Visible = expanded
		if expanded then
			card.Size = UDim2.new(1, 0, 0, 58 + #options * 34 + 8)
			optionsFrame.Position = UDim2.new(0, 14, 0, 54)
			optionsFrame.Size = UDim2.new(1, -28, 0, #options * 34)
		else
			card.Size = UDim2.new(1, 0, 0, 58)
		end
	end)
	for _, option in ipairs(options) do
		local optionButton = Instance.new("TextButton")
		optionButton.Size = UDim2.new(1, 0, 0, 30)
		optionButton.BackgroundColor3 = Color3.fromRGB(16, 16, 22)
		optionButton.BorderSizePixel = 0
		optionButton.Font = Enum.Font.Gotham
		optionButton.TextSize = 13
		optionButton.TextColor3 = Themes[Settings.Theme].TextSub
		optionButton.Text = option
		optionButton.AutoButtonColor = false
		optionButton.Parent = optionsFrame
		AddCorner(optionButton, 8)
		optionButton.MouseEnter:Connect(function()
			optionButton.TextColor3 = Themes[Settings.Theme].TextMain
		end)
		optionButton.MouseLeave:Connect(function()
			optionButton.TextColor3 = Themes[Settings.Theme].TextSub
		end)
		optionButton.MouseButton1Click:Connect(function()
			selected = option
			header.Text = option .. "  ▾"
			expanded = false
			optionsFrame.Visible = false
			card.Size = UDim2.new(1, 0, 0, 58)
			if callback then
				callback(option)
			end
		end)
	end
	return {
		Get = function()
			return selected
		end,
	}
end

local function CreateInput(parent, name, placeholder, callback)
	local card = CreateCard(parent, 58, name)
	local nameLabel = Instance.new("TextLabel")
	nameLabel.Size = UDim2.new(1, -28, 0, 20)
	nameLabel.Position = UDim2.new(0, 14, 0, 10)
	nameLabel.BackgroundTransparency = 1
	nameLabel.Font = Enum.Font.GothamBold
	nameLabel.TextSize = 14
	nameLabel.TextColor3 = Themes[Settings.Theme].TextMain
	nameLabel.TextXAlignment = Enum.TextXAlignment.Left
	nameLabel.Text = name
	nameLabel.Parent = card
	table.insert(AllMainLabels, nameLabel)
	local box = Instance.new("TextBox")
	box.Size = UDim2.new(1, -28, 0, 26)
	box.Position = UDim2.new(0, 14, 0, 28)
	box.BackgroundColor3 = Color3.fromRGB(16, 16, 22)
	box.BorderSizePixel = 0
	box.Font = Enum.Font.Gotham
	box.TextSize = 13
	box.TextColor3 = Themes[Settings.Theme].TextMain
	box.PlaceholderText = placeholder
	box.PlaceholderColor3 = Themes[Settings.Theme].TextSub
	box.Text = ""
	box.ClearTextOnFocus = false
	box.TextXAlignment = Enum.TextXAlignment.Left
	box.Parent = card
	AddCorner(box, 8)
	AddStroke(box, Themes[Settings.Theme].Stroke, 1, 0.6)
	AddPadding(box, 10, 0, 10, 0)
	box.FocusLost:Connect(function(enterPressed)
		if enterPressed and callback then
			callback(box.Text)
		end
	end)
	return box
end

local function CreateColorPicker(parent, name, defaultColor, callback)
	local card = CreateCard(parent, 68, name)
	local nameLabel = Instance.new("TextLabel")
	nameLabel.Size = UDim2.new(1, -28, 0, 20)
	nameLabel.Position = UDim2.new(0, 14, 0, 8)
	nameLabel.BackgroundTransparency = 1
	nameLabel.Font = Enum.Font.GothamBold
	nameLabel.TextSize = 14
	nameLabel.TextColor3 = Themes[Settings.Theme].TextMain
	nameLabel.TextXAlignment = Enum.TextXAlignment.Left
	nameLabel.Text = name
	nameLabel.Parent = card
	table.insert(AllMainLabels, nameLabel)
	local selectedColor = defaultColor
	local swatches = {}
	for index, color in ipairs(AccentPalette) do
		local swatch = Instance.new("TextButton")
		swatch.Size = UDim2.new(0, 30, 0, 30)
		swatch.Position = UDim2.new(0, 14 + (index - 1) * 38, 0, 30)
		swatch.BackgroundColor3 = color
		swatch.BorderSizePixel = 0
		swatch.Text = ""
		swatch.AutoButtonColor = false
		swatch.Parent = card
		AddCorner(swatch, 9)
		swatches[index] = swatch
		swatch.MouseButton1Click:Connect(function()
			selectedColor = color
			for _, other in ipairs(swatches) do
				local existing = other:FindFirstChildOfClass("UIStroke")
				if existing then
					existing:Destroy()
				end
			end
			AddStroke(swatch, Color3.fromRGB(255, 255, 255), 2, 0)
			if callback then
				callback(color)
			end
		end)
	end
	AddStroke(swatches[1], Color3.fromRGB(255, 255, 255), 2, 0)
	return {
		Get = function()
			return selectedColor
		end,
	}
end

local function CreateKeybind(parent, name, defaultKey, callback)
	local card = CreateCard(parent, 58, name)
	local nameLabel = Instance.new("TextLabel")
	nameLabel.Size = UDim2.new(1, -100, 0, 20)
	nameLabel.Position = UDim2.new(0, 14, 0, 10)
	nameLabel.BackgroundTransparency = 1
	nameLabel.Font = Enum.Font.GothamBold
	nameLabel.TextSize = 14
	nameLabel.TextColor3 = Themes[Settings.Theme].TextMain
	nameLabel.TextXAlignment = Enum.TextXAlignment.Left
	nameLabel.Text = name
	nameLabel.Parent = card
	table.insert(AllMainLabels, nameLabel)
	local descLabel = Instance.new("TextLabel")
	descLabel.Size = UDim2.new(1, -100, 0, 16)
	descLabel.Position = UDim2.new(0, 14, 0, 32)
	descLabel.BackgroundTransparency = 1
	descLabel.Font = Enum.Font.Gotham
	descLabel.TextSize = 11
	descLabel.TextColor3 = Themes[Settings.Theme].TextSub
	descLabel.TextXAlignment = Enum.TextXAlignment.Left
	descLabel.Text = "Pulsa para cambiar la tecla"
	descLabel.Parent = card
	table.insert(AllSubLabels, descLabel)
	local keyButton = Instance.new("TextButton")
	keyButton.Size = UDim2.new(0, 72, 0, 32)
	keyButton.Position = UDim2.new(1, -86, 0, 13)
	keyButton.BackgroundColor3 = Color3.fromRGB(16, 16, 22)
	keyButton.BorderSizePixel = 0
	keyButton.Font = Enum.Font.GothamBold
	keyButton.TextSize = 13
	keyButton.TextColor3 = Themes[Settings.Theme].TextMain
	keyButton.Text = defaultKey.Name
	keyButton.AutoButtonColor = false
	keyButton.Parent = card
	AddCorner(keyButton, 9)
	AddStroke(keyButton, Themes[Settings.Theme].Stroke, 1, 0.6)
	local currentKey = defaultKey
	local listening = false
	keyButton.MouseButton1Click:Connect(function()
		listening = true
		keyButton.Text = "..."
	end)
	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed then
			return
		end
		if listening then
			if input.KeyCode ~= Enum.KeyCode.Unknown then
				currentKey = input.KeyCode
				keyButton.Text = currentKey.Name
				listening = false
				ShowToast(name .. ": " .. currentKey.Name)
			end
			return
		end
		if input.KeyCode == currentKey and callback then
			callback(currentKey)
		end
	end)
	return {
		Get = function()
			return currentKey
		end,
	}
end

local function CreateProgress(parent, name)
	local card = CreateCard(parent, 68, name)
	local nameLabel = Instance.new("TextLabel")
	nameLabel.Size = UDim2.new(1, -100, 0, 20)
	nameLabel.Position = UDim2.new(0, 14, 0, 10)
	nameLabel.BackgroundTransparency = 1
	nameLabel.Font = Enum.Font.GothamBold
	nameLabel.TextSize = 14
	nameLabel.TextColor3 = Themes[Settings.Theme].TextMain
	nameLabel.TextXAlignment = Enum.TextXAlignment.Left
	nameLabel.Text = name
	nameLabel.Parent = card
	table.insert(AllMainLabels, nameLabel)
	local percentLabel = Instance.new("TextLabel")
	percentLabel.Size = UDim2.new(0, 60, 0, 20)
	percentLabel.Position = UDim2.new(1, -74, 0, 10)
	percentLabel.BackgroundTransparency = 1
	percentLabel.Font = Enum.Font.GothamBold
	percentLabel.TextSize = 13
	percentLabel.TextColor3 = Lighten(Settings.Accent, 40)
	percentLabel.TextXAlignment = Enum.TextXAlignment.Right
	percentLabel.Text = "0%"
	percentLabel.Parent = card
	local track = Instance.new("Frame")
	track.Size = UDim2.new(1, -28, 0, 10)
	track.Position = UDim2.new(0, 14, 0, 38)
	track.BackgroundColor3 = Themes[Settings.Theme].Track
	track.BorderSizePixel = 0
	track.Parent = card
	AddCorner(track, 5)
	local fill = Instance.new("Frame")
	fill.Size = UDim2.new(0, 0, 1, 0)
	fill.BackgroundColor3 = Settings.Accent
	fill.BorderSizePixel = 0
	fill.Parent = track
	AddCorner(fill, 5)
	AddGradient(fill, Lighten(Settings.Accent, 40), Settings.Accent, 0)
	table.insert(AccentFills, fill)
	local progress = 0
	return {
		Set = function(value)
			progress = math.clamp(value, 0, 100)
			Tween(fill, { Size = UDim2.new(progress / 100, 0, 1, 0) }, 0.2):Play()
			percentLabel.Text = tostring(progress) .. "%"
		end,
		Get = function()
			return progress
		end,
	}
end

local function CreateStat(parent, name, initialValue, suffix)
	local card = CreateCard(parent, 58, name)
	local nameLabel = Instance.new("TextLabel")
	nameLabel.Size = UDim2.new(1, -100, 0, 20)
	nameLabel.Position = UDim2.new(0, 14, 0, 10)
	nameLabel.BackgroundTransparency = 1
	nameLabel.Font = Enum.Font.GothamBold
	nameLabel.TextSize = 14
	nameLabel.TextColor3 = Themes[Settings.Theme].TextMain
	nameLabel.TextXAlignment = Enum.TextXAlignment.Left
	nameLabel.Text = name
	nameLabel.Parent = card
	table.insert(AllMainLabels, nameLabel)
	local descLabel = Instance.new("TextLabel")
	descLabel.Size = UDim2.new(1, -100, 0, 16)
	descLabel.Position = UDim2.new(0, 14, 0, 32)
	descLabel.BackgroundTransparency = 1
	descLabel.Font = Enum.Font.Gotham
	descLabel.TextSize = 11
	descLabel.TextColor3 = Themes[Settings.Theme].TextSub
	descLabel.TextXAlignment = Enum.TextXAlignment.Left
	descLabel.Text = "Valor en vivo"
	descLabel.Parent = card
	table.insert(AllSubLabels, descLabel)
	local valuePill = Instance.new("Frame")
	valuePill.Size = UDim2.new(0, 72, 0, 30)
	valuePill.Position = UDim2.new(1, -86, 0, 14)
	valuePill.BackgroundColor3 = Settings.Accent
	valuePill.BorderSizePixel = 0
	valuePill.Parent = card
	AddCorner(valuePill, 15)
	AddGradient(valuePill, Lighten(Settings.Accent, 40), Settings.Accent, 45)
	local valueLabel = Instance.new("TextLabel")
	valueLabel.Size = UDim2.new(1, 0, 1, 0)
	valueLabel.BackgroundTransparency = 1
	valueLabel.Font = Enum.Font.GothamBold
	valueLabel.TextSize = 14
	valueLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	valueLabel.TextXAlignment = Enum.TextXAlignment.Center
	valueLabel.Text = tostring(initialValue) .. (suffix or "")
	valueLabel.Parent = valuePill
	return {
		Set = function(value)
			valueLabel.Text = tostring(value) .. (suffix or "")
		end,
	}
end

local tabs = {}
local tabButtons = {}
local activeTab = nil

local function CreateTab(name)
	local scroll = Instance.new("ScrollingFrame")
	scroll.Size = UDim2.new(1, 0, 1, 0)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 3
	scroll.ScrollBarImageColor3 = Settings.Accent
	scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.Visible = false
	scroll.Parent = Content
	local list = Instance.new("UIListLayout")
	list.FillDirection = Enum.FillDirection.Vertical
	list.Padding = UDim.new(0, 10)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = scroll
	AddPadding(scroll, 16, 16, 16, 16)
	local button = Instance.new("TextButton")
	button.Size = UDim2.new(1, -8, 0, 40)
	button.BackgroundColor3 = Color3.fromRGB(28, 28, 38)
	button.BorderSizePixel = 0
	button.Font = Enum.Font.GothamBold
	button.TextSize = 14
	button.TextColor3 = Color3.fromRGB(150, 150, 165)
	button.Text = "  " .. name
	button.TextXAlignment = Enum.TextXAlignment.Left
	button.AutoButtonColor = false
	button.Parent = Sidebar
	AddCorner(button, 11)
	local bar = Instance.new("Frame")
	bar.Size = UDim2.new(0, 3, 0, 20)
	bar.Position = UDim2.new(0, 8, 0, 10)
	bar.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	bar.BorderSizePixel = 0
	bar.Visible = false
	bar.Parent = button
	AddCorner(bar, 2)
	button.MouseButton1Click:Connect(function()
		for tabName, tabScroll in pairs(tabs) do
			tabScroll.Visible = (tabName == name)
		end
		for tabName, tabButton in pairs(tabButtons) do
			local tabBar = tabButton:FindFirstChildOfClass("Frame")
			if tabName == name then
				tabButton.BackgroundColor3 = Settings.Accent
				tabButton.TextColor3 = Color3.fromRGB(255, 255, 255)
				if tabBar then
					tabBar.Visible = true
				end
			else
				tabButton.BackgroundColor3 = Color3.fromRGB(28, 28, 38)
				tabButton.TextColor3 = Color3.fromRGB(150, 150, 165)
				if tabBar then
					tabBar.Visible = false
				end
			end
		end
		activeTab = name
	end)
	tabs[name] = scroll
	tabButtons[name] = button
	return scroll
end

local GeneralTab = CreateTab("General")
local ControlsTab = CreateTab("Controles")
local VisualTab = CreateTab("Visuales")
local SettingsTab = CreateTab("Ajustes")

CreateSection(GeneralTab, "Bienvenida")
CreateParagraph(GeneralTab, "Esta es tu GUI propia v3, con estilo Rayfield Gen2 pero codigo propio: sin Rayfield y sin funciones. Solo la interfaz para probar en Delta y en cualquier executor.")
CreateDivider(GeneralTab)
CreateSection(GeneralTab, "Acciones")
CreateButton(GeneralTab, "Probar notificacion", function()
	ShowToast("La GUI funciona correctamente")
end)
local demoProgress = CreateProgress(GeneralTab, "Progreso de prueba")
CreateButton(GeneralTab, "Animar progreso", function()
	task.spawn(function()
		for i = 0, 100, 5 do
			demoProgress:Set(i)
			task.wait(0.05)
		end
	end)
end)
CreateSection(GeneralTab, "Estado")
local fpsStat = CreateStat(GeneralTab, "FPS", 0, "")
local pingStat = CreateStat(GeneralTab, "Ping", 0, " ms")
CreateButton(GeneralTab, "Minimizar", function()
	Window.Visible = false
	FloatingButton.Visible = true
end)

CreateSection(ControlsTab, "Interruptores")
CreateToggle(ControlsTab, "Ejemplo 1", "Un interruptor de prueba", false, function(value)
	ShowToast("Ejemplo 1: " .. tostring(value))
end)
CreateToggle(ControlsTab, "Ejemplo 2", "Otro interruptor", true, function(value)
	ShowToast("Ejemplo 2: " .. tostring(value))
end)
CreateSection(ControlsTab, "Deslizadores")
CreateSlider(ControlsTab, "Volumen", 0, 100, 50, "%", function(value)
	ShowToast("Volumen: " .. tostring(value) .. "%")
end)
CreateSlider(ControlsTab, "Brillo", 0, 10, 5, "", function(value)
	ShowToast("Brillo: " .. tostring(value))
end)
CreateSection(ControlsTab, "Seleccion")
CreateDropdown(ControlsTab, "Modo", { "Normal", "Rapido", "Lento" }, 1, function(option)
	ShowToast("Modo: " .. option)
end)
CreateInput(ControlsTab, "Nombre", "Escribe aqui y pulsa Enter", function(text)
	ShowToast("Texto: " .. text)
end)
CreateKeybind(ControlsTab, "Tecla de accion", Enum.KeyCode.E, function(key)
	ShowToast("Tecla pulsada: " .. key.Name)
end)

CreateSection(VisualTab, "Apariencia")
CreateParagraph(VisualTab, "Cambia el tema y el color de acento. Todo se actualiza al instante.")
CreateDropdown(VisualTab, "Tema", { "Default", "Cobalt", "Ember", "Amethyst", "Frost", "Rose" }, 1, function(option)
	ApplyTheme(option)
	ShowToast("Tema: " .. option)
end)
CreateColorPicker(VisualTab, "Color de acento", Settings.Accent, function(color)
	ApplyAccent(color)
	ShowToast("Color de acento actualizado")
end)
CreateToggle(VisualTab, "Animaciones", "Activa las animaciones suaves", true, function(value)
	Settings.Animations = value
	ShowToast("Animaciones: " .. tostring(value))
end)
CreateSlider(VisualTab, "Opacidad", 50, 100, 100, "%", function(value)
	Settings.Opacity = value
	Window.BackgroundTransparency = (100 - value) / 200
	ShowToast("Opacidad: " .. tostring(value) .. "%")
end)

CreateSection(SettingsTab, "Ajustes")
CreateParagraph(SettingsTab, "Arrastra la ventana desde la barra superior. En movil usa el boton VVV flotante para volver a abrirla. La tecla K tambien la oculta y la muestra.")
CreateDivider(SettingsTab)
CreateButton(SettingsTab, "Guardar ajustes", function()
	ShowToast("Ajustes guardados (demo)")
end)
CreateButton(SettingsTab, "Restablecer", function()
	ApplyTheme("Default")
	ApplyAccent(AccentPalette[1])
	ShowToast("Ajustes restablecidos")
end)
CreateButton(SettingsTab, "Cerrar GUI", function()
	getgenv().VVV_GUI_LOADED = nil
	Tween(WindowScale, { Scale = 0.95 }, 0.15):Play()
	task.wait(0.2)
	ScreenGui:Destroy()
end)

tabButtons["General"].BackgroundColor3 = Settings.Accent
tabButtons["General"].TextColor3 = Color3.fromRGB(255, 255, 255)
tabButtons["General"]:FindFirstChildOfClass("Frame").Visible = true
tabs["General"].Visible = true
activeTab = "General"

SearchBox:GetPropertyChangedSignal("Text"):Connect(function()
	local query = string.lower(SearchBox.Text)
	if not activeTab or not tabs[activeTab] then
		return
	end
	for _, child in ipairs(tabs[activeTab]:GetChildren()) do
		if child:IsA("Frame") and child:GetAttribute("SearchName") then
			local searchName = child:GetAttribute("SearchName")
			if query == "" or string.find(searchName, query, 1, true) then
				child.Visible = true
			else
				child.Visible = false
			end
		end
	end
end)

MakeDraggable(Topbar, Window)
MakeDraggable(FloatingButton, FloatingButton)

MinimizeButton.MouseButton1Click:Connect(function()
	Window.Visible = false
	FloatingButton.Visible = true
end)

FloatingButton.MouseButton1Click:Connect(function()
	FloatingButton.Visible = false
	Window.Visible = true
	WindowScale.Scale = 0.95
	Tween(WindowScale, { Scale = 1 }, 0.2):Play()
end)

CloseButton.MouseButton1Click:Connect(function()
	getgenv().VVV_GUI_LOADED = nil
	Tween(WindowScale, { Scale = 0.95 }, 0.15):Play()
	task.wait(0.2)
	ScreenGui:Destroy()
end)

UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if gameProcessed then
		return
	end
	if input.KeyCode == Settings.ToggleKey then
		Window.Visible = not Window.Visible
		FloatingButton.Visible = not Window.Visible
		if Window.Visible then
			WindowScale.Scale = 0.95
			Tween(WindowScale, { Scale = 1 }, 0.2):Play()
		end
	end
end)

local frameCount = 0
local lastFpsTime = os.clock()
RunService.RenderStepped:Connect(function()
	frameCount = frameCount + 1
	local now = os.clock()
	if now - lastFpsTime >= 0.5 then
		local fps = math.floor(frameCount / (now - lastFpsTime) + 0.5)
		fpsStat:Set(fps)
		frameCount = 0
		lastFpsTime = now
		pcall(function()
			local stats = game:GetService("Stats")
			local ping = stats.Network.ServerStatsItem["Data Ping"]:GetValue()
			pingStat:Set(math.floor(ping + 0.5))
		end)
	end
end)

ShowToast("VVV GUI v3 estilo Gen2 cargada")
