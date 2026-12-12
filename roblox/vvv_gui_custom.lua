-- VVV | GUI propia v4.1 (sin dependencias externas)
-- Interfaz propia estilo Rayfield Gen2: sombras, gradientes, animaciones suaves,
-- selector de pestanas animado, popup modal, temas en vivo.
-- Incluye ESP + Hitbox Expander integrados (pestanas ESP y Hitbox). Codigo 100% propio.
-- Loadstring:
-- loadstring(game:HttpGet("https://raw.githubusercontent.com/maneulgonzalez1012-cyber/vvv/arena/13c29f42-vvv/roblox/vvv_gui.lua"))()

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local LocalPlayer = Players.LocalPlayer

-- Temas estilo Rayfield Gen2: Default, Cobalt, Ember, Amethyst, Frost, Rose.
local Themes = {
	Default = {
		Window = Color3.fromRGB(18, 18, 22),
		Topbar = Color3.fromRGB(24, 24, 32),
		Sidebar = Color3.fromRGB(20, 20, 28),
		Card = Color3.fromRGB(28, 28, 38),
		CardTop = Color3.fromRGB(34, 34, 46),
		Field = Color3.fromRGB(16, 16, 22),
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
		CardTop = Color3.fromRGB(24, 38, 66),
		Field = Color3.fromRGB(9, 15, 28),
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
		CardTop = Color3.fromRGB(62, 42, 28),
		Field = Color3.fromRGB(24, 15, 10),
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
		CardTop = Color3.fromRGB(38, 28, 60),
		Field = Color3.fromRGB(15, 11, 24),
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
		CardTop = Color3.fromRGB(26, 46, 62),
		Field = Color3.fromRGB(10, 18, 25),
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
		CardTop = Color3.fromRGB(60, 30, 48),
		Field = Color3.fromRGB(24, 11, 18),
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

if getgenv().VVV_GUI_LOADED then
	warn("[VVV] GUI ya esta cargada.")
	return
end
getgenv().VVV_GUI_LOADED = true

local AllCards = {}
local CardGradients = {}
local AllMainLabels = {}
local AllSubLabels = {}
local AllTracks = {}
local AllFields = {}
local AllGlowStrokes = {}
local AccentGradients = {}
local AllDropdownOptions = {}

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
	obj.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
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
	local duration = time or 0.15
	if not Settings.Animations then
		duration = 0.01
	end
	local info = TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	return TweenService:Create(obj, info, props)
end

local function TweenBack(obj, props, time)
	local duration = time or 0.25
	if not Settings.Animations then
		duration = 0.01
	end
	local info = TweenInfo.new(duration, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	return TweenService:Create(obj, info, props)
end

local function Lighten(color, amount)
	return Color3.fromRGB(
		math.clamp(math.floor(color.R * 255) + amount, 0, 255),
		math.clamp(math.floor(color.G * 255) + amount, 0, 255),
		math.clamp(math.floor(color.B * 255) + amount, 0, 255)
	)
end

local function Darken(color, amount)
	return Lighten(color, -amount)
end

local function MakeDraggable(handle, target)
	local dragging = false
	local dragStart = Vector2.new()
	local frameStart = Vector2.new()
	local moved = false
	handle.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			moved = false
			dragStart = Vector2.new(input.Position.X, input.Position.Y)
			frameStart = target.Position
			input.Changed:Connect(function()
				if input.UserInputState == Enum.UserInputState.End then
					dragging = false
					target:SetAttribute("JustDragged", moved)
				end
			end)
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			local delta = Vector2.new(input.Position.X, input.Position.Y) - dragStart
			if math.abs(delta.X) > 4 or math.abs(delta.Y) > 4 then
				moved = true
			end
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

-- Sombra suave detras de la ventana (dos capas simulando desenfoque).
local function MakeShadowLayer(inset, transparency, radius)
	local layer = Instance.new("Frame")
	layer.AnchorPoint = Vector2.new(0.5, 0.5)
	layer.Position = UDim2.new(0.5, 0, 0.5, inset)
	layer.Size = UDim2.new(1, 40 + inset * 2, 1, 40 + inset * 2)
	layer.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	layer.BackgroundTransparency = transparency
	layer.BorderSizePixel = 0
	layer.ZIndex = 0
	layer.Parent = ScreenGui
	AddCorner(layer, radius)
	local scale = Instance.new("UIScale")
	scale.Parent = layer
	return layer
end

local ShadowOuter = MakeShadowLayer(14, 0.82, 34)
local ShadowInner = MakeShadowLayer(7, 0.66, 26)

local Window = Instance.new("Frame")
Window.Name = "Window"
Window.AnchorPoint = Vector2.new(0.5, 0.5)
Window.Position = UDim2.new(0.5, 0, 0.5, 0)
Window.Size = UDim2.new(0.88, 0, 0.78, 0)
Window.BackgroundColor3 = Themes.Default.Window
Window.BorderSizePixel = 0
Window.ClipsDescendants = true
Window.ZIndex = 1
Window.Parent = ScreenGui
AddCorner(Window, 16)
AddStroke(Window, Themes.Default.Stroke, 1, 0.55)

-- Gradiente vivo de fondo (como el LiveAnimation de Gen2).
local WindowGradient = Instance.new("UIGradient")
WindowGradient.Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Lighten(Themes.Default.Window, 10)),
	ColorSequenceKeypoint.new(1, Darken(Themes.Default.Window, 6)),
})
WindowGradient.Rotation = 35
WindowGradient.Parent = Window

local SizeConstraint = Instance.new("UISizeConstraint")
SizeConstraint.MinSize = Vector2.new(460, 350)
SizeConstraint.MaxSize = Vector2.new(760, 540)
SizeConstraint.Parent = Window

local WindowScale = Instance.new("UIScale")
WindowScale.Scale = 0.94
WindowScale.Parent = Window

-- Barra superior.
local Topbar = Instance.new("Frame")
Topbar.Name = "Topbar"
Topbar.Size = UDim2.new(1, 0, 0, 56)
Topbar.BackgroundColor3 = Themes.Default.Topbar
Topbar.BorderSizePixel = 0
Topbar.ZIndex = 2
Topbar.Parent = Window

local TopbarGradient = Instance.new("UIGradient")
TopbarGradient.Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Lighten(Themes.Default.Topbar, 6)),
	ColorSequenceKeypoint.new(1, Themes.Default.Topbar),
})
TopbarGradient.Rotation = 90
TopbarGradient.Parent = Topbar

local AccentDot = Instance.new("Frame")
AccentDot.Size = UDim2.new(0, 14, 0, 14)
AccentDot.Position = UDim2.new(0, 18, 0, 21)
AccentDot.BorderSizePixel = 0
AccentDot.ZIndex = 3
AccentDot.Parent = Topbar
AddCorner(AccentDot, 7)
AddGradient(AccentDot, Lighten(Settings.Accent, 50), Settings.Accent, 45)
local AccentDotGlow = AddStroke(AccentDot, Settings.Accent, 3, 0.75)
table.insert(AllGlowStrokes, AccentDotGlow)

local TitleLabel = Instance.new("TextLabel")
TitleLabel.Size = UDim2.new(0, 260, 0, 24)
TitleLabel.Position = UDim2.new(0, 40, 0, 6)
TitleLabel.BackgroundTransparency = 1
TitleLabel.Font = Enum.Font.GothamBlack
TitleLabel.TextSize = 18
TitleLabel.TextColor3 = Themes.Default.TextMain
TitleLabel.TextXAlignment = Enum.TextXAlignment.Left
TitleLabel.Text = "VVV  INTERFACE"
TitleLabel.ZIndex = 3
TitleLabel.Parent = Topbar
table.insert(AllMainLabels, TitleLabel)

local SubtitleLabel = Instance.new("TextLabel")
SubtitleLabel.Size = UDim2.new(0, 260, 0, 14)
SubtitleLabel.Position = UDim2.new(0, 40, 0, 31)
SubtitleLabel.BackgroundTransparency = 1
SubtitleLabel.Font = Enum.Font.Gotham
SubtitleLabel.TextSize = 11
SubtitleLabel.TextColor3 = Themes.Default.TextSub
SubtitleLabel.TextXAlignment = Enum.TextXAlignment.Left
SubtitleLabel.Text = "Estilo Rayfield Gen2  ·  interfaz propia"
SubtitleLabel.ZIndex = 3
SubtitleLabel.Parent = Topbar
table.insert(AllSubLabels, SubtitleLabel)

local VersionTag = Instance.new("Frame")
VersionTag.Size = UDim2.new(0, 46, 0, 20)
VersionTag.Position = UDim2.new(0, 212, 0, 18)
VersionTag.BorderSizePixel = 0
VersionTag.ZIndex = 3
VersionTag.Parent = Topbar
AddCorner(VersionTag, 10)
AddGradient(VersionTag, Lighten(Settings.Accent, 50), Settings.Accent, 45)
local VersionLabel = Instance.new("TextLabel")
VersionLabel.Size = UDim2.new(1, 0, 1, 0)
VersionLabel.BackgroundTransparency = 1
VersionLabel.Font = Enum.Font.GothamBold
VersionLabel.TextSize = 10
VersionLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
VersionLabel.Text = "v4.1"
VersionLabel.ZIndex = 4
VersionLabel.Parent = VersionTag

local function MakeWindowButton(text, x, hoverColor)
	local button = Instance.new("TextButton")
	button.Size = UDim2.new(0, 36, 0, 36)
	button.Position = UDim2.new(1, x, 0, 10)
	button.BackgroundColor3 = Themes.Default.Field
	button.BorderSizePixel = 0
	button.Font = Enum.Font.GothamBold
	button.TextSize = 14
	button.TextColor3 = Themes.Default.TextSub
	button.Text = text
	button.AutoButtonColor = false
	button.ZIndex = 3
	button.Parent = Topbar
	AddCorner(button, 11)
	AddStroke(button, Themes.Default.Stroke, 1, 0.6)
	local baseColor = Themes.Default.Field
	button.MouseEnter:Connect(function()
		Tween(button, { BackgroundColor3 = hoverColor, TextColor3 = Color3.fromRGB(255, 255, 255) }, 0.12):Play()
	end)
	button.MouseLeave:Connect(function()
		Tween(button, { BackgroundColor3 = baseColor, TextColor3 = Themes.Default.TextSub }, 0.12):Play()
	end)
	return button
end

local MinimizeButton = MakeWindowButton("–", -86, Color3.fromRGB(60, 60, 80))
local CloseButton = MakeWindowButton("✕", -42, Color3.fromRGB(185, 55, 65))

