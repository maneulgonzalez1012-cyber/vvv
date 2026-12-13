-- VVV | ESP + Hitbox Expander (Rayfield Gen2)
-- ESP UNIVERSAL: Highlight + BillboardGui (instancias estandar de Roblox).
-- No usa Drawing ni APIs del executor: funciona en cualquier executor si o si.
-- Hitbox: cambio de propiedades del HRP (igual de universal).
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
	HitboxVisible = true,
	HitboxNoQuery = false,
}

-- ============================================================
-- ESP UNIVERSAL (Highlight + BillboardGui)
-- Solo usa Instance.new y propiedades estandar: sin Drawing,
-- sin gethui obligatorio, sin getcustomasset. Cualquier executor.
-- ============================================================

local ESPObjects = {}
local ESPContainer = nil
local OriginalHitbox = {}
local ESPRenderConnection = nil
local HitboxHeartbeatConnection = nil
local HitboxRenderConnection = nil
local HitboxSteppedConnection = nil
local HotkeyConnection = nil
local HitboxReverts = 0
local RevertNoticeShown = false

local function GetESPParent()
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

local function EnsureContainer()
	if ESPContainer and ESPContainer.Parent then
		return ESPContainer
	end
	ESPContainer = Instance.new("ScreenGui")
	ESPContainer.Name = "VVV_ESP_CONTAINER"
	ESPContainer.ResetOnSpawn = false
	ESPContainer.Parent = GetESPParent()
	return ESPContainer
end

local function GetCharacterParts(player)
	local character = player and player.Character
	if not character then
		return nil, nil, nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local rootPart = character:FindFirstChild("HumanoidRootPart")
	if not humanoid or not rootPart or not rootPart:IsA("BasePart") then
		return nil, nil, nil
	end
	return rootPart, humanoid, character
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

local function AddRound(obj, radius)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = obj
end

local function CreateESP(player)
	if ESPObjects[player] then
		return ESPObjects[player]
	end
	local container = EnsureContainer()

	-- Caja: Highlight estandar de Roblox ( AlwaysOnTop = visible a traves de paredes ).
	local highlight = Instance.new("Highlight")
	highlight.Name = "VVV_Highlight"
	highlight.FillColor = ESPConfig.BoxColor
	highlight.OutlineColor = ESPConfig.BoxColor
	highlight.FillTransparency = 0.72
	highlight.OutlineTransparency = 0
	highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	highlight.Enabled = false
	highlight.Parent = container

	-- Etiqueta: BillboardGui estandar (nombre + distancia + barra de vida).
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "VVV_Billboard"
	billboard.Size = UDim2.new(0, 150, 0, 54)
	billboard.StudsOffset = Vector3.new(0, 3.5, 0)
	billboard.AlwaysOnTop = true
	billboard.MaxDistance = ESPConfig.MaxDistance
	billboard.Enabled = false
	billboard.Parent = container

	local nameLabel = Instance.new("TextLabel")
	nameLabel.Name = "NameLabel"
	nameLabel.Size = UDim2.new(1, 0, 0, 17)
	nameLabel.BackgroundTransparency = 1
	nameLabel.Font = Enum.Font.GothamBold
	nameLabel.TextSize = 14
	nameLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	nameLabel.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
	nameLabel.TextStrokeTransparency = 0.35
	nameLabel.Text = player.DisplayName or player.Name
	nameLabel.Parent = billboard

	local distanceLabel = Instance.new("TextLabel")
	distanceLabel.Name = "DistanceLabel"
	distanceLabel.Position = UDim2.new(0, 0, 0, 17)
	distanceLabel.Size = UDim2.new(1, 0, 0, 13)
	distanceLabel.BackgroundTransparency = 1
	distanceLabel.Font = Enum.Font.Gotham
	distanceLabel.TextSize = 12
	distanceLabel.TextColor3 = Color3.fromRGB(225, 225, 230)
	distanceLabel.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
	distanceLabel.TextStrokeTransparency = 0.5
	distanceLabel.Text = ""
	distanceLabel.Parent = billboard

	local healthBG = Instance.new("Frame")
	healthBG.Name = "HealthBG"
	healthBG.Position = UDim2.new(0, 0, 0, 34)
	healthBG.Size = UDim2.new(1, 0, 0, 8)
	healthBG.BackgroundColor3 = Color3.fromRGB(18, 18, 18)
	healthBG.BackgroundTransparency = 0.25
	healthBG.BorderSizePixel = 0
	healthBG.Parent = billboard
	AddRound(healthBG, 4)

	local healthFill = Instance.new("Frame")
	healthFill.Name = "HealthFill"
	healthFill.Size = UDim2.new(1, 0, 1, 0)
	healthFill.BackgroundColor3 = Color3.fromRGB(0, 200, 80)
	healthFill.BorderSizePixel = 0
	healthFill.Parent = healthBG
	AddRound(healthFill, 4)

	local objects = {
		Highlight = highlight,
		Billboard = billboard,
		Name = nameLabel,
		Distance = distanceLabel,
		HealthBG = healthBG,
		HealthFill = healthFill,
	}
	ESPObjects[player] = objects
	return objects
