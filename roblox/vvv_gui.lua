-- VVV | GUI propia (sin dependencias, sin ESP, sin Hitbox)
-- Solo interfaz para probar. Funciona en Delta y en cualquier executor.
-- Loadstring:
-- loadstring(game:HttpGet("https://raw.githubusercontent.com/maneulgonzalez1012-cyber/vvv/arena/13c29f42-vvv/roblox/vvv_gui.lua"))()

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local LocalPlayer = Players.LocalPlayer

local ACCENT = Color3.fromRGB(124, 58, 237)
local ACCENT_LIGHT = Color3.fromRGB(167, 139, 250)
local BG_WINDOW = Color3.fromRGB(16, 16, 20)
local BG_TOPBAR = Color3.fromRGB(22, 22, 30)
local BG_SIDEBAR = Color3.fromRGB(19, 19, 26)
local BG_CARD = Color3.fromRGB(24, 24, 34)
local BG_TRACK = Color3.fromRGB(45, 45, 58)
local TEXT_MAIN = Color3.fromRGB(240, 240, 245)
local TEXT_SUB = Color3.fromRGB(150, 150, 165)
local STROKE_COLOR = Color3.fromRGB(55, 55, 70)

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
Window.Size = UDim2.new(0.88, 0, 0.72, 0)
Window.BackgroundColor3 = BG_WINDOW
Window.BorderSizePixel = 0
Window.ClipsDescendants = true
Window.Parent = ScreenGui
AddCorner(Window, 14)
AddStroke(Window, STROKE_COLOR, 1, 0.5)
AddGradient(Window, Color3.fromRGB(22, 22, 28), BG_WINDOW, 90)

local WindowScale = Instance.new("UIScale")
WindowScale.Scale = 0.95
WindowScale.Parent = Window
Tween(WindowScale, { Scale = 1 }, 0.2):Play()

local SizeConstraint = Instance.new("UISizeConstraint")
SizeConstraint.MinSize = Vector2.new(420, 320)
SizeConstraint.MaxSize = Vector2.new(620, 460)
SizeConstraint.Parent = Window

local Topbar = Instance.new("Frame")
Topbar.Name = "Topbar"
Topbar.Size = UDim2.new(1, 0, 0, 48)
Topbar.BackgroundColor3 = BG_TOPBAR
Topbar.BorderSizePixel = 0
Topbar.Parent = Window

local AccentDot = Instance.new("Frame")
AccentDot.Size = UDim2.new(0, 10, 0, 10)
AccentDot.Position = UDim2.new(0, 16, 0, 19)
AccentDot.BackgroundColor3 = ACCENT
AccentDot.BorderSizePixel = 0
AccentDot.Parent = Topbar
AddCorner(AccentDot, 5)
AddGradient(AccentDot, ACCENT_LIGHT, ACCENT, 45)

local TitleLabel = Instance.new("TextLabel")
TitleLabel.Size = UDim2.new(0, 200, 0, 20)
TitleLabel.Position = UDim2.new(0, 34, 0, 6)
TitleLabel.BackgroundTransparency = 1
TitleLabel.Font = Enum.Font.GothamBold
TitleLabel.TextSize = 16
TitleLabel.TextColor3 = TEXT_MAIN
TitleLabel.TextXAlignment = Enum.TextXAlignment.Left
TitleLabel.Text = "VVV  •  GUI"
TitleLabel.Parent = Topbar

local SubtitleLabel = Instance.new("TextLabel")
SubtitleLabel.Size = UDim2.new(0, 200, 0, 14)
SubtitleLabel.Position = UDim2.new(0, 34, 0, 27)
SubtitleLabel.BackgroundTransparency = 1
SubtitleLabel.Font = Enum.Font.Gotham
SubtitleLabel.TextSize = 11
SubtitleLabel.TextColor3 = TEXT_SUB
SubtitleLabel.TextXAlignment = Enum.TextXAlignment.Left
SubtitleLabel.Text = "Interfaz de prueba"
SubtitleLabel.Parent = Topbar

