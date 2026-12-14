--[[
	volt/core/hitbox.lua — expansor de hitbox inline (misma lógica que
	roblox/hitbox_expander.lua, sin GUI propia).

	diferencia con el archivo standalone: acá el estado vive en un solo
	`records` y se reaplica en el mismo tick del hub, así no hay dos loops
	RenderStepped compitiendo.

	realidad que el usuario tiene que saber:
	  · en TU personaje, Size replica al servidor. te volvés un blanco más
	    grande, no más letal.
	  · en OTROS personajes, Size es solo local: cambia lo que ves y lo que
	    raycastéas desde tu cliente.

	gotcha de motor: escribir Size cada frame aunque el valor no cambie dispara
	replicación y resetea la masa. Solo se escribe si difiere del valor ya
	aplicado.
]]

return function(ctx)
	local U = ctx.modules.util
	local config = ctx.config.hitbox

	local M = {}
	local saved = setmetatable({}, { __mode = "k" })
	local targets = {}

	local HEAD = { Head = true }
	local TORSO = { Torso = true, UpperTorso = true, LowerTorso = true }
	local ROOT = { HumanoidRootPart = true, Torso = true }
	local LIMB = {
		["Left Arm"] = true, ["Right Arm"] = true,
		["Left Leg"] = true, ["Right Leg"] = true,
		LeftUpperArm = true, RightUpperArm = true,
		LeftLowerArm = true, RightLowerArm = true,
		LeftHand = true, RightHand = true,
		LeftUpperLeg = true, RightUpperLeg = true,
		LeftLowerLeg = true, RightLowerLeg = true,
		LeftFoot = true, RightFoot = true,
	}

	local function categoryOf(part)
		if HEAD[part.Name] then
			return "Head"
		elseif TORSO[part.Name] then
			return "Torso"
		elseif ROOT[part.Name] then
			return "Root"
		elseif LIMB[part.Name] then
			return "Limb"
		end
		return nil
	end

	local function boostFor(category)
		if category == "Root" then
			return config.RootBoost
		elseif category == "Head" then
			return config.HeadBoost
		elseif category == "Torso" then
			return config.TorsoBoost
		elseif category == "Limb" then
			return config.LimbBoost
		end
		return 1
	end

	local function wanted(category)
		if category == "Root" then
			return config.Mode == "Root" or config.Mode == "Body"
				or (config.Mode == "Custom" and config.UseRoot)
		elseif category == "Head" then
			return config.Mode == "Body" or (config.Mode == "Custom" and config.UseHead)
		elseif category == "Torso" then
			return config.Mode == "Body" or (config.Mode == "Custom" and config.UseTorso)
		elseif category == "Limb" then
			return config.Mode == "Body" or (config.Mode == "Custom" and config.UseLimb)
		end
		return false
	end

	local function recordOf(part)
		local record = saved[part]
		if not record then
			record = {
				size = part.Size,
				transparency = part.Transparency,
				canCollide = part.CanCollide,
				canTouch = part.CanTouch,
				canQuery = part.CanQuery,
				massless = part.Massless,
				applied = nil,
			}
			saved[part] = record
		end
		return record
	end

	local function sameVector(a, b)
		if a == b then
			return true
		end
		if type(a) ~= "table" or type(b) ~= "table" then
			return false
		end
		return a.X == b.X and a.Y == b.Y and a.Z == b.Z
	end

	local function restorePart(part)
		local record = saved[part]
		if not record then
			return false
		end
		local changed = record.applied ~= nil
		if changed then
			part.Size = record.size
			part.Transparency = record.transparency
			part.CanCollide = record.canCollide
			part.CanTouch = record.canTouch
			part.CanQuery = record.canQuery
			part.Massless = record.massless
			record.applied = nil
		end
		return changed
	end

	----------------------------------------------------------------------
	-- selección de personajes
	----------------------------------------------------------------------

	local function shouldAffect(player)
		local isSelf = player == ctx.localPlayer
		if config.Scope == "Self" then
			return isSelf
		elseif config.Scope == "Enemies" then
			return not isSelf and not (config.TeamCheck and U.isTeammate(player))
		end
		if config.TeamCheck and not isSelf and U.isTeammate(player) then
			return false
		end
		return true
	end

	local function applyToCharacter(character)
		local parts = {}
		for _, part in ipairs(character:GetDescendants()) do
			-- Accessory contiene el Handle de un sombrero: si lo escalamos, el
			-- sombrero crece y delata el cheat. Se salta todo lo que no cuelgue
			-- directo del Model del personaje.
			if part:IsA("BasePart") and part.Parent == character then
				table.insert(parts, part)
			end
		end

		local entry = targets[character]
		if not entry then
			entry = { parts = {} }
			targets[character] = entry
		end

		local reachable = {}
		local root = character:FindFirstChild("HumanoidRootPart") or character:FindFirstChild("Torso")
		local center = root and root.Position or nil

		for _, part in ipairs(parts) do
			local category = categoryOf(part)
			if category and wanted(category) then
				local boost = boostFor(category)
				local record = recordOf(part)
				reachable[part] = true
				if boost ~= 1 then
					local target = Vector3.new(
						record.size.X * boost,
						record.size.Y * boost,
						record.size.Z * boost
					)
					if not sameVector(record.applied, target) then
						part.Size = target
						record.applied = target
					end
					if not part.Massless then
						part.Massless = true
					end
					if not part.CanQuery then
						part.CanQuery = true
					end
					if config.Hide then
						part.Transparency = 1
					end
					if not config.KeepCollision and part.CanCollide then
						part.CanCollide = false
					end
				else
					restorePart(part)
				end
			end
		end

		-- partes que salieron del set (cambio de modo/alcance) vuelven a su tamaño
		for _, part in ipairs(entry.parts) do
			if not reachable[part] then
				restorePart(part)
			end
		end
		entry.parts = parts
		entry.center = center
		return entry
	end

	local function revertCharacter(character)
		local entry = targets[character]
		if not entry then
			return 0
		end
		local restored = 0
		for _, part in ipairs(entry.parts) do
			if restorePart(part) then
				restored += 1
			end
		end
		targets[character] = nil
		return restored
	end

	----------------------------------------------------------------------
	-- tick
	----------------------------------------------------------------------

	function M.tick()
		local wanted_ = config.Enabled and true or false
		if not wanted_ then
			if next(targets) then
				M.revertAll()
			end
			return
		end

		local seen = {}
		for _, player in ipairs(ctx.players:GetPlayers()) do
			local character = player.Character
			local humanoid = character and U.humanoidOf(character)
			if character and humanoid and humanoid.Health > 0 and shouldAffect(player) then
				local entry = targets[character]
				local root = character:FindFirstChild("HumanoidRootPart")
				local distance = 0
				if (config.MaxDistance or 0) > 0 and root then
					local myRoot = U.rootOf(ctx.localPlayer.Character)
					if myRoot then
						distance = U.studs(myRoot.Position, root.Position)
					end
				end
				if (config.MaxDistance or 0) <= 0 or distance <= config.MaxDistance then
					seen[character] = true
					applyToCharacter(character)
				end
			end
		end

		for character in pairs(targets) do
			if not seen[character] then
				revertCharacter(character)
			end
		end
	end

	function M.revertAll()
		local restored = 0
		for character in pairs(targets) do
			restored += revertCharacter(character)
		end
		return restored
	end

	function M.stats()
		local count = 0
		for character, entry in pairs(targets) do
			if character.Parent then
				count += #entry.parts
			end
		end
		return count
	end

	function M.destroy()
		M.revertAll()
		-- tabla weak: las partes restauradas no sobreviven a un respawn, pero el
		-- record se mantiene por si el mismo Instance vuelve.
		return true
	end

	M.applyToCharacter = applyToCharacter
	M.revertCharacter = revertCharacter

	return M
end
