-- VVV | ESP + Hitbox Expander (Rayfield Gen2)
-- Interfaz: Rayfield Gen2 oficial. Logica ESP/Hitbox propia, sin offsets inventados.
-- Loadstring:
-- loadstring(game:HttpGet("https://raw.githubusercontent.com/maneulgonzalez1012-cyber/vvv/arena/13c29f42-vvv/roblox/vvv_gui.lua"))()

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local LocalPlayer = Players.LocalPlayer

if getgenv().VVV_GUI_LOADED then
	warn("[VVV] GUI ya esta cargada.")
	return
end

-- Cargar Rayfield Gen2.
local Rayfield
do
	local ok, result = pcall(function()
		return loadstring(game:HttpGet("https://sirius.menu/gen2"))()
	end)
	if not ok or not result then
		warn("[VVV] No se pudo cargar Rayfield Gen2: " .. tostring(result))
		return
	end
	Rayfield = result
end

getgenv().VVV_GUI_LOADED = true

-- Config: todo valor dependiente del juego vive aqui.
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
local HotkeyConnection = nil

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
		return false
	end
	if not ESPRenderConnection then
		ESPRenderConnection = RunService.RenderStepped:Connect(UpdateESP)
	end
	return true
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

local function Cleanup()
	StopESP()
	StopHitbox()
	if HotkeyConnection then
		HotkeyConnection:Disconnect()
		HotkeyConnection = nil
	end
	for player in pairs(ESPObjects) do
		DestroyESP(player)
	end
	getgenv().VVV_GUI_LOADED = nil
end

-- Ventana Gen2 con sidebar.
local Window = Rayfield:CreateWindow({
	name = "VVV",
	subtitle = "ESP + Hitbox Expander",
	sidebarLayout = true,
	theme = "cobalt",
})

local ESPTab = Window:CreateTab({ name = "ESP" })
local HitboxTab = Window:CreateTab({ name = "Hitbox" })
local SettingsTab = Window:CreateTab({ name = "Ajustes" })

-- Pestaña ESP.
ESPTab:CreateSection({ name = "ESP general" })
ESPTab:CreateToggle({
	name = "ESP Activado",
	description = "Caja, nombre, distancia y vida sobre enemigos",
	value = false,
	flag = "ESPEnabled",
	callback = function(value)
		ESPConfig.ESPEnabled = value
		if value then
			local ok = StartESP()
			if not ok then
				Window:Notify({
					title = "ESP",
					content = "Drawing no disponible en este executor.",
					duration = 4,
				})
			end
		else
			StopESP()
		end
	end,
})
ESPTab:CreateToggle({
	name = "Caja",
	description = "Cuadro alrededor del jugador",
	value = true,
	flag = "ShowBox",
	callback = function(value)
		ESPConfig.ShowBox = value
	end,
})
ESPTab:CreateToggle({
	name = "Nombre",
	description = "Nombre sobre la caja",
	value = true,
	flag = "ShowName",
	callback = function(value)
		ESPConfig.ShowName = value
	end,
})
ESPTab:CreateToggle({
	name = "Distancia",
	description = "Distancia en studs",
	value = true,
	flag = "ShowDistance",
	callback = function(value)
		ESPConfig.ShowDistance = value
	end,
})
ESPTab:CreateToggle({
	name = "Vida",
	description = "Barra de salud lateral",
	value = true,
	flag = "ShowHealth",
	callback = function(value)
		ESPConfig.ShowHealth = value
	end,
})
ESPTab:CreateToggle({
	name = "Ignorar Equipo",
	description = "No marcar a tu propio equipo",
	value = true,
	flag = "TeamCheck",
	callback = function(value)
		ESPConfig.TeamCheck = value
	end,
})
ESPTab:CreateSection({ name = "Ajustes del ESP" })
ESPTab:CreateSlider({
	name = "Distancia Maxima",
	range = { 100, 2000 },
	increment = 50,
	suffix = " studs",
	value = 1000,
	flag = "MaxDistance",
	callback = function(value)
		ESPConfig.MaxDistance = value
	end,
})
ESPTab:CreateColorPicker({
	name = "Color de Caja",
	color = ESPConfig.BoxColor,
	flag = "BoxColor",
	callback = function(color)
		ESPConfig.BoxColor = color
	end,
})

-- Pestaña Hitbox.
HitboxTab:CreateSection({ name = "Hitbox Expander" })
HitboxTab:CreateToggle({
	name = "Hitbox Activado",
	description = "Expande el HRP de los enemigos",
	value = false,
	flag = "HitboxEnabled",
	callback = function(value)
		ESPConfig.HitboxEnabled = value
		if value then
			StartHitbox()
		else
			StopHitbox()
		end
	end,
})
HitboxTab:CreateSlider({
	name = "Tamano de Hitbox",
	range = { 2, 20 },
	increment = 0.5,
	suffix = " studs",
	value = 5,
	flag = "HitboxSize",
	callback = function(value)
		ESPConfig.HitboxSize = value
	end,
})
HitboxTab:CreateButton({
	name = "Restaurar Hitboxes",
	description = "Vuelve las cajas a su tamano original",
	callback = function()
		RestoreHitboxes()
		Window:Notify({
			title = "Hitbox",
			content = "Hitboxes restauradas.",
			duration = 3,
		})
	end,
})
HitboxTab:CreateSection({ name = "Avisos" })
HitboxTab:CreateButton({
	name = "Info de compatibilidad",
	description = "Aviso: si tu Delta esta desactualizado para la version actual de Roblox, puede dejar de inyectar hasta su update.",
	callback = function()
		Window:Notify({
			title = "Delta",
			content = "Mantene tu Delta actualizado con la version de Roblox.",
			duration = 5,
		})
	end,
})

-- Pestaña Ajustes.
SettingsTab:CreateSection({ name = "Apariencia" })
SettingsTab:CreateDropdown({
	name = "Tema",
	description = "Cambia el tema en vivo",
	options = { "default", "cobalt", "ember", "amethyst", "frost", "rose" },
	value = "cobalt",
	flag = "Theme",
	callback = function(selected)
		Window:ChangeTheme(selected)
	end,
})
SettingsTab:CreateSection({ name = "Sistema" })
SettingsTab:CreateButton({
	name = "Notificacion de prueba",
	description = "Comprueba que las notificaciones funcionan",
	callback = function()
		Window:Notify({
			title = "VVV",
			content = "Todo funciona correctamente.",
			duration = 4,
		})
	end,
})
SettingsTab:CreateButton({
	name = "Descargar Script",
	description = "Restaura todo y cierra la interfaz",
	callback = function()
		Cleanup()
		pcall(function()
			Window:Unload()
		end)
	end,
})

-- Tecla K para ocultar/mostrar la ventana.
HotkeyConnection = UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if gameProcessed then
		return
	end
	if input.KeyCode == Enum.KeyCode.K then
		Window:ToggleHide()
	end
end)

-- Jugadores que entran/salen: crear/destruir objetos ESP.
Players.PlayerAdded:Connect(function(player)
	if player ~= LocalPlayer then
		CreateESP(player)
	end
end)
Players.PlayerRemoving:Connect(function(player)
	DestroyESP(player)
end)
for _, player in ipairs(Players:GetPlayers()) do
	if player ~= LocalPlayer then
		CreateESP(player)
	end
end

-- Aviso de carga.
Window:Notify({
	title = "VVV",
	content = "ESP + Hitbox Expander cargado. Tecla K para ocultar.",
	duration = 5,
})