local MinimizeButton = Instance.new("TextButton")
MinimizeButton.Size = UDim2.new(0, 32, 0, 32)
MinimizeButton.Position = UDim2.new(1, -76, 0, 8)
MinimizeButton.BackgroundColor3 = Color3.fromRGB(32, 32, 42)
MinimizeButton.BorderSizePixel = 0
MinimizeButton.Font = Enum.Font.GothamBold
MinimizeButton.TextSize = 16
MinimizeButton.TextColor3 = TEXT_SUB
MinimizeButton.Text = "—"
MinimizeButton.AutoButtonColor = false
MinimizeButton.Parent = Topbar
AddCorner(MinimizeButton, 8)
AddStroke(MinimizeButton, STROKE_COLOR, 1, 0.6)

local CloseButton = Instance.new("TextButton")
CloseButton.Size = UDim2.new(0, 32, 0, 32)
CloseButton.Position = UDim2.new(1, -40, 0, 8)
CloseButton.BackgroundColor3 = Color3.fromRGB(32, 32, 42)
CloseButton.BorderSizePixel = 0
CloseButton.Font = Enum.Font.GothamBold
CloseButton.TextSize = 13
CloseButton.TextColor3 = TEXT_SUB
CloseButton.Text = "✕"
CloseButton.AutoButtonColor = false
CloseButton.Parent = Topbar
AddCorner(CloseButton, 8)
AddStroke(CloseButton, STROKE_COLOR, 1, 0.6)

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
	CloseButton.TextColor3 = TEXT_SUB
end)

local Sidebar = Instance.new("Frame")
Sidebar.Name = "Sidebar"
Sidebar.Position = UDim2.new(0, 0, 0, 48)
Sidebar.Size = UDim2.new(0, 150, 1, -48)
Sidebar.BackgroundColor3 = BG_SIDEBAR
Sidebar.BorderSizePixel = 0
Sidebar.Parent = Window

local SidebarList = Instance.new("UIListLayout")
SidebarList.FillDirection = Enum.FillDirection.Vertical
SidebarList.HorizontalAlignment = Enum.HorizontalAlignment.Center
SidebarList.Padding = UDim.new(0, 8)
SidebarList.SortOrder = Enum.SortOrder.LayoutOrder
SidebarList.Parent = Sidebar
AddPadding(Sidebar, 12, 14, 12, 14)

local Content = Instance.new("Frame")
Content.Name = "Content"
Content.Position = UDim2.new(0, 150, 0, 48)
Content.Size = UDim2.new(1, -150, 1, -48)
Content.BackgroundTransparency = 1
Content.Parent = Window

local FloatingButton = Instance.new("TextButton")
FloatingButton.Name = "FloatingButton"
FloatingButton.AnchorPoint = Vector2.new(0.5, 0.5)
FloatingButton.Position = UDim2.new(0.5, 0, 0.5, 0)
FloatingButton.Size = UDim2.new(0, 56, 0, 56)
FloatingButton.BackgroundColor3 = ACCENT
FloatingButton.BorderSizePixel = 0
FloatingButton.Font = Enum.Font.GothamBold
FloatingButton.TextSize = 16
FloatingButton.TextColor3 = Color3.fromRGB(255, 255, 255)
FloatingButton.Text = "VVV"
FloatingButton.Visible = false
FloatingButton.Parent = ScreenGui
AddCorner(FloatingButton, 16)
AddStroke(FloatingButton, Color3.fromRGB(255, 255, 255), 1, 0.7)
AddGradient(FloatingButton, ACCENT_LIGHT, ACCENT, 45)

local Toast = Instance.new("Frame")
Toast.Name = "Toast"
Toast.AnchorPoint = Vector2.new(0.5, 1)
Toast.Position = UDim2.new(0.5, 0, 1, -20)
Toast.Size = UDim2.new(0, 260, 0, 40)
Toast.BackgroundColor3 = BG_CARD
Toast.BorderSizePixel = 0
Toast.Visible = false
Toast.Parent = ScreenGui
AddCorner(Toast, 10)
AddStroke(Toast, STROKE_COLOR, 1, 0.5)

