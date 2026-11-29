--[[
	nova_demo.lua — NOVA UI, ejemplo completo.

	Todos los métodos hacen algo real: mueven al personaje, cambian la escena,
	filtran listas, guardan configuración. Nada de prints de relleno.

	Uso recomendado (executor):

		local REPO = "https://raw.githubusercontent.com/maneulgonzalez1012-cyber/vvv/abfb90f8d4e640e82bf3e12f9c8537e4d02d5c91"
		local NOVA = loadstring(game:HttpGet(REPO .. "/roblox/nova.lua"))()
		-- getgenv().NOVA ya queda seteado por nova.lua
		loadstring(game:HttpGet(REPO .. "/examples/nova_demo.lua"))()

	Path correcto del demo: examples/nova_demo.lua (NO roblox/nova_demo.lua).
]]

local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")

-- Robusto: funciona aunque getgenv no exista o el entorno se limpie entre loadstrings
local env = (type(getgenv) == "function" and getgenv()) or _G
local NOVA = env.NOVA
if not NOVA then
	error("[NOVA] carga nova.lua antes que el demo (getgenv().NOVA / _G.NOVA no encontrado)")
end

local player = Players.LocalPlayer

local function humanoid()
	local char = player.Character
	return char and char:FindFirstChildOfClass("Humanoid")
end

local State = {
	walkSpeed = 16,
	jumpPower = 50,
	infiniteJump = false,
	sprinting = false,
	fullbright = false,
	nightVision = false,
	originalBrightness = Lighting.Brightness,
}

local function applySpeed()
	local h = humanoid()
	if h then
		h.WalkSpeed = State.walkSpeed
	end
end

local function applyJump()
	local h = humanoid()
	if h then
		h.UseJumpPower = true
		h.JumpPower = State.jumpPower
	end
end

-- salto infinito real: se engancha al Humanoid al reaparecer
local function hookInfiniteJump(hum)
	hum.StateChanged:Connect(function(_, new)
		if new == Enum.HumanoidStateType.Landed or new == Enum.HumanoidStateType.Freefall then
			if State.infiniteJump and not State.sprinting then
				task.wait(0.05)
				local h = humanoid()
				if h and State.infiniteJump then
					h:ChangeState(Enum.HumanoidStateType.Jumping)
				end
			end
		end
	end)
end

player.CharacterAdded:Connect(function(char)
	task.wait(0.3)
	local h = char:FindFirstChildOfClass("Humanoid")
	if h then
		applySpeed()
		applyJump()
		hookInfiniteJump(h)
	end
end)

local existing = humanoid()
if existing then
	hookInfiniteJump(existing)
end

------------------------------------------------------------------------
-- ventana
--

local UI = NOVA:CreateWindow({
	Title = "NOVA UI",
	Subtitle = "Ultimate Framework",
	Theme = "Midnight",
	Size = UDim2.fromOffset(850, 560),
})

------------------------------------------------------------------------
-- tab: dashboard
------------------------------------------------------------------------

local dashboard = UI:CreateTab({ Name = "Dashboard", Icon = "home" })

dashboard:CreateParagraph({
	Text = "NOVA UI v1.0.0 — framework propio, sin assets externos. Ctrl+K abre el buscador de acciones, RightShift oculta la ventana.",
})

dashboard:CreateSection("General")

local sprintToggle = dashboard:CreateToggle({
	Name = "Auto Sprint",
	Default = false,
	Callback = function(on)
		State.sprinting = on
		local h = humanoid()
		if h then
			h.WalkSpeed = on and State.walkSpeed * 1.6 or State.walkSpeed
		end
	end,
})

dashboard:CreateSlider({
	Name = "WalkSpeed",
	Min = 8,
	Max = 200,
	Default = 16,
	Step = 1,
	Suffix = "studs",
	Tooltip = "Velocidad base. Auto Sprint multiplica por 1.6 sin tocar este valor.",
	Callback = function(v)
		State.walkSpeed = v
		if not State.sprinting then
			applySpeed()
		end
	end,
})

dashboard:CreateSlider({
	Name = "JumpPower",
	Min = 30,
	Max = 400,
	Default = 50,
	Step = 5,
	Callback = function(v)
		State.jumpPower = v
		applyJump()
	end,
})

dashboard:CreateToggle({
	Name = "Salto infinito",
	Default = false,
	Tooltip = "Reengancha el Humanoid en cada salto. Se desactiva al aterrizar.",
	Callback = function(on)
		State.infiniteJump = on
		UI:Notify({
			title = "Salto infinito",
			content = on and "activado" or "desactivado",
			kind = on and "success" or nil,
			duration = 2,
		})
	end,
})

