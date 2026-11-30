--[[
	ESP.Config — valores por defecto y validación.

	Todo lo que dependa del juego, del executor o del build vive acá.
	La lógica (ESP, Hitbox, Panel) nunca escribe un valor por defecto en
	su propio código: siempre pasa por esta tabla.

	Rutas: "esp.boxStyle", "hitbox.scale", "keys.esp".
]]

local Config = {}

--[[
	Valores por defecto.

	hitbox.scope:
		"Local"   -> agranda las partes de TU personaje. El cliente es dueño
		             del character, así que el cambio REPLICA al servidor:
		             pasás a ser un blanco más fácil de acertar.
		"Enemies" -> agranda las partes de los OTROS jugadores SOLO en tu
		             cliente (no replica al server). Sirve en juegos con hit
		             detection del lado del cliente.
		"All"     -> las dos cosas.

	hitbox.partMode:
		"Root"    -> solo HumanoidRootPart.
		"Body"    -> root + torso + cabeza + extremidades (R6 y R15).

	esp.renderMode:
		"Auto"    -> Drawing si el executor lo expone, si no GUI (Frames).
		"Drawing" -> fuerza la librería Drawing del executor.
		"Gui"     -> fuerza overlays con instancias de Roblox (sin Drawing).
]]
Config.DEFAULTS = {
	esp = {
		enabled = true,
		renderMode = "Auto",
		boxStyle = "Full",
		boxColor = Color3.fromRGB(255, 255, 255),
		cornerSize = 12,
		thickness = 1,
		maxDistance = 400,
		maxFOV = 0,
		teamCheck = false,
		showName = true,
		showDistance = true,
		showHealth = true,
		showTracer = false,
		tracerColor = Color3.fromRGB(255, 255, 255),
		visibleCheck = false,
		visibleColor = Color3.fromRGB(90, 255, 130),
		hiddenColor = Color3.fromRGB(255, 90, 90),
		nameColor = Color3.fromRGB(255, 255, 255),
		distanceColor = Color3.fromRGB(190, 190, 190),
		outlineText = true,
	},

	hitbox = {
		enabled = false,
		scope = "Enemies",
		partMode = "Root",
		scale = 4,
		invisible = true,
		hideBody = false,
		keepCollision = true,
		cameraHitbox = false,
		cameraHitboxSize = 8,
		cameraHitboxOffset = 0,
	},
	-- hitbox.invisible oculta la parte raíz (no se ve igual, es invisible de
	-- fábrica). hitbox.hideBody además oculta torso, cabeza y extremidades:
	-- eso SÍ se replica al server cuando el scope es "Local", o sea que tu
	-- avatar queda invisible para los demás.
	-- hitbox.keepCollision conserva el CanCollide original: en tu propio
	-- personaje ponerlo false te hace caer al vacío.

	keys = {
		esp = Enum.KeyCode.F,
		hitbox = Enum.KeyCode.G,
		panel = Enum.KeyCode.RightShift,
	},
}

--[[
	Datos que dependen del juego. Todo lo que no se haya verificado queda
	marcado como "Unknown": no se inventa ni se da por hecho.
]]
Config.GAME = {
	gameName = "Unknown",
	-- "Client" | "Server" | "Unknown" — quién decide el impacto de un disparo.
	hitAuthority = "Unknown",
}

Config.VALID = {
	boxStyle = { "Full", "Corners" },
	scope = { "Local", "Enemies", "All" },
	partMode = { "Root", "Body" },
	renderMode = { "Auto", "Drawing", "Gui" },
}

--[[
	Copia profunda. Las tablas con Color3 se copian por referencia (son
	objetos inmutables en la práctica), el resto se clona a mano para no
	depender de deepcopy de Luau.
]]
function Config.clone(value)
	if type(value) ~= "table" then
		return value
	end
	local out = {}
	for k, v in pairs(value) do
		out[k] = Config.clone(v)
	end
	return out
end

--[[
	Lee una ruta con puntos: Config.get(cfg, "esp.maxDistance").
	Devuelve nil si la ruta no existe.
]]
function Config.get(root, path)
	local node = root
	for part in string.gmatch(path, "[^%.]+") do
		if type(node) ~= "table" then
			return nil
		end
		node = node[part]
		if node == nil then
			return nil
		end
	end
	return node
end

--[[
	Escribe una ruta con puntos. Devuelve true si se escribió.
]]
function Config.set(root, path, value)
	local parts = {}
	for part in string.gmatch(path, "[^%.]+") do
		table.insert(parts, part)
	end
	if #parts == 0 then
		return false
	end
	local node = root
	for i = 1, #parts - 1 do
		local key = parts[i]
		if type(node[key]) ~= "table" then
			return false
		end
		node = node[key]
	end
	node[parts[#parts]] = value
	return true
end

local function clampNumber(value, minValue, maxValue, fallback)
	local n = tonumber(value)
	if n == nil then
		return fallback
	end
	if n < minValue then
		return minValue
	end
	if n > maxValue then
		return maxValue
	end
	return n
end

--[[
	Valida y normaliza una configuración completa.

	Devuelve la tabla normalizada y una lista de correcciones aplicadas
	("hitbox.scale fuera de rango -> 4"), para poder avisar en consola sin
	mentir sobre lo que se cambió.
]]
function Config.validate(cfg)
	local fixes = {}

	local function fixNumber(path, minValue, maxValue)
		local value = Config.get(cfg, path)
		local normalized = clampNumber(value, minValue, maxValue, value)
		if normalized ~= value then
			Config.set(cfg, path, normalized)
			table.insert(fixes, path .. " fuera de rango -> " .. tostring(normalized))
		end
	end

	local function fixEnum(path, allowed)
		local value = Config.get(cfg, path)
		for _, option in ipairs(allowed) do
			if value == option then
				return
			end
		end
		Config.set(cfg, path, allowed[1])
		table.insert(fixes, path .. " invalido -> " .. tostring(allowed[1]))
	end

	fixNumber("esp.maxDistance", 0, 5000, 400)
	fixNumber("esp.maxFOV", 0, 2000, 0)
	fixNumber("esp.thickness", 1, 6, 1)
	fixNumber("esp.cornerSize", 2, 80, 12)
	fixNumber("hitbox.scale", 0.25, 20, 4)
	fixNumber("hitbox.cameraHitboxSize", 1, 100, 8)
	fixNumber("hitbox.cameraHitboxOffset", -50, 50, 0)

	fixEnum("esp.boxStyle", Config.VALID.boxStyle)
	fixEnum("esp.renderMode", Config.VALID.renderMode)
	fixEnum("hitbox.scope", Config.VALID.scope)
	fixEnum("hitbox.partMode", Config.VALID.partMode)

	local espEnabled = Config.get(cfg, "esp.enabled")
	if espEnabled ~= true and espEnabled ~= false then
		Config.set(cfg, "esp.enabled", false)
		table.insert(fixes, "esp.enabled no es booleano -> false")
	end

	local hitboxEnabled = Config.get(cfg, "hitbox.enabled")
	if hitboxEnabled ~= true and hitboxEnabled ~= false then
		Config.set(cfg, "hitbox.enabled", false)
		table.insert(fixes, "hitbox.enabled no es booleano -> false")
	end

	return cfg, fixes
end

--[[
	Construye una configuración nueva desde DEFAULTS y la valida.
]]
function Config.new()
	local cfg = Config.clone(Config.DEFAULTS)
	local _, fixes = Config.validate(cfg)
	return cfg, fixes
end

return Config