local ToastLabel = Instance.new("TextLabel")
ToastLabel.Size = UDim2.new(1, -20, 1, 0)
ToastLabel.Position = UDim2.new(0, 10, 0, 0)
ToastLabel.BackgroundTransparency = 1
ToastLabel.Font = Enum.Font.Gotham
ToastLabel.TextSize = 13
ToastLabel.TextColor3 = TEXT_MAIN
ToastLabel.TextXAlignment = Enum.TextXAlignment.Center
ToastLabel.TextYAlignment = Enum.TextYAlignment.Center
ToastLabel.TextWrapped = true
ToastLabel.Text = ""
ToastLabel.Parent = Toast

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

local function CreateCard(parent, height)
	local card = Instance.new("Frame")
	card.Size = UDim2.new(1, 0, 0, height)
	card.BackgroundColor3 = BG_CARD
	card.BorderSizePixel = 0
	card.Parent = parent
	AddCorner(card, 10)
	AddStroke(card, STROKE_COLOR, 1, 0.75)
	return card
end

local function CreateSection(parent, text)
	local section = Instance.new("Frame")
	section.Size = UDim2.new(1, 0, 0, 24)
	section.BackgroundTransparency = 1
	section.Parent = parent
	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, 0, 1, 0)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextSize = 12
	label.TextColor3 = ACCENT_LIGHT
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Text = string.upper(text)
	label.Parent = section
	return section
end