-- Sidebar con pestanas estilo pildora + selector animado.
local Sidebar = Instance.new("Frame")
Sidebar.Name = "Sidebar"
Sidebar.Position = UDim2.new(0, 0, 0, 56)
Sidebar.Size = UDim2.new(0, 190, 1, -56)
Sidebar.BackgroundColor3 = Themes.Default.Sidebar
Sidebar.BorderSizePixel = 0
Sidebar.ZIndex = 2
Sidebar.Parent = Window

local SidebarGradient = Instance.new("UIGradient")
SidebarGradient.Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Lighten(Themes.Default.Sidebar, 5)),
	ColorSequenceKeypoint.new(1, Themes.Default.Sidebar),
})
SidebarGradient.Rotation = 90
SidebarGradient.Parent = Sidebar

local SearchBox = Instance.new("TextBox")
SearchBox.Size = UDim2.new(1, -24, 0, 44)
SearchBox.Position = UDim2.new(0, 12, 0, 12)
SearchBox.BackgroundColor3 = Themes.Default.Field
SearchBox.BorderSizePixel = 0
SearchBox.Font = Enum.Font.Gotham
SearchBox.TextSize = 13
SearchBox.TextColor3 = Themes.Default.TextMain
SearchBox.PlaceholderText = "Buscar..."
SearchBox.PlaceholderColor3 = Themes.Default.TextSub
SearchBox.Text = ""
SearchBox.ClearTextOnFocus = false
SearchBox.TextXAlignment = Enum.TextXAlignment.Left
SearchBox.ZIndex = 3
SearchBox.Parent = Sidebar
AddCorner(SearchBox, 11)
AddStroke(SearchBox, Themes.Default.Stroke, 1, 0.6)
AddPadding(SearchBox, 14, 0, 10, 0)
table.insert(AllFields, SearchBox)

local Content = Instance.new("Frame")
Content.Name = "Content"
Content.Position = UDim2.new(0, 190, 0, 56)
Content.Size = UDim2.new(1, -190, 1, -56)
Content.BackgroundTransparency = 1
Content.ZIndex = 2
Content.Parent = Window

-- Boton flotante para volver a abrir la GUI.
local FloatingButton = Instance.new("TextButton")
FloatingButton.Name = "FloatingButton"
FloatingButton.AnchorPoint = Vector2.new(0.5, 0.5)
FloatingButton.Position = UDim2.new(0.5, 0, 0.5, 0)
FloatingButton.Size = UDim2.new(0, 66, 0, 66)
FloatingButton.BorderSizePixel = 0
FloatingButton.Font = Enum.Font.GothamBlack
FloatingButton.TextSize = 17
FloatingButton.TextColor3 = Color3.fromRGB(255, 255, 255)
FloatingButton.Text = "VVV"
FloatingButton.Visible = false
FloatingButton.ZIndex = 5
FloatingButton.Parent = ScreenGui
AddCorner(FloatingButton, 20)
AddGradient(FloatingButton, Lighten(Settings.Accent, 50), Settings.Accent, 45)
AddStroke(FloatingButton, Color3.fromRGB(255, 255, 255), 1.5, 0.75)
local FloatingScale = Instance.new("UIScale")
FloatingScale.Parent = FloatingButton
task.spawn(function()
	while FloatingButton.Parent do
		Tween(FloatingButton, { Rotation = 2 }, 0.9):Play()
		task.wait(1)
		Tween(FloatingButton, { Rotation = -2 }, 0.9):Play()
		task.wait(1)
	end
end)

-- Toast inferior.
local Toast = Instance.new("Frame")
Toast.Name = "Toast"
Toast.AnchorPoint = Vector2.new(0.5, 1)
Toast.Position = UDim2.new(0.5, 0, 1, -24)
Toast.Size = UDim2.new(0, 300, 0, 48)
Toast.BackgroundColor3 = Themes.Default.Card
Toast.BorderSizePixel = 0
Toast.Visible = false
Toast.ZIndex = 8
Toast.Parent = ScreenGui
AddCorner(Toast, 14)
AddStroke(Toast, Themes.Default.Stroke, 1, 0.5)

local ToastBar = Instance.new("Frame")
ToastBar.Size = UDim2.new(0, 4, 1, -20)
ToastBar.Position = UDim2.new(0, 10, 0, 10)
ToastBar.BorderSizePixel = 0
ToastBar.ZIndex = 9
ToastBar.Parent = Toast
AddCorner(ToastBar, 2)
AddGradient(ToastBar, Lighten(Settings.Accent, 50), Settings.Accent, 90)

local ToastLabel = Instance.new("TextLabel")
ToastLabel.Size = UDim2.new(1, -40, 1, 0)
ToastLabel.Position = UDim2.new(0, 26, 0, 0)
ToastLabel.BackgroundTransparency = 1
ToastLabel.Font = Enum.Font.Gotham
ToastLabel.TextSize = 13
ToastLabel.TextColor3 = Themes.Default.TextMain
ToastLabel.TextXAlignment = Enum.TextXAlignment.Left
ToastLabel.TextYAlignment = Enum.TextYAlignment.Center
ToastLabel.TextWrapped = true
ToastLabel.Text = ""
ToastLabel.ZIndex = 9
ToastLabel.Parent = Toast
table.insert(AllMainLabels, ToastLabel)

local toastVisible = false
local function ShowToast(text)
	ToastLabel.Text = text
	toastVisible = true
	Toast.Visible = true
	Toast.BackgroundTransparency = 1
	ToastLabel.TextTransparency = 1
	ToastBar.BackgroundTransparency = 1
	Tween(Toast, { BackgroundTransparency = 0 }, 0.18):Play()
	Tween(ToastLabel, { TextTransparency = 0 }, 0.22):Play()
	Tween(ToastBar, { BackgroundTransparency = 0 }, 0.22):Play()
	task.delay(2.4, function()
		if not toastVisible then
			return
		end
		Tween(Toast, { BackgroundTransparency = 1 }, 0.25):Play()
		Tween(ToastLabel, { TextTransparency = 1 }, 0.25):Play()
		Tween(ToastBar, { BackgroundTransparency = 1 }, 0.25):Play()
		task.wait(0.3)
		toastVisible = false
		Toast.Visible = false
	end)
end

-- Popup modal estilo Gen2 (para confirmaciones y avisos).
local PopupOverlay = Instance.new("Frame")
PopupOverlay.Name = "PopupOverlay"
PopupOverlay.Size = UDim2.new(1, 0, 1, 0)
PopupOverlay.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
PopupOverlay.BackgroundTransparency = 1
PopupOverlay.BorderSizePixel = 0
PopupOverlay.Visible = false
PopupOverlay.ZIndex = 10
PopupOverlay.Parent = ScreenGui

local PopupCard = Instance.new("Frame")
PopupCard.AnchorPoint = Vector2.new(0.5, 0.5)
PopupCard.Position = UDim2.new(0.5, 0, 0.5, 0)
PopupCard.Size = UDim2.new(0, 360, 0, 210)
PopupCard.BackgroundColor3 = Themes.Default.Card
PopupCard.BorderSizePixel = 0
PopupCard.ZIndex = 11
PopupCard.Parent = PopupOverlay
AddCorner(PopupCard, 16)
AddStroke(PopupCard, Themes.Default.Stroke, 1, 0.5)

local PopupCardGradient = Instance.new("UIGradient")
PopupCardGradient.Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Themes.Default.CardTop),
	ColorSequenceKeypoint.new(1, Themes.Default.Card),
})
PopupCardGradient.Rotation = 90
PopupCardGradient.Parent = PopupCard

local PopupTitle = Instance.new("TextLabel")
PopupTitle.Size = UDim2.new(1, -40, 0, 26)
PopupTitle.Position = UDim2.new(0, 20, 0, 20)
PopupTitle.BackgroundTransparency = 1
PopupTitle.Font = Enum.Font.GothamBlack
PopupTitle.TextSize = 17
PopupTitle.TextColor3 = Themes.Default.TextMain
PopupTitle.TextXAlignment = Enum.TextXAlignment.Left
PopupTitle.Text = "Titulo"
PopupTitle.ZIndex = 12
PopupTitle.Parent = PopupCard
table.insert(AllMainLabels, PopupTitle)

local PopupMessage = Instance.new("TextLabel")
PopupMessage.Size = UDim2.new(1, -40, 0, 60)
PopupMessage.Position = UDim2.new(0, 20, 0, 54)
PopupMessage.BackgroundTransparency = 1
PopupMessage.Font = Enum.Font.Gotham
PopupMessage.TextSize = 13
PopupMessage.TextColor3 = Themes.Default.TextSub
PopupMessage.TextXAlignment = Enum.TextXAlignment.Left
PopupMessage.TextYAlignment = Enum.TextYAlignment.Top
PopupMessage.TextWrapped = true
PopupMessage.Text = "Mensaje"
PopupMessage.ZIndex = 12
PopupMessage.Parent = PopupCard
table.insert(AllSubLabels, PopupMessage)

local popupConfirmCallback = nil

local function MakePopupButton(text, x, primary)
	local button = Instance.new("TextButton")
	button.Size = UDim2.new(0.5, -26, 0, 42)
	button.Position = UDim2.new(x, 0, 1, -60)
	button.BorderSizePixel = 0
	button.Font = Enum.Font.GothamBold
	button.TextSize = 14
	button.TextColor3 = primary and Color3.fromRGB(255, 255, 255) or Themes.Default.TextMain
	button.Text = text
	button.AutoButtonColor = false
	button.ZIndex = 12
	button.Parent = PopupCard
	AddCorner(button, 12)
	if primary then
		AddGradient(button, Lighten(Settings.Accent, 50), Settings.Accent, 45)
	else
		button.BackgroundColor3 = Themes.Default.Field
		AddStroke(button, Themes.Default.Stroke, 1, 0.55)
	end
	local scale = Instance.new("UIScale")
	scale.Parent = button
	button.MouseEnter:Connect(function()
		Tween(scale, { Scale = 1.04 }, 0.1):Play()
	end)
	button.MouseLeave:Connect(function()
		Tween(scale, { Scale = 1 }, 0.1):Play()
	end)
	button.MouseButton1Down:Connect(function()
		Tween(scale, { Scale = 0.96 }, 0.07):Play()
	end)
	button.MouseButton1Up:Connect(function()
		Tween(scale, { Scale = 1.02 }, 0.1):Play()
	end)
	return button
end

local PopupCancel = MakePopupButton("Cancelar", 0.02, false)
local PopupConfirm = MakePopupButton("Aceptar", 0.51, true)

local function HidePopup()
	Tween(PopupCard, { BackgroundTransparency = 1 }, 0.16):Play()
	Tween(PopupOverlay, { BackgroundTransparency = 1 }, 0.2):Play()
	task.wait(0.22)
	PopupOverlay.Visible = false
	PopupCard.BackgroundTransparency = 0
end