end

local function DestroyESP(player)
	local objects = ESPObjects[player]
	if not objects then
		return
	end
	pcall(function()
		objects.Highlight:Destroy()
	end)
	pcall(function()
		objects.Billboard:Destroy()
	end)
	ESPObjects[player] = nil
end

local function HideESP(objects)
	if not objects then
		return
	end
	objects.Highlight.Enabled = false
	objects.Highlight.Adornee = nil
	objects.Billboard.Enabled = false
	objects.Billboard.Adornee = nil
end

local function HideAllESP()
	for _, objects in pairs(ESPObjects) do
		HideESP(objects)
	end
end

-- Devuelve true si mostro algo a este jugador (para diagnostico).
local function UpdateESPForPlayer(player, camera)
	local objects = ESPObjects[player]

	-- Si las instancias fueron destruidas (p. ej. el contenedor), se recrean.
	if objects and (not objects.Highlight.Parent or not objects.Billboard.Parent) then
		ESPObjects[player] = nil
		objects = nil
	end

	local rootPart, humanoid, character = GetCharacterParts(player)
	if not objects then
		if ESPConfig.ESPEnabled and character then
			objects = CreateESP(player)
		end
		if not objects then
			return false
		end
	end

	local shouldShow = ESPConfig.ESPEnabled
		and character ~= nil
		and rootPart ~= nil
		and humanoid ~= nil
		and humanoid.Health > 0
		and humanoid.MaxHealth > 0
		and not IsSameTeam(player)

	local distance = 0
	if rootPart then
		distance = (camera.CFrame.Position - rootPart.Position).Magnitude
		if distance ~= distance or distance > ESPConfig.MaxDistance then
			shouldShow = false
		end
	end

	if not shouldShow then
		HideESP(objects)
		return false
	end

	-- Caja (Highlight).
	objects.Highlight.Enabled = ESPConfig.ShowBox
	objects.Highlight.Adornee = character
	objects.Highlight.FillColor = ESPConfig.BoxColor
	objects.Highlight.OutlineColor = ESPConfig.BoxColor

	-- Etiqueta (BillboardGui).
	local head = character:FindFirstChild("Head") or rootPart
	objects.Billboard.Adornee = head
	objects.Billboard.MaxDistance = ESPConfig.MaxDistance
	objects.Billboard.Enabled = true

	objects.Name.Visible = ESPConfig.ShowName
	objects.Name.Text = player.DisplayName or player.Name

	objects.Distance.Visible = ESPConfig.ShowDistance
	objects.Distance.Text = string.format("%d studs", math.floor(distance))

	local fraction = math.clamp(humanoid.Health / humanoid.MaxHealth, 0, 1)
	objects.HealthBG.Visible = ESPConfig.ShowHealth
	objects.HealthFill.Size = UDim2.new(fraction, 0, 1, 0)
	objects.HealthFill.BackgroundColor3 = Color3.fromRGB(
		math.floor(255 * (1 - fraction)),
		math.floor(255 * fraction),
		0
	)

	return true
end

-- Devuelve cuantos jugadores se mostraron en este cuadro.
local function UpdateESP()
	local camera = workspace.CurrentCamera
	if not camera then
		return 0
	end
	EnsureContainer()

	local shown = 0
	for _, player in ipairs(Players:GetPlayers()) do
		if player ~= LocalPlayer then
			if UpdateESPForPlayer(player, camera) then
				shown = shown + 1
			end
		end
	end
	return shown
end

-- ============================================================
-- HITBOX EXPANDER (universal: cambio de propiedades del HRP)
-- ============================================================

