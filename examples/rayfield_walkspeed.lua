-- Vanta — Rayfield Gen 2 GUI: WalkSpeed, JumpPower, ESP, Hitbox (Roblox / executor)
--
-- Loadstring (una línea):
--   loadstring(game:HttpGet("https://raw.githubusercontent.com/maneulgonzalez1012-cyber/vvv/arena/db48e9ad-vvv/examples/rayfield_walkspeed.lua"))()
--
-- Rayfield Gen 2: https://sirius.menu/gen2 (build stable oficial,
-- repo SiriusSoftwareLtd/rayfield-gen2). API verificada contra
-- example.client.luau y docs.sirius.menu/rayfield-gen2.
--
-- Alcance: solo Roblox estándar (Humanoid.WalkSpeed/JumpPower/UseJumpPower,
-- Highlight, BillboardGui). Sin datos de juegos concretos.
-- Walk/jump se re-aplican en RenderStepped + Stepped + Heartbeat para ganarle
-- a juegos que reescriben esas propiedades en cualquier evento del frame.
-- Hitbox: redimensiona todas las partes del cuerpo de otros jugadores (R6/R15)
-- con captura/restore por parte, Massless/CanCollide controlados y hook de
-- __newindex para Size si el executor lo permite. Detección solo cliente:
-- un hitreg del servidor no se afecta.

-- Si el loadstring falla (bloqueo de red, executor sin HttpGet), que el fallo
-- sea visible en consola en vez de morir en silencio.
local Rayfield do
	local ok, result = pcall(function()
		return loadstring(game:HttpGet("https://sirius.menu/gen2"))()
	end)
	if not ok then
		error("Vanta: no se pudo cargar Rayfield Gen2 — " .. tostring(result), 0)
	end
	Rayfield = result
end

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local LocalPlayer = Players.LocalPlayer

-- ── Estado ────────────────────────────────────────────────
local DEFAULT_WALKSPEED = 16 -- default del motor
local DEFAULT_JUMPPOWER = 50 -- default del motor

local CurrentWalkSpeed = DEFAULT_WALKSPEED
local CurrentJumpPower = DEFAULT_JUMPPOWER

-- Armados solo cuando el valor elegido difiere del default: sin eso, fijar
-- 16/50 pisaría juegos que usan su propio WalkSpeed o JumpHeight.
local WalkArmed = CurrentWalkSpeed ~= DEFAULT_WALKSPEED
local JumpArmed = CurrentJumpPower ~= DEFAULT_JUMPPOWER
-- "Se forzó un valor no-default": da la señal de restaurar una sola vez
-- cuando el usuario vuelve al default.
local WalkWasArmed = false
local JumpWasArmed = false

local ESPEnabled = false
local HitboxEnabled = false
local ShowHitbox = false
local CurrentHitboxSize = 10

local ESP_HIGHLIGHT = "VantaESPHighlight"
local ESP_BOARD = "VantaESPBoard"

-- Originales por Humanoid (weak keys: el humanoide destruido se recolecta).
local MovementOriginals = setmetatable({}, { __mode = "k" })
-- Originales por HumanoidRootPart: tamaño y transparencia antes de tocarlos.
local HitboxOriginals = setmetatable({}, { __mode = "k" })

local RenderConn = nil
local MovementConns = {}

-- ── Movimiento ────────────────────────────────────────────
local function ApplyMovement(humanoid)
	local original = MovementOriginals[humanoid]
	if not original then
		original = {
			walk = humanoid.WalkSpeed,
			useJumpPower = humanoid.UseJumpPower,
			jumpPower = humanoid.JumpPower,
		}
		MovementOriginals[humanoid] = original
	end

	if WalkArmed then
		if humanoid.WalkSpeed ~= CurrentWalkSpeed then
			humanoid.WalkSpeed = CurrentWalkSpeed
		end
		WalkWasArmed = true
	elseif WalkWasArmed then
		-- vuelta al default: restaurar lo que el juego tenía, una sola vez
		if humanoid.WalkSpeed ~= original.walk then
			humanoid.WalkSpeed = original.walk
		end
		WalkWasArmed = false
	end

	if JumpArmed then
		if not humanoid.UseJumpPower or humanoid.JumpPower ~= CurrentJumpPower then
			humanoid.UseJumpPower = true
			humanoid.JumpPower = CurrentJumpPower
		end
		JumpWasArmed = true
	elseif JumpWasArmed then
		if humanoid.UseJumpPower ~= original.useJumpPower then
			humanoid.UseJumpPower = original.useJumpPower
		end
		if humanoid.JumpPower ~= original.jumpPower then
			humanoid.JumpPower = original.jumpPower
		end
		JumpWasArmed = false
	end
