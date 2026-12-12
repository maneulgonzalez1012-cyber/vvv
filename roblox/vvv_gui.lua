-- VVV | ESP + Hitbox Expander (Rayfield Gen2)
-- Interfaz: Rayfield Gen2 oficial. Logica ESP/Hitbox propia, sin offsets inventados.
-- Incluye diagnostico: 3 botones de prueba en Ajustes que reportan que falla.
-- Loadstring:
-- loadstring(game:HttpGet("https://raw.githubusercontent.com/maneulgonzalez1012-cyber/vvv/arena/13c29f42-vvv/roblox/vvv_gui.lua"))()

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local StarterGui = game:GetService("StarterGui")
local LocalPlayer = Players.LocalPlayer

-- Busca la GUI custom (ScreenGui "VVV_GUI") en gethui/CoreGui/PlayerGui.
local function FindCustomGUIScreen()
	local parents = {}
	if gethui then
		local ok, result = pcall(gethui)
		if ok and result then
			table.insert(parents, result)
		end
	end
	table.insert(parents, game:GetService("CoreGui"))
	local ok, playerGui = pcall(function()
		return LocalPlayer:WaitForChild("PlayerGui", 5)
	end)
	if ok and playerGui then
		table.insert(parents, playerGui)
	end
	for _, parent in ipairs(parents) do
		local okFind, found = pcall(function()
			return parent:FindFirstChild("VVV_GUI")
		end)
		if okFind and found then
			return found
		end
	end
	return nil
end

-- Guards: si Gen2 ya esta cargado, no duplicar. Si la GUI custom quedo abierta,
-- se cierra sola (el usuario cambio a Gen2) y se libera el guard viejo.
if getgenv().VVV_GEN2_LOADED then
	warn("[VVV] Gen2 ya esta cargado.")
	return
end
if getgenv().VVV_GUI_LOADED then
	local custom = FindCustomGUIScreen()
	if custom then
		pcall(function()
			custom:Destroy()
		end)
		print("[VVV] GUI custom cerrada automaticamente para cargar Gen2.")
	end
	getgenv().VVV_GUI_LOADED = nil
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
getgenv().VVV_GEN2_LOADED = true
print("[VVV] Rayfield Gen2 cargado.")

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

-- Devuelve true si dibujo algo para este jugador (util para diagnostico).
local function UpdateESPForPlayer(player, camera, viewportSize)
	local objects = ESPObjects[player]
	if not objects then
		if ESPConfig.ESPEnabled then
			objects = CreateESP(player)
		end
		if not objects then
			return false
		end
	end

	if not ESPConfig.ESPEnabled or IsSameTeam(player) then
		HideESP(objects)
		return false
	end

	local rootPart, humanoid = GetCharacterParts(player)
	if not rootPart or not humanoid or humanoid.Health <= 0 or humanoid.MaxHealth <= 0 then
		HideESP(objects)
		return false
	end

	local distance = (camera.CFrame.Position - rootPart.Position).Magnitude
	if distance > ESPConfig.MaxDistance or distance ~= distance then
		HideESP(objects)
		return false
	end

	local topWorld = rootPart.Position + Vector3.new(0, 3, 0)
	local bottomWorld = rootPart.Position - Vector3.new(0, 3, 0)
	local topScreen, topOnScreen = camera:WorldToViewportPoint(topWorld)
	local bottomScreen, bottomOnScreen = camera:WorldToViewportPoint(bottomWorld)
	if not topOnScreen or not bottomOnScreen then
		HideESP(objects)
		return false
	end

	local boxHeight = math.abs(topScreen.Y - bottomScreen.Y)
	if boxHeight < 2 or boxHeight > viewportSize.Y * 2 then
		HideESP(objects)
		return false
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

	return objects.Box.Visible or objects.Name.Visible or objects.Distance.Visible
end

-- Devuelve cuantas cajas dibujo en este cuadro.
local function UpdateESP()
	local camera = workspace.CurrentCamera
	if not camera then
		return 0
	end
	local viewportSize = camera.ViewportSize
	if viewportSize.X <= 0 or viewportSize.Y <= 0 then
		return 0
	end

	local drawn = 0
	for _, player in ipairs(Players:GetPlayers()) do
		if player ~= LocalPlayer then
			if UpdateESPForPlayer(player, camera, viewportSize) then
				drawn = drawn + 1
			end
		end
	end
	return drawn