dashboard:CreateDivider({ Text = "estado" })

local fps = dashboard:CreateLabel({ Text = "FPS: —" })
local ping = dashboard:CreateLabel({ Text = "Ping: —" })
local speedRead = dashboard:CreateLabel({ Text = "Velocidad: 16" })

task.spawn(function()
	local frames, acc = 0, 0
	RunService.RenderStepped:Connect(function(dt)
		frames += 1
		acc += dt
		if acc >= 1 then
			fps:Set("FPS: " .. frames)
			frames, acc = 0, 0
		end
	end)

	while task.wait(2) do
		local ok, val = pcall(function()
			return game:GetService("Stats").Network.ServerStatsItem["Data Ping"]:GetValue()
		end)
		if ok then
			ping:Set("Ping: " .. math.floor(val) .. "ms")
		end
		local h = humanoid()
		if h then
			speedRead:Set("Velocidad: " .. math.floor(h.WalkSpeed))
		end
	end
end)

------------------------------------------------------------------------
-- tab: visuales
------------------------------------------------------------------------

local visuals = UI:CreateTab({ Name = "Visuales", Icon = "eye" })

visuals:CreateSection("Escena")

visuals:CreateToggle({
	Name = "Fullbright",
	Default = false,
	Callback = function(on)
		State.fullbright = on
		if on then
			Lighting.Brightness = 3
			Lighting.ClockTime = 13.5
			Lighting.FogEnd = 1e5
			Lighting.GlobalShadows = false
		else
			Lighting.Brightness = State.originalBrightness
			Lighting.GlobalShadows = true
		end
	end,
})

visuals:CreateToggle({
	Name = "Night vision",
	Default = false,
	Callback = function(on)
		local existingCC = Lighting:FindFirstChild("NovaNV")
		if on and not existingCC then
			local cc = Instance.new("ColorCorrectionEffect")
			cc.Name = "NovaNV"
			cc.Brightness = 0.3
			cc.Contrast = 0.25
			cc.TintColor = Color3.fromRGB(110, 255, 160)
			cc.Parent = Lighting
		elseif not on and existingCC then
			existingCC:Destroy()
		end
	end,
})

visuals:CreateColorPicker({
	Name = "Tinte de escena",
	Default = Color3.fromRGB(255, 255, 255),
	Callback = function(color)
		local cc = Lighting:FindFirstChild("NovaTint")
		if not cc then
			cc = Instance.new("ColorCorrectionEffect")
			cc.Name = "NovaTint"
			cc.Parent = Lighting
		end
		cc.TintColor = color
	end,
})

visuals:CreateSection("Interfaz")

local themeDropdown = visuals:CreateDropdown({
	Name = "Tema",
	Options = NOVA:GetThemes(),
	Default = "Midnight",
	Callback = function(name)
		NOVA:SetTheme(name)
		UI:Notify({ title = "Tema", content = name, duration = 2 })
	end,
})

visuals:CreateSlider({
	Name = "Velocidad de animación",
	Min = 0.5,
	Max = 3,
	Default = 1,
	Step = 0.25,
	Suffix = "x",
	Callback = function(v)
		NOVA:SetPreference("AnimSpeed", v)
	end,
})

visuals:CreateToggle({
	Name = "Reducir movimiento",
	Default = false,
	Callback = function(on)
		NOVA:SetPreference("ReducedMotion", on)
	end,
})

------------------------------------------------------------------------
-- tab: jugadores
------------------------------------------------------------------------

local playersTab = UI:CreateTab({ Name = "Jugadores", Icon = "users" })

playersTab:CreateSection("Servidor")

local search = playersTab:CreateSearchBar({
	Placeholder = "filtrar por nombre...",
})

local playerList = playersTab:CreateDropdown({
	Name = "Jugador",
	Options = {},
})

local function allNames()
	local out = {}
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= player then
			table.insert(out, p.Name)
		end
	end
	table.sort(out)
	return out
end

local cachedNames = allNames()
playerList:SetOptions(cachedNames)

search.OnChanged:Connect(function(query)
	local names = allNames()
	if query ~= "" then
		local filtered = {}
		for _, n in ipairs(names) do
			if n:lower():find(query:lower(), 1, true) then
				table.insert(filtered, n)
			end
		end
		names = filtered
	end
	playerList:SetOptions(names)
end)