end

local function ApplyMovementToCurrent()
	local character = LocalPlayer.Character
	if not character then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		ApplyMovement(humanoid)
	end
end

-- Enforcement en los TRES eventos del frame. Los juegos que reescriben
-- WalkSpeed/JumpPower en Stepped o Heartbeat nos ganarían si solo corriéramos
-- en RenderStepped; al conectarnos después que el juego, corremos después de
-- ellos dentro de cada evento y el valor que ve la física es el nuestro.
local function SyncMovementConn()
	local needed = WalkArmed or JumpArmed
	if needed and #MovementConns == 0 then
		local function tick()
			local character = LocalPlayer.Character
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			if humanoid then
				ApplyMovement(humanoid)
			end
		end
		MovementConns[#MovementConns + 1] = RunService.RenderStepped:Connect(tick)
		MovementConns[#MovementConns + 1] = RunService.Stepped:Connect(tick)
		MovementConns[#MovementConns + 1] = RunService.Heartbeat:Connect(tick)
	elseif not needed and #MovementConns > 0 then
		for _, conn in ipairs(MovementConns) do
			conn:Disconnect()
		end
		table.clear(MovementConns)
	end
end

-- ── ESP ───────────────────────────────────────────────────
local function ESPColorFor(player)
	local myTeam = LocalPlayer.Team
	if myTeam and player.Team and player.Team == myTeam then
		return Color3.fromRGB(80, 220, 90)
	end
	return Color3.fromRGB(255, 64, 64)
end

local function UpdateESPFor(player, character, camera)
	local highlight = character:FindFirstChild(ESP_HIGHLIGHT)
	if not highlight then
		highlight = Instance.new("Highlight")
		highlight.Name = ESP_HIGHLIGHT
		highlight.FillTransparency = 0.55
		highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		highlight.Parent = character
	end

	local board = character:FindFirstChild(ESP_BOARD)
	if not board then
		board = Instance.new("BillboardGui")
		board.Name = ESP_BOARD
		board.Size = UDim2.new(0, 160, 0, 30)
		board.StudsOffset = Vector3.new(0, 2.4, 0)
		board.AlwaysOnTop = true

		local label = Instance.new("TextLabel")
		label.Name = "Label"
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundTransparency = 1
		label.Font = Enum.Font.GothamBold
		label.TextScaled = true
		label.TextStrokeTransparency = 0.4
		label.Parent = board

		board.Parent = character
	end

	local color = ESPColorFor(player)
	highlight.FillColor = color
	highlight.OutlineColor = color

	local root = character:FindFirstChild("HumanoidRootPart")
	if not (root and camera) then
		return
	end

	-- Adornee se reasigna cada frame: si el Head murió (o el juego lo
	-- reemplaza), apuntar al muerto dejaría el label invisible.
	board.Adornee = character:FindFirstChild("Head") or root

	local label = board:FindFirstChild("Label")
	if not label then
		return
	end

	local distance = (camera.CFrame.Position - root.Position).Magnitude
	if distance ~= distance then
		return -- NaN: raíz corrupta, no pintar
	end
	label.Text = string.format("%s [%d]", player.DisplayName, math.floor(distance + 0.5))
	label.TextColor3 = color
end

local function ClearESP()
	for _, player in ipairs(Players:GetPlayers()) do
		local character = player.Character
		if character then
			local highlight = character:FindFirstChild(ESP_HIGHLIGHT)
			if highlight then
				highlight:Destroy()
			end
			local board = character:FindFirstChild(ESP_BOARD)
			if board then
				board:Destroy()
			end
		end
	end
end

-- ── Hitbox universal: todas las partes del cuerpo de otros jugadores ──
-- Cubre R6 y R15 sin listas de nombres: todas las BasePart del modelo salvo
-- las que cuelgan de Accessory/Tool (sombreros, armas). Captura por parte:
-- Size, Transparency, Color, Massless, CanCollide + transparencia del decal.
-- Cubre raycasts (CanQuery), Touched (CanTouch sigue true) y chequeos de
-- nombre (Head/HRP/torso se agrandan de verdad).

local EXPAND_TRANSPARENCY = 0.7 -- look fantasma por defecto
local HITBOX_SHOW_COLOR = Color3.fromRGB(255, 64, 64)

local function IsBodyPart(part, character)
	local node = part
	while node and node ~= character do
		if node:IsA("Accessory") or node:IsA("Tool") then
			return false
		end
		node = node.Parent
	end
	return node == character
end

local function CaptureHitboxPart(part)
	local original = HitboxOriginals[part]
	local decal = part:FindFirstChildWhichIsA("Decal")
	if not original then
		original = {
			size = part.Size,
			transparency = part.Transparency,
			color = part.Color,
			massless = part.Massless,
			canCollide = part.CanCollide,
			decalTransparency = decal and decal.Transparency,
		}
		HitboxOriginals[part] = original
	elseif original.decalTransparency == nil and decal then
		-- el decal apareció después de la captura: guardar su valor real
		original.decalTransparency = decal.Transparency
	end
	return original
end

local function RestoreHitboxPart(part, original)
	if part.Size ~= original.size then
		part.Size = original.size
	end
	if part.Transparency ~= original.transparency then
		part.Transparency = original.transparency
	end
	if part.Color ~= original.color then
		part.Color = original.color
	end
	if part.Massless ~= original.massless then
		part.Massless = original.massless
	end
	if part.CanCollide ~= original.canCollide then
		part.CanCollide = original.canCollide
	end
	local decal = part:FindFirstChildWhichIsA("Decal")
	if decal and original.decalTransparency and decal.Transparency ~= original.decalTransparency then
		decal.Transparency = original.decalTransparency
	end
end

local function EnsureHitbox(character)
	local size = CurrentHitboxSize

	for _, part in ipairs(character:GetDescendants()) do
		if part:IsA("BasePart") and IsBodyPart(part, character) then
			if size <= 0 then
				local original = HitboxOriginals[part]
				if original then
					RestoreHitboxPart(part, original)
					HitboxOriginals[part] = nil
				end
			else
				local original = CaptureHitboxPart(part)

				local wanted = Vector3.new(size, size, size)
				if part.Size ~= wanted then
					part.Size = wanted
				end
				-- volumen grande no debe cambiar la masa salvo en el HRP
				if part.Name ~= "HumanoidRootPart" and not part.Massless then
					part.Massless = true
				end
				if part.CanCollide then
					part.CanCollide = false
				end

				local transparency = ShowHitbox and 0.5 or math.max(original.transparency, EXPAND_TRANSPARENCY)
				if part.Transparency ~= transparency then
					part.Transparency = transparency
				end

				local color = ShowHitbox and HITBOX_SHOW_COLOR or original.color
				if part.Color ~= color then
					part.Color = color
				end

				local decal = part:FindFirstChildWhichIsA("Decal")
				if decal and original.decalTransparency then
					-- el decal escala con la cara agrandada; igualar transparencia
					if decal.Transparency ~= transparency then
						decal.Transparency = transparency
					end
				end
			end
		end
	end
end

local function ClearHitboxes()
	for _, player in ipairs(Players:GetPlayers()) do
		local character = player.Character
		if character then
			for _, part in ipairs(character:GetDescendants()) do
				if part:IsA("BasePart") then
					local original = HitboxOriginals[part]
					if original then
						RestoreHitboxPart(part, original)
						HitboxOriginals[part] = nil
					end
				end
			end
		end
	end
end

-- Intercepta escrituras de Size hechas por scripts del juego mientras el
-- expander está activo (checkcaller false = hilo del juego). Sin esta API el
-- pcall falla en silencio y el bucle por frame sigue cubriendo el caso.
local hookOk = pcall(function()
	if not (hookmetamethod and checkcaller) then
		error("sin hookmetamethod/checkcaller")
	end
	local old
	old = hookmetamethod(game, "__newindex", function(self, key, value)
		if key == "Size" and HitboxEnabled and CurrentHitboxSize > 0
			and HitboxOriginals[self] and not checkcaller() then
			return -- tragamos la escritura: el tamaño expandido se mantiene
		end
		return old(self, key, value)
	end)
	assert(old, "hookmetamethod sin original")
end)
if not hookOk then
	print("Vanta: hook de Size no disponible; hitbox solo por bucle de frame")
end

-- ── Bucle de render (auto-healing: cubre joins, respawns y rigs) ──
local function RenderTick()
	if HitboxEnabled then
		for _, player in ipairs(Players:GetPlayers()) do
			if player ~= LocalPlayer and player.Character then
				EnsureHitbox(player.Character)
			end
		end
	end

	if ESPEnabled then
		local camera = Workspace.CurrentCamera
		if camera then
			for _, player in ipairs(Players:GetPlayers()) do
				if player ~= LocalPlayer and player.Character then
					UpdateESPFor(player, player.Character, camera)
				end
			end
		end
	end
end

local function SyncRenderConn()
	local needed = ESPEnabled or HitboxEnabled
	if needed and not RenderConn then
		RenderConn = RunService.RenderStepped:Connect(RenderTick)
	elseif not needed and RenderConn then
		RenderConn:Disconnect()
		RenderConn = nil
	end
end

-- ── Respawn del jugador local ─────────────────────────────
LocalPlayer.CharacterAdded:Connect(function(character)
	task.spawn(function()
		local humanoid = character:WaitForChild("Humanoid", 10)
		if humanoid then
			ApplyMovement(humanoid)
		end
	end)
end)

task.spawn(function()
	local character = LocalPlayer.Character
	if character then
		local humanoid = character:WaitForChild("Humanoid", 10)
		if humanoid then
			ApplyMovement(humanoid)
		end
	end
end)

-- ── UI ────────────────────────────────────────────────────
local window = Rayfield:CreateWindow({
	name = "Vanta",
	subtitle = "Rayfield Gen 2",
	sidebarLayout = true,
	configuration = {
		autoSave = true,
		autoLoad = true,
		fileName = "Vanta",
	},
})

-- Walk / Jump (juntos)
local playerTab = window:CreateTab({ name = "Player" })

playerTab:CreateSection({ name = "Movement" })

playerTab:CreateSlider({
	name = "WalkSpeed",
	description = "Velocidad de movimiento. Volver a 16 restaura el valor original del juego.",
	range = { 16, 250 },
	increment = 1,
	value = DEFAULT_WALKSPEED,
	suffix = "Speed",
	flag = "WalkSpeed",
	callback = function(Value)
		CurrentWalkSpeed = Value
		WalkArmed = Value ~= DEFAULT_WALKSPEED
		ApplyMovementToCurrent()
		SyncMovementConn()
	end,
})

playerTab:CreateSlider({
	name = "JumpPower",
	description = "Potencia de salto (fuerza UseJumpPower). Volver a 50 restaura el valor original.",
	range = { 0, 300 },
	increment = 1,
	value = DEFAULT_JUMPPOWER,
	suffix = "Power",
	flag = "JumpPower",
	callback = function(Value)
		CurrentJumpPower = Value
		JumpArmed = Value ~= DEFAULT_JUMPPOWER
		ApplyMovementToCurrent()
		SyncMovementConn()
	end,
})

-- ESP (separado de walk/jump)
local espTab = window:CreateTab({ name = "ESP" })

espTab:CreateSection({ name = "Visual" })

espTab:CreateToggle({
	name = "ESP",
	description = "Caja, nombre y distancia en studs de otros jugadores. Solo cliente.",
	flag = "ESP",
	callback = function(Enabled)
		ESPEnabled = Enabled
		if not Enabled then
			ClearESP()
		end
		SyncRenderConn()
	end,
})

-- Hitbox (separado de walk/jump)
local hitboxTab = window:CreateTab({ name = "Hitbox" })

hitboxTab:CreateSection({ name = "Hitbox" })

hitboxTab:CreateToggle({
	name = "Hitbox Expander",
	description = "Agranda todas las partes del cuerpo de otros jugadores (R6/R15). Solo cliente.",
	flag = "Hitbox",
	callback = function(Enabled)
		HitboxEnabled = Enabled
		if not Enabled then
			ClearHitboxes()
		end
		SyncRenderConn()
	end,
})

hitboxTab:CreateToggle({
	name = "Show Hitbox",
	description = "Pinta las partes expandidas de rojo (0.5). Necesita Hitbox Expander activo.",
	flag = "ShowHitbox",
	callback = function(Enabled)
		ShowHitbox = Enabled
		-- el bucle de frame reaplica el look en el siguiente frame
		SyncRenderConn()
	end,
})

hitboxTab:CreateSlider({
	name = "Hitbox Size",
	description = "Tamaño en studs. 0 desactiva la expansión.",
	range = { 0, 30 },
	increment = 1,
	value = CurrentHitboxSize,
	suffix = "studs",
	flag = "HitboxSize",
	callback = function(Value)
		CurrentHitboxSize = Value
		-- el bucle se encarga de crear/ajustar/destruir en el siguiente frame
	end,
})