local function ShowPopup(title, message, confirmText, onConfirm)
	PopupTitle.Text = title
	PopupMessage.Text = message
	PopupConfirm.Text = confirmText or "Aceptar"
	popupConfirmCallback = onConfirm
	PopupOverlay.Visible = true
	PopupOverlay.BackgroundTransparency = 1
	PopupCard.BackgroundTransparency = 0
	PopupCard.Size = UDim2.new(0, 340, 0, 196)
	Tween(PopupOverlay, { BackgroundTransparency = 0.55 }, 0.2):Play()
	TweenBack(PopupCard, { Size = UDim2.new(0, 360, 0, 210) }, 0.28):Play()
end

PopupCancel.MouseButton1Click:Connect(function()
 HidePopup()
end)
PopupConfirm.MouseButton1Click:Connect(function()
 HidePopup()
	if popupConfirmCallback then
		popupConfirmCallback()
	end
end)
PopupOverlay.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		local pos = Vector2.new(input.Position.X, input.Position.Y)
		local cardPos = PopupCard.AbsolutePosition
		local cardSize = PopupCard.AbsoluteSize
		local inside = pos.X >= cardPos.X and pos.X <= cardPos.X + cardSize.X
			and pos.Y >= cardPos.Y and pos.Y <= cardPos.Y + cardSize.Y
		if not inside then
			HidePopup()
		end
	end
end)

-- Aplicar tema y acento en vivo.
local function ApplyTheme(themeName)
	local theme = Themes[themeName]
	if not theme then
		return
	end
	Settings.Theme = themeName
	Window.BackgroundColor3 = theme.Window
	WindowGradient.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Lighten(theme.Window, 10)),
		ColorSequenceKeypoint.new(1, Darken(theme.Window, 6)),
	})
	Topbar.BackgroundColor3 = theme.Topbar
	TopbarGradient.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Lighten(theme.Topbar, 6)),
		ColorSequenceKeypoint.new(1, theme.Topbar),
	})
	Sidebar.BackgroundColor3 = theme.Sidebar
	SidebarGradient.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Lighten(theme.Sidebar, 5)),
		ColorSequenceKeypoint.new(1, theme.Sidebar),
	})
	PopupCard.BackgroundColor3 = theme.Card
	PopupCardGradient.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, theme.CardTop),
		ColorSequenceKeypoint.new(1, theme.Card),
	})
	for _, card in ipairs(AllCards) do
		card.BackgroundColor3 = theme.Card
	end
	for _, entry in ipairs(CardGradients) do
		entry.gradient.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, theme.CardTop),
			ColorSequenceKeypoint.new(1, theme.Card),
		})
	end
	for _, label in ipairs(AllMainLabels) do
		label.TextColor3 = theme.TextMain
	end
	for _, label in ipairs(AllSubLabels) do
		label.TextColor3 = theme.TextSub
	end
	for _, track in ipairs(AllTracks) do
		if not track:GetAttribute("On") then
			track.BackgroundColor3 = theme.Track
		end
	end
	for _, field in ipairs(AllFields) do
		field.BackgroundColor3 = theme.Field
	end
	for _, option in ipairs(AllDropdownOptions) do
		if option:GetAttribute("Selected") then
			option.BackgroundColor3 = Settings.Accent
		else
			option.BackgroundColor3 = theme.Field
		end
	end
end

local function ApplyAccent(color)
	Settings.Accent = color
	for _, gradient in ipairs(AccentGradients) do
		gradient.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Lighten(color, 50)),
			ColorSequenceKeypoint.new(1, color),
		})
	end
	for _, stroke in ipairs(AllGlowStrokes) do
		stroke.Color = color
	end
	for _, option in ipairs(AllDropdownOptions) do
		if option:GetAttribute("Selected") then
			option.BackgroundColor3 = color
		end
	end
	for _, track in ipairs(AllTracks) do
		if track:GetAttribute("On") then
			track.BackgroundColor3 = color
		end
	end
end

-- Constructores de secciones.
local function CreateCard(parent, height, searchName)
	local card = Instance.new("Frame")
	card.Size = UDim2.new(1, 0, 0, height)
	card.BackgroundColor3 = Themes[Settings.Theme].Card
	card.BorderSizePixel = 0
	card.ZIndex = 3
	card.Parent = parent
	AddCorner(card, 14)
	local stroke = AddStroke(card, Themes[Settings.Theme].Stroke, 1, 0.75)
	local gradient = Instance.new("UIGradient")
	gradient.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Themes[Settings.Theme].CardTop),
		ColorSequenceKeypoint.new(1, Themes[Settings.Theme].Card),
	})
	gradient.Rotation = 90
	gradient.Parent = card
	table.insert(CardGradients, { gradient = gradient })
	card:SetAttribute("SearchName", string.lower(searchName or ""))
	table.insert(AllCards, card)
	card.MouseEnter:Connect(function()
		Tween(stroke, { Transparency = 0.3 }, 0.15):Play()
	end)
	card.MouseLeave:Connect(function()
		Tween(stroke, { Transparency = 0.75 }, 0.15):Play()
	end)
	return card
end

local function CreateSection(parent, text)
	local section = Instance.new("Frame")
	section.Size = UDim2.new(1, 0, 0, 28)
	section.BackgroundTransparency = 1
	section.ZIndex = 3
	section.Parent = parent
	local marker = Instance.new("Frame")
	marker.Size = UDim2.new(0, 10, 0, 10)
	marker.Position = UDim2.new(0, 2, 0, 9)
	marker.BorderSizePixel = 0
	marker.ZIndex = 4
	marker.Parent = section
	AddCorner(marker, 3)
	AddGradient(marker, Lighten(Settings.Accent, 50), Settings.Accent, 45)
	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, -30, 1, 0)
	label.Position = UDim2.new(0, 20, 0, 0)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextSize = 12
	label.TextColor3 = Lighten(Settings.Accent, 45)
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Text = string.upper(text)
	label.ZIndex = 4
	label.Parent = section
	table.insert(AllMainLabels, label)
	return section
end

local function CreateParagraph(parent, text)
	local paragraph = Instance.new("TextLabel")
	paragraph.Size = UDim2.new(1, 0, 0, 44)
	paragraph.BackgroundTransparency = 1
	paragraph.Font = Enum.Font.Gotham
	paragraph.TextSize = 12.5
	paragraph.TextColor3 = Themes[Settings.Theme].TextSub
	paragraph.TextXAlignment = Enum.TextXAlignment.Left
	paragraph.TextYAlignment = Enum.TextYAlignment.Top
	paragraph.TextWrapped = true
	paragraph.Text = text
	paragraph.ZIndex = 3
	paragraph.Parent = parent
	table.insert(AllSubLabels, paragraph)
	return paragraph
end

local function CreateDivider(parent)
	local holder = Instance.new("Frame")
	holder.Size = UDim2.new(1, 0, 0, 9)
	holder.BackgroundTransparency = 1
	holder.ZIndex = 3
	holder.Parent = parent
	local line = Instance.new("Frame")
	line.Size = UDim2.new(1, 0, 0, 1)
	line.Position = UDim2.new(0, 0, 0, 4)
	line.BackgroundColor3 = Themes[Settings.Theme].Stroke
	line.BackgroundTransparency = 0.55
	line.BorderSizePixel = 0
	line.ZIndex = 3
	line.Parent = holder
	return holder
end

