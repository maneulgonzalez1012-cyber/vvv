--[[
	ESP.Config — valores por defecto y validación.

	Todo lo que dependa del juego, del executor o del build vive acá.
	La lógica (ESP, Hitbox) nunca escribe un valor por defecto en su
	propio código: siempre pasa por esta tabla.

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
		"Body"    -> raíz + torso + cabeza + extremidades.
		"Custom"  -> decide cada grupo con useRoot/useHead/useTorso/useLimb.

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
		showTool = false,
		showPing = false,
		outlineText = true,

		-- esqueleto
		bones = false,
		boneColor = Color3.fromRGB(255, 255, 255),

		-- chams: Highlight de Roblox, se ve a través de las paredes
		chams = false,
		chamsColor = Color3.fromRGB(255, 90, 90),
		chamsTransparency = 0.65,
		chamsOutline = true,
		chamsOutlineColor = Color3.fromRGB(255, 255, 255),
		chamsOutlineTransparency = 0.15,

		-- indicador fuera de pantalla
		offscreen = false,
		offscreenColor = Color3.fromRGB(255, 200, 60),

		-- círculo de FOV
		fovCircle = false,
		fovCircleColor = Color3.fromRGB(255, 255, 255),

		-- punto en la cabeza
		headDot = false,
		headDotSize = 3,
		headDotColor = Color3.fromRGB(255, 80, 80),

		-- objetos tirados en el mundo (tools sueltos)
		items = false,
		itemsMaxDistance = 250,
		itemColor = Color3.fromRGB(120, 220, 255),

		-- línea que arranca en los pies del objetivo
		snapLine = false,

		-- check de visibilidad
		visibleCheck = false,
		visibleColor = Color3.fromRGB(90, 255, 130),
		hiddenColor = Color3.fromRGB(255, 90, 90),
		nameColor = Color3.fromRGB(255, 255, 255),
		distanceColor = Color3.fromRGB(190, 190, 190),
	},

	hitbox = {
		enabled = false,
		scope = "Enemies",
		partMode = "Root",
		scale = 4,

		-- grupos (solo se usan con partMode = "Custom")
		useRoot = true,
		useHead = true,
		useTorso = true,
		useLimb = true,

		-- multiplicadores extra por grupo
		headBoost = 1,
		torsoBoost = 1,
		limbBoost = 1,

		-- 0 = instantáneo, 0.9 = interpolación lenta
		smooth = 0,

		invisible = true,
		hideBody = false,
		keepCollision = true,

		-- hitbox anclada a la cámara
		cameraHitbox = false,
		cameraHitboxSize = 8,
		cameraHitboxOffset = 0,

		-- hitbox en el punto de mira (sigue la cámara a distancia fija)
		lookHitbox = false,
		lookHitboxSize = 4,
		lookHitboxDistance = 30,
	},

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
	partMode = { "Root", "Body", "Custom" },
	renderMode = { "Auto", "Drawing", "Gui" },
}

--[[
	¿El valor es un tipo de Roblox (Color3, EnumItem, Vector3...)?

	Esos valores se copian por referencia: son inmutables en la práctica
	y clonarlos a mano perdería el tipo (un Color3 clonado deja de ser
	un Color3).

	En Roblox `typeof` los distingue sin problema. En los mocks de
	prueba no existe `typeof`, así que se cae al chequeo por forma:
	metatable (Color3, Vector3, CFrame) o Name+Value (EnumItem).
]]
local function isRobloxValue(value)
	if type(value) ~= "table" then
		return false
	end

	if type(typeof) == "function" then
		local ok, kind = pcall(typeof, value)
		if ok and kind ~= nil then
			return kind ~= "table"
		end
	end

	-- Color3, Vector3, CFrame: tienen metatable
	if getmetatable(value) ~= nil then
		return true
	end

	-- EnumItem: en Roblox es userdata, en los mocks es una tabla con
	-- Name. Ninguna tabla de configuración tiene un campo Name, así que
	-- la regla es segura y mantiene la identidad de las teclas.
	if type(value.Name) == "string" and value.Value ~= nil then
		return true
	end

	return false
end