local function CreateParagraph(parent, text)
	local paragraph = Instance.new("TextLabel")
	paragraph.Size = UDim2.new(1, 0, 0, 36)
	paragraph.BackgroundTransparency = 1
	paragraph.Font = Enum.Font.Gotham
	paragraph.TextSize = 12
	paragraph.TextColor3 = TEXT_SUB
	paragraph.TextXAlignment = Enum.TextXAlignment.Left
	paragraph.TextYAlignment = Enum.TextYAlignment.Top
	paragraph.TextWrapped = true
	paragraph.Text = text
	paragraph.Parent = parent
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
	local card = CreateCard(parent, 56)
	local nameLabel = Instance.new("TextLabel")
	nameLabel.Size = UDim2.new(1, -80, 0, 20)
	nameLabel.Position = UDim2.new(0, 14, 0, 10)
	nameLabel.BackgroundTransparency = 1
	nameLabel.Font = Enum.Font.GothamBold
	nameLabel.TextSize = 14
	nameLabel.TextColor3 = TEXT_MAIN
	nameLabel.TextXAlignment = Enum.TextXAlignment.Left
	nameLabel.Text = name
	nameLabel.Parent = card
	local descLabel = Instance.new("TextLabel")
	descLabel.Size = UDim2.new(1, -80, 0, 16)
	descLabel.Position = UDim2.new(0, 14, 0, 31)
	descLabel.BackgroundTransparency = 1
	descLabel.Font = Enum.Font.Gotham
	descLabel.TextSize = 11
	descLabel.TextColor3 = TEXT_SUB
	descLabel.TextXAlignment = Enum.TextXAlignment.Left
	descLabel.Text = description
	descLabel.Parent = card
	local track = Instance.new("TextButton")
	track.Size = UDim2.new(0, 46, 0, 26)
	track.Position = UDim2.new(1, -60, 0, 15)
	track.BackgroundColor3 = BG_TRACK
	track.BorderSizePixel = 0
	track.Text = ""
	track.AutoButtonColor = false
	track.Parent = card
	AddCorner(track, 13)
	local knob = Instance.new("Frame")
	knob.Size = UDim2.new(0, 20, 0, 20)
	knob.Position = UDim2.new(0, 3, 0, 3)
	knob.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	knob.BorderSizePixel = 0
	knob.Parent = track
	AddCorner(knob, 10)
	local state = defaultValue
	local function Refresh()
		if state then
			track.BackgroundColor3 = ACCENT
			Tween(knob, { Position = UDim2.new(0, 23, 0, 3) }, 0.15):Play()
		else
			track.BackgroundColor3 = BG_TRACK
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
	local card = CreateCard(parent, 72)
	local nameLabel = Instance.new("TextLabel")
	nameLabel.Size = UDim2.new(1, -90, 0, 20)
	nameLabel.Position = UDim2.new(0, 14, 0, 10)
	nameLabel.BackgroundTransparency = 1
	nameLabel.Font = Enum.Font.GothamBold
	nameLabel.TextSize = 14
	nameLabel.TextColor3 = TEXT_MAIN
	nameLabel.TextXAlignment = Enum.TextXAlignment.Left
	nameLabel.Text = name
	nameLabel.Parent = card
	local valueLabel = Instance.new("TextLabel")
	valueLabel.Size = UDim2.new(0, 70, 0, 20)
	valueLabel.Position = UDim2.new(1, -84, 0, 10)
	valueLabel.BackgroundTransparency = 1
	valueLabel.Font = Enum.Font.GothamBold
	valueLabel.TextSize = 13
	valueLabel.TextColor3 = ACCENT_LIGHT
	valueLabel.TextXAlignment = Enum.TextXAlignment.Right
	valueLabel.Parent = card
	local track = Instance.new("TextButton")
	track.Size = UDim2.new(1, -28, 0, 8)
	track.Position = UDim2.new(0, 14, 0, 44)
	track.BackgroundColor3 = BG_TRACK
	track.BorderSizePixel = 0
	track.Text = ""
	track.AutoButtonColor = false
	track.Parent = card
	AddCorner(track, 4)
	local fill = Instance.new("Frame")
	fill.Size = UDim2.new(0.5, 0, 1, 0)
	fill.BackgroundColor3 = ACCENT
	fill.BorderSizePixel = 0
	fill.Parent = track
	AddCorner(fill, 4)
	AddGradient(fill, ACCENT_LIGHT, ACCENT, 0)
	local knob = Instance.new("Frame")
	knob.Size = UDim2.new(0, 18, 0, 18)
	knob.Position = UDim2.new(0.5, -9, 0, -5)
	knob.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	knob.BorderSizePixel = 0
	knob.Parent = track
	AddCorner(knob, 9)
	AddStroke(knob, STROKE_COLOR, 1, 0.4)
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
	button.BackgroundColor3 = ACCENT
	button.BorderSizePixel = 0
	button.Font = Enum.Font.GothamBold
	button.TextSize = 14
	button.TextColor3 = Color3.fromRGB(255, 255, 255)
	button.Text = text
	button.AutoButtonColor = false
	button.Parent = parent
	AddCorner(button, 10)
	AddGradient(button, ACCENT_LIGHT, ACCENT, 45)
	button.MouseEnter:Connect(function()
		Tween(button, { BackgroundColor3 = ACCENT_LIGHT }, 0.12):Play()
	end)
	button.MouseLeave:Connect(function()
		Tween(button, { BackgroundColor3 = ACCENT }, 0.12):Play()
	end)
	button.MouseButton1Click:Connect(function()
		if callback then
			callback()
		end
	end)
	return button
end