local function CreateToggle(parent, name, description, defaultValue, callback)
	local card = CreateCard(parent, 62, name .. " " .. description)
	local nameLabel = Instance.new("TextLabel")
	nameLabel.Size = UDim2.new(1, -90, 0, 20)
	nameLabel.Position = UDim2.new(0, 16, 0, 11)
	nameLabel.BackgroundTransparency = 1
	nameLabel.Font = Enum.Font.GothamBold
	nameLabel.TextSize = 14
	nameLabel.TextColor3 = Themes[Settings.Theme].TextMain
	nameLabel.TextXAlignment = Enum.TextXAlignment.Left
	nameLabel.Text = name
	nameLabel.ZIndex = 4
	nameLabel.Parent = card
	table.insert(AllMainLabels, nameLabel)
	local descLabel = Instance.new("TextLabel")
	descLabel.Size = UDim2.new(1, -90, 0, 16)
	descLabel.Position = UDim2.new(0, 16, 0, 34)
	descLabel.BackgroundTransparency = 1
	descLabel.Font = Enum.Font.Gotham
	descLabel.TextSize = 11
	descLabel.TextColor3 = Themes[Settings.Theme].TextSub
	descLabel.TextXAlignment = Enum.TextXAlignment.Left
	descLabel.Text = description
	descLabel.ZIndex = 4
	descLabel.Parent = card
	table.insert(AllSubLabels, descLabel)
	local track = Instance.new("TextButton")
	track.Size = UDim2.new(0, 50, 0, 28)
	track.Position = UDim2.new(1, -66, 0, 17)
	track.BackgroundColor3 = Themes[Settings.Theme].Track
	track.BorderSizePixel = 0
	track.Text = ""
	track.AutoButtonColor = false
	track.ZIndex = 4
	track.Parent = card
	AddCorner(track, 14)
	table.insert(AllTracks, track)
	local glow = AddStroke(track, Settings.Accent, 3, 0.85)
	glow.Transparency = 1
	table.insert(AllGlowStrokes, glow)
	local knob = Instance.new("Frame")
	knob.Size = UDim2.new(0, 22, 0, 22)
	knob.Position = UDim2.new(0, 3, 0, 3)
	knob.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	knob.BorderSizePixel = 0
	knob.ZIndex = 5
	knob.Parent = track
	AddCorner(knob, 11)
	AddStroke(knob, Color3.fromRGB(0, 0, 0), 1, 0.85)
	local state = defaultValue
	local function Refresh()
		track:SetAttribute("On", state)
		if state then
			Tween(track, { BackgroundColor3 = Settings.Accent }, 0.18):Play()
			Tween(knob, { Position = UDim2.new(0, 25, 0, 3) }, 0.2):Play()
			Tween(glow, { Transparency = 0.75 }, 0.2):Play()
		else
			Tween(track, { BackgroundColor3 = Themes[Settings.Theme].Track }, 0.18):Play()
			Tween(knob, { Position = UDim2.new(0, 3, 0, 3) }, 0.2):Play()
			Tween(glow, { Transparency = 1 }, 0.2):Play()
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
	local card = CreateCard(parent, 80, name)
	local nameLabel = Instance.new("TextLabel")
	nameLabel.Size = UDim2.new(1, -110, 0, 20)
	nameLabel.Position = UDim2.new(0, 16, 0, 11)
	nameLabel.BackgroundTransparency = 1
	nameLabel.Font = Enum.Font.GothamBold
	nameLabel.TextSize = 14
	nameLabel.TextColor3 = Themes[Settings.Theme].TextMain
	nameLabel.TextXAlignment = Enum.TextXAlignment.Left
	nameLabel.Text = name
	nameLabel.ZIndex = 4
	nameLabel.Parent = card
	table.insert(AllMainLabels, nameLabel)
	local minLabel = Instance.new("TextLabel")
	minLabel.Size = UDim2.new(0, 34, 0, 14)
	minLabel.Position = UDim2.new(0, 16, 0, 58)
	minLabel.BackgroundTransparency = 1
	minLabel.Font = Enum.Font.Gotham
	minLabel.TextSize = 10
	minLabel.TextColor3 = Themes[Settings.Theme].TextSub
	minLabel.TextXAlignment = Enum.TextXAlignment.Left
	minLabel.Text = tostring(minValue)
	minLabel.ZIndex = 4
	minLabel.Parent = card
	table.insert(AllSubLabels, minLabel)
	local maxLabel = Instance.new("TextLabel")
	maxLabel.Size = UDim2.new(0, 34, 0, 14)
	maxLabel.Position = UDim2.new(1, -50, 0, 58)
	maxLabel.BackgroundTransparency = 1
	maxLabel.Font = Enum.Font.Gotham
	maxLabel.TextSize = 10
	maxLabel.TextColor3 = Themes[Settings.Theme].TextSub
	maxLabel.TextXAlignment = Enum.TextXAlignment.Right
	maxLabel.Text = tostring(maxValue)
	maxLabel.ZIndex = 4
	maxLabel.Parent = card
	table.insert(AllSubLabels, maxLabel)
	local valuePill = Instance.new("Frame")
	valuePill.Size = UDim2.new(0, 70, 0, 26)
	valuePill.Position = UDim2.new(1, -86, 0, 9)
	valuePill.BorderSizePixel = 0
	valuePill.ZIndex = 4
	valuePill.Parent = card
	AddCorner(valuePill, 13)
	AddGradient(valuePill, Lighten(Settings.Accent, 50), Settings.Accent, 45)
	local valueLabel = Instance.new("TextLabel")
	valueLabel.Size = UDim2.new(1, 0, 1, 0)
	valueLabel.BackgroundTransparency = 1
	valueLabel.Font = Enum.Font.GothamBold
	valueLabel.TextSize = 12
	valueLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	valueLabel.TextXAlignment = Enum.TextXAlignment.Center
	valueLabel.ZIndex = 5
	valueLabel.Parent = valuePill
	local track = Instance.new("TextButton")
	track.Size = UDim2.new(1, -32, 0, 10)
	track.Position = UDim2.new(0, 16, 0, 40)
	track.BackgroundColor3 = Themes[Settings.Theme].Track
	track.BorderSizePixel = 0
	track.Text = ""
	track.AutoButtonColor = false
	track.ZIndex = 4
	track.Parent = card
	AddCorner(track, 5)
	AddStroke(track, Themes[Settings.Theme].Stroke, 1, 0.7)
	local fill = Instance.new("Frame")
	fill.Size = UDim2.new(0.5, 0, 1, 0)
	fill.BorderSizePixel = 0
	fill.ZIndex = 5
	fill.Parent = track
	AddCorner(fill, 5)
	AddGradient(fill, Lighten(Settings.Accent, 50), Settings.Accent, 0)
	local knob = Instance.new("Frame")
	knob.Size = UDim2.new(0, 20, 0, 20)
	knob.Position = UDim2.new(0.5, -10, 0, -5)
	knob.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	knob.BorderSizePixel = 0
	knob.ZIndex = 6
	knob.Parent = track
	AddCorner(knob, 10)
	local knobStroke = AddStroke(knob, Settings.Accent, 2, 0.35)
	table.insert(AllGlowStrokes, knobStroke)
	local value = defaultValue
	local dragging = false
	local function Refresh()
		local fraction = math.clamp((value - minValue) / (maxValue - minValue), 0, 1)
		fill.Size = UDim2.new(fraction, 0, 1, 0)
		knob.Position = UDim2.new(fraction, -10, 0, -5)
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
			Tween(knob, { Size = UDim2.new(0, 24, 0, 24), Position = UDim2.new((value - minValue) / (maxValue - minValue), -12, 0, -7) }, 0.1):Play()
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
			if dragging then
				dragging = false
				local fraction = math.clamp((value - minValue) / (maxValue - minValue), 0, 1)
				Tween(knob, { Size = UDim2.new(0, 20, 0, 20), Position = UDim2.new(fraction, -10, 0, -5) }, 0.12):Play()
			end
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
	button.Size = UDim2.new(1, 0, 0, 46)
	button.BorderSizePixel = 0
	button.Font = Enum.Font.GothamBold
	button.TextSize = 14
	button.TextColor3 = Color3.fromRGB(255, 255, 255)
	button.Text = text
	button.AutoButtonColor = false
	button.ZIndex = 3
	button.Parent = parent
	AddCorner(button, 12)
	AddGradient(button, Lighten(Settings.Accent, 50), Settings.Accent, 45)
	local scale = Instance.new("UIScale")
	scale.Parent = button
	button.MouseEnter:Connect(function()
		Tween(scale, { Scale = 1.02 }, 0.1):Play()
	end)
	button.MouseLeave:Connect(function()
		Tween(scale, { Scale = 1 }, 0.1):Play()
	end)
	button.MouseButton1Down:Connect(function()
		Tween(scale, { Scale = 0.97 }, 0.07):Play()
	end)
	button.MouseButton1Up:Connect(function()
		Tween(scale, { Scale = 1.01 }, 0.1):Play()
	end)
	button.MouseButton1Click:Connect(function()
		if callback then
			callback()
		end
	end)
	return button
end