-- Notificacion segura (nunca rompe un callback por error de Notify).
-- Se define aqui porque ApplyHitboxes la usa para avisar de reverts.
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
				local entry = OriginalHitbox[rootPart]
				if not entry then
					-- Guarda TODAS las propiedades originales antes de tocar nada.
					entry = {
						Size = rootPart.Size,
						CanCollide = rootPart.CanCollide,
						Massless = rootPart.Massless,
						Transparency = rootPart.Transparency,
						Color = rootPart.Color,
						Material = rootPart.Material,
						CanQuery = rootPart.CanQuery,
						CanTouch = rootPart.CanTouch,
					}
					OriginalHitbox[rootPart] = entry
				end
				-- Detector de reverts: si el tamano cambio sin que nosotros lo
				-- cambiemos, algo lo reseteo (anti-cheat local o servidor).
				if entry.LastSetSize and rootPart.Size ~= entry.LastSetSize then
					HitboxReverts = HitboxReverts + 1
					if not RevertNoticeShown then
						RevertNoticeShown = true
						warn("[VVV] Algo reseteo el tamano del HRP. Reverts: " .. HitboxReverts)
						Notify("Hitbox", "El juego esta reseteando el tamano (anti-cheat). Baja el tamano o revisa Estado del hitbox.", 8)
					end
				end
				rootPart.Size = size
				entry.LastSetSize = size
				rootPart.CanCollide = false
				rootPart.Massless = true
				rootPart.CanTouch = true
				if ESPConfig.HitboxNoQuery then
					rootPart.CanQuery = false
				else
					rootPart.CanQuery = entry.CanQuery
				end
				if ESPConfig.HitboxVisible then
					-- Caja roja neón: prueba visual de que el tamano aplica.
					rootPart.Transparency = 0.4
					rootPart.Color = Color3.fromRGB(255, 60, 60)
					rootPart.Material = Enum.Material.Neon
				else
					rootPart.Transparency = entry.Transparency
					rootPart.Color = entry.Color
					rootPart.Material = entry.Material
				end
				applied = applied + 1
			end
		end
	end
	return applied
end

local function RestoreHitboxes()
	for part, original in pairs(OriginalHitbox) do
		if part.Parent then
			pcall(function()
				part.Size = original.Size
				part.CanCollide = original.CanCollide
				part.Massless = original.Massless
				part.Transparency = original.Transparency
				part.Color = original.Color
				part.Material = original.Material
				part.CanQuery = original.CanQuery
				part.CanTouch = original.CanTouch
			end)
		end
	end
	table.clear(OriginalHitbox)
end

-- Conexiones protegidas: un error se reporta una vez en la consola.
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
	-- Se aplica en Stepped + RenderStepped (como los expanders clasicos) Y en
	-- Heartbeat (tras la fisica): tres puntos por cuadro para re-aplicar
	-- aunque el juego lo resetee en otro momento del frame.
	HitboxReverts = 0
	RevertNoticeShown = false
	if not HitboxRenderConnection then
		HitboxRenderConnection = RunService.RenderStepped:Connect(SafeApplyHitboxes)
	end
	if not HitboxHeartbeatConnection then
		HitboxHeartbeatConnection = RunService.Heartbeat:Connect(SafeApplyHitboxes)
	end
	if not HitboxSteppedConnection then
		HitboxSteppedConnection = RunService.Stepped:Connect(SafeApplyHitboxes)
	end
end

local function StopHitbox()
	if HitboxRenderConnection then
		HitboxRenderConnection:Disconnect()
		HitboxRenderConnection = nil
	end
	if HitboxHeartbeatConnection then
		HitboxHeartbeatConnection:Disconnect()
		HitboxHeartbeatConnection = nil
	end
	if HitboxSteppedConnection then
		HitboxSteppedConnection:Disconnect()
		HitboxSteppedConnection = nil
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
	if ESPContainer then
		pcall(function()
			ESPContainer:Destroy()
		end)
		ESPContainer = nil
	end
	getgenv().VVV_GEN2_LOADED = nil
	getgenv().VVV_GUI_LOADED = nil
end

-- ============================================================
-- DIAGNOSTICO: prueban la logica sin depender de los interruptores.
-- ============================================================