--[[
	Copia profunda de la configuración.

	Las sub-tablas (esp, hitbox, keys) se clonan a mano para no depender
	de deepcopy de Luau. Los valores de Roblox (Color3, EnumItem) se
	copian por referencia: son inmutables en la práctica y clonarlos
	perdería el tipo.
]]
function Config.clone(value)
	if type(value) ~= "table" then
		return value
	end
	if isRobloxValue(value) then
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
	¿La ruta existe en DEFAULTS?

	Las rutas se validan contra la forma de la configuración: si una
	ruta no existe, escribir en ella crearía una clave fantasma que
	nadie lee (y que ni siquiera se puede guardar bien).
]]
function Config.exists(path)
	local node = Config.DEFAULTS
	for part in string.gmatch(path, "[^%.]+") do
		if type(node) ~= "table" then
			return false
		end
		local ok, value = pcall(function()
			return node[part]
		end)
		if not ok or value == nil then
			return false
		end
		node = value
	end
	return true
end

--[[
	Escribe una ruta con puntos. Devuelve true si se escribió.

	Las rutas que no existen en DEFAULTS se rechazan: una configuración
	con claves inventadas rompe la validación y la persistencia.
]]
function Config.set(root, path, value)
	local parts = {}
	for part in string.gmatch(path, "[^%.]+") do
		table.insert(parts, part)
	end
	if #parts == 0 then
		return false
	end
	if not Config.exists(path) then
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

	local function fixNumber(path, minValue, maxValue, fallback)
		local value = Config.get(cfg, path)
		-- sin fallback, un valor que no es número (un archivo de config
		-- editado a mano, por ejemplo) queda como está y rompe el motor
		local normalized = clampNumber(value, minValue, maxValue, fallback)
		if normalized ~= value then
			Config.set(cfg, path, normalized)
			local reason = "fuera de rango"
			if tonumber(value) == nil then
				reason = "no es un numero"
			end
			table.insert(fixes, path .. " " .. reason .. " -> " .. tostring(normalized))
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

	local function fixBoolean(path)
		local value = Config.get(cfg, path)
		if value ~= true and value ~= false then
			Config.set(cfg, path, false)
			table.insert(fixes, path .. " no es booleano -> false")
		end
	end

	fixNumber("esp.maxDistance", 0, 5000, 400)
	fixNumber("esp.maxFOV", 0, 2000, 0)
	fixNumber("esp.thickness", 1, 6, 1)
	fixNumber("esp.cornerSize", 2, 80, 12)
	fixNumber("esp.headDotSize", 1, 30, 3)
	fixNumber("esp.chamsTransparency", 0, 1, 0.65)
	fixNumber("esp.chamsOutlineTransparency", 0, 1, 0.15)
	fixNumber("esp.itemsMaxDistance", 0, 2000, 250)

	fixNumber("hitbox.scale", 0.25, 20, 4)
	fixNumber("hitbox.headBoost", 0.25, 10, 1)
	fixNumber("hitbox.torsoBoost", 0.25, 10, 1)
	fixNumber("hitbox.limbBoost", 0.25, 10, 1)
	fixNumber("hitbox.smooth", 0, 0.95, 0)
	fixNumber("hitbox.cameraHitboxSize", 1, 100, 8)
	fixNumber("hitbox.cameraHitboxOffset", -50, 50, 0)
	fixNumber("hitbox.lookHitboxSize", 0.5, 50, 4)
	fixNumber("hitbox.lookHitboxDistance", 1, 500, 30)

	fixEnum("esp.boxStyle", Config.VALID.boxStyle)
	fixEnum("esp.renderMode", Config.VALID.renderMode)
	fixEnum("hitbox.scope", Config.VALID.scope)
	fixEnum("hitbox.partMode", Config.VALID.partMode)

	fixBoolean("esp.enabled")
	fixBoolean("esp.bones")
	fixBoolean("esp.chams")
	fixBoolean("esp.chamsOutline")
	fixBoolean("esp.offscreen")
	fixBoolean("esp.fovCircle")
	fixBoolean("esp.headDot")
	fixBoolean("esp.items")
	fixBoolean("esp.snapLine")
	fixBoolean("esp.showName")
	fixBoolean("esp.showDistance")
	fixBoolean("esp.showHealth")
	fixBoolean("esp.showTracer")
	fixBoolean("esp.showTool")
	fixBoolean("esp.showPing")
	fixBoolean("esp.teamCheck")
	fixBoolean("esp.visibleCheck")
	fixBoolean("esp.outlineText")

	fixBoolean("hitbox.enabled")
	fixBoolean("hitbox.useRoot")
	fixBoolean("hitbox.useHead")
	fixBoolean("hitbox.useTorso")
	fixBoolean("hitbox.useLimb")
	fixBoolean("hitbox.invisible")
	fixBoolean("hitbox.hideBody")
	fixBoolean("hitbox.keepCollision")
	fixBoolean("hitbox.cameraHitbox")
	fixBoolean("hitbox.lookHitbox")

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