local function CreateDropdown(parent, name, options, defaultIndex, callback)
	local card = CreateCard(parent, 62, name)
	local nameLabel = Instance.new("TextLabel")
	nameLabel.Size = UDim2.new(1, -180, 0, 20)
	nameLabel.Position = UDim2.new(0, 16, 0, 11)
	nameLabel.BackgroundTransparency = 1
	nameLabel.Font = Enum.Font.GothamBold
	nameLabel.TextSize = 14
	nameLabel.TextColor3 = Themes[Settings.Theme].TextMain
	nameLabel.TextXAlignment = Enum.TextXAlignment.Left
	nameLabel.Text = name
	nameLabel.ZIndex = 4
	nameLabel.Parent = card
	table.insert(AllMainLabels, nameLabel)
	local descLabel = Instance.new("TextLabel")
	descLabel.Size = UDim2.new(1, -180, 0, 16)
	descLabel.Position = UDim2.new(0, 16, 0, 34)
	descLabel.BackgroundTransparency = 1
	descLabel.Font = Enum.Font.Gotham
	descLabel.TextSize = 11
	descLabel.TextColor3 = Themes[Settings.Theme].TextSub
	descLabel.TextXAlignment = Enum.TextXAlignment.Left
	descLabel.Text = "Elige una opcion"
	descLabel.ZIndex = 4
	descLabel.Parent = card
	table.insert(AllSubLabels, descLabel)
	local selectedIndex = defaultIndex or 1
	local header = Instance.new("TextButton")
	header.Size = UDim2.new(0, 152, 0, 34)
	header.Position = UDim2.new(1, -168, 0, 14)
	header.BackgroundColor3 = Themes[Settings.Theme].Field
	header.BorderSizePixel = 0
	header.Font = Enum.Font.GothamBold
	header.TextSize = 13
	header.TextColor3 = Themes[Settings.Theme].TextMain
	header.Text = options[selectedIndex] .. "   ▾"
	header.AutoButtonColor = false
	header.ZIndex = 4
	header.Parent = card
	AddCorner(header, 10)
	AddStroke(header, Themes[Settings.Theme].Stroke, 1, 0.6)
	table.insert(AllFields, header)
	local optionsFrame = Instance.new("Frame")
	optionsFrame.Size = UDim2.new(1, -32, 0, 0)
	optionsFrame.Position = UDim2.new(0, 16, 0, 58)
	optionsFrame.BackgroundTransparency = 1
	optionsFrame.Visible = false
	optionsFrame.ZIndex = 6
	optionsFrame.Parent = card
	local optionsList = Instance.new("UIListLayout")
	optionsList.FillDirection = Enum.FillDirection.Vertical
	optionsList.Padding = UDim.new(0, 5)
	optionsList.Parent = optionsFrame
	local expanded = false
	header.MouseButton1Click:Connect(function()
		expanded = not expanded
		if expanded then
			optionsFrame.Visible = true
			optionsFrame.Size = UDim2.new(1, -32, 0, #options * 35)
			Tween(card, { Size = UDim2.new(1, 0, 0, 66 + #options * 35) }, 0.2):Play()
		else
			Tween(card, { Size = UDim2.new(1, 0, 0, 62) }, 0.2):Play()
			task.delay(0.2, function()
				if not expanded then
					optionsFrame.Visible = false
				end
			end)
		end
	end)
	for index, option in ipairs(options) do
		local optionButton = Instance.new("TextButton")
		optionButton.Size = UDim2.new(1, 0, 0, 30)
		optionButton.BackgroundColor3 = index == selectedIndex and Settings.Accent or Themes[Settings.Theme].Field
		optionButton.BorderSizePixel = 0
		optionButton.Font = Enum.Font.Gotham
		optionButton.TextSize = 13
		optionButton.TextColor3 = index == selectedIndex and Color3.fromRGB(255, 255, 255) or Themes[Settings.Theme].TextSub
		optionButton.Text = option
		optionButton.AutoButtonColor = false
		optionButton.ZIndex = 7
		optionButton.Parent = optionsFrame
		optionButton:SetAttribute("Selected", index == selectedIndex)
		AddCorner(optionButton, 9)
		table.insert(AllDropdownOptions, optionButton)
		optionButton.MouseEnter:Connect(function()
			if not optionButton:GetAttribute("Selected") then
				Tween(optionButton, { TextColor3 = Themes[Settings.Theme].TextMain }, 0.1):Play()
			end
		end)
		optionButton.MouseLeave:Connect(function()
			if not optionButton:GetAttribute("Selected") then
				Tween(optionButton, { TextColor3 = Themes[Settings.Theme].TextSub }, 0.1):Play()
			end
		end)
		optionButton.MouseButton1Click:Connect(function()
			selectedIndex = index
			header.Text = option .. "   ▾"
			expanded = false
			Tween(card, { Size = UDim2.new(1, 0, 0, 62) }, 0.2):Play()
			task.delay(0.2, function()
				if not expanded then
					optionsFrame.Visible = false
				end
			end)
			for _, other in ipairs(AllDropdownOptions) do
				-- solo las opciones de este dropdown comparten el frame; las demas se ignoran por ancestro
				if other:IsDescendantOf(optionsFrame) then
					local isSelected = (other.Text == option)
					other:SetAttribute("Selected", isSelected)
					if isSelected then
						other.BackgroundColor3 = Settings.Accent
						other.TextColor3 = Color3.fromRGB(255, 255, 255)
					else
						other.BackgroundColor3 = Themes[Settings.Theme].Field
						other.TextColor3 = Themes[Settings.Theme].TextSub
					end
				end
			end
			if callback then
				callback(option)
			end
		end)
	end
	return {
		Get = function()
			return options[selectedIndex]
		end,
	}
end

local function CreateInput(parent, name, placeholder, callback)
	local card = CreateCard(parent, 62, name)
	local nameLabel = Instance.new("TextLabel")
	nameLabel.Size = UDim2.new(1, -32, 0, 20)
	nameLabel.Position = UDim2.new(0, 16, 0, 11)
	nameLabel.BackgroundTransparency = 1
	nameLabel.Font = Enum.Font.GothamBold
	nameLabel.TextSize = 14
	nameLabel.TextColor3 = Themes[Settings.Theme].TextMain
	nameLabel.TextXAlignment = Enum.TextXAlignment.Left
	nameLabel.Text = name
	nameLabel.ZIndex = 4
	nameLabel.Parent = card
	table.insert(AllMainLabels, nameLabel)
	local box = Instance.new("TextBox")
	box.Size = UDim2.new(1, -32, 0, 28)
	box.Position = UDim2.new(0, 16, 0, 32)
	box.BackgroundColor3 = Themes[Settings.Theme].Field
	box.BorderSizePixel = 0
	box.Font = Enum.Font.Gotham
	box.TextSize = 13
	box.TextColor3 = Themes[Settings.Theme].TextMain
	box.PlaceholderText = placeholder
	box.PlaceholderColor3 = Themes[Settings.Theme].TextSub
	box.Text = ""
	box.ClearTextOnFocus = false
	box.TextXAlignment = Enum.TextXAlignment.Left
	box.ZIndex = 4
	box.Parent = card
	AddCorner(box, 9)
	AddStroke(box, Themes[Settings.Theme].Stroke, 1, 0.6)
	AddPadding(box, 12, 0, 12, 0)
	table.insert(AllFields, box)
	box.FocusLost:Connect(function(enterPressed)
		if enterPressed and callback then
			callback(box.Text)
		end
	end)
	return box
end

local function CreateColorPicker(parent, name, defaultColor, callback)
	local card = CreateCard(parent, 84, name)
	local nameLabel = Instance.new("TextLabel")
	nameLabel.Size = UDim2.new(1, -160, 0, 20)
	nameLabel.Position = UDim2.new(0, 16, 0, 10)
	nameLabel.BackgroundTransparency = 1
	nameLabel.Font = Enum.Font.GothamBold
	nameLabel.TextSize = 14
	nameLabel.TextColor3 = Themes[Settings.Theme].TextMain
	nameLabel.TextXAlignment = Enum.TextXAlignment.Left
	nameLabel.Text = name
	nameLabel.ZIndex = 4
	nameLabel.Parent = card
	table.insert(AllMainLabels, nameLabel)
	local rgbLabel = Instance.new("TextLabel")
	rgbLabel.Size = UDim2.new(0, 140, 0, 16)
	rgbLabel.Position = UDim2.new(1, -156, 0, 12)
	rgbLabel.BackgroundTransparency = 1
	rgbLabel.Font = Enum.Font.Gotham
	rgbLabel.TextSize = 11
	rgbLabel.TextColor3 = Themes[Settings.Theme].TextSub
	rgbLabel.TextXAlignment = Enum.TextXAlignment.Right
	rgbLabel.Text = string.format("rgb(%d, %d, %d)", math.floor(defaultColor.R * 255), math.floor(defaultColor.G * 255), math.floor(defaultColor.B * 255))
	rgbLabel.ZIndex = 4
	rgbLabel.Parent = card
	table.insert(AllSubLabels, rgbLabel)
	local selectedColor = defaultColor
	local swatches = {}
	for index, color in ipairs(AccentPalette) do
		local swatch = Instance.new("TextButton")
		swatch.Size = UDim2.new(0, 32, 0, 32)
		swatch.Position = UDim2.new(0, 16 + (index - 1) * 40, 0, 38)
		swatch.BackgroundColor3 = color
		swatch.BorderSizePixel = 0
		swatch.Text = ""
		swatch.AutoButtonColor = false
		swatch.ZIndex = 4
		swatch.Parent = card
		AddCorner(swatch, 10)
		swatches[index] = swatch
		local scale = Instance.new("UIScale")
		scale.Parent = swatch
		swatch.MouseEnter:Connect(function()
			Tween(scale, { Scale = 1.12 }, 0.1):Play()
		end)
		swatch.MouseLeave:Connect(function()
			Tween(scale, { Scale = 1 }, 0.1):Play()
		end)
		swatch.MouseButton1Click:Connect(function()
			selectedColor = color
			for _, other in ipairs(swatches) do
				local existing = other:FindFirstChildOfClass("UIStroke")
				if existing then
					existing:Destroy()
				end
			end
			AddStroke(swatch, Color3.fromRGB(255, 255, 255), 2.5, 0)
			rgbLabel.Text = string.format("rgb(%d, %d, %d)", math.floor(color.R * 255), math.floor(color.G * 255), math.floor(color.B * 255))
			if callback then
				callback(color)
			end
		end)
	end
	AddStroke(swatches[1], Color3.fromRGB(255, 255, 255), 2.5, 0)
	return {
		Get = function()
			return selectedColor
		end,
	}
end

local function CreateKeybind(parent, name, defaultKey, callback)
	local card = CreateCard(parent, 62, name)
	local nameLabel = Instance.new("TextLabel")
	nameLabel.Size = UDim2.new(1, -110, 0, 20)
	nameLabel.Position = UDim2.new(0, 16, 0, 11)
	nameLabel.BackgroundTransparency = 1
	nameLabel.Font = Enum.Font.GothamBold
	nameLabel.TextSize = 14
	nameLabel.TextColor3 = Themes[Settings.Theme].TextMain
	nameLabel.TextXAlignment = Enum.TextXAlignment.Left
	nameLabel.Text = name
	nameLabel.ZIndex = 4
	nameLabel.Parent = card
	table.insert(AllMainLabels, nameLabel)
	local descLabel = Instance.new("TextLabel")
	descLabel.Size = UDim2.new(1, -110, 0, 16)
	descLabel.Position = UDim2.new(0, 16, 0, 34)
	descLabel.BackgroundTransparency = 1
	descLabel.Font = Enum.Font.Gotham
	descLabel.TextSize = 11
	descLabel.TextColor3 = Themes[Settings.Theme].TextSub
	descLabel.TextXAlignment = Enum.TextXAlignment.Left
	descLabel.Text = "Pulsa para cambiar la tecla"
	descLabel.ZIndex = 4
	descLabel.Parent = card
	table.insert(AllSubLabels, descLabel)
	local keyButton = Instance.new("TextButton")
	keyButton.Size = UDim2.new(0, 78, 0, 34)
	keyButton.Position = UDim2.new(1, -94, 0, 14)
	keyButton.BackgroundColor3 = Themes[Settings.Theme].Field
	keyButton.BorderSizePixel = 0
	keyButton.Font = Enum.Font.GothamBold
	keyButton.TextSize = 13
	keyButton.TextColor3 = Themes[Settings.Theme].TextMain
	keyButton.Text = defaultKey.Name
	keyButton.AutoButtonColor = false
	keyButton.ZIndex = 4
	keyButton.Parent = card
	AddCorner(keyButton, 10)
	AddStroke(keyButton, Themes[Settings.Theme].Stroke, 1, 0.6)
	table.insert(AllFields, keyButton)
	local currentKey = defaultKey
	local listening = false
	keyButton.MouseButton1Click:Connect(function()
		listening = true
		keyButton.Text = "..."
		Tween(keyButton, { BackgroundColor3 = Settings.Accent }, 0.15):Play()
	end)
	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed then
			return
		end
		if listening then
			if input.KeyCode == Enum.KeyCode.Escape then
				listening = false
				keyButton.Text = currentKey.Name
				Tween(keyButton, { BackgroundColor3 = Themes[Settings.Theme].Field }, 0.15):Play()
				return
			end
			if input.KeyCode ~= Enum.KeyCode.Unknown then
				currentKey = input.KeyCode
				keyButton.Text = currentKey.Name
				listening = false
				Tween(keyButton, { BackgroundColor3 = Themes[Settings.Theme].Field }, 0.15):Play()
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
	local card = CreateCard(parent, 72, name)
	local nameLabel = Instance.new("TextLabel")
	nameLabel.Size = UDim2.new(1, -110, 0, 20)
	nameLabel.Position = UDim2.new(0, 16, 0, 11)
	nameLabel.BackgroundTransparency = 1
	nameLabel.Font = Enum.Font.GothamBold
	nameLabel.TextSize = 14
	nameLabel.TextColor3 = Themes[Settings.Theme].TextMain
	nameLabel.TextXAlignment = Enum.TextXAlignment.Left
	nameLabel.Text = name
	nameLabel.ZIndex = 4
	nameLabel.Parent = card
	table.insert(AllMainLabels, nameLabel)
	local percentLabel = Instance.new("TextLabel")
	percentLabel.Size = UDim2.new(0, 64, 0, 20)
	percentLabel.Position = UDim2.new(1, -80, 0, 11)
	percentLabel.BackgroundTransparency = 1
	percentLabel.Font = Enum.Font.GothamBold
	percentLabel.TextSize = 13
	percentLabel.TextColor3 = Lighten(Settings.Accent, 45)
	percentLabel.TextXAlignment = Enum.TextXAlignment.Right
	percentLabel.Text = "0%"
	percentLabel.ZIndex = 4
	percentLabel.Parent = card
	table.insert(AllMainLabels, percentLabel)
	local track = Instance.new("Frame")
	track.Size = UDim2.new(1, -32, 0, 12)
	track.Position = UDim2.new(0, 16, 0, 42)
	track.BackgroundColor3 = Themes[Settings.Theme].Track
	track.BorderSizePixel = 0
	track.ZIndex = 4
	track.Parent = card
	AddCorner(track, 6)
	local fill = Instance.new("Frame")
	fill.Size = UDim2.new(0, 0, 1, 0)
	fill.BorderSizePixel = 0
	fill.ZIndex = 5
	fill.Parent = track
	AddCorner(fill, 6)
	AddGradient(fill, Lighten(Settings.Accent, 50), Settings.Accent, 0)
	local progress = 0
	return {
		Set = function(value)
			progress = math.clamp(value, 0, 100)
			Tween(fill, { Size = UDim2.new(progress / 100, 0, 1, 0) }, 0.25):Play()
			percentLabel.Text = tostring(progress) .. "%"
		end,
		Get = function()
			return progress
		end,
	}
end

local function CreateStatCard(parent, tag, initialValue, position)
	local card = Instance.new("Frame")
	card.Size = UDim2.new(0.5, -5, 1, 0)
	card.Position = position
	card.BackgroundColor3 = Themes[Settings.Theme].Card
	card.BorderSizePixel = 0
	card.ZIndex = 3
	card.Parent = parent
	AddCorner(card, 14)
	AddStroke(card, Themes[Settings.Theme].Stroke, 1, 0.75)
	local gradient = Instance.new("UIGradient")
	gradient.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Themes[Settings.Theme].CardTop),
		ColorSequenceKeypoint.new(1, Themes[Settings.Theme].Card),
	})
	gradient.Rotation = 90
	gradient.Parent = card
	table.insert(CardGradients, { gradient = gradient })
	table.insert(AllCards, card)
	local tagPill = Instance.new("Frame")
	tagPill.Size = UDim2.new(0, 46, 0, 20)
	tagPill.Position = UDim2.new(0, 14, 0, 12)
	tagPill.BorderSizePixel = 0
	tagPill.ZIndex = 4
	tagPill.Parent = card
	AddCorner(tagPill, 10)
	AddGradient(tagPill, Lighten(Settings.Accent, 50), Settings.Accent, 45)
	local tagLabel = Instance.new("TextLabel")
	tagLabel.Size = UDim2.new(1, 0, 1, 0)
	tagLabel.BackgroundTransparency = 1
	tagLabel.Font = Enum.Font.GothamBold
	tagLabel.TextSize = 10
	tagLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	tagLabel.Text = tag
	tagLabel.ZIndex = 5
	tagLabel.Parent = tagPill
	local valueLabel = Instance.new("TextLabel")
	valueLabel.Size = UDim2.new(1, -28, 0, 30)
	valueLabel.Position = UDim2.new(0, 14, 0, 38)
	valueLabel.BackgroundTransparency = 1
	valueLabel.Font = Enum.Font.GothamBlack
	valueLabel.TextSize = 24
	valueLabel.TextColor3 = Themes[Settings.Theme].TextMain
	valueLabel.TextXAlignment = Enum.TextXAlignment.Left
	valueLabel.TextTruncate = Enum.TextTruncate.AtEnd
	valueLabel.Text = tostring(initialValue)
	valueLabel.ZIndex = 4
	valueLabel.Parent = card
	table.insert(AllMainLabels, valueLabel)
	local nameLabel = Instance.new("TextLabel")
	nameLabel.Size = UDim2.new(1, -28, 0, 14)
	nameLabel.Position = UDim2.new(0, 14, 0, 66)
	nameLabel.BackgroundTransparency = 1
	nameLabel.Font = Enum.Font.Gotham
	nameLabel.TextSize = 10.5
	nameLabel.TextColor3 = Themes[Settings.Theme].TextSub
	nameLabel.TextXAlignment = Enum.TextXAlignment.Left
	nameLabel.Text = "en vivo"
	nameLabel.ZIndex = 4
	nameLabel.Parent = card
	table.insert(AllSubLabels, nameLabel)
	return {
		Set = function(value)
			valueLabel.Text = tostring(value)
		end,
	}
end

local function CreateStatRow(parent)
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, 0, 0, 96)
	row.BackgroundTransparency = 1
	row.ZIndex = 3
	row.Parent = parent
	return row
