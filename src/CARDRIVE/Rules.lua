--[[
	Rules.lua — reglas puras del turbo de Driving Empire.

	Sin Roblox y sin estado: todo entra por argumento y sale por return.
	Eso permite probarlas sin juego, sin física y sin executor.

	Los techos no son gusto. Cada número salió de cómo se comporta el
	juego de verdad:

	  ~525 studs/s  VehicleTeleportDetectionController (el guardia que
	                corre en el cliente de Driving Empire) empieza a
	                contar el movimiento como teletransporte.
	  >1000 studs/s los reportes de la comunidad ubican ahí la
	                detección del lado del servidor (vehículo devuelto
	                o kick).
	  250-500       rango en el que trabajan los hubs que siguen vivos
	                sin quejas de ban.

	Por eso el modo Suave se queda bien abajo del primer umbral y el
	modo Turbo justo debajo, nunca arriba.
]]

local Rules = {}

Rules.MIN_SPEED = 20    -- abajo de esto no se siente como turbo
Rules.SOFT_CAP  = 480   -- techo del modo Suave
Rules.HARD_CAP  = 512   -- techo duro: debajo del umbral de ~525
Rules.CAUTION   = 500   -- desde acá la GUI avisa "zona de riesgo"
Rules.LIMIT     = 1000  -- arriba de esto la comunidad reporta ban
Rules.MIN_SCALE = 1
Rules.MAX_SCALE = 8

local MODES = { "Suave", "Turbo" }

-- clamp propio: math.clamp es de Luau y estas reglas también corren en 5.4
local function clamp(value, low, high)
	if value ~= value then
		return low
	end
	if value < low then
		return low
	end
	if value > high then
		return high
	end
	return value
end

function Rules.isMode(value)
	for _, mode in ipairs(MODES) do
		if mode == value then
			return true
		end
	end
	return false
end

function Rules.modes()
	return { "Suave", "Turbo" }
end

--[[
	Recorta la velocidad objetivo al techo pedido.

	Devuelve valor, aviso. El aviso es nil cuando no hubo que tocar nada,
	así la GUI solo avisa cuando de verdad cambió algo.
]]
function Rules.clampSpeed(value, cap)
	local top = cap or Rules.HARD_CAP
	if type(value) ~= "number" or value ~= value then
		return Rules.MIN_SPEED, "no es un numero"
	end
	local clamped = clamp(value, Rules.MIN_SPEED, top)
	if clamped ~= value then
		if value > top then
			return clamped, "recortado al techo"
		end
		return clamped, "subido al minimo"
	end
	return clamped, nil
end

function Rules.clampScale(value)
	if type(value) ~= "number" or value ~= value then
		return 1, "no es un numero"
	end
	local clamped = clamp(value, Rules.MIN_SCALE, Rules.MAX_SCALE)
	if clamped ~= value then
		return clamped, "recortado"
	end
	return clamped, nil
end

--[[
	Semáforo. Devuelve uno de:

		"offline"  no hay auto detectado (o el jugador no está sentado)
		"idle"     hay auto pero el pedal está suelto
		"on"       empujando normal
		"fast"     cerca del techo del modo
		"risky"    en la zona que la GUI marca en naranja
]]
function Rules.tone(speed, cap, pressing)
	if not cap then
		return "offline"
	end
	if not pressing then
		return "idle"
	end
	-- el riesgo se evalúa antes que "cerca del techo": un objetivo de 505
	-- está en los dos, y lo que importa avisar es el riesgo
	if speed >= Rules.CAUTION then
		return "risky"
	end
	if speed >= cap * 0.95 then
		return "fast"
	end
	return "on"
end

-- 0..1: qué tan cerca del techo va. Para la barra de la GUI.
function Rules.pressure(speed, cap)
	if not cap or cap <= 0 then
		return 0
	end
	return clamp(speed / cap, 0, 1)
end

-- ¿este objetivo está en la zona que la comunidad asocia a bans?
function Rules.isRisky(speed)
	return type(speed) == "number" and speed > Rules.CAUTION
end

-- ¿este objetivo pasa el límite que reportan como baneable?
function Rules.isOverLimit(speed)
	return type(speed) == "number" and speed > Rules.LIMIT
end

--[[
	Plan de un frame: junta todo lo anterior en una sola tabla para que
	el bucle del motor no tenga que repetir reglas.

	opts = { speed, scale, mode, pressing, reversing }
]]
function Rules.plan(opts)
	local mode = opts.mode
	if not Rules.isMode(mode) then
		mode = "Turbo"
	end

	local cap = Rules.HARD_CAP
	if mode == "Suave" then
		cap = Rules.SOFT_CAP
	end

	local speed, note = Rules.clampSpeed(opts.speed, cap)
	local scale, scaleNote = Rules.clampScale(opts.scale or 1)

	-- en reversa no tiene sentido ir al mismo techo
	local goal = speed
	if opts.reversing then
		goal = speed * 0.4
	end

	return {
		mode = mode,
		cap = cap,
		speed = goal,
		scale = scale,
		note = note or scaleNote,
		tone = Rules.tone(goal, cap, opts.pressing),
		pressure = Rules.pressure(goal, cap),
		risky = Rules.isRisky(goal),
	}
end

return Rules