end

-- Devuelve cuantos HRP toco en esta pasada.
local function ApplyHitboxes()
	for part in pairs(OriginalHitbox) do
		if not part.Parent then
			OriginalHitbox[part] = nil
		end
	end
	if not ESPConfig.HitboxEnabled then
		return 0
	end
	local size = Vector3.new(ESPConfig.HitboxSize, ESPConfig.HitboxSize, ESPConfig.HitboxSize)
	local applied = 0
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
				applied = applied + 1
			end
		end
	end
	return applied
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

-- Conexiones protegidas: un error se reporta una vez en la consola y en la GUI.
local ESPErrorReported = false
local HitboxErrorReported = false

local function SafeUpdateESP()
	local ok, err = pcall(UpdateESP)
	if not ok and not ESPErrorReported then
		ESPErrorReported = true
		warn("[VVV] Error en UpdateESP: " .. tostring(err))
	end
end

local function SafeApplyHitboxes()
	local ok, err = pcall(ApplyHitboxes)
	if not ok and not HitboxErrorReported then
		HitboxErrorReported = true
		warn("[VVV] Error en ApplyHitboxes: " .. tostring(err))
	end
end

local function StartESP()
	if not IsDrawingAvailable() then
		return false
	end
	if not ESPRenderConnection then
		ESPRenderConnection = RunService.RenderStepped:Connect(SafeUpdateESP)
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
		HitboxHeartbeatConnection = RunService.Heartbeat:Connect(SafeApplyHitboxes)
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
	getgenv().VVV_GEN2_LOADED = nil
	getgenv().VVV_GUI_LOADED = nil
end

-- Notificacion segura (nunca rompe un callback por error de Notify).
local Window
local function Notify(title, content, duration)
	if not Window then
		return
	end
	local ok, err = pcall(function()
		Window:Notify({
			title = title,
			content = content,
			duration = duration or 4,
		})
	end)
	if not ok then
		warn("[VVV] Notify fallo: " .. tostring(err))
	end
end

-- Diagnostico: prueban la logica sin depender de los interruptores.
local function TestEnvironment()
	local enemies = 0
	local withChar = 0
	for _, player in ipairs(Players:GetPlayers()) do
		if player ~= LocalPlayer then
			enemies = enemies + 1
			local rootPart = GetCharacterParts(player)
			if rootPart then
				withChar = withChar + 1
			end
		end
	end
	local drawing = IsDrawingAvailable()
	local camera = workspace.CurrentCamera ~= nil
	local msg = string.format(
		"Drawing: %s | Camara: %s | Enemigos: %d | Con personaje: %d",
		drawing and "OK" or "NO",
		camera and "OK" or "NO",
		enemies,
		withChar
	)
	Notify("Verificar entorno", msg, 8)
	print("[VVV] entorno: " .. msg)
end

local function TestESPFrame()
	local previous = ESPConfig.ESPEnabled
	ESPConfig.ESPEnabled = true
	local ok, result = pcall(UpdateESP)
	ESPConfig.ESPEnabled = previous
	if not ok then
		warn("[VVV] TestESP: " .. tostring(result))
		Notify("ESP test", "Error interno: mira la consola.", 6)
		return
	end
	local drawn = result or 0
	if drawn > 0 then
		Notify("ESP test", drawn .. " cajas dibujadas. Si las ves, Drawing funciona.", 6)
	else
		Notify("ESP test", "0 cajas. ¿Hay enemigos vivos y en pantalla?", 6)
	end
	if not previous then
		-- El ESP seguia apagado: deja ver las cajas 3 segundos y luego las oculta.
		task.delay(3, function()
			if not ESPConfig.ESPEnabled then
				HideAllESP()
			end
		end)
	end
	print("[VVV] TestESP drawn = " .. tostring(drawn))
end