Players.PlayerAdded:Connect(function()
	playerList:SetOptions(allNames())
end)
Players.PlayerRemoving:Connect(function()
	playerList:SetOptions(allNames())
end)

playersTab:CreateButton({
	Name = "Ir al jugador seleccionado",
	Callback = function()
		local name = playerList:Get()
		local target = name and Players:FindFirstChild(name)
		if not target or not target.Character then
			UI:Notify({ title = "Sin objetivo", content = "ningún jugador válido", kind = "warning" })
			return
		end
		local hrp = target.Character:FindFirstChild("HumanoidRootPart")
		local myRoot = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if hrp and myRoot then
			myRoot.CFrame = hrp.CFrame * CFrame.new(0, 0, 4)
			UI:Notify({ title = "Teleport", content = "junto a " .. target.Name, kind = "success" })
		end
	end,
})

playersTab:CreateParagraph({
	Text = "La lista se reconstruye en vivo cuando alguien entra o sale, y el buscador filtra sobre la lista actual.",
})

------------------------------------------------------------------------
-- tab: utilidades
------------------------------------------------------------------------

local tools = UI:CreateTab({ Name = "Utilidades", Icon = "wrench" })

tools:CreateSection("Atajos")

tools:CreateKeybind({
	Name = "Sprint momentáneo",
	Default = Enum.KeyCode.LeftShift,
	Pressed = function()
		State.sprinting = true
		local h = humanoid()
		if h then
			h.WalkSpeed = State.walkSpeed * 1.6
		end
	end,
	Released = function()
		State.sprinting = false
		applySpeed()
	end,
})

tools:CreateSection("Configuración")

local statusBar = tools:CreateProgressBar({ Name = "Operación" })
statusBar:Set(0)

tools:CreateButton({
	Name = "Guardar configuración",
	Callback = function()
		local data = UI:SaveConfig()
		if data then
			local lines = select(2, data:gsub("\n", "\n")) + 1
			UI:Notify({
				title = "Config guardada",
				content = lines .. " valores serializados",
				kind = "success",
			})
			statusBar:Set(1)
		end
	end,
})

tools:CreateTextbox({
	Name = "Nombre de config",
	Placeholder = "NovaConfig",
	Default = "NovaConfig",
	Validate = function(text)
		return text:match("^[%w_%-]+$") ~= nil
	end,
	Callback = function(text)
		NOVA.Config.SetName(text)
	end,
})

tools:CreateButton({
	Name = "Restaurar defaults",
	Callback = function()
		local h = humanoid()
		State.walkSpeed = 16
		State.jumpPower = 50
		if h then
			h.WalkSpeed = 16
			h.JumpPower = 50
		end
		sprintToggle:Set(false)
		UI:Notify({ title = "Restaurado", content = "16 / 50", duration = 2 })
	end,
})

tools:CreateDivider({ Text = "framework" })

tools:CreateButton({
	Name = "Abrir Command Palette",
	Callback = function()
		NOVA:OpenPalette()
	end,
})

tools:CreateButton({
	Name = "Cerrar todo",
	Callback = function()
		NOVA:Destroy()
	end,
})

------------------------------------------------------------------------
-- plugin de ejemplo: demuestra la arquitectura extensible
------------------------------------------------------------------------

NOVA:RegisterPlugin("badge", {
	validate = function(opts)
		return opts.Text ~= nil, "necesita Text"
	end,
	build = function(tab, opts)
		local Util = NOVA.Util
		local Theme = NOVA.Theme

		local t = Theme.All()
		local holder = Util.new("Frame", {
			Name = "Badge",
			Size = UDim2.new(1, 0, 0, 30),
			BackgroundColor3 = t.Surface,
			BorderSizePixel = 0,
		}, tab.list)
		Util.corner(holder, t.Radius)

		local lbl = Util.new("TextLabel", {
			BackgroundTransparency = 1,
			Font = t.FontHeading,
			Size = UDim2.fromScale(1, 1),
			Text = opts.Text,
			TextColor3 = t.Accent,
			TextSize = 11,
		}, holder)

		return {
			Set = function(_, text)
				lbl.Text = text
			end,
			Destroy = function()
				holder:Destroy()
			end,
		}
	end,
})

tools:Create("badge", { Text = "badge vía plugin — sin tocar el core" })

------------------------------------------------------------------------
-- arranque
------------------------------------------------------------------------

UI:Notify({
	title = "NOVA UI",
	content = "Ctrl+K para buscar · RightShift para ocultar",
	duration = 5,
})

return UI
