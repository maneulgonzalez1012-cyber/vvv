--[[
	volt/core/misc.lua — lo que todo shooter necesita y nadie pone
	anti-afk, fullbright, sin niebla, limpieza de efectos, salto infinito,
	anti-fling y walk-on-water no van acá: el agua no existe en todos los mapas.

	trampas de API:
	  · anti-afk: el kick por inactividad lo decide el servidor contando
	    input del cliente. VirtualUser:CaptureController() + ClickButton1 mantiene
	    el contador vivo. Sin VirtualUser no hay anti-afk real, solo un aviso.
	  · Lighting: Ambient/OutdoorAmbient/FogEnd se resetean si el juego tiene un
	    script de ciclo día-noche. se reaplica cada segundo comparando, no a ciegas.
	  · efectos (Fire, Smoke, Sparkles, ParticleEmitter): se destruyen, pero un
	    juego que los recrea por frame los devuelve. ChildAdded en Workspace los
	    caza al nacer, que es más barato que recorrer el árbol en un loop.
	  · InfiniteJump: el Humanoid usa HumanoidStateType.Jumping. forzar
	    ChangeState en cada estado Jumping es lo único que funciona con
	    JumpPower bajo. No funciona en R15 con PlatformStand.
]]

return function(ctx)
	local U = ctx.modules.util
	local Services = ctx.services
	local RunService = Services.RunService
	local config = ctx.config.misc

	local M = {}

	local effectClasses = {
		Fire = true,
		Smoke = true,
		Sparkles = true,
		ParticleEmitter = true,
		Explosion = true,
	}

	local lightingDefaults = nil
	local lastAfk = 0
	local lastLighting = 0
	local effectConnection = nil
	local jumpConnection = nil

	----------------------------------------------------------------------
	-- anti-afk
	----------------------------------------------------------------------

	function M.pokeAntiAfk()
		local virtualUser = Services.VirtualUser
		if not virtualUser then
			return false
		end
		local ok = pcall(function()
			virtualUser:CaptureController()
			virtualUser:ClickButton1(Vector2.new(0, 0))
		end)
		return ok
	end

	----------------------------------------------------------------------
	-- lighting
	----------------------------------------------------------------------

	function M.applyLighting()
		local lighting = Services.Lighting
		if not lighting then
			return
		end
		if not lightingDefaults then
			lightingDefaults = {
				Ambient = lighting.Ambient,
				OutdoorAmbient = lighting.OutdoorAmbient,
				Brightness = lighting.Brightness,
				FogEnd = lighting.FogEnd,
				GlobalShadows = lighting.GlobalShadows,
				ClockTime = lighting.ClockTime,
			}
		end

		if config.FullBright then
			if lighting.Ambient ~= Color3.fromRGB(200, 200, 200) then
				lighting.Ambient = Color3.fromRGB(200, 200, 200)
			end
			if lighting.OutdoorAmbient ~= Color3.fromRGB(200, 200, 200) then
				lighting.OutdoorAmbient = Color3.fromRGB(200, 200, 200)
			end
			if lighting.Brightness ~= 3 then
				lighting.Brightness = 3
			end
			if lighting.GlobalShadows then
				lighting.GlobalShadows = false
			end
		elseif lightingDefaults then
			lighting.Ambient = lightingDefaults.Ambient
			lighting.OutdoorAmbient = lightingDefaults.OutdoorAmbient
			lighting.Brightness = lightingDefaults.Brightness
			lighting.GlobalShadows = lightingDefaults.GlobalShadows
		end

		if config.NoFog then
			if lighting.FogEnd ~= 1e6 then
				lighting.FogEnd = 1e6
			end
			-- niebla también puede venir por Atmosphere; no se toca porque borrarla
			-- cambia el look del mapa de forma irreversible para el jugador.
		elseif lightingDefaults then
			lighting.FogEnd = lightingDefaults.FogEnd
		end
	end

	----------------------------------------------------------------------
	-- efectos
	----------------------------------------------------------------------

	local function scrub(instance)
		if effectClasses[instance.ClassName] then
			pcall(function()
				instance:Destroy()
			end)
			return true
		end
		return false
	end

	function M.scrubNow()
		local removed = 0
		for _, instance in ipairs(ctx.workspace:GetDescendants()) do
			if scrub(instance) then
				removed += 1
			end
		end
		return removed
	end

	function M.setEffects(enabled)
		config.NoEffects = enabled and true or false
		if config.NoEffects then
			if not effectConnection then
				effectConnection = ctx.workspace.ChildAdded:Connect(function(child)
					if config.NoEffects and not scrub(child) then
						for _, descendant in ipairs(child:GetDescendants()) do
							scrub(descendant)
						end
					end
				end)
				table.insert(ctx.connections, effectConnection)
			end
			return M.scrubNow()
		end
		return 0
	end

	----------------------------------------------------------------------
	-- salto infinito
	----------------------------------------------------------------------

	function M.setInfiniteJump(enabled)
		config.InfJump = enabled and true or false
		if config.InfJump and not jumpConnection then
			jumpConnection = ctx.userInput.InputBegan:Connect(function(input, processed)
				if processed or not config.InfJump then
					return
				end
				if input.KeyCode ~= Enum.KeyCode.Space then
					return
				end
				local character = ctx.localPlayer.Character
				local humanoid = character and U.humanoidOf(character)
				if humanoid then
					humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
				end
			end)
			table.insert(ctx.connections, jumpConnection)
		end
	end

	----------------------------------------------------------------------
	-- anti-fling
	----------------------------------------------------------------------

	-- fling = alguien te pone una velocidad enorme en una parte. limitar la
	-- velocidad del HumanoidRootPart cada frame lo corta sin tocar el resto.
	local MAX_PART_SPEED = 350

	function M.antiFlingTick()
		if not config.AntiFling then
			return
		end
		local character = ctx.localPlayer.Character
		local root = character and U.rootOf(character)
		if not root or not root.AssemblyLinearVelocity then
			return
		end
		local velocity = root.AssemblyLinearVelocity
		local speed = math.sqrt(velocity.X * velocity.X + velocity.Y * velocity.Y + velocity.Z * velocity.Z)
		if speed > MAX_PART_SPEED then
			root.AssemblyLinearVelocity = Vector3.new(
				velocity.X / speed * MAX_PART_SPEED,
				velocity.Y / speed * MAX_PART_SPEED,
				velocity.Z / speed * MAX_PART_SPEED
			)
		end
	end

	----------------------------------------------------------------------
	-- tick
	----------------------------------------------------------------------

	function M.tick(now)
		if config.AntiAfk and now - lastAfk > 1 then
			lastAfk = now
			M.pokeAntiAfk()
		end
		if now - lastLighting > 1 then
			lastLighting = now
			if config.FullBright or config.NoFog then
				M.applyLighting()
			end
		end
		M.antiFlingTick()
	end

	function M.reset()
		if lightingDefaults then
			M.applyLighting()
		end
	end

	function M.destroy()
		if effectConnection then
			effectConnection:Disconnect()
			effectConnection = nil
		end
		if jumpConnection then
			jumpConnection:Disconnect()
			jumpConnection = nil
		end
		M.reset()
	end

	return M
end