end

-- Logica ESP + Hitbox Expander (misma del script standalone, integrada en la GUI).
local ESPConfig = {
	ESPEnabled = false,
	ShowBox = true,
	ShowName = true,
	ShowDistance = true,
	ShowHealth = true,
	TeamCheck = true,
	MaxDistance = 1000,
	BoxColor = Color3.fromRGB(255, 255, 255),
	HitboxEnabled = false,
	HitboxSize = 5,
}

local ESPObjects = {}
local OriginalHitbox = {}
local ESPRenderConnection = nil
local HitboxHeartbeatConnection = nil

local function IsDrawingAvailable()
	return typeof(Drawing) ~= "nil" and typeof(Drawing.new) == "function"
end

local function GetCharacterParts(player)
	local character = player and player.Character
	if not character then
		return nil, nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local rootPart = character:FindFirstChild("HumanoidRootPart")
	if not humanoid or not rootPart or not rootPart:IsA("BasePart") then
		return nil, nil
	end
	return rootPart, humanoid
end

local function IsSameTeam(player)
	if not ESPConfig.TeamCheck then
		return false
	end
	if not player.Team or not LocalPlayer.Team then
		return false
	end
	return player.Team == LocalPlayer.Team
end

local function CreateESP(player)
	if ESPObjects[player] then
		return ESPObjects[player]
	end
	if not IsDrawingAvailable() then
		return nil
	end
	local box = Drawing.new("Square")
	box.Filled = false
	box.Thickness = 1
	box.Visible = false

	local nameText = Drawing.new("Text")
	nameText.Center = true
	nameText.Outline = true
	nameText.Size = 13
	nameText.Visible = false
	if Drawing.Fonts and Drawing.Fonts.Plex then
		nameText.Font = Drawing.Fonts.Plex
	end

	local distanceText = Drawing.new("Text")
	distanceText.Center = true
	distanceText.Outline = true
	distanceText.Size = 12
	distanceText.Visible = false
	if Drawing.Fonts and Drawing.Fonts.Plex then
		distanceText.Font = Drawing.Fonts.Plex
	end

	local healthBackground = Drawing.new("Line")
	healthBackground.Thickness = 3
	healthBackground.Visible = false

	local healthForeground = Drawing.new("Line")
	healthForeground.Thickness = 3
	healthForeground.Visible = false

	local objects = {
		Box = box,
		Name = nameText,
		Distance = distanceText,
		HealthBackground = healthBackground,
		HealthForeground = healthForeground,
	}
	ESPObjects[player] = objects
	return objects
end

local function DestroyESP(player)
	local objects = ESPObjects[player]
	if not objects then
		return
	end
	for _, drawing in pairs(objects) do
		pcall(function()
			drawing:Remove()
		end)
	end
	ESPObjects[player] = nil
end

local function HideESP(objects)
	if not objects then
		return
	end
	objects.Box.Visible = false
	objects.Name.Visible = false
	objects.Distance.Visible = false
	objects.HealthBackground.Visible = false
	objects.HealthForeground.Visible = false
end

local function HideAllESP()
	for _, objects in pairs(ESPObjects) do
		HideESP(objects)
	end
end

local function UpdateESPForPlayer(player, camera, viewportSize)
	local objects = ESPObjects[player]
	if not objects then
		if ESPConfig.ESPEnabled then
			objects = CreateESP(player)
		end
		if not objects then
			return
		end
	end

	if not ESPConfig.ESPEnabled or IsSameTeam(player) then
		HideESP(objects)
		return
	end

	local rootPart, humanoid = GetCharacterParts(player)
	if not rootPart or not humanoid or humanoid.Health <= 0 or humanoid.MaxHealth <= 0 then
		HideESP(objects)
		return
	end

	local distance = (camera.CFrame.Position - rootPart.Position).Magnitude
	if distance > ESPConfig.MaxDistance or distance ~= distance then
		HideESP(objects)
		return
	end

	local topWorld = rootPart.Position + Vector3.new(0, 3, 0)
	local bottomWorld = rootPart.Position - Vector3.new(0, 3, 0)
	local topScreen, topOnScreen = camera:WorldToViewportPoint(topWorld)
	local bottomScreen, bottomOnScreen = camera:WorldToViewportPoint(bottomWorld)
	if not topOnScreen or not bottomOnScreen then
		HideESP(objects)
		return
	end

	local boxHeight = math.abs(topScreen.Y - bottomScreen.Y)
	if boxHeight < 2 or boxHeight > viewportSize.Y * 2 then
		HideESP(objects)
		return
	end
	local boxWidth = boxHeight * 0.6
	local boxPosition = Vector2.new(topScreen.X - boxWidth / 2, topScreen.Y)

	if ESPConfig.ShowBox then
		objects.Box.Position = boxPosition
		objects.Box.Size = Vector2.new(boxWidth, boxHeight)
		objects.Box.Color = ESPConfig.BoxColor
		objects.Box.Visible = true
	else
		objects.Box.Visible = false
	end

	if ESPConfig.ShowName then
		objects.Name.Position = Vector2.new(boxPosition.X + boxWidth / 2, boxPosition.Y - 14)
		objects.Name.Text = player.DisplayName or player.Name
		objects.Name.Color = Color3.fromRGB(255, 255, 255)
		objects.Name.Visible = true
	else
		objects.Name.Visible = false
	end

	if ESPConfig.ShowDistance then
		objects.Distance.Position = Vector2.new(boxPosition.X + boxWidth / 2, boxPosition.Y + boxHeight + 2)
		objects.Distance.Text = string.format("%d studs", math.floor(distance))
		objects.Distance.Color = Color3.fromRGB(200, 200, 200)
		objects.Distance.Visible = true
	else
		objects.Distance.Visible = false
	end

	if ESPConfig.ShowHealth then
		local fraction = math.clamp(humanoid.Health / humanoid.MaxHealth, 0, 1)
		local barX = boxPosition.X - 5
		local barTop = boxPosition.Y
		local barBottom = boxPosition.Y + boxHeight
		objects.HealthBackground.From = Vector2.new(barX, barTop)
		objects.HealthBackground.To = Vector2.new(barX, barBottom)
		objects.HealthBackground.Color = Color3.fromRGB(0, 0, 0)
		objects.HealthBackground.Visible = true
		objects.HealthForeground.From = Vector2.new(barX, barBottom - boxHeight * fraction)
		objects.HealthForeground.To = Vector2.new(barX, barBottom)
		objects.HealthForeground.Color = Color3.fromRGB(math.floor(255 * (1 - fraction)), math.floor(255 * fraction), 0)
		objects.HealthForeground.Visible = true
	else
		objects.HealthBackground.Visible = false
		objects.HealthForeground.Visible = false
	end
end

local function UpdateESP()
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local viewportSize = camera.ViewportSize
	if viewportSize.X <= 0 or viewportSize.Y <= 0 then
		return
	end

	for _, player in ipairs(Players:GetPlayers()) do
		if player ~= LocalPlayer then
			UpdateESPForPlayer(player, camera, viewportSize)
		end
	end
end

