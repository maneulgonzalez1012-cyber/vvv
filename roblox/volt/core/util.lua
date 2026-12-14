--[[
	volt/core/util.lua — primitivas compartidas.

	cada módulo es `function(ctx) ... return M end`: el loader los ejecuta en
	orden y arma ctx.modules. Sin require, sin filesystem, sin globals nuevos.

	trampas de las APIs que toca:
	  · typeof() en un executor devuelve "function" para writefile/readfile
	    incluso si están bloqueados; siempre el primer write va en pcall.
	  · Vector3.Unit de un vector cero es nan silencioso — normalizamos a mano.
	  · Player.Character cambia al respawnear: guardar la referencia, no el
	    objeto vía Player.
]]

return function(ctx)
	local U = {}

	----------------------------------------------------------------------
	-- tablas / números
	----------------------------------------------------------------------

	function U.merge(...)
		local out = {}
		for i = 1, select("#", ...) do
			local t = select(i, ...)
			if type(t) == "table" then
				for k, v in pairs(t) do
					out[k] = v
				end
			end
		end
		return out
	end

	-- Rayfield Gen2 acepta `Name` y `name` según la versión del build: emitimos
	-- ambos para no depender de cuál esté mirando.
	function U.dual(name, value)
		local lower = name:sub(1, 1):lower() .. name:sub(2)
		if lower == name then
			return { [name] = value }
		end
		return { [name] = value, [lower] = value }
	end

	function U.clamp(value, low, high)
		if value < low then
			return low
		elseif value > high then
			return high
		end
		return value
	end

	function U.lerp(a, b, alpha)
		return a + (b - a) * alpha
	end

	function U.normalize(vec)
		local length = math.sqrt(vec.X * vec.X + vec.Y * vec.Y + vec.Z * vec.Z)
		if length < 1e-5 then
			return nil, 0
		end
		return Vector3.new(vec.X / length, vec.Y / length, vec.Z / length), length
	end

	function U.studs(a, b)
		local dx, dy, dz = a.X - b.X, a.Y - b.Y, a.Z - b.Z
		return math.sqrt(dx * dx + dy * dy + dz * dz)
	end

	----------------------------------------------------------------------
	-- personajes y jugadores
	----------------------------------------------------------------------

	function U.humanoidOf(character)
		if typeof(character) ~= "Instance" then
			return nil
		end
		return character:FindFirstChildOfClass("Humanoid")
	end

	function U.rootOf(character)
		if typeof(character) ~= "Instance" then
			return nil
		end
		return character:FindFirstChild("HumanoidRootPart") or character:FindFirstChild("Torso")
	end

	function U.alive(player)
		local character = player and player.Character
		local humanoid = U.humanoidOf(character)
		if not humanoid or not U.rootOf(character) then
			return false
		end
		-- Health puede ir por debajo de 0 en un frame; 0 ya no es un target.
		return (humanoid.Health or 0) > 0
	end

	function U.isTeammate(player)
		local mine = ctx.localPlayer
		if not mine or not player or player == mine then
			return false
		end
		local a, b = mine.Team, player.Team
		return a ~= nil and b ~= nil and a == b
	end

	-- objetivo: enemigo vivo, fuera de tu equipo, dentro de la distancia
	function U.targets(config)
		local out = {}
		local myCharacter = ctx.localPlayer and ctx.localPlayer.Character
		local myRoot = U.rootOf(myCharacter)
		local players = ctx.players:GetPlayers()
		for _, player in ipairs(players) do
			if player ~= ctx.localPlayer and U.alive(player) then
				local character = player.Character
				if not (config and config.TeamCheck and U.isTeammate(player)) then
					local root = U.rootOf(character)
					local distance = 0
					if myRoot and root then
						distance = U.studs(myRoot.Position, root.Position)
					end
					local limit = (config and config.MaxDistance) or 0
					if limit <= 0 or distance <= limit then
						table.insert(out, { player = player, character = character, distance = distance })
					end
				end
			end
		end
		table.sort(out, function(a, b)
			return a.distance < b.distance
		end)
		return out
	end

	----------------------------------------------------------------------
	-- conexiones
	----------------------------------------------------------------------

	function U.connect(signal, fn)
		if not signal or type(signal.Connect) ~= "function" then
			return nil
		end
		local ok, connection = pcall(function()
			return signal:Connect(fn)
		end)
		if not ok or not connection then
			return nil
		end
		table.insert(ctx.connections, connection)
		return connection
	end

	----------------------------------------------------------------------
	-- disco (config persistente)
	----------------------------------------------------------------------

	local disk = typeof(writefile) == "function"
		and typeof(readfile) == "function"
		and typeof(isfile) == "function"
	U.hasDisk = disk

	local function encode(value)
		local kind = typeof(value)
		if kind == "boolean" then
			return "b:" .. tostring(value)
		elseif kind == "number" then
			return "n:" .. string.format("%.4f", value)
		elseif kind == "string" then
			return "s:" .. value
		end
		return nil
	end

	local function decode(raw)
		local kind, rest = raw:match("^(%a):(.*)$")
		if kind == "b" then
			return rest == "true"
		elseif kind == "n" then
			return tonumber(rest)
		elseif kind == "s" then
			return rest
		end
		return nil
	end

	-- guarda solo escalares: una tabla con Color3 dentro no es persistible sin
	-- un serializer propio, y fingir que sí es cómo se rompe un config.
	function U.saveTable(file, tbl)
		if not disk then
			return false, "sin API de disco"
		end
		local lines = {}
		for key, value in pairs(tbl) do
			local encoded = encode(value)
			if encoded then
				table.insert(lines, key .. "=" .. encoded)
			end
		end
		table.sort(lines)
		local ok = pcall(writefile, file, table.concat(lines, "\n"))
		if not ok then
			return false, "writefile falló"
		end
		return true, nil
	end

	-- lee un archivo entero a una tabla plana { clave = valor }. loadTable exige
	-- que la clave ya exista en el destino; esto sirve para construir desde cero.
	function U.readFlat(file)
		if not disk then
			return nil, "sin API de disco"
		end
		local exists = false
		pcall(function()
			exists = isfile(file)
		end)
		if not exists then
			return nil, "sin archivo"
		end
		local data
		if not pcall(function()
			data = readfile(file)
		end) or type(data) ~= "string" then
			return nil, "readfile falló"
		end
		local out, count = {}, 0
		for line in data:gmatch("[^\n]+") do
			local key, raw = line:match("^([%w_%.]+)=(.*)$")
			if key then
				local value = decode(raw)
				if value ~= nil then
					out[key] = value
					count += 1
				end
			end
		end
		return out, count
	end

	function U.loadTable(file, tbl)
		if not disk then
			return 0, "sin API de disco"
		end
		local exists = false
		pcall(function()
			exists = isfile(file)
		end)
		if not exists then
			return 0, "sin archivo"
		end
		local data
		if not pcall(function()
			data = readfile(file)
		end) or type(data) ~= "string" then
			return 0, "readfile falló"
		end
		local applied = 0
		for line in data:gmatch("[^\n]+") do
			local key, raw = line:match("^([%w_]+)=(.*)$")
			if key and tbl[key] ~= nil then
				local value = decode(raw)
				if value ~= nil then
					tbl[key] = value
					applied += 1
				end
			end
		end
		return applied
	end

	----------------------------------------------------------------------
	-- avisos
	----------------------------------------------------------------------

	function U.notify(title, content)
		local window = ctx.window
		if window and type(window.Notify) == "function" then
			pcall(function()
				window:Notify(U.merge(U.dual("Title", title), U.dual("Content", content), {
					Duration = 4,
				}))
			end)
		end
		print(string.format("[VOLT] %s — %s", title, content))
	end

	return U
end