local function TestEnvironment()
	local enemies = 0
	local withChar = 0
	for _, player in ipairs(Players:GetPlayers()) do
		if player ~= LocalPlayer then
			enemies = enemies + 1
			local _, _, character = GetCharacterParts(player)
			if character then
				withChar = withChar + 1
			end
		end
	end

	-- Prueba real: crear un Highlight y un BillboardGui, parentearlos y destruirlos.
	local instanceTest = "OK"
	local okTest = pcall(function()
		local container = EnsureContainer()
		local hl = Instance.new("Highlight")
		hl.Parent = container
		local bb = Instance.new("BillboardGui")
		bb.Parent = container
		hl:Destroy()
		bb:Destroy()
	end)
	if not okTest then
		instanceTest = "FALLO"
	end

	local msg = string.format(
		"Highlight/Billboard: %s | Enemigos: %d | Con personaje: %d",
		instanceTest,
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
	local shown = result or 0
	if shown > 0 then
		Notify("ESP test", shown .. " jugadores marcados (caja + etiqueta).", 6)
	else
		Notify("ESP test", "0 marcados. ¿Hay enemigos vivos, no de tu equipo y en rango?", 6)
	end
	if not previous then
		task.delay(3, function()
			if not ESPConfig.ESPEnabled then
				HideAllESP()
			end
		end)
	end
	print("[VVV] TestESP shown = " .. tostring(shown))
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
		Notify("Hitbox test", applied .. " HRP agrandados y en rojo. Se restauran solos en 3 s.", 7)
	else
		Notify("Hitbox test", "0 HRP. ¿Hay enemigos con personaje?", 6)
	end
	if not previous then
		task.delay(3, function()
			if not ESPConfig.HitboxEnabled then
				RestoreHitboxes()
			end
		end)
	end
	print("[VVV] TestHitbox applied = " .. tostring(applied))
end

-- Estado del hitbox: tamano actual vs esperado + reverts detectados.
local function TestHitboxStatus()
	local expected = ESPConfig.HitboxSize
	local tracked, mismatched = 0, 0
	for _, player in ipairs(Players:GetPlayers()) do
		if player ~= LocalPlayer then
			local rootPart = GetCharacterParts(player)
			if rootPart and OriginalHitbox[rootPart] then
				tracked = tracked + 1
				if math.abs(rootPart.Size.X - expected) > 0.01 then
					mismatched = mismatched + 1
				end
			end
		end
	end
	local msg
	if tracked == 0 then
		msg = "Sin HRP rastreados: activa Hitbox y busca enemigos vivos."
	elseif HitboxReverts > 0 then
		msg = string.format("Reverts: %d. %d/%d con tamano distinto a %.1f. El juego lo resetea: baja el tamano.", HitboxReverts, mismatched, tracked, expected)
	elseif mismatched > 0 then
		msg = string.format("%d/%d con tamano inesperado. Se re-aplica solo.", mismatched, tracked)
	else
		msg = string.format("OK: %d HRP a %.1f studs, 0 reverts. Si a tamanos altos no registra, es validacion del juego (rango/servidor).", tracked, expected)
	end
	Notify("Estado del hitbox", msg, 8)
	print("[VVV] " .. msg)
end

-- ============================================================
-- CONSTRUCCION DE LA UI (Rayfield Gen2): cada pieza con pcall
-- para que un fallo concreto no deje la GUI a medias sin avisar.
-- ============================================================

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
					StartESP()
				else
					StopESP()
				end
			end,
		})
	end)
	Try("ESP box toggle", function()
		ESPTab:CreateToggle({
			name = "Caja",
			description = "Resaltado alrededor del jugador",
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
			description = "Nombre sobre la cabeza",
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
			description = "Barra de salud bajo el nombre",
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
					SafeApplyHitboxes()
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
	Try("Hitbox visible toggle", function()
		HitboxTab:CreateToggle({
			name = "Ver Hitbox",
			description = "Caja roja neón para confirmar que aplica",
			value = true,
			flag = "HitboxVisible",
			callback = function(value)
				ESPConfig.HitboxVisible = value
				SafeApplyHitboxes()
			end,
		})
	end)
	Try("Hitbox noquery toggle", function()
		HitboxTab:CreateToggle({
			name = "Atravesar raycasts",
			description = "El HRP agrandado no interrumpe raycasts (prueba si el juego detecta por partes especificas)",
			value = false,
			flag = "HitboxNoQuery",
			callback = function(value)
				ESPConfig.HitboxNoQuery = value
				SafeApplyHitboxes()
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
			description = "Prueba crear Highlight/Billboard y cuenta enemigos",
			callback = function()
				TestEnvironment()
			end,
		})
	end)
	Try("Settings test esp", function()
		SettingsTab:CreateButton({
			name = "Probar ESP (1 cuadro)",
			description = "Marca una vez y cuenta a cuantos jugadores",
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
	Try("Settings hitbox status", function()
		SettingsTab:CreateButton({
			name = "Estado del hitbox",
			description = "Tamano actual, reverts detectados y si algo lo resetea",
			callback = function()
				TestHitboxStatus()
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

-- Carga: aviso con estado.
local enemies = math.max(#Players:GetPlayers() - 1, 0)
Notify(
	"VVV",
	string.format("ESP universal (Highlight+Billboard) listo · Enemigos: %d · Tecla K oculta/muestra", enemies),
	7
)
print(string.format("[VVV] Gen2 cargado | ESP: Highlight+Billboard (universal) | Jugadores: %d | buildErrors: %d",
	#Players:GetPlayers(), #buildErrors))