local function ApplyHitboxes()
	for part in pairs(OriginalHitbox) do
		if not part.Parent then
			OriginalHitbox[part] = nil
		end
	end
	if not ESPConfig.HitboxEnabled then
		return
	end
	local size = Vector3.new(ESPConfig.HitboxSize, ESPConfig.HitboxSize, ESPConfig.HitboxSize)
	for _, player in ipairs(Players:GetPlayers()) do
		if player ~= LocalPlayer and not IsSameTeam(player) then
			local rootPart = GetCharacterParts(player)
			if rootPart then
				if not OriginalHitbox[rootPart] then
					OriginalHitbox[rootPart] = {
						Size = rootPart.Size,
						CanCollide = rootPart.CanCollide,
					}
				end
				rootPart.Size = size
				rootPart.CanCollide = false
				rootPart.Massless = true
			end
		end
	end
end

local function RestoreHitboxes()
	for part, original in pairs(OriginalHitbox) do
		if part.Parent then
			part.Size = original.Size
			part.CanCollide = original.CanCollide
		end
	end
	table.clear(OriginalHitbox)
end

local function StartESP()
	if not IsDrawingAvailable() then
		ShowToast("Drawing no disponible en este executor")
		return
	end
	if not ESPRenderConnection then
		ESPRenderConnection = RunService.RenderStepped:Connect(UpdateESP)
	end
end

local function StopESP()
	if ESPRenderConnection then
		ESPRenderConnection:Disconnect()
		ESPRenderConnection = nil
	end
	HideAllESP()
end

local function StartHitbox()
	if not HitboxHeartbeatConnection then
		HitboxHeartbeatConnection = RunService.Heartbeat:Connect(ApplyHitboxes)
	end
end

local function StopHitbox()
	if HitboxHeartbeatConnection then
		HitboxHeartbeatConnection:Disconnect()
		HitboxHeartbeatConnection = nil
	end
	RestoreHitboxes()
end

local function CleanupESP()
	StopESP()
	StopHitbox()
	for player in pairs(ESPObjects) do
		DestroyESP(player)
	end
end

for _, player in ipairs(Players:GetPlayers()) do
	if player ~= LocalPlayer then
		CreateESP(player)
	end
end
Players.PlayerAdded:Connect(function(player)
	if player ~= LocalPlayer then
		CreateESP(player)
	end
end)
Players.PlayerRemoving:Connect(function(player)
	DestroyESP(player)
end)

-- Pestañas con selector animado estilo pildora Gen2 (en scroll para pantallas chicas).
local TAB_START_Y = 8
local TAB_HEIGHT = 44
local TAB_GAP = 8

local tabs = {}
local tabButtons = {}
local tabOrder = {}
local activeTab = nil

local TabScroll = Instance.new("ScrollingFrame")
TabScroll.Size = UDim2.new(1, 0, 1, -128)
TabScroll.Position = UDim2.new(0, 0, 0, 64)
TabScroll.BackgroundTransparency = 1
TabScroll.BorderSizePixel = 0
TabScroll.ScrollBarThickness = 3
TabScroll.ScrollBarImageColor3 = Settings.Accent
TabScroll.ScrollBarImageTransparency = 0.4
TabScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
TabScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
TabScroll.ZIndex = 3
TabScroll.Parent = Sidebar

local TabSelector = Instance.new("Frame")
TabSelector.Size = UDim2.new(0, 166, 0, TAB_HEIGHT)
TabSelector.Position = UDim2.new(0, 12, 0, TAB_START_Y)
TabSelector.BorderSizePixel = 0
TabSelector.ZIndex = 2
TabSelector.Visible = false
TabSelector.Parent = TabScroll
AddCorner(TabSelector, 12)
AddGradient(TabSelector, Lighten(Settings.Accent, 45), Settings.Accent, 45)
AddStroke(TabSelector, Color3.fromRGB(255, 255, 255), 1, 0.82)

local function ApplySearchFilter()
	if not activeTab or not tabs[activeTab] then
		return
	end
	local query = string.lower(SearchBox.Text)
	for _, child in ipairs(tabs[activeTab]:GetChildren()) do
		if child:IsA("Frame") and child:GetAttribute("SearchName") ~= nil then
			local searchName = child:GetAttribute("SearchName")
			if query == "" or string.find(searchName, query, 1, true) then
				child.Visible = true
			else
				child.Visible = false
			end
		end
	end
end

local function SelectTab(name)
	local targetIndex = nil
	for index, tabName in ipairs(tabOrder) do
		if tabName == name then
			targetIndex = index
		end
	end
	if not targetIndex then
		return
	end
	for tabName, tabScroll in pairs(tabs) do
		tabScroll.Visible = (tabName == name)
	end
	for tabName, button in pairs(tabButtons) do
		if tabName == name then
			Tween(button, { TextColor3 = Color3.fromRGB(255, 255, 255) }, 0.15):Play()
		else
			Tween(button, { TextColor3 = Themes[Settings.Theme].TextSub }, 0.15):Play()
		end
	end
	local targetY = TAB_START_Y + (targetIndex - 1) * (TAB_HEIGHT + TAB_GAP)
	TabSelector.Visible = true
	Tween(TabSelector, { Position = UDim2.new(0, 12, 0, targetY) }, 0.25):Play()
	activeTab = name
	ApplySearchFilter()
end

local function CreateTab(name, icon)
	local scroll = Instance.new("ScrollingFrame")
	scroll.Size = UDim2.new(1, 0, 1, 0)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 4
	scroll.ScrollBarImageColor3 = Settings.Accent
	scroll.ScrollBarImageTransparency = 0.35
	scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.Visible = false
	scroll.ZIndex = 3
	scroll.Parent = Content
	local list = Instance.new("UIListLayout")
	list.FillDirection = Enum.FillDirection.Vertical
	list.Padding = UDim.new(0, 12)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = scroll
	AddPadding(scroll, 18, 18, 18, 18)
	local index = #tabOrder + 1
	local button = Instance.new("TextButton")
	button.Size = UDim2.new(0, 166, 0, TAB_HEIGHT)
	button.Position = UDim2.new(0, 12, 0, TAB_START_Y + (index - 1) * (TAB_HEIGHT + TAB_GAP))
	button.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	button.BackgroundTransparency = 1
	button.Font = Enum.Font.GothamBold
	button.TextSize = 14
	button.TextColor3 = Themes.Default.TextSub
	button.Text = "   " .. icon .. "   " .. name
	button.TextXAlignment = Enum.TextXAlignment.Left
	button.AutoButtonColor = false
	button.ZIndex = 3
	button.Parent = TabScroll
	table.insert(tabOrder, name)
	tabs[name] = scroll
	tabButtons[name] = button
	button.MouseEnter:Connect(function()
		if activeTab ~= name then
			Tween(button, { TextColor3 = Themes[Settings.Theme].TextMain }, 0.12):Play()
		end
	end)
	button.MouseLeave:Connect(function()
		if activeTab ~= name then
			Tween(button, { TextColor3 = Themes[Settings.Theme].TextSub }, 0.12):Play()
		end
	end)
	button.MouseButton1Click:Connect(function()
		SelectTab(name)
	end)
	return scroll
end

local GeneralTab = CreateTab("General", "★")
local ControlsTab = CreateTab("Controles", "◆")
local ESPTab = CreateTab("ESP", "◈")
local HitboxTab = CreateTab("Hitbox", "▲")
local VisualTab = CreateTab("Visuales", "●")
local SettingsTab = CreateTab("Ajustes", "■")

-- Contenido: General.
CreateSection(GeneralTab, "Bienvenida")
CreateParagraph(GeneralTab, "Esta es tu GUI propia v4, con estilo Rayfield Gen2 pero codigo propio: sin Rayfield, sin ESP y sin funciones de juego. Solo la interfaz, animada y con temas en vivo.")
CreateDivider(GeneralTab)
CreateSection(GeneralTab, "Acciones rapidas")
CreateButton(GeneralTab, "Probar notificacion", function()
	ShowToast("La GUI funciona correctamente")
end)
local demoProgress = CreateProgress(GeneralTab, "Progreso de prueba")
CreateButton(GeneralTab, "Animar progreso", function()
	task.spawn(function()
		for i = 0, 100, 4 do
			demoProgress:Set(i)
			task.wait(0.04)
		end
	end)
end)
CreateButton(GeneralTab, "Abrir popup de ejemplo", function()
	ShowPopup("Popup de ejemplo", "Un modal suave con animacion, como los popups de Rayfield Gen2. Puedes cerrarlo con Cancelar o tocando fuera.", "Entendido", function()
		ShowToast("Popup confirmado")
	end)
end)
CreateSection(GeneralTab, "Estado en vivo")
local statRow = CreateStatRow(GeneralTab)
local fpsStat = CreateStatCard(statRow, "FPS", "0", UDim2.new(0, 0, 0, 0))
local pingStat = CreateStatCard(statRow, "PING", "0", UDim2.new(0.5, 5, 0, 0))
local clockStat = CreateStatRow(GeneralTab)
local hourStat = CreateStatCard(clockStat, "HORA", "--:--", UDim2.new(0, 0, 0, 0))
local playerStat = CreateStatCard(clockStat, "JUGADOR", "???", UDim2.new(0.5, 5, 0, 0))
playerStat.Set(LocalPlayer.Name)

-- Contenido: Controles.
CreateSection(ControlsTab, "Interruptores")
CreateToggle(ControlsTab, "Ejemplo 1", "Un interruptor de prueba", false, function(value)
	ShowToast("Ejemplo 1: " .. tostring(value))
end)
CreateToggle(ControlsTab, "Ejemplo 2", "Otro interruptor con estado inicial", true, function(value)
	ShowToast("Ejemplo 2: " .. tostring(value))
end)
CreateToggle(ControlsTab, "Ejemplo 3", "Tercer interruptor", false, function(value)
	ShowToast("Ejemplo 3: " .. tostring(value))
end)
CreateSection(ControlsTab, "Deslizadores")
CreateSlider(ControlsTab, "Volumen", 0, 100, 50, "%", function(value)
	ShowToast("Volumen: " .. tostring(value) .. "%")
end)
CreateSlider(ControlsTab, "Brillo", 0, 10, 5, "", function(value)
	ShowToast("Brillo: " .. tostring(value))
end)
CreateSection(ControlsTab, "Seleccion y texto")
CreateDropdown(ControlsTab, "Modo", { "Normal", "Rapido", "Lento", "Personalizado" }, 1, function(option)
	ShowToast("Modo: " .. option)
end)
CreateInput(ControlsTab, "Nombre", "Escribe aqui y pulsa Enter", function(text)
	ShowToast("Texto: " .. text)
end)
CreateKeybind(ControlsTab, "Tecla de accion", Enum.KeyCode.E, function(key)
	ShowToast("Tecla pulsada: " .. key.Name)
end)