local function TestHitboxOnce()
	local previous = ESPConfig.HitboxEnabled
	ESPConfig.HitboxEnabled = true
	local ok, result = pcall(ApplyHitboxes)
	ESPConfig.HitboxEnabled = previous
	if not ok then
		warn("[VVV] TestHitbox: " .. tostring(result))
		Notify("Hitbox test", "Error interno: mira la consola.", 6)
		return
	end
	local applied = result or 0
	if applied > 0 then
		Notify("Hitbox test", applied .. " HRP agrandados (prueba local). Usa Restaurar para volver.", 7)
	else
		Notify("Hitbox test", "0 HRP. ¿Hay enemigos con personaje?", 6)
	end
	print("[VVV] TestHitbox applied = " .. tostring(applied))
end

-- Construccion de la UI: cada pieza se crea con pcall para que un fallo
-- concreto no deje la GUI a medias sin avisar.
local buildErrors = {}

local function Try(label, fn)
	local ok, err = pcall(fn)
	if not ok then
		table.insert(buildErrors, label .. ": " .. tostring(err))
		warn("[VVV] " .. label .. " fallo: " .. tostring(err))
	end
end

local buildOk, buildErr = xpcall(function()
	local okWindow, errWindow = pcall(function()
		Window = Rayfield:CreateWindow({
			name = "VVV",
			subtitle = "ESP + Hitbox Expander",
			sidebarLayout = true,
			theme = "cobalt",
		})
	end)
	if not okWindow or not Window then
		error("CreateWindow: " .. tostring(errWindow))
	end

	local ESPTab, HitboxTab, SettingsTab

	Try("CreateTab ESP", function()
		ESPTab = Window:CreateTab({ name = "ESP" })
	end)
	Try("CreateTab Hitbox", function()
		HitboxTab = Window:CreateTab({ name = "Hitbox" })
	end)
	Try("CreateTab Ajustes", function()
		SettingsTab = Window:CreateTab({ name = "Ajustes" })
	end)

	if not ESPTab or not HitboxTab or not SettingsTab then
		error("No se pudieron crear las pestanas.")
	end

	-- Pestaña ESP.
	Try("ESP section", function()
		ESPTab:CreateSection({ name = "ESP general" })
	end)
	Try("ESP toggle", function()
		ESPTab:CreateToggle({
			name = "ESP Activado",
			description = "Caja, nombre, distancia y vida sobre enemigos",
			value = false,
			flag = "ESPEnabled",
			callback = function(value)
				print("[VVV] callback ESP = " .. tostring(value))
				ESPConfig.ESPEnabled = value
				if value then
					local ok = StartESP()
					if not ok then
						Notify("ESP", "Drawing no disponible en este executor.", 5)
					end
				else
					StopESP()
				end
			end,
		})
	end)
	Try("ESP box toggle", function()
		ESPTab:CreateToggle({
			name = "Caja",
			description = "Cuadro alrededor del jugador",
			value = true,
			flag = "ShowBox",
			callback = function(value)
				ESPConfig.ShowBox = value
			end,
		})
	end)
	Try("ESP name toggle", function()
		ESPTab:CreateToggle({
			name = "Nombre",
			description = "Nombre sobre la caja",
			value = true,
			flag = "ShowName",
			callback = function(value)
				ESPConfig.ShowName = value
			end,
		})
	end)
	Try("ESP distance toggle", function()
		ESPTab:CreateToggle({
			name = "Distancia",
			description = "Distancia en studs",
			value = true,
			flag = "ShowDistance",
			callback = function(value)
				ESPConfig.ShowDistance = value
			end,
		})
	end)
	Try("ESP health toggle", function()
		ESPTab:CreateToggle({
			name = "Vida",
			description = "Barra de salud lateral",
			value = true,
			flag = "ShowHealth",
			callback = function(value)
				ESPConfig.ShowHealth = value
			end,
		})
	end)
	Try("ESP team toggle", function()
		ESPTab:CreateToggle({
			name = "Ignorar Equipo",
			description = "No marcar a tu propio equipo",
			value = true,
			flag = "TeamCheck",
			callback = function(value)
				ESPConfig.TeamCheck = value
			end,
		})
	end)
	Try("ESP section 2", function()
		ESPTab:CreateSection({ name = "Ajustes del ESP" })
	end)
	Try("ESP slider", function()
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
	end)
	Try("ESP colorpicker", function()
		ESPTab:CreateColorPicker({
			name = "Color de Caja",
			color = ESPConfig.BoxColor,
			flag = "BoxColor",
			callback = function(color)
				ESPConfig.BoxColor = color
			end,
		})
	end)

	-- Pestaña Hitbox.
	Try("Hitbox section", function()
		HitboxTab:CreateSection({ name = "Hitbox Expander" })
	end)
	Try("Hitbox toggle", function()
		HitboxTab:CreateToggle({
			name = "Hitbox Activado",
			description = "Expande el HRP de los enemigos",
			value = false,
			flag = "HitboxEnabled",
			callback = function(value)
				print("[VVV] callback Hitbox = " .. tostring(value))
				ESPConfig.HitboxEnabled = value
				if value then
					StartHitbox()
				else
					StopHitbox()
				end
			end,
		})
	end)
	Try("Hitbox slider", function()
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
	end)
	Try("Hitbox restore button", function()
		HitboxTab:CreateButton({
			name = "Restaurar Hitboxes",
			description = "Vuelve las cajas a su tamano original",
			callback = function()
				RestoreHitboxes()
				Notify("Hitbox", "Hitboxes restauradas.", 3)
			end,
		})
	end)

	-- Pestaña Ajustes.
	Try("Settings section", function()
		SettingsTab:CreateSection({ name = "Apariencia" })
	end)
	Try("Settings theme dropdown", function()
		SettingsTab:CreateDropdown({
			name = "Tema",
			description = "Cambia el tema en vivo",
			options = { "default", "cobalt", "ember", "amethyst", "frost", "rose" },
			value = "cobalt",
			flag = "Theme",
			callback = function(selected)
				print("[VVV] tema = " .. tostring(selected))
				pcall(function()
					Window:ChangeTheme(selected)
				end)
			end,
		})
	end)
	Try("Settings diag section", function()
		SettingsTab:CreateSection({ name = "Diagnostico" })
	end)
	Try("Settings test env", function()
		SettingsTab:CreateButton({
			name = "Verificar entorno",
			description = "Reporta Drawing, camara, enemigos y personajes",
			callback = function()
				TestEnvironment()
			end,
		})
	end)
	Try("Settings test esp", function()
		SettingsTab:CreateButton({
			name = "Probar ESP (1 cuadro)",
			description = "Dibuja una vez y cuenta las cajas",
			callback = function()
				TestESPFrame()
			end,
		})
	end)
	Try("Settings test hitbox", function()
		SettingsTab:CreateButton({
			name = "Probar Hitbox (1 vez)",
			description = "Agranda HRP una vez y cuenta a cuantos toco",
			callback = function()
				TestHitboxOnce()
			end,
		})
	end)
	Try("Settings unload", function()
		SettingsTab:CreateSection({ name = "Sistema" })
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
	end)

	-- Tecla K para ocultar/mostrar la ventana.
	HotkeyConnection = UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed then
			return
		end
		if input.KeyCode == Enum.KeyCode.K then
			pcall(function()
				Window:ToggleHide()
			end)
		end
	end)
