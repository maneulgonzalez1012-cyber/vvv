--[[
	Store.lua — que el turbo arranque como lo dejaste.

	Guarda cinco cosas en un archivo del executor:

		enabled, speed, scale, mode, channel

	No guarda las teclas todavía: rebindear es raro y un archivo con una
	tecla que el jugador ya no recuerda haber puesto es peor que el
	default.

	Todo es opcional. Si el executor no tiene writefile/readfile (o está
	en un sandbox sin disco), el turbo funciona igual en memoria y
	solo pierde la memoria entre sesiones. Nunca se cae por eso.

	La lectura valida campo por campo: un archivo viejo o editado a mano
	no puede prender el turbo en un modo inválido ni con una velocidad
	de 99999.
]]

local Rules = require(script.Parent.Rules)

local Store = {}

Store.FILE = "DriveEmpireTurbo.json"

local function safe(fn, ...)
	local ok, value = pcall(fn, ...)
	if ok then
		return value
	end
	return nil
end

local function services()
	return {
		http = safe(function()
			return game:GetService("HttpService")
		end),
	}
end

local function canPersist()
	return type(writefile) == "function" and type(readfile) == "function"
end

Store.canPersist = canPersist

local function defaults()
	return {
		enabled = false,
		speed = 420,
		scale = 2,
		mode = "Turbo",
		channel = "auto",
	}
end

Store.defaults = defaults

--[[
	Normaliza lo que vino del disco. Devuelve settings, repaired.

	`repaired` es la lista de campos que hubo que tocar: la GUI la usa
	para avisar "tu archivo tenía un valor raro y lo arreglé" en vez de
	arrancar en silencio con otra cosa.
]]
function Store.sanitize(raw, rules)
	local settings = defaults()
	local repaired = {}
	rules = rules or Rules

	if type(raw) ~= "table" then
		return settings, repaired
	end

	-- velocidad
	if raw.speed ~= nil then
		local speed, note = rules.clampSpeed(raw.speed)
		settings.speed = speed
		if note then
			table.insert(repaired, "speed")
		end
	end

	-- multiplicador
	if raw.scale ~= nil then
		local scale, note = rules.clampScale(raw.scale)
		settings.scale = scale
		if note then
			table.insert(repaired, "scale")
		end
	end

	-- modo
	if raw.mode ~= nil then
		if rules.isMode(raw.mode) then
			settings.mode = raw.mode
		else
			table.insert(repaired, "mode")
		end
	end

	-- canal
	if raw.channel ~= nil then
		local valid = { auto = true, assist = true, legacy = true }
		if valid[raw.channel] then
			settings.channel = raw.channel
		else
			table.insert(repaired, "channel")
		end
	end

	-- encendido: solo un booleano de verdad lo prende
	if raw.enabled ~= nil then
		settings.enabled = raw.enabled == true
	end

	return settings, repaired
end

--[[
	Lee del disco. Devuelve settings, repaired, source.

	source es "disco" o "defaults": la GUI lo muestra para que el
	jugador sepa si está viendo lo que dejó la sesión pasada.
]]
function Store.load(rules)
	if not canPersist() then
		return defaults(), {}, "defaults"
	end

	local ok, contents = pcall(readfile, Store.FILE)
	if not ok or type(contents) ~= "string" or contents == "" then
		return defaults(), {}, "defaults"
	end

	local http = services().http
	local decoded
	if http then
		decoded = safe(function()
			return http:JSONDecode(contents)
		end)
	else
		-- sin HttpService no hay parser: se acepta el archivo pero vacío
		decoded = nil
	end

	local settings, repaired = Store.sanitize(decoded, rules)
	return settings, repaired, "disco"
end

--[[
	Escribe. Devuelve true/false; fallar no es un error, es un executor
	sin disco.
]]
function Store.save(settings)
	if not canPersist() then
		return false
	end

	local http = services().http
	if not http then
		return false
	end

	local encoded = safe(function()
		return http:JSONEncode({
			enabled = settings.enabled == true,
			speed = settings.speed,
			scale = settings.scale,
			mode = settings.mode,
			channel = settings.channel,
		})
	end)
	if not encoded then
		return false
	end

	local ok = pcall(writefile, Store.FILE, encoded)
	return ok
end

function Store.wipe()
	if not canPersist() then
		return false
	end
	if type(delfile) == "function" then
		return pcall(delfile, Store.FILE)
	end
	return pcall(writefile, Store.FILE, "{}")
end

return Store
