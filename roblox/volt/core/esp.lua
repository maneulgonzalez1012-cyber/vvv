--[[
	volt/core/esp.lua — ESP: caja, vida, nombre, distancia, tracer y chams.

	mismo motor de dibujo que volt_esp.lua pero sin GUI propia: el hub ya tiene
	ventana, y dos ScreenGui peleando por ZIndex es peor que uno solo.

	gotchas que el código respeta:
	  · ScreenGui necesita IgnoreGuiInset = true, si no todo sube 36 px (topbar).
	  · GetBoundingBox() devuelve CFrame orientado al mundo: proyectar 8 esquinas
	    cubre al tipo acostado o girado. proyectar Head+Root no.
	  · WorldToViewportPoint devuelve (Vector3, boolean) — Vector3, no Vector2.
	    El booleano es "dentro del frustum", NO "visible": alguien detrás de una
	    pared sigue en true. Para visibilidad real hay que raycast.
	  · RenderStepped corre antes del render: mover GUI ahí evita el frame de lag
	    que produce Heartbeat.
]]

return function(ctx)
	local U = ctx.modules.util
	local Services = ctx.services
	local Camera = ctx.camera
	local config = ctx.config.esp

	local M = {}

	----------------------------------------------------------------------
	-- gui raíz
	----------------------------------------------------------------------

	local screen = Instance.new("ScreenGui")
	screen.Name = "VOLT_ESP"
	screen.ResetOnSpawn = false
	screen.IgnoreGuiInset = true
	screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screen.DisplayOrder = 5

	local playerGui = ctx.localPlayer:FindFirstChild("PlayerGui")
	if not playerGui then
		pcall(function()
			playerGui = ctx.localPlayer:WaitForChild("PlayerGui", 5)
		end)
	end
	if playerGui then
		screen.Parent = playerGui
	else
		warn("[VOLT] ESP sin PlayerGui — no se dibuja")
	end

	for _, gui in ipairs(ctx.guis) do
		if gui.Name == screen.Name then
			gui:Destroy()
		end
	end
	table.insert(ctx.guis, screen)

	----------------------------------------------------------------------
	-- pool de elementos
	----------------------------------------------------------------------

	local pool = {}
	local entries = setmetatable({}, { __mode = "k" })

	local function newFrame(parent, order)
		local f = Instance.new("Frame")
		f.BorderSizePixel = 0
		f.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		f.Visible = false
		f.ZIndex = order
		f.Parent = parent
		return f
	end

	local function ensure(player)
		local e = entries[player]
		if e then
			return e
		end

		local frame = Instance.new("Frame")
		frame.BackgroundTransparency = 1
		frame.BorderSizePixel = 0
		frame.Visible = false
		frame.Parent = screen
		table.insert(pool, frame)

		e = {
			root = frame,
			box = {},
			healthBg = newFrame(frame, 2),
			healthFg = newFrame(frame, 3),
			name = Instance.new("TextLabel"),
			distance = Instance.new("TextLabel"),
			tracer = newFrame(screen, 1),
			chams = nil,
			character = nil,
		}

		for i = 1, 4 do
			e.box[i] = newFrame(frame, 4)
		end

		for _, label in ipairs({ e.name, e.distance }) do
			label.BackgroundTransparency = 1
			label.Font = Enum.Font.GothamBold
			label.TextSize = config.TextSize
			label.TextColor3 = Color3.fromRGB(255, 255, 255)
			label.TextStrokeTransparency = 0.4
			label.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
			label.Visible = false
			label.Parent = screen
			table.insert(pool, label)
		end
		e.name.TextXAlignment = Enum.TextXAlignment.Center
		e.distance.TextXAlignment = Enum.TextXAlignment.Center

		Instance.new("UICorner", e.healthBg).CornerRadius = UDim.new(1, 0)
		Instance.new("UICorner", e.healthFg).CornerRadius = UDim.new(1, 0)

		entries[player] = e
		return e
	end

	local function hide(e)
		e.root.Visible = false
		for _, line in ipairs(e.box) do
			line.Visible = false
		end
		e.healthBg.Visible = false
		e.healthFg.Visible = false
		e.name.Visible = false
		e.distance.Visible = false
		e.tracer.Visible = false
		if e.chams then
			e.chams:Destroy()
			e.chams = nil
		end
		e.character = nil
	end

	local function destroy(player)
		local e = entries[player]
		if not e then
			return
		end
		hide(e)
		e.root:Destroy()
		for _, line in ipairs(e.box) do
			line:Destroy()
		end
		e.healthBg:Destroy()
		e.healthFg:Destroy()
		e.name:Destroy()
		e.distance:Destroy()
		e.tracer:Destroy()
		entries[player] = nil
	end

	----------------------------------------------------------------------
	-- proyección
	----------------------------------------------------------------------

	local atan2 = math.atan2 or function(y, x) return math.atan(y, x) end

	local function project(point)
		local pos, onScreen = Camera:WorldToViewportPoint(point)
		return pos, onScreen
	end

	local function bounds(character)
		local cf, size = character:GetBoundingBox()
		local minX, minY, maxX, maxY = math.huge, math.huge, -math.huge, -math.huge
		local found = false

		for _, sx in ipairs({ -0.5, 0.5 }) do
			for _, sy in ipairs({ -0.5, 0.5 }) do
				for _, sz in ipairs({ -0.5, 0.5 }) do
					local corner = (cf * CFrame.new(size.X * sx, size.Y * sy, size.Z * sz)).Position
					local pos, onScreen = project(corner)
					if pos.Z > 0.1 and onScreen then
						found = true
						minX = math.min(minX, pos.X)
						maxX = math.max(maxX, pos.X)
						minY = math.min(minY, pos.Y)
						maxY = math.max(maxY, pos.Y)
					end
				end
			end
		end
		return found, minX, minY, maxX, maxY
	end

	local function drawBox(e, minX, minY, maxX, maxY, color)
		local x, y = math.floor(minX), math.floor(minY)
		local w, h = math.max(2, math.floor(maxX - minX)), math.max(2, math.floor(maxY - minY))
		local t = config.Thickness

		e.box[1].Position = UDim2.fromOffset(x, y)
		e.box[1].Size = UDim2.fromOffset(w, t)
		e.box[2].Position = UDim2.fromOffset(x, y + h - t)
		e.box[2].Size = UDim2.fromOffset(w, t)
		e.box[3].Position = UDim2.fromOffset(x, y)
		e.box[3].Size = UDim2.fromOffset(t, h)
		e.box[4].Position = UDim2.fromOffset(x + w - t, y)
		e.box[4].Size = UDim2.fromOffset(t, h)

		for _, line in ipairs(e.box) do
			line.BackgroundColor3 = color
			line.Visible = true
		end
		return x, y, w, h
	end

	----------------------------------------------------------------------
	-- render
	----------------------------------------------------------------------

	local function chamsFor(e, character, color)
		if not config.Chams then
			if e.chams then
				e.chams:Destroy()
				e.chams = nil
			end
			return
		end
		if e.chams and e.character == character then
			e.chams.FillColor = color
			e.chams.OutlineColor = color
			return
		end
		if e.chams then
			e.chams:Destroy()
		end
		local highlight = Instance.new("Highlight")
		highlight.Name = "VOLT_Chams"
		highlight.Adornee = character
		highlight.FillColor = color
		highlight.OutlineColor = color
		highlight.FillTransparency = config.ChamsTransparency
		highlight.OutlineTransparency = 0
		highlight.DepthMode = config.ChamsThroughWall
			and Enum.HighlightDepthMode.AlwaysOnTop
			or Enum.HighlightDepthMode.Occluded
		highlight.Parent = character
		e.chams = highlight
		e.character = character
	end

	local function colorFor(player)
		local mine = ctx.localPlayer
		if mine and mine.Team ~= nil and player.Team == mine.Team then
			return config.Ally
		end
		return config.Enemy
	end

	function M.render()
		-- limpiar jugadores que ya no están
		for player in pairs(entries) do
			if not player.Parent then
				destroy(player)
			end
		end

		if not config.Enabled then
			for _, e in pairs(entries) do
				hide(e)
			end
			return
		end

		local myCharacter = ctx.localPlayer.Character
		local myRoot = U.rootOf(myCharacter)
		local myPos = myRoot and myRoot.Position or Camera.CFrame.Position

		for _, player in ipairs(ctx.players:GetPlayers()) do
			local isSelf = player == ctx.localPlayer
			if isSelf and not config.ShowSelf then
				local e = entries[player]
				if e then
					hide(e)
				end
			else
				local e = ensure(player)
				local character = player.Character
				local humanoid = character and U.humanoidOf(character)
				local root = character and U.rootOf(character)

				if not character or not humanoid or not root or humanoid.Health <= 0 then
					hide(e)
				elseif config.TeamCheck and not isSelf and U.isTeammate(player) then
					hide(e)
				elseif U.studs(myPos, root.Position) > config.MaxDistance then
					hide(e)
				else
					local found, minX, minY, maxX, maxY = bounds(character)
					if not found then
						hide(e)
					else
						local color = colorFor(player)
						local x, y, w, h = drawBox(e, minX, minY, maxX, maxY, color)
						local rootPos = project(root.Position)

						if config.HealthBar then
							local ratio = U.clamp(humanoid.Health / math.max(humanoid.MaxHealth, 1), 0, 1)
							local barHeight = math.floor(h * ratio)
							e.healthBg.Position = UDim2.fromOffset(x - 6, y)
							e.healthBg.Size = UDim2.fromOffset(3, h)
							e.healthBg.BackgroundColor3 = Color3.fromRGB(30, 30, 30)
							e.healthBg.BackgroundTransparency = 0.35
							e.healthBg.Visible = true
							e.healthFg.Position = UDim2.fromOffset(x - 6, y + h - barHeight)
							e.healthFg.Size = UDim2.fromOffset(3, barHeight)
							e.healthFg.BackgroundColor3 = ratio > 0.5
								and Color3.fromRGB(120, 255, 150)
								or (ratio > 0.25 and Color3.fromRGB(255, 210, 90) or Color3.fromRGB(255, 90, 90))
							e.healthFg.Visible = true
						else
							e.healthBg.Visible = false
							e.healthFg.Visible = false
						end

						if config.Names then
							e.name.Text = player.Name
							e.name.TextSize = config.TextSize
							e.name.TextColor3 = color
							e.name.Size = UDim2.fromOffset(w, 14)
							e.name.Position = UDim2.fromOffset(x, y - 16)
							e.name.Visible = true
						else
							e.name.Visible = false
						end

						if config.Distance then
							local studs = math.floor(U.studs(myPos, root.Position))
							e.distance.Text = tostring(studs) .. "m"
							e.distance.TextSize = config.TextSize - 2
							e.distance.TextColor3 = color
							e.distance.Size = UDim2.fromOffset(w, 12)
							e.distance.Position = UDim2.fromOffset(x, y + h + 2)
							e.distance.Visible = true
						else
							e.distance.Visible = false
						end

						if config.Tracers and not isSelf and rootPos and rootPos.Z > 0.1 then
							local ox, oy = Camera.ViewportSize.X / 2, Camera.ViewportSize.Y
							local dx, dy = rootPos.X - ox, rootPos.Y - oy
							local length = math.sqrt(dx * dx + dy * dy)
							if length > 1 then
								e.tracer.Visible = true
								e.tracer.AnchorPoint = Vector2.new(0, 0.5)
								e.tracer.Position = UDim2.fromOffset(ox, oy)
								e.tracer.Size = UDim2.fromOffset(math.floor(length), config.Thickness)
								e.tracer.Rotation = math.deg(atan2(dy, dx))
								e.tracer.BackgroundColor3 = color
							else
								e.tracer.Visible = false
							end
						else
							e.tracer.Visible = false
						end

						chamsFor(e, character, color)
					end
				end
			end
		end
	end

	function M.clear()
		for player in pairs(entries) do
			destroy(player)
		end
		table.clear(pool)
	end

	function M.destroy()
		M.clear()
		screen:Destroy()
	end

	return M
end
