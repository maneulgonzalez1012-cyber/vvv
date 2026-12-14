--[[
	volt/core/aim.lua — aimbot / silent aim / triggerbot / predicción.

	decisiones que separan un aimbot que pega de uno que falla:
	  · apuntar al hueso real (Head / UpperTorso), no al HumanoidRootPart. la
	    raíz está a media altura; con lead o desync el tiro cae en el pecho.
	  · camuflar la velocidad de giro: escribir Camera.CFrame a 1/60s se ve como
	    un snap. `Smoothing` interpola el ángulo, no la posición
	    (interpolar posición deforma la cámara cuando el target se acerca).
	  · esperar el frame: escribir Camera.CFrame en RenderStepped gana sobre el
	    script de cámara del juego la mayoría de las veces; escribir en
	    Heartbeat pierde. Por eso el hub corre en RenderStepped con Prioridad
	    Camera cuando está disponible.

	trampas de API:
	  · Camera.CameraType debe ser Scriptable mientras el aim escribe, si no el
	    motor reimpone el CFrame del script de cámara y el aim "tiembla".
	  · Mouse.Hit / Mouse.UnitRay son propiedades derivadas: no se pueden
	    escribir. el silent aim real necesita hookear la metatable del Mouse
	    (getrawmetatable + hookfunction); si el executor no lo permite, se
	    degrada a aimbot de cámara y lo dice, no finge.
	  · MouseButton1Click: Fire() no dispara el arma real; el juego escucha el
	    input del motor. el triggerbot usa VirtualUser:ClickButton1 (executors
	    lo exponen) y cae a Mouse:Click() como segundo intento.
]]

