--[[
	volt/core/ui.lua — ventana Rayfield Gen 2 del hub.

	Rayfield Gen 2 no tiene docs estables y cambia nombres entre builds: los
	creadores de elementos aceptan `Name`/`name`, `CurrentValue`/`value`,
	`Options`/`options`. Emitimos ambos con U.dual para no depender del build.
	Los handles exponen `.value` y `Set(value, skipCallback)`.

	Si Rayfield no está, se arma un panel mínimo propio: sin sliders ni
	dropdowns, solo toggles y botones, que es lo que se puede hacer sin assets.
]]

return function(ctx)
	local U = ctx.modules.util
	local config = ctx.config
	local M = {}

	local env = ctx.env
	local function dual(name, value)
		return U.dual(name, value)
	end

	-- mapa key -> handle, para poder reflejar cambios hechos por API
	local setters = {}

	local function bind(tbl, key, handle, kind)
		-- kind: "toggle" | "slider" | "dropdown"
		table.insert(setters, function()
			if not handle or type(handle.Set) ~= "function" then
				return
			end
			local value = tbl[key]
			if kind == "dropdown" then
				value = ctx.configDropdownValue and ctx.configDropdownValue(key, value) or value
			end
			pcall(handle.Set, handle, value, true)
		end)
	end

	M.syncHandles = function()
		for _, setter in ipairs(setters) do
			pcall(setter)
		end
	end

	----------------------------------------------------------------------
	-- fallback
	----------------------------------------------------------------------

	local window = nil

	local function buildFallback()
		local playerGui = ctx.localPlayer:FindFirstChild("PlayerGui")
		if not playerGui then
			return nil
		end

		local old = playerGui:FindFirstChild("VOLT_Fallback")
		if old then
			old:Destroy()
		end

		local screen = Instance.new("ScreenGui")
		screen.Name = "VOLT_Fallback"
		screen.ResetOnSpawn = false
		screen.DisplayOrder = 50

		local frame = Instance.new("Frame")
		frame.Size = UDim2.fromOffset(260, 300)
		frame.Position = UDim2.fromOffset(20, 100)
		frame.BackgroundColor3 = Color3.fromRGB(18, 18, 26)
		frame.BorderSizePixel = 0
		frame.Parent = screen
		Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 8)
		local stroke = Instance.new("UIStroke", frame)
		stroke.Color = Color3.fromRGB(180, 140, 255)

		local title = Instance.new("TextLabel")
		title.Size = UDim2.new(1, 0, 0, 28)
		title.BackgroundTransparency = 1
		title.Font = Enum.Font.GothamBold
		title.TextSize = 13
		title.TextColor3 = Color3.fromRGB(200, 180, 255)
		title.Text = "VOLT · panel mínimo"
		title.Parent = frame

		local list = Instance.new("ScrollingFrame")
		list.Size = UDim2.new(1, -16, 1, -40)
		list.Position = UDim2.fromOffset(8, 32)
		list.BackgroundTransparency = 1
		list.BorderSizePixel = 0
		list.ScrollBarThickness = 3
		list.CanvasSize = UDim2.fromOffset(0, 0)
		list.AutomaticCanvasSize = Enum.AutomaticSize.Y
		list.Parent = frame

		for _, row in ipairs(ctx.fallbackRows()) do
			local button = Instance.new("TextButton")
			button.Size = UDim2.new(1, 0, 0, 24)
			button.BackgroundColor3 = Color3.fromRGB(32, 30, 46)
			button.BorderSizePixel = 0
			button.Font = Enum.Font.GothamMedium
			button.TextSize = 11
			button.TextColor3 = Color3.fromRGB(220, 214, 255)
			button.Text = (row.tbl[row.key] and "[x] " or "[ ] ") .. row.label
			button.Parent = list
			Instance.new("UICorner", button).CornerRadius = UDim.new(0, 5)
			button.Activated:Connect(function()
				row.tbl[row.key] = not row.tbl[row.key]
				button.Text = (row.tbl[row.key] and "[x] " or "[ ] ") .. row.label
				if row.callback then
					row.callback(row.tbl[row.key])
				end
			end)
		end

		screen.Parent = playerGui
		return {
			Notify = function() end,
			Unload = function()
				screen:Destroy()
			end,
		}
	end

	----------------------------------------------------------------------
	-- Rayfield
	----------------------------------------------------------------------

	local function element(tab, method, props)
		if not tab or type(tab[method]) ~= "function" then
			return nil
		end
		local ok, handle = pcall(function()
			return tab[method](tab, props)
		end)
		if ok then
			return handle
		end
		warn(string.format("[VOLT] %s falló: %s", method, tostring(handle)))
		return nil
	end

	function M.build()
		local Rayfield = ctx.rayfield
		if not Rayfield or type(Rayfield.CreateWindow) ~= "function" then
			warn("[VOLT] Rayfield Gen2 no disponible — panel mínimo activo")
			window = buildFallback()
			ctx.window = window
			return window
		end

		local create = Rayfield.CreateWindow or Rayfield.createWindow
		local ok, result = pcall(function()
			return create(Rayfield, U.merge(
				dual("Name", "VOLT"),
				dual("Subtitle", "hub de shooter · " .. tostring(ctx.placeName or "place")),
				{
					LoadingTitle = "VOLT",
					LoadingSubtitle = "cargando módulos",
					Theme = "Amethyst",
					ConfigurationSaving = { Enabled = false },
					Discord = { Enabled = false, Invite = "", RememberJoiner = false },
					KeySystem = false,
				}
			))
		end)

		if not ok or type(result) ~= "table" then
			warn("[VOLT] CreateWindow falló: " .. tostring(result) .. " — panel mínimo activo")
			window = buildFallback()
			ctx.window = window
			return window
		end

		local win = result
		ctx.window = win
		window = win

		local function tab(name, icon)
			local okTab, t = pcall(function()
				return win:CreateTab(U.merge(dual("Name", name), { Icon = icon, icon = icon }))
			end)
			if okTab then
				return t
			end
			return nil
		end

		local function section(t, name)
			if t and type(t.CreateSection) == "function" then
				pcall(function()
					t:CreateSection(dual("Name", name))
				end)
			end
		end

		local function toggle(t, label, tbl, key, description, onChange)
			local handle = element(t, "CreateToggle", U.merge(
				dual("Name", label),
				dual("CurrentValue", tbl[key] == true),
				{
					Flag = "volt_" .. key,
					Description = description,
					Callback = function(value)
						tbl[key] = value == true
						if onChange then
							onChange(tbl[key])
						end
					end,
				}
			))
			bind(tbl, key, handle, "toggle")
			return handle
		end

		local function slider(t, label, tbl, key, min, max, step, onChange)
			local handle = element(t, "CreateSlider", U.merge(
				dual("Name", label),
				dual("Range", { min, max }),
				{
					Increment = step or 1,
					Suffix = "",
					Flag = "volt_" .. key,
					CurrentValue = tbl[key],
					Callback = function(value)
						tbl[key] = value
						if onChange then
							onChange(value)
						end
					end,
				}
			))
			bind(tbl, key, handle, "slider")
			return handle
		end

		local function dropdown(t, label, tbl, key, options, onChange)
			local handle = element(t, "CreateDropdown", U.merge(
				dual("Name", label),
				dual("Options", options),
				{
					Flag = "volt_" .. key,
					CurrentOption = tbl[key],
					Callback = function(option)
						if type(option) == "table" then
							option = option[1]
						end
						tbl[key] = option
						if onChange then
							onChange(option)
						end
					end,
				}
			))
			bind(tbl, key, handle, "dropdown")
			return handle
		end

		local function button(t, label, callback)
			local handle = element(t, "CreateButton", U.merge(
				dual("Name", label),
				{ Callback = callback }
			))
			return handle
		end

		------------------------------------------------------------------
		-- Combat
		------------------------------------------------------------------

		local Combat = tab("Combate", "crosshair")
		local aimCfg = config.aim

		section(Combat, "Aimbot")
		toggle(Combat, "Aimbot", aimCfg, "Enabled", "apunta al hueso elegido dentro del FOV")
		dropdown(Combat, "Activación", aimCfg, "Mode", { "Hold", "Toggle" })
		dropdown(Combat, "Parte objetivo", aimCfg, "HitPart", { "Head", "UpperTorso", "HumanoidRootPart" })
		dropdown(Combat, "Prioridad", aimCfg, "Priority", { "FOV", "Distancia" })
		slider(Combat, "FOV", aimCfg, "FOV", 5, 360, 5)
		slider(Combat, "Smoothing", aimCfg, "Smoothing", 0, 1, 0.02)
		slider(Combat, "Lead (predicción)", aimCfg, "Lead", 0, 0.4, 0.01)
		toggle(Combat, "Caída de bala", aimCfg, "Drop", "compensa gravedad; apagado en casi todo Roblox")
		toggle(Combat, "Chequeo de pared", aimCfg, "WallCheck", "raycast antes de apuntar")
		toggle(Combat, "Ignorar equipo", aimCfg, "TeamCheck")

		section(Combat, "Silent aim")
		toggle(Combat, "Silent aim", aimCfg, "Silent", "hookea Mouse.Hit; requiere getrawmetatable", function(value)
			if value then
				local ok = ctx.modules.aim.aim.installHook()
				if not ok then
					aimCfg.Silent = false
					U.notify("Silent aim", "el executor no permite hookear el Mouse: " .. tostring(ctx.modules.aim.aim.hookState))
					M.syncHandles()
				end
			else
				ctx.modules.aim.aim.removeHook()
			end
		end)

		section(Combat, "Triggerbot")
		toggle(Combat, "Triggerbot", aimCfg, "Trigger", "dispara solo cuando la mira está sobre el hueso")
		slider(Combat, "Delay (s)", aimCfg, "TriggerDelay", 0, 0.5, 0.01)

		------------------------------------------------------------------
		-- Visual
		------------------------------------------------------------------

		local Visual = tab("Visual", "eye")
		local espCfg = config.esp

		section(Visual, "ESP")
		toggle(Visual, "ESP", espCfg, "Enabled")
		toggle(Visual, "Cajas", espCfg, "Boxes")
		toggle(Visual, "Barra de vida", espCfg, "HealthBar")
		toggle(Visual, "Nombres", espCfg, "Names")
		toggle(Visual, "Distancia", espCfg, "Distance")
		toggle(Visual, "Tracers", espCfg, "Tracers")
		toggle(Visual, "Chams", espCfg, "Chams")
		toggle(Visual, "Chams por paredes", espCfg, "ChamsThroughWall")
		toggle(Visual, "Solo enemigos", espCfg, "TeamCheck")
		toggle(Visual, "Mostrarme a mí", espCfg, "ShowSelf")
		slider(Visual, "Distancia máxima", espCfg, "MaxDistance", 50, 2000, 50)
		slider(Visual, "Grosor", espCfg, "Thickness", 1, 4, 1)
		slider(Visual, "Tamaño de texto", espCfg, "TextSize", 8, 20, 1)

		------------------------------------------------------------------
		-- Movimiento
		------------------------------------------------------------------

		local Move = tab("Movimiento", "move")
		local moveCfg = config.move

		section(Move, "Velocidad")
		toggle(Move, "WalkSpeed", moveCfg, "Speed", "se reaplica si el juego lo resetea")
		slider(Move, "Valor", moveCfg, "SpeedValue", 16, 300, 1)
		toggle(Move, "JumpPower", moveCfg, "Jump")
		slider(Move, "Salto", moveCfg, "JumpValue", 50, 400, 5)
		toggle(Move, "Salto infinito", config.misc, "InfJump", "ChangeState(Jumping) en cada Space", function(value)
			ctx.modules.misc.setInfiniteJump(value)
		end)

		section(Move, "Vuelo")
		toggle(Move, "Fly", moveCfg, "Fly", "WASD relativo a la cámara", function(value)
			ctx.modules.move.move.setFly(value)
		end)
		slider(Move, "Velocidad de vuelo", moveCfg, "FlySpeed", 20, 500, 10)

		section(Move, "Colisiones")
		toggle(Move, "NoClip", moveCfg, "NoClip")

		------------------------------------------------------------------
		-- Hitbox
		------------------------------------------------------------------

		local Hitbox = tab("Hitbox", "box")
		local hitCfg = config.hitbox

		section(Hitbox, "Expansor")
		toggle(Hitbox, "Activar", hitCfg, "Enabled")
		dropdown(Hitbox, "Alcance", hitCfg, "Scope", { "Self", "Enemies", "All" })
		dropdown(Hitbox, "Modo", hitCfg, "Mode", { "Root", "Body", "Custom" })
		slider(Hitbox, "Raíz", hitCfg, "RootBoost", 1, 6, 0.1)
		slider(Hitbox, "Cabeza", hitCfg, "HeadBoost", 1, 6, 0.1)
		slider(Hitbox, "Torso", hitCfg, "TorsoBoost", 1, 6, 0.1)
		slider(Hitbox, "Extremidades", hitCfg, "LimbBoost", 1, 6, 0.1)
		toggle(Hitbox, "Mantener colisión", hitCfg, "KeepCollision")
		toggle(Hitbox, "Invisible", hitCfg, "Hide")

		------------------------------------------------------------------
		-- Varios
		------------------------------------------------------------------

		local Misc = tab("Varios", "settings")
		local miscCfg = config.misc

		section(Misc, "Entorno")
		toggle(Misc, "Anti-AFK", miscCfg, "AntiAfk", "VirtualUser mantiene el contador de input vivo")
		toggle(Misc, "Fullbright", miscCfg, "FullBright", nil, function()
			ctx.modules.misc.applyLighting()
		end)
		toggle(Misc, "Sin niebla", miscCfg, "NoFog", nil, function()
			ctx.modules.misc.applyLighting()
		end)
		toggle(Misc, "Sin efectos", miscCfg, "NoEffects", "borra Fire/Smoke/Particles de Workspace", function(value)
			ctx.modules.misc.setEffects(value)
		end)

		section(Misc, "Defensa")
		toggle(Misc, "Anti-fling", miscCfg, "AntiFling")

		section(Misc, "Config")
		button(Misc, "Guardar", function()
			local ok, reason = ctx.modules.config.save("volt_hub.cfg", config)
			U.notify("Config", ok and "guardado en volt_hub.cfg" or tostring(reason))
		end)
		button(Misc, "Cargar", function()
			local n = ctx.modules.config.load("volt_hub.cfg", config)
			M.syncHandles()
			U.notify("Config", string.format("%d valores cargados", n))
		end)
		button(Misc, "Restaurar todo", function()
			ctx.restoreAll()
			U.notify("VOLT", "tamaños y físicas restaurados")
		end)
		button(Misc, "Desactivar todo", function()
			ctx.disableAll()
			M.syncHandles()
			U.notify("VOLT", "todo apagado")
		end)

		section(Misc, "Estado")
		local statMethod = Misc and (Misc.CreateStat or Misc.createStat)
		if type(statMethod) == "function" then
			local function stat(label, value)
				pcall(function()
					statMethod(Misc, U.merge(dual("Name", label), {
						Value = value,
						ValueColor = Color3.fromRGB(180, 255, 200),
					}))
				end)
			end
			stat("Partes escaladas", "0")
			stat("Targets", "0")
		end

		if type(win.ToggleHide) == "function" or type(win.toggleHide) == "function" then
			pcall(function()
				local method = win.ToggleHide or win.toggleHide
				local bind = ctx.userInput.InputBegan:Connect(function(input, processed)
					if processed then
						return
					end
					if input.KeyCode == Enum.KeyCode.RightControl then
						method(win)
					end
				end)
				table.insert(ctx.connections, bind)
			end)
		end

		return win
	end

	function M.destroy()
		if window and type(window.Unload) == "function" then
			pcall(function()
				window:Unload()
			end)
		end
		window = nil
	end

	return M
end
