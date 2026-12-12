-- VVV | ESP + Hitbox Expander (Rayfield Gen1 - compatible con Delta)
-- Loadstring:
-- loadstring(game:HttpGet("https://raw.githubusercontent.com/maneulgonzalez1012-cyber/vvv/arena/13c29f42-vvv/roblox/esp_hitbox_delta.lua"))()

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local LocalPlayer = Players.LocalPlayer

-- Config: todo valor dependiente del juego vive aqui.
local Settings = {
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
local RenderConnection = nil
local HeartbeatConnection = nil
local Running = true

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
	if not Settings.TeamCheck then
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

local function UpdateESP()
	if not Running then
		return
	end
	local Camera = workspace.CurrentCamera
	if not Camera then
		return
	end
	local viewportSize = Camera.ViewportSize
	if viewportSize.X <= 0 or viewportSize.Y <= 0 then
		return
	end

	for _, player in ipairs(Players:GetPlayers()) do
		if player == LocalPlayer then
			continue
		end
		local objects = ESPObjects[player]
		if not objects then
			if Settings.ESPEnabled then
				objects = CreateESP(player)
			end
			if not objects then
				continue
			end
		end

		if not Settings.ESPEnabled or IsSameTeam(player) then
			HideESP(objects)
			continue
		end

		local rootPart, humanoid = GetCharacterParts(player)
		if not rootPart or not humanoid or humanoid.Health <= 0 or humanoid.MaxHealth <= 0 then
			HideESP(objects)
			continue
		end

		local distance = (Camera.CFrame.Position - rootPart.Position).Magnitude
		if distance > Settings.MaxDistance or distance ~= distance then
			HideESP(objects)
			continue
		end

		local topWorld = rootPart.Position + Vector3.new(0, 3, 0)
		local bottomWorld = rootPart.Position - Vector3.new(0, 3, 0)
		local topScreen, topOnScreen = Camera:WorldToViewportPoint(topWorld)
		local bottomScreen, bottomOnScreen = Camera:WorldToViewportPoint(bottomWorld)
		if not topOnScreen or not bottomOnScreen then
			HideESP(objects)
			continue
		end

		local boxHeight = math.abs(topScreen.Y - bottomScreen.Y)
		if boxHeight < 2 or boxHeight > viewportSize.Y * 2 then
			HideESP(objects)
			continue
		end
		local boxWidth = boxHeight * 0.6
		local boxPosition = Vector2.new(topScreen.X - boxWidth / 2, topScreen.Y)

		if Settings.ShowBox then
			objects.Box.Position = boxPosition
			objects.Box.Size = Vector2.new(boxWidth, boxHeight)
			objects.Box.Color = Settings.BoxColor
			objects.Box.Visible = true
		else
			objects.Box.Visible = false
		end

		if Settings.ShowName then
			objects.Name.Position = Vector2.new(boxPosition.X + boxWidth / 2, boxPosition.Y - 14)
			objects.Name.Text = player.DisplayName or player.Name
			objects.Name.Color = Color3.fromRGB(255, 255, 255)
			objects.Name.Visible = true
		else
			objects.Name.Visible = false
		end

		if Settings.ShowDistance then
			objects.Distance.Position = Vector2.new(boxPosition.X + boxWidth / 2, boxPosition.Y + boxHeight + 2)
			objects.Distance.Text = string.format("%d studs", math.floor(distance))
			objects.Distance.Color = Color3.fromRGB(200, 200, 200)
			objects.Distance.Visible = true
		else
			objects.Distance.Visible = false
		end

		if Settings.ShowHealth then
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
end

local function ApplyHitboxes()
	if not Running then
		return
	end
	for part in pairs(OriginalHitbox) do
		if not part.Parent then
			OriginalHitbox[part] = nil
		end
	end
	if not Settings.HitboxEnabled then
		return
	end
	local size = Vector3.new(Settings.HitboxSize, Settings.HitboxSize, Settings.HitboxSize)
	for _, player in ipairs(Players:GetPlayers()) do
		if player == LocalPlayer then
			continue
		end
		if IsSameTeam(player) then
			continue
		end
		local rootPart = GetCharacterParts(player)
		if not rootPart then
			continue
		end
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

local function RestoreHitboxes()
	for part, original in pairs(OriginalHitbox) do
		if part.Parent then
			part.Size = original.Size
			part.CanCollide = original.CanCollide
		end
	end
	table.clear(OriginalHitbox)
end

local function Cleanup()
	Running = false
	if RenderConnection then
		RenderConnection:Disconnect()
		RenderConnection = nil
	end
	if HeartbeatConnection then
		HeartbeatConnection:Disconnect()
		HeartbeatConnection = nil
	end
	for player in pairs(ESPObjects) do
		DestroyESP(player)
	end
	RestoreHitboxes()
end

if getgenv().VVV_ESP_LOADED then
	warn("[VVV] ESP + Hitbox ya esta cargado.")
	return
end

local Rayfield
do
	local ok, result = pcall(function()
		return loadstring(game:HttpGet("https://sirius.menu/rayfield"))()
	end)
	if not ok or not result then
		warn("[VVV] No se pudo cargar Rayfield: " .. tostring(result))
		pcall(function()
			game:GetService("StarterGui"):SetCore("SendNotification", {
				Title = "VVV",
				Text = "No se pudo cargar Rayfield. Revisa tu internet.",
				Duration = 5,
			})
		end)
		return
	end
	Rayfield = result
end

local Window = Rayfield:CreateWindow({
	Name = "VVV | ESP + Hitbox",
	Icon = 0,
	LoadingTitle = "VVV",
	LoadingSubtitle = "ESP + Hitbox",
	ShowText = "VVV",
	Theme = "Default",
	ToggleUIKeybind = "K",
	ConfigurationSaving = { Enabled = false },
	Discord = { Enabled = false },
	KeySystem = false,
})
getgenv().VVV_ESP_LOADED = true

local ESPTab = Window:CreateTab("ESP", 4483362458)
ESPTab:CreateToggle({
	Name = "ESP Activado",
	CurrentValue = false,
	Flag = "ESPEnabled",
	Callback = function(Value)
		Settings.ESPEnabled = Value
		if not Value then
			HideAllESP()
		end
	end,
})
ESPTab:CreateToggle({
	Name = "Caja",
	CurrentValue = true,
	Flag = "ShowBox",
	Callback = function(Value)
		Settings.ShowBox = Value
	end,
})
ESPTab:CreateToggle({
	Name = "Nombre",
	CurrentValue = true,
	Flag = "ShowName",
	Callback = function(Value)
		Settings.ShowName = Value
	end,
})
ESPTab:CreateToggle({
	Name = "Distancia",
	CurrentValue = true,
	Flag = "ShowDistance",
	Callback = function(Value)
		Settings.ShowDistance = Value
	end,
})
ESPTab:CreateToggle({
	Name = "Vida",
	CurrentValue = true,
	Flag = "ShowHealth",
	Callback = function(Value)
		Settings.ShowHealth = Value
	end,
})
ESPTab:CreateToggle({
	Name = "Ignorar Equipo",
	CurrentValue = true,
	Flag = "TeamCheck",
	Callback = function(Value)
		Settings.TeamCheck = Value
	end,
})
ESPTab:CreateSlider({
	Name = "Distancia Maxima",
	Range = { 100, 2000 },
	Increment = 50,
	Suffix = " studs",
	CurrentValue = 1000,
	Flag = "MaxDistance",
	Callback = function(Value)
		Settings.MaxDistance = Value
	end,
})
ESPTab:CreateColorPicker({
	Name = "Color de Caja",
	Color = Color3.fromRGB(255, 255, 255),
	Flag = "BoxColor",
	Callback = function(Value)
		Settings.BoxColor = Value
	end,
})

local HitboxTab = Window:CreateTab("Hitbox Expander", 4483362458)
HitboxTab:CreateToggle({
	Name = "Hitbox Activado",
	CurrentValue = false,
	Flag = "HitboxEnabled",
	Callback = function(Value)
		Settings.HitboxEnabled = Value
		if not Value then
			RestoreHitboxes()
		end
	end,
})
HitboxTab:CreateSlider({
	Name = "Tamano de Hitbox",
	Range = { 2, 20 },
	Increment = 0.5,
	Suffix = " studs",
	CurrentValue = 5,
	Flag = "HitboxSize",
	Callback = function(Value)
		Settings.HitboxSize = Value
	end,
})
HitboxTab:CreateButton({
	Name = "Restaurar Hitboxes",
	Callback = function()
		RestoreHitboxes()
	end,
})
HitboxTab:CreateButton({
	Name = "Descargar Script",
	Callback = function()
		Cleanup()
		getgenv().VVV_ESP_LOADED = nil
		pcall(function()
			Rayfield:Destroy()
		end)
	end,
})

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

RenderConnection = RunService.RenderStepped:Connect(UpdateESP)
HeartbeatConnection = RunService.Heartbeat:Connect(ApplyHitboxes)
