--[[
	volt/core/move.lua — walk speed, jump, fly, noclip, anti-afk, jump boost.

	por qué casi todos los "speed hacks" se caen a los 3 segundos:
	  · el juego reescribe Humanoid.WalkSpeed en su propio loop. escribir una vez
	    no alcanza; hay que reaplicar en Heartbeat comparando el valor actual.
	  · WalkSpeed > ~150 studs/s hace que el motor te expulse por "moving too
	    fast" en juegos con anti-cheat de server; el tope práctico es 4x-6x.
	  · Humanoid.PlatformStand o la cámara en Scriptable rompen el control normal
	    de WASD. fly necesita CameraType Custom para que el ratón siga mirando.
	  · noclip: CanCollide=false en cada parte del personaje. el HumanoidRootPart
	    TAMBIÉN: si lo dejás en true, el torso igual choca. Hay que reaplicar en
	    ChildAdded porque el respawn repone las partes.
]]

return function(ctx)
	local U = ctx.modules.util
	local Services = ctx.services
	local RunService = Services.RunService
	local config = ctx.config.move

	local M = {}
	local move = {
		flying = false,
		velocity = Vector3.new(0, 0, 0),
	}
	M.move = move

	----------------------------------------------------------------------
	-- humanoide
	----------------------------------------------------------------------

	local function humanoid()
		local character = ctx.localPlayer and ctx.localPlayer.Character
		return character and U.humanoidOf(character), character
	end

	local sentinels = { speed = nil, jump = nil }

	function move.apply()
		local hum = humanoid()
		if not hum then
			return
		end
		if config.Speed and hum.WalkSpeed ~= config.SpeedValue then
			hum.WalkSpeed = config.SpeedValue
		end
		if config.Jump and hum.JumpPower ~= config.JumpValue then
			hum.JumpPower = config.JumpValue
		end
	end

	----------------------------------------------------------------------
	-- noclip
	----------------------------------------------------------------------

	local function setCollide(character, value)
		for _, part in ipairs(character:GetDescendants()) do
			if part:IsA("BasePart") and part.CanCollide ~= value then
				part.CanCollide = value
			end
		end
	end

	function move.noclipTick()
		local _, character = humanoid()
		if not character then
			return
		end
		if config.NoClip then
			setCollide(character, false)
		end
	end

	----------------------------------------------------------------------
	-- fly
	----------------------------------------------------------------------

	-- fly por BodyVelocity en el HumanoidRootPart: el motor mueve el personaje y
	-- las colisiones del juego siguen funcionando. PlatformStand evita que el
	-- Humanoid pelee por la posición con la gravedad.
	local bodyVelocity = nil
	local bodyGyro = nil
	local flyConnection = nil

	local function stopFly()
		move.flying = false
		if bodyVelocity then
			bodyVelocity:Destroy()
			bodyVelocity = nil
		end
		if bodyGyro then
			bodyGyro:Destroy()
			bodyGyro = nil
		end
		if flyConnection then
			flyConnection:Disconnect()
			flyConnection = nil
		end
		local hum = humanoid()
		if hum then
			hum.PlatformStand = false
		end
	end

	local function startFly()
		local _, character = humanoid()
		local root = character and U.rootOf(character)
		if not root then
			return
		end
		move.flying = true

		bodyVelocity = Instance.new("BodyVelocity")
		bodyVelocity.Velocity = Vector3.new(0, 0, 0)
		bodyVelocity.MaxForce = Vector3.new(1e5, 1e5, 1e5)
		bodyVelocity.P = 1250
		bodyVelocity.Parent = root

		bodyGyro = Instance.new("BodyGyro")
		bodyGyro.MaxTorque = Vector3.new(1e5, 1e5, 1e5)
		bodyGyro.P = 3000
		bodyGyro.Parent = root

		local hum = humanoid()
		if hum then
			hum.PlatformStand = true
		end

		flyConnection = RunService.Heartbeat:Connect(function()
			if not config.Fly or not bodyVelocity or bodyVelocity.Parent == nil then
				stopFly()
				return
			end
			local cam = ctx.camera
			local look = cam.CFrame.LookVector
			local right = cam.CFrame.RightVector or Vector3.new(1, 0, 0)

			local dir = Vector3.new(0, 0, 0)
			local keys = ctx.keysHeld or {}
			if keys.W then
				dir = Vector3.new(dir.X + look.X, dir.Y + look.Y, dir.Z + look.Z)
			end
			if keys.S then
				dir = Vector3.new(dir.X - look.X, dir.Y - look.Y, dir.Z - look.Z)
			end
			if keys.A then
				dir = Vector3.new(dir.X - right.X, dir.Y - right.Y, dir.Z - right.Z)
			end
			if keys.D then
				dir = Vector3.new(dir.X + right.X, dir.Y + right.Y, dir.Z + right.Z)
			end

			local unit = U.normalize(dir)
			if not unit then
				bodyVelocity.Velocity = Vector3.new(0, 0, 0)
			else
				local speed = config.FlySpeed
				bodyVelocity.Velocity = Vector3.new(unit.X * speed, unit.Y * speed, unit.Z * speed)
			end
			bodyGyro.CFrame = cam.CFrame
		end)
	end

	function move.setFly(value)
		config.Fly = value and true or false
		if config.Fly and not move.flying then
			startFly()
		elseif not config.Fly and move.flying then
			stopFly()
		end
	end

	----------------------------------------------------------------------
	-- ticks
	----------------------------------------------------------------------

	function move.tick()
		move.apply()
		move.noclipTick()
		if config.Fly and not move.flying then
			startFly()
		elseif not config.Fly and move.flying then
			stopFly()
		end
	end

	function move.reset()
		stopFly()
		local hum, character = humanoid()
		if hum then
			hum.WalkSpeed = sentinels.speed or 16
			hum.JumpPower = sentinels.jump or 50
		end
		if character then
			setCollide(character, true)
		end
	end

	function move.captureSentinels()
		local hum = humanoid()
		if hum then
			sentinels.speed = hum.WalkSpeed
			sentinels.jump = hum.JumpPower
		end
	end

	return M
end