end, debug.traceback)

if not buildOk then
	getgenv().VVV_GEN2_LOADED = nil
	warn("[VVV] Error construyendo la UI Gen2:\n" .. tostring(buildErr))
	if Window then
		pcall(function()
			Window:Unload()
		end)
	end
	pcall(function()
		StarterGui:SetCore("SendNotification", {
			Title = "VVV",
			Text = "Error al construir la UI. Mira la consola del executor.",
			Duration = 6,
		})
	end)
	return
end

-- Errores parciales: se listan en consola y se avisa en la GUI.
if #buildErrors > 0 then
	warn("[VVV] " .. #buildErrors .. " elementos fallaron al construir:")
	for _, entry in ipairs(buildErrors) do
		warn("  - " .. entry)
	end
	Notify("VVV", #buildErrors .. " elementos fallaron. Mira la consola.", 7)
end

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

-- Carga: aviso con estado del entorno.
local enemies = math.max(#Players:GetPlayers() - 1, 0)
local drawingStatus = IsDrawingAvailable() and "OK" or "NO"
Notify(
	"VVV",
	string.format("Gen2 cargado · Drawing: %s · Enemigos: %d · Tecla K oculta/muestra", drawingStatus, enemies),
	7
)
print(string.format("[VVV] Gen2 cargado | Drawing: %s | Jugadores: %d | buildErrors: %d",
	drawingStatus, #Players:GetPlayers(), #buildErrors))
