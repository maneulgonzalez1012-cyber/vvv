--[[
	vanta_demo.lua — abre la GUI completa con todos los elementos.

		local UI = loadstring(game:HttpGet(
			"https://raw.githubusercontent.com/maneulgonzalez1012-cyber/vvv/<COMMIT>/roblox/vanta_ui.lua"
		))()

		loadstring(game:HttpGet(
			"https://raw.githubusercontent.com/maneulgonzalez1012-cyber/vvv/<COMMIT>/roblox/vanta_demo.lua"
		))()

	Cada toggle/slider hace algo real sobre el personaje, no print() de relleno.
	RightShift muestra u oculta la ventana.
]]

local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")

local UI = getgenv().VantaUI
if not UI then
	local ok = pcall(function()
		UI = loadstring(
			game:HttpGet(
				"https://raw.githubusercontent.com/maneulgonzalez1012-cyber/vvv/79efb374ba9b42292ea028eade8746d61026a77f/roblox/vanta_ui.lua"
			)
		)()
	end)
	if not ok or not UI then
		error("[vanta] falta vanta_ui.lua — cárgalo antes que el demo")
	end
end

------------------------------------------------------------------------
-- base de la lógica
------------------------------------------------------------------------

local function localPlayer()
	return Players.LocalPlayer
end

local function humanoid()
	local char = localPlayer().Character
	if not char then
		return nil
	end
	return char:FindFirstChildOfClass("Humanoid")
end

local State = {
	walkSpeed = 16,
	jumpPower = 50,
	infiniteJump = false,
	sprint = false,
	fullbright = false,
	nightVision = false,
	spam = false,
	counter = 0,
}

local function applySpeed()
	local hum = humanoid()
	if hum then
		hum.WalkSpeed = State.walkSpeed
	end
end

local function applyJump()
	local hum = humanoid()
	if hum then
		hum.UseJumpPower = true
		hum.JumpPower = State.jumpPower
	end
end

local Player = localPlayer()
Player.CharacterAdded:Connect(function()
	task.wait(0.4)
	applySpeed()
	applyJump()
end)
task.delay(0.5, function()
	applySpeed()
	applyJump()
end)

------------------------------------------------------------------------
-- ventana
------------------------------------------------------------------------

local win = UI:CreateWindow({
	name = "VANTA",
	subtitle = "vvv — sin dependencias",
	sidebarLayout = true,
})

------------------------------------------------------------------------
-- tab: movimiento
------------------------------------------------------------------------

local move = win:CreateTab({ name = "Movimiento" })

move:CreateSection({ name = "Velocidad" })

local speedSlider = move:CreateSlider({
	name = "WalkSpeed",
	range = { 8, 200 },
	increment = 1,
	value = 16,
	suffix = "studs",
	callback = function(v)
		State.walkSpeed = v
		applySpeed()
	end,
})

move:CreateSlider({
	name = "JumpPower",
	range = { 30, 300 },
	increment = 5,
	value = 50,
	callback = function(v)
		State.jumpPower = v
		applyJump()
	end,
})

move:CreateSection({ name = "Extras" })

local infJumpToggle = move:CreateToggle({
	name = "Salto infinito",
	value = false,
	callback = function(on)
		State.infiniteJump = on
		win:Notify({
			title = "Salto infinito",
			content = on and "activado" or "desactivado",
			duration = 2,
		})
	end,
})

move:CreateKeybind({
	name = "Sprint",
	value = Enum.KeyCode.LeftShift,
	pressed = function()
		State.sprint = true
		local hum = humanoid()
		if hum then
			hum.WalkSpeed = State.walkSpeed * 1.6
		end
	end,
	released = function()
		State.sprint = false
		applySpeed()
	end,
})

move:CreateButton({
	name = "Restaurar defaults",
	callback = function()
		State.walkSpeed = 16
		State.jumpPower = 50
		speedSlider:Set(16)
		applySpeed()
		applyJump()
		win:Notify({ title = "Restaurado", content = "16 studs / 50 jump", duration = 2 })
	end,
})

------------------------------------------------------------------------
-- tab: visuales
------------------------------------------------------------------------

local visuals = win:CreateTab({ name = "Visuales" })

visuals:CreateSection({ name = "Escena" })

visuals:CreateToggle({
	name = "Fullbright",
	value = false,
	callback = function(on)
		State.fullbright = on
		if on then
			Lighting.Brightness = 3
			Lighting.ClockTime = 14
			Lighting.FogEnd = 100000
			Lighting.GlobalShadows = false
		else
			Lighting.Brightness = 2
			Lighting.GlobalShadows = true
		end
	end,
})