local function CreateDropdown(parent, name, options, defaultIndex, callback)
	local card = CreateCard(parent, 56)
	local nameLabel = Instance.new("TextLabel")
	nameLabel.Size = UDim2.new(1, -80, 0, 20)
	nameLabel.Position = UDim2.new(0, 14, 0, 10)
	nameLabel.BackgroundTransparency = 1
	nameLabel.Font = Enum.Font.GothamBold
	nameLabel.TextSize = 14
	nameLabel.TextColor3 = TEXT_MAIN
	nameLabel.TextXAlignment = Enum.TextXAlignment.Left
	nameLabel.Text = name
	nameLabel.Parent = card
	local selected = options[defaultIndex] or options[1]
	local header = Instance.new("TextButton")
	header.Size = UDim2.new(0, 140, 0, 30)
	header.Position = UDim2.new(1, -154, 0, 13)
	header.BackgroundColor3 = Color3.fromRGB(16, 16, 22)
	header.BorderSizePixel = 0
	header.Font = Enum.Font.Gotham
	header.TextSize = 13
	header.TextColor3 = TEXT_MAIN
	header.Text = selected .. "  ▾"
	header.AutoButtonColor = false
	header.Parent = card
	AddCorner(header, 8)
	AddStroke(header, STROKE_COLOR, 1, 0.6)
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
			card.Size = UDim2.new(1, 0, 0, 56 + #options * 34 + 8)
			optionsFrame.Position = UDim2.new(0, 14, 0, 52)
			optionsFrame.Size = UDim2.new(1, -28, 0, #options * 34)
		else
			card.Size = UDim2.new(1, 0, 0, 56)
		end
	end)
	for _, option in ipairs(options) do
		local optionButton = Instance.new("TextButton")
		optionButton.Size = UDim2.new(1, 0, 0, 30)
		optionButton.BackgroundColor3 = Color3.fromRGB(16, 16, 22)
		optionButton.BorderSizePixel = 0
		optionButton.Font = Enum.Font.Gotham
		optionButton.TextSize = 13
		optionButton.TextColor3 = TEXT_SUB
		optionButton.Text = option
		optionButton.AutoButtonColor = false
		optionButton.Parent = optionsFrame
		AddCorner(optionButton, 8)
		optionButton.MouseButton1Click:Connect(function()
			selected = option
			header.Text = option .. "  ▾"
			expanded = false
			optionsFrame.Visible = false
			card.Size = UDim2.new(1, 0, 0, 56)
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
	local card = CreateCard(parent, 56)
	local nameLabel = Instance.new("TextLabel")
	nameLabel.Size = UDim2.new(1, -28, 0, 20)
	nameLabel.Position = UDim2.new(0, 14, 0, 10)
	nameLabel.BackgroundTransparency = 1
	nameLabel.Font = Enum.Font.GothamBold
	nameLabel.TextSize = 14
	nameLabel.TextColor3 = TEXT_MAIN
	nameLabel.TextXAlignment = Enum.TextXAlignment.Left
	nameLabel.Text = name
	nameLabel.Parent = card
	local box = Instance.new("TextBox")
	box.Size = UDim2.new(1, -28, 0, 26)
	box.Position = UDim2.new(0, 14, 0, 28)
	box.BackgroundColor3 = Color3.fromRGB(16, 16, 22)
	box.BorderSizePixel = 0
	box.Font = Enum.Font.Gotham
	box.TextSize = 13
	box.TextColor3 = TEXT_MAIN
	box.PlaceholderText = placeholder
	box.PlaceholderColor3 = TEXT_SUB
	box.Text = ""
	box.ClearTextOnFocus = false
	box.TextXAlignment = Enum.TextXAlignment.Left
	box.Parent = card
	AddCorner(box, 8)
	AddStroke(box, STROKE_COLOR, 1, 0.6)
	AddPadding(box, 10, 0, 10, 0)
	box.FocusLost:Connect(function(enterPressed)
		if enterPressed and callback then
			callback(box.Text)
		end
	end)
	return box
end

local function CreateColorPicker(parent, name, defaultColor, callback)
	local card = CreateCard(parent, 64)
	local nameLabel = Instance.new("TextLabel")
	nameLabel.Size = UDim2.new(1, -28, 0, 20)
	nameLabel.Position = UDim2.new(0, 14, 0, 8)
	nameLabel.BackgroundTransparency = 1
	nameLabel.Font = Enum.Font.GothamBold
	nameLabel.TextSize = 14
	nameLabel.TextColor3 = TEXT_MAIN
	nameLabel.TextXAlignment = Enum.TextXAlignment.Left
	nameLabel.Text = name
	nameLabel.Parent = card
	local palette = {
		Color3.fromRGB(124, 58, 237),
		Color3.fromRGB(59, 130, 246),
		Color3.fromRGB(16, 185, 129),
		Color3.fromRGB(245, 158, 11),
		Color3.fromRGB(239, 68, 68),
		Color3.fromRGB(236, 72, 153),
	}
	local selectedColor = defaultColor
	local swatches = {}
	for index, color in ipairs(palette) do
		local swatch = Instance.new("TextButton")
		swatch.Size = UDim2.new(0, 30, 0, 30)
		swatch.Position = UDim2.new(0, 14 + (index - 1) * 38, 0, 28)
		swatch.BackgroundColor3 = color
		swatch.BorderSizePixel = 0
		swatch.Text = ""
		swatch.AutoButtonColor = false
		swatch.Parent = card
		AddCorner(swatch, 8)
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

local tabs = {}
local tabButtons = {}
local activeTab = nil

local function CreateTab(name)
	local scroll = Instance.new("ScrollingFrame")
	scroll.Size = UDim2.new(1, 0, 1, 0)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 3
	scroll.ScrollBarImageColor3 = ACCENT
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
	button.Size = UDim2.new(1, -16, 0, 38)
	button.BackgroundColor3 = Color3.fromRGB(28, 28, 38)
	button.BorderSizePixel = 0
	button.Font = Enum.Font.GothamBold
	button.TextSize = 14
	button.TextColor3 = TEXT_SUB
	button.Text = "  " .. name
	button.TextXAlignment = Enum.TextXAlignment.Left
	button.AutoButtonColor = false
	button.Parent = Sidebar
	AddCorner(button, 10)
	button.MouseButton1Click:Connect(function()
		for tabName, tabScroll in pairs(tabs) do
			tabScroll.Visible = (tabName == name)
		end
		for tabName, tabButton in pairs(tabButtons) do
			if tabName == name then
				tabButton.BackgroundColor3 = ACCENT
				tabButton.TextColor3 = Color3.fromRGB(255, 255, 255)
			else
				tabButton.BackgroundColor3 = Color3.fromRGB(28, 28, 38)
				tabButton.TextColor3 = TEXT_SUB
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
local SettingsTab = CreateTab("Ajustes")

CreateSection(GeneralTab, "Bienvenida")
CreateParagraph(GeneralTab, "Esta es tu GUI propia, sin Rayfield y sin funciones. Solo la interfaz para probar en Delta y en cualquier executor.")
CreateDivider(GeneralTab)
CreateSection(GeneralTab, "Acciones")
CreateButton(GeneralTab, "Probar notificacion", function()
	ShowToast("La GUI funciona correctamente")
end)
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
CreateColorPicker(ControlsTab, "Color de acento", ACCENT, function(color)
	ShowToast("Color elegido")
end)

CreateSection(SettingsTab, "Ajustes")
CreateParagraph(SettingsTab, "Arrastra la ventana desde la barra superior. En movil usa el boton VVV flotante para volver a abrirla.")
CreateDivider(SettingsTab)
CreateToggle(SettingsTab, "Animaciones", "Activa las animaciones suaves", true, function(value)
	ShowToast("Animaciones: " .. tostring(value))
end)
CreateButton(SettingsTab, "Cerrar GUI", function()
	getgenv().VVV_GUI_LOADED = nil
	Tween(WindowScale, { Scale = 0.95 }, 0.15):Play()
	task.wait(0.2)
	ScreenGui:Destroy()
end)

tabButtons["General"].BackgroundColor3 = ACCENT
tabButtons["General"].TextColor3 = Color3.fromRGB(255, 255, 255)
tabs["General"].Visible = true
activeTab = "General"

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

ShowToast("VVV GUI cargada")