return function(ctx)
	local U = ctx.modules.util
	local Services = ctx.services
	local Camera = ctx.camera
	local Players = ctx.players
	local config = ctx.config.aim

	local M = {}
	local atan2 = math.atan2 or function(y, x) return math.atan(y, x) end
	local lastPositions = setmetatable({}, { __mode = "k" })

	local aim = {
		holding = false,
		silentTarget = nil,
		silentApplied = false,
		hookState = "off",
	}
	M.aim = aim

	----------------------------------------------------------------------
	-- geometría
	----------------------------------------------------------------------

	local function angleTo(worldPoint)
		local camCF = Camera.CFrame
		local origin = camCF.Position
		local look = camCF.LookVector
		local dir, length = U.normalize(Vector3.new(
			worldPoint.X - origin.X,
			worldPoint.Y - origin.Y,
			worldPoint.Z - origin.Z
		))
		if not dir then
			return math.huge, 0
		end
		local dot = dir.X * look.X + dir.Y * look.Y + dir.Z * look.Z
		local angle = math.deg(math.acos(U.clamp(dot, -1, 1)))
		return angle, length
	end

	local function hitPartOf(character)
		return character:FindFirstChild(config.HitPart)
			or character:FindFirstChild("Head")
			or U.rootOf(character)
	end

	----------------------------------------------------------------------
	-- predicción
	----------------------------------------------------------------------

	function aim.predict(part, lead)
		local now = os.clock and os.clock() or 0
		local velocity = Vector3.new(0, 0, 0)
		local record = lastPositions[part]
		if record and now > record.t then
			local dt = now - record.t
			-- 0.5s de ventana: con menos, un frame perdido da velocidad infinita
			if dt > 1e-4 and dt < 0.5 then
				velocity = Vector3.new(
					(part.Position.X - record.p.X) / dt,
					(part.Position.Y - record.p.Y) / dt,
					(part.Position.Z - record.p.Z) / dt
				)
			end
		end
		lastPositions[part] = { p = part.Position, t = now }

		if lead <= 0 then
			return part.Position, velocity
		end

		local future = Vector3.new(
			part.Position.X + velocity.X * lead,
			part.Position.Y + velocity.Y * lead,
			part.Position.Z + velocity.Z * lead
		)
		-- caída de bala: 1/2 g t², g = 196.2 studs/s² en Roblox. Solo suma si el
		-- usuario lo pide: la mayoría de los shooters de Roblox no tienen drop.
		if config.Drop then
			future = Vector3.new(future.X, future.Y + 0.5 * 196.2 * lead * lead, future.Z)
		end
		return future, velocity
	end

	----------------------------------------------------------------------
	-- selección
	----------------------------------------------------------------------

	function aim.findBest()
		local best, bestScore = nil, math.huge
		local fov = config.FOV
		local maxDistance = config.MaxDistance

		for _, target in ipairs(U.targets({ TeamCheck = config.TeamCheck, MaxDistance = maxDistance })) do
			local part = hitPartOf(target.character)
			if part then
				local point = aim.predict(part, config.Lead)
				local angle, distance = angleTo(point)
				-- chequeo de pared: raycast desde cámara al hueso. sin esto el
				-- aimbot se traba apuntando a alguien detrás de un muro.
				local visible = true
				if config.WallCheck then
					visible = aim.visible(target.character, point)
				end
				if visible and distance > 0 then
					if config.Silent or angle <= fov / 2 then
						local score = config.Priority == "Distancia" and distance or angle
						if score < bestScore then
							bestScore = score
							best = {
								target = target,
								part = part,
								point = point,
								angle = angle,
								distance = distance,
							}
						end
					end
				end
			end
		end
		return best
	end

	-- rayo desde la cámara hasta el hueso; si lo primero que tocamos no es el
	-- personaje del target, hay pared en el medio.
	function aim.visible(character, point)
		local params = ctx.newRaycastParams()
		if not params then
			return true
		end
		params.FilterType = Enum.RaycastFilterType.Exclude
		local ignore = { ctx.localPlayer and ctx.localPlayer.Character }
		if config.WallCheckIgnoreChar then
			table.insert(ignore, character)
		end
		params.FilterDescendantsInstances = ignore
		local result = ctx.raycast(Camera.CFrame.Position, Vector3.new(
			point.X - Camera.CFrame.Position.X,
			point.Y - Camera.CFrame.Position.Y,
			point.Z - Camera.CFrame.Position.Z
		), params)
		if not result then
			return true
		end
		local hit = result.Instance
		if not hit then
			return true
		end
		return hit:IsDescendantOf(character)
	end

	----------------------------------------------------------------------
	-- escritura de cámara
	----------------------------------------------------------------------

	local function pointCameraAt(worldPoint, alpha)
		local origin = Camera.CFrame.Position
		local dir = Vector3.new(
			worldPoint.X - origin.X,
			worldPoint.Y - origin.Y,
			worldPoint.Z - origin.Z
		)
		local unit = U.normalize(dir)
		if not unit then
			return
		end

		local target = Vector3.new(origin.X + unit.X, origin.Y + unit.Y, origin.Z + unit.Z)

		if alpha >= 1 then
			Camera.CFrame = CFrame.lookAt(origin, target)
			return
		end

		-- interpolar dirección, no posición: renormalizar después evita que la
		-- cámara se acerque al target a mitad de giro.
		local look = Camera.CFrame.LookVector
		local blended = Vector3.new(
			look.X + (unit.X - look.X) * alpha,
			look.Y + (unit.Y - look.Y) * alpha,
			look.Z + (unit.Z - look.Z) * alpha
		)
		local blendedUnit = U.normalize(blended)
		if not blendedUnit then
			Camera.CFrame = CFrame.lookAt(origin, target)
			return
		end
		Camera.CFrame = CFrame.lookAt(origin, Vector3.new(
			origin.X + blendedUnit.X,
			origin.Y + blendedUnit.Y,
			origin.Z + blendedUnit.Z
		))
	end

	----------------------------------------------------------------------
	-- silent aim: hook de la metatable del Mouse
	----------------------------------------------------------------------

	-- El "silent aim" de verdad no mueve la cámara: intercepta lo que el juego
	-- LEE del mouse (Hit / UnitRay / Target). Eso solo es posible con
	-- getrawmetatable + setreadonly + hookfunction. Si el executor no los
	-- expone, no hay silent aim — hay aimbot. Reportamos el estado real.
	function aim.installHook()
		if aim.hookState == "active" then
			return true
		end
		if type(getrawmetatable) ~= "function" or type(hookfunction) ~= "function"
			or type(setreadonly) ~= "function" then
			aim.hookState = "unavailable"
			return false
		end

		local mouse = ctx.mouse
		if not mouse then
			aim.hookState = "no-mouse"
			return false
		end

		local mt = getrawmetatable(mouse)
		if type(mt) ~= "table" or type(mt.__index) ~= "function" then
			aim.hookState = "no-metatable"
			return false
		end

		local original = mt.__index
		ctx.mouseRestore = function()
			pcall(function()
				setreadonly(mt, false)
				mt.__index = original
				setreadonly(mt, true)
			end)
		end
		local ok = pcall(function()
			setreadonly(mt, false)
			mt.__index = function(self, key)
				if key == "Hit" and aim.silentTarget then
					return CFrame.new(aim.silentTarget)
				elseif key == "UnitRay" and aim.silentTarget then
					local origin = Camera.CFrame.Position
					local dir = Vector3.new(
						aim.silentTarget.X - origin.X,
						aim.silentTarget.Y - origin.Y,
						aim.silentTarget.Z - origin.Z
					)
					local unit, length = U.normalize(dir)
					if unit then
						return Ray.new(origin, Vector3.new(unit.X * length, unit.Y * length, unit.Z * length))
					end
				end
				return original(self, key)
			end
			setreadonly(mt, true)
		end)

		aim.hookState = ok and "active" or "failed"
		return ok
	end

	function aim.removeHook()
		-- el hook reescribe el __index original: no se puede "desinstalar" sin
		-- guardar la referencia. Guardamos el original en el ctx para poder
		-- restaurarlo al Unload.
		local restore = ctx.mouseRestore
		if restore then
			pcall(restore)
			ctx.mouseRestore = nil
		end
		aim.hookState = "off"
	end

	----------------------------------------------------------------------
	-- triggerbot
	----------------------------------------------------------------------

	local lastClick = 0

	function aim.triggerTick()
		if not config.Trigger or not ctx.alive then
			return
		end
		local mouse = ctx.mouse
		if not mouse then
			return
		end

		local hit = mouse.Target
		if typeof(hit) ~= "Instance" then
			return
		end
		local character = hit:FindFirstAncestorOfClass("Model")
		if not character then
			return
		end
		local player = Players:GetPlayerFromCharacter(character)
		if not player or player == ctx.localPlayer then
			return
		end
		if config.TeamCheck and U.isTeammate(player) then
			return
		end
		if not U.alive(player) then
			return
		end
		if hit ~= hitPartOf(character) then
			return
		end

		local now = os.clock and os.clock() or 0
		if now - lastClick < (config.TriggerDelay or 0) then
			return
		end
		lastClick = now

		local virtualUser = Services.VirtualUser
		if virtualUser then
			pcall(function()
				virtualUser:ClickButton1(Vector2.new(0, 0))
			end)
		else
			pcall(function()
				mouse:Click()
			end)
		end
	end

	----------------------------------------------------------------------
	-- ciclo
	----------------------------------------------------------------------

	function aim.tick()
		if not config.Enabled or not ctx.alive then
			return
		end

		local holding = aim.holding
		if config.Mode == "Toggle" then
			holding = config.Active == true
		end
		if not holding then
			aim.silentTarget = nil
			return
		end

		local best = aim.findBest()
		if not best then
			aim.silentTarget = nil
			return
		end

		if config.Silent then
			aim.silentTarget = best.point
			if aim.hookState ~= "active" then
				-- el hook falló: no hay silent, pero al menos apuntamos la cámara
				pointCameraAt(best.point, 1)
			end
		else
			aim.silentTarget = nil
			local alpha = config.Smoothing > 0
				and U.clamp(1 / (60 * config.Smoothing), 0.05, 1)
				or 1
			pointCameraAt(best.point, alpha)
		end
	end

	function aim.setHolding(value)
		aim.holding = value and true or false
	end

	function aim.setActive(value)
		config.Active = value and true or false
	end

	function aim.reset()
		aim.holding = false
		aim.silentTarget = nil
		table.clear(lastPositions)
	end

	return M
end