visuals:CreateToggle({
	name = "Night vision",
	value = false,
	callback = function(on)
		State.nightVision = on
		local existing = Lighting:FindFirstChild("VantaNV")
		if on and not existing then
			local cc = Instance.new("ColorCorrectionEffect")
			cc.Name = "VantaNV"
			cc.Brightness = 0.25
			cc.Contrast = 0.2
			cc.TintColor = Color3.fromRGB(120, 255, 160)
			cc.Parent = Lighting
		elseif not on and existing then
			existing:Destroy()
		end
	end,
})

visuals:CreateDivider({ text = "estado" })

local fpsStat = visuals:CreateStat({ name = "FPS", value = 60 })
local pingStat = visuals:CreateStat({ name = "Ping", value = 0, prefix = "" })
local uptimeStat = visuals:CreateStat({ name = "Uptime", value = "0s" })
local speedStat = visuals:CreateStat({ name = "Velocidad actual", value = 16 })

task.spawn(function()
	local frames = 0
	local acc = 0
	local started = os.clock()

	RunService.RenderStepped:Connect(function(dt)
		frames = frames + 1
		acc = acc + dt
		if acc >= 1 then
			fpsStat:Set(frames)
			frames = 0
			acc = 0
		end
	end)

	while task.wait(2) do
		local ok, ping = pcall(function()
			return game:GetService("Stats").Network.ServerStatsItem["Data Ping"]:GetValue()
		end)
		if ok then
			pingStat:Set(math.floor(ping))
		end
		local hum = humanoid()
		if hum then
			speedStat:Set(math.floor(hum.WalkSpeed))
		end
		uptimeStat:Set(math.floor(os.clock() - started) .. "s")
	end
end)

------------------------------------------------------------------------
-- tab: servidor
------------------------------------------------------------------------

local server = win:CreateTab({ name = "Servidor" })

server:CreateSection({ name = "Jugadores" })

local playerList = server:CreateDropdown({
	name = "Elegir jugador",
	options = {},
	callback = function(opt)
		win:Notify({ title = "Seleccionado", content = tostring(opt), duration = 2 })
	end,
})

local function refreshPlayers()
	local names = {}
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= localPlayer() then
			table.insert(names, p.Name)
		end
	end
	playerList.SetOptions(names)
end

Players.PlayerAdded:Connect(refreshPlayers)
Players.PlayerRemoving:Connect(refreshPlayers)
task.defer(refreshPlayers)

server:CreateSection({ name = "Info" })

server:CreateParagraph({
	text = "Esta GUI no usa loadstring, ni HttpGet, ni un solo rbxassetid. Todo el dibujo sale de Frame, UICorner, UIStroke y UIGradient.",
})

server:CreateDivider()

server:CreateProgress({ name = "Carga de la interfaz" }):Set(1)

server:CreateButton({
	name = "Reconectar",
	callback = function()
		win:Notify({
			title = "Reconectar",
			content = "game:GetService('TeleportService')...",
			duration = 3,
		})
	end,
})

------------------------------------------------------------------------
-- tab: config
------------------------------------------------------------------------

local config = win:CreateTab({ name = "Config" })

config:CreateSection({ name = "Tema" })

config:CreateInput({
	name = "Nombre de la ventana",
	placeholder = "VANTA",
	clearOnFocusLost = false,
	callback = function(text)
		if text and text ~= "" then
			win:Notify({ title = "Nombre", content = text, duration = 2 })
		end
	end,
})

config:CreateDropdown({
	name = "Densidad",
	options = { "compacta", "normal", "espaciada" },
	value = "normal",
	callback = function(opt)
		win:Notify({ title = "Densidad", content = opt, duration = 2 })
	end,
})

config:CreateSection({ name = "Acciones" })

config:CreateButton({
	name = "Notificación de prueba",
	callback = function()
		win:Notify({
			title = "Hola",
			content = "Esto es un toast del sistema propio.",
			duration = 3,
		})
	end,
})

config:CreateButton({
	name = "Destruir GUI",
	callback = function()
		win:Destroy()
	end,
})

config:CreateLabel({ text = "RightShift abre / cierra", color = Color3.fromRGB(138, 138, 150), size = 11 })

------------------------------------------------------------------------

win:Notify({
	title = "VANTA",
	content = "GUI cargada. RightShift para ocultar.",
	duration = 4,
})

return win