-- Contenido: ESP.
CreateSection(ESPTab, "ESP general")
CreateParagraph(ESPTab, "ESP con cuadro, nombre, distancia y barra de vida sobre los enemigos. Requiere Drawing (Delta lo soporta).")
CreateToggle(ESPTab, "ESP Activado", "Muestra el ESP sobre jugadores", false, function(value)
	ESPConfig.ESPEnabled = value
	if value then
		StartESP()
		ShowToast("ESP activado")
	else
		StopESP()
		ShowToast("ESP desactivado")
	end
end)
CreateToggle(ESPTab, "Caja", "Cuadro alrededor del jugador", true, function(value)
	ESPConfig.ShowBox = value
end)
CreateToggle(ESPTab, "Nombre", "Nombre sobre la caja", true, function(value)
	ESPConfig.ShowName = value
end)
CreateToggle(ESPTab, "Distancia", "Distancia en studs", true, function(value)
	ESPConfig.ShowDistance = value
end)
CreateToggle(ESPTab, "Vida", "Barra de salud lateral", true, function(value)
	ESPConfig.ShowHealth = value
end)
CreateToggle(ESPTab, "Ignorar Equipo", "No marcar a tu equipo", true, function(value)
	ESPConfig.TeamCheck = value
end)
CreateSection(ESPTab, "Ajustes del ESP")
CreateSlider(ESPTab, "Distancia Maxima", 100, 2000, 1000, " studs", function(value)
	ESPConfig.MaxDistance = value
end)
CreateColorPicker(ESPTab, "Color de Caja", ESPConfig.BoxColor, function(color)
	ESPConfig.BoxColor = color
end)

-- Contenido: Hitbox Expander.
CreateSection(HitboxTab, "Hitbox Expander")
CreateParagraph(HitboxTab, "Expande el HRP de los enemigos para golpeos mas faciles. Se restaura solo al desactivarlo o al cerrar la GUI.")
CreateToggle(HitboxTab, "Hitbox Activado", "Agrandar cajas de colision", false, function(value)
	ESPConfig.HitboxEnabled = value
	if value then
		StartHitbox()
		ShowToast("Hitbox activado")
	else
		StopHitbox()
		ShowToast("Hitbox restaurado")
	end
end)
CreateSlider(HitboxTab, "Tamano de Hitbox", 2, 20, 5, " studs", function(value)
	ESPConfig.HitboxSize = value
end)
CreateButton(HitboxTab, "Restaurar Hitboxes ahora", function()
	RestoreHitboxes()
	ShowToast("Hitboxes restauradas")
end)
CreateDivider(HitboxTab)
CreateSection(HitboxTab, "Avisos")
CreateParagraph(HitboxTab, "Si tu Delta esta desactualizado para la version actual de Roblox, puede dejar de inyectar hasta que salga su update.")

-- Contenido: Visuales.
CreateSection(VisualTab, "Apariencia")
CreateParagraph(VisualTab, "Cambia el tema y el color de acento. Todo se actualiza al instante con animacion, igual que ChangeTheme de Gen2.")
CreateDropdown(VisualTab, "Tema", { "Default", "Cobalt", "Ember", "Amethyst", "Frost", "Rose" }, 1, function(option)
	ApplyTheme(option)
	SelectTab(activeTab)
	ShowToast("Tema: " .. option)
end)
CreateColorPicker(VisualTab, "Color de acento", Settings.Accent, function(color)
	ApplyAccent(color)
	ShowToast("Color de acento actualizado")
end)
CreateSection(VisualTab, "Comportamiento")
CreateToggle(VisualTab, "Animaciones", "Activa las animaciones suaves", true, function(value)
	Settings.Animations = value
	ShowToast("Animaciones: " .. tostring(value))
end)
CreateSlider(VisualTab, "Opacidad", 50, 100, 100, "%", function(value)
	Settings.Opacity = value
	local transparency = (100 - value) / 200
	Window.BackgroundTransparency = transparency
	Topbar.BackgroundTransparency = transparency
	Sidebar.BackgroundTransparency = transparency
	ShowToast("Opacidad: " .. tostring(value) .. "%")
end)

-- Contenido: Ajustes.
CreateSection(SettingsTab, "Informacion")
CreateParagraph(SettingsTab, "Arrastra la ventana desde la barra superior. En movil usa el boton VVV flotante para volver a abrirla. La tecla K (reasignable) tambien la oculta y la muestra.")
CreateDivider(SettingsTab)
CreateSection(SettingsTab, "Gestion")
CreateButton(SettingsTab, "Guardar ajustes", function()
	ShowToast("Ajustes guardados (demo)")
end)
CreateButton(SettingsTab, "Acerca de", function()
	ShowPopup("VVV Interface v4", "Interfaz propia estilo Rayfield Gen2, escrita desde cero sin librerias externas. Sin ESP, sin hitbox, sin dependencias.", "Genial", function()
		ShowToast("Gracias!")
	end)
end)
CreateButton(SettingsTab, "Restablecer todo", function()
	ShowPopup("Restablecer", "Volveras al tema Default y al color de acento original. Continuar?", "Restablecer", function()
		ApplyTheme("Default")
		ApplyAccent(AccentPalette[1])
		SelectTab(activeTab)
		ShowToast("Ajustes restablecidos")
	end)
end)
CreateButton(SettingsTab, "Cerrar GUI", function()
	ShowPopup("Cerrar GUI", "Se cerrara la interfaz. Puedes volver a cargarla con el mismo loadstring.", "Cerrar", function()
		CleanupESP()
		getgenv().VVV_GUI_LOADED = nil
		Tween(WindowScale, { Scale = 0.94 }, 0.15):Play()
		task.wait(0.2)
		ScreenGui:Destroy()
	end)
end)

-- Panel inferior del sidebar.
local SidebarFooter = Instance.new("Frame")
SidebarFooter.Size = UDim2.new(1, -24, 0, 40)
SidebarFooter.Position = UDim2.new(0, 12, 1, -52)
SidebarFooter.BackgroundColor3 = Themes.Default.Field
SidebarFooter.BorderSizePixel = 0
SidebarFooter.ZIndex = 3
SidebarFooter.Parent = Sidebar
AddCorner(SidebarFooter, 11)
AddStroke(SidebarFooter, Themes.Default.Stroke, 1, 0.7)
table.insert(AllFields, SidebarFooter)

local FooterDot = Instance.new("Frame")
FooterDot.Size = UDim2.new(0, 9, 0, 9)
FooterDot.Position = UDim2.new(0, 12, 0.5, -4)
FooterDot.BorderSizePixel = 0
FooterDot.ZIndex = 4
FooterDot.Parent = SidebarFooter
AddCorner(FooterDot, 5)
AddGradient(FooterDot, Color3.fromRGB(52, 211, 153), Color3.fromRGB(16, 185, 129), 45)

local FooterLabel = Instance.new("TextLabel")
FooterLabel.Size = UDim2.new(1, -34, 1, 0)
FooterLabel.Position = UDim2.new(0, 28, 0, 0)
FooterLabel.BackgroundTransparency = 1
FooterLabel.Font = Enum.Font.GothamBold
FooterLabel.TextSize = 11
FooterLabel.TextColor3 = Themes.Default.TextSub
FooterLabel.TextXAlignment = Enum.TextXAlignment.Left
FooterLabel.Text = "Conectado  ·  local"
FooterLabel.ZIndex = 4
FooterLabel.Parent = SidebarFooter
table.insert(AllSubLabels, FooterLabel)

-- Conexiones generales.
-- Las sombras siguen a la ventana al arrastrarla y se ocultan con ella.
local function SyncShadows()
	local pos = Window.Position
	ShadowOuter.Position = UDim2.new(pos.X.Scale, pos.X.Offset, pos.Y.Scale, pos.Y.Offset + 14)
	ShadowInner.Position = UDim2.new(pos.X.Scale, pos.X.Offset, pos.Y.Scale, pos.Y.Offset + 7)
	ShadowOuter.Visible = Window.Visible
	ShadowInner.Visible = Window.Visible
end
Window:GetPropertyChangedSignal("Position"):Connect(SyncShadows)
Window:GetPropertyChangedSignal("Visible"):Connect(SyncShadows)

SelectTab("General")

SearchBox:GetPropertyChangedSignal("Text"):Connect(function()
	ApplySearchFilter()
end)

MakeDraggable(Topbar, Window)
MakeDraggable(FloatingButton, FloatingButton)

MinimizeButton.MouseButton1Click:Connect(function()
	Window.Visible = false
	FloatingButton.Visible = true
	FloatingScale.Scale = 0.6
	TweenBack(FloatingScale, { Scale = 1 }, 0.3):Play()
end)

FloatingButton.MouseButton1Click:Connect(function()
	if FloatingButton:GetAttribute("JustDragged") then
		FloatingButton:SetAttribute("JustDragged", false)
		return
	end
	FloatingButton.Visible = false
	Window.Visible = true
	WindowScale.Scale = 0.94
	TweenBack(WindowScale, { Scale = 1 }, 0.28):Play()
end)

CloseButton.MouseButton1Click:Connect(function()
	CleanupESP()
	getgenv().VVV_GUI_LOADED = nil
	Tween(WindowScale, { Scale = 0.94 }, 0.15):Play()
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
			WindowScale.Scale = 0.94
			TweenBack(WindowScale, { Scale = 1 }, 0.28):Play()
		end
	end
end)

-- Estadisticas en vivo + gradiente vivo de la ventana.
local frameCount = 0
local lastTick = os.clock()
RunService.RenderStepped:Connect(function()
	frameCount = frameCount + 1
	local now = os.clock()
	if now - lastTick >= 0.5 then
		local fps = math.floor(frameCount / (now - lastTick) + 0.5)
		fpsStat.Set(fps)
		hourStat.Set(os.date("%H:%M"))
		frameCount = 0
		lastTick = now
		pcall(function()
			local stats = game:GetService("Stats")
			local ping = stats.Network.ServerStatsItem["Data Ping"]:GetValue()
			pingStat.Set(math.floor(ping + 0.5))
		end)
	end
	if Settings.Animations then
		WindowGradient.Rotation = (WindowGradient.Rotation + 0.12) % 360
	end
end)

-- Entrada de la ventana.
local shadowScaleOuter = ShadowOuter:FindFirstChildOfClass("UIScale")
local shadowScaleInner = ShadowInner:FindFirstChildOfClass("UIScale")
if shadowScaleOuter then
	shadowScaleOuter.Scale = 0.94
	TweenBack(shadowScaleOuter, { Scale = 1 }, 0.35):Play()
end
if shadowScaleInner then
	shadowScaleInner.Scale = 0.94
	TweenBack(shadowScaleInner, { Scale = 1 }, 0.35):Play()
end
TweenBack(WindowScale, { Scale = 1 }, 0.35):Play()
task.wait(0.05)
ShowToast("VVV Interface v4.1 cargada  ·  ESP + Hitbox incluidos")
