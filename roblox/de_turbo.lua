--[[
	Drive Empire — turbo de velocidad.
	Generado por tools/build_cardrive.py — NO EDITAR A MANO.
	Fuente: src/CARDRIVE/ (8 módulos)

	Cargar:
		local TURBO = loadstring(game:HttpGet("<URL>/roblox/de_turbo.lua"))()

	Autostart activo. Atajos: RightCtrl prende/apaga, RightAlt cambia
	de modo. El panel es Rayfield Gen2 (examples/de_turbo_rayfield.lua):
	este artefacto no trae GUI propia.

	?diagnostico en la barra de comandos imprime el estado completo.
]]

local __cardrive_modules = {}
local __cardrive_cache = {}

local function __cardrive_require(key)
	local cached = __cardrive_cache[key]
	if cached ~= nil then
		return cached
	end
	local factory = __cardrive_modules[key]
	if not factory then
		error("[turbo] módulo inexistente: " .. tostring(key), 2)
	end
	local result = factory()
	__cardrive_cache[key] = result
	return result
end

-- =====================================================
-- Rules
-- =====================================================
__cardrive_modules["Rules"] = function()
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
end

-- =====================================================
-- Legacy
-- =====================================================
__cardrive_modules["Legacy"] = function()
--[[
	Legacy.lua — tocar el auto de verdad: asiento, motores y ruedas.

	Este es el camino que empuja el vehículo por debajo del turbo. Tiene
	dos mitades:

	  apply   lee lo que hay y escribe el objetivo
	  restore devuelve CADA valor a como estaba

	Sin el restore, apagar el turbo deja el auto con la configuración
	abierta: el jugador cree que se apagó y sigue corriendo. Por eso cada
	escritura guarda el original antes de tocar nada.

	Todo acá es tolerante a fallos: en un executor, leer una propiedad
	protegida puede fallar y eso no puede tumbar el script. Cada acceso
	va con pcall y lista de nombres alternativos, porque distintas
	temporadas de Driving Empire usan nombres distintos
	(Handling / DriveInfo / Stats, Torque / MotorMaxTorque / MaxTorque).
]]

local Legacy = {}

-- propiedades donde el juego guarda el techo del asiento
local SEAT_SPEED = { "MaxSpeed" }
local SEAT_TORQUE = { "Torque" }

-- propiedades donde el juego guarda los números del auto
local FOLDER_MAXSPEED = { "MaxSpeed", "TopSpeed", "Speed" }
local FOLDER_TORQUE = { "Torque", "Acceleration", "Accel" }

-- motores: el nombre del campo de par cambia según el tipo de constraint
local MOTOR_TORQUE = { "MotorMaxTorque", "MaxTorque", "MotorMaxAcceleration" }

-- carpetas donde el juego cuelga los números de manejo
local FOLDERS = { "Handling", "DriveInfo", "Stats", "Config", "Settings" }

local MOTOR_CLASSES = {
	HingeConstraint = true,
	CylindricalConstraint = true,
	Motor6D = true,
}

local function safe(fn, ...)
	local ok, value = pcall(fn, ...)
	if ok then
		return value
	end
	return nil
end

local function isNumber(value)
	return type(value) == "number"
end

--------------------------------------------------------------------------
-- lectura
--------------------------------------------------------------------------

-- ¿esto es un ValueBase numérico? Se usa para las carpetas de tuning.
local function isNumberValue(instance)
	if type(instance) ~= "table" and type(instance) ~= "userdata" then
		return false
	end
	local ok = safe(function()
		return instance.Value ~= nil and type(instance.Value) == "number"
	end)
	return ok == true
end

local function nameIsOneOf(name, list)
	for _, candidate in ipairs(list) do
		if name == candidate then
			return true
		end
	end
	return false
end

--[[
	Junta los handles del auto una sola vez. No escribe nada.
	Devuelve una tabla con listas vacías si el auto no expone nada: el
	resto del código recorre listas, nunca asume que hay algo.
]]
function Legacy.inspect(car)
	local handles = {
		car = car,
		seat = nil,
		motors = {},
		wheels = {},
		numbers = {},
	}

	if not car then
		return handles
	end

	-- el asiento: el que ocupa el jugador, si se puede saber; si no, el primero
	local seat = safe(function()
		return car:FindFirstChildWhichIsA("VehicleSeat", true)
	end)
	handles.seat = seat or nil

	local descendants = safe(function()
		return car:GetDescendants()
	end) or {}

	local wheelsFolder = safe(function()
		return car:FindFirstChild("Wheels") or car:FindFirstChild("Wheel")
	end)

	for _, item in ipairs(descendants) do
		local className = safe(function()
			return item.ClassName
		end)

		if className and MOTOR_CLASSES[className] then
			table.insert(handles.motors, item)
		end

		-- ruedas: las del folder Wheel(s), no cualquier parte del chasis
		if wheelsFolder and safe(function()
			return item:IsDescendantOf(wheelsFolder)
		end) then
			local isPart = safe(function()
				return item:IsA("BasePart")
			end)
			if isPart then
				table.insert(handles.wheels, item)
			end
		end
	end

	-- carpetas de tuning con ValueBase numéricos
	for _, folderName in ipairs(FOLDERS) do
		local folder = safe(function()
			return car:FindFirstChild(folderName, true)
		end)
		if folder then
			local children = safe(function()
				return folder:GetChildren()
			end) or {}
			for _, child in ipairs(children) do
				local name = safe(function()
					return child.Name
				end)
				if name
					and isNumberValue(child)
					and (nameIsOneOf(name, FOLDER_MAXSPEED) or nameIsOneOf(name, FOLDER_TORQUE))
				then
					table.insert(handles.numbers, {
						object = child,
						name = name,
						isSpeed = nameIsOneOf(name, FOLDER_MAXSPEED),
					})
				end
			end
			if #handles.numbers > 0 then
				break
			end
		end
	end

	return handles
end

--------------------------------------------------------------------------
-- escritura con memoria de lo original
--------------------------------------------------------------------------

--[[
	Escribe una propiedad guardando antes el valor que tenía.

	`originals` es un mapa objeto -> { campo = valor }. Se llena la
	primera vez y no se pisa en las siguientes: si el turbo cambia el
	valor 200 veces, el original sigue siendo el del principio.
]]
local function remember(originals, object, field)
	local bucket = originals[object]
	if not bucket then
		bucket = {}
		originals[object] = bucket
	end
	return bucket
end

local function write(originals, object, field, value)
	local bucket = remember(originals, object, field)
	if bucket[field] == nil then
		local current = safe(function()
			return object[field]
		end)
		if current == nil then
			return false
		end
		bucket[field] = current
	end
	local ok = pcall(function()
		object[field] = value
	end)
	return ok
end

--[[
	Aplica un plan (Rules.plan) sobre el auto.

	Devuelve la lista de originals para poder restaurar. Es la misma
	tabla en cada llamada, así que llamar dos veces no pierde nada.
]]
function Legacy.apply(handles, plan, originals)
	originals = originals or {}
	if not handles or not plan then
		return originals
	end

	local touched = 0

	-- 1) el asiento: sube el techo y el par
	if handles.seat then
		for _, field in ipairs(SEAT_SPEED) do
			if write(originals, handles.seat, field, plan.speed) then
				touched = touched + 1
			end
		end
		local torque = plan.speed * plan.scale * 100
		for _, field in ipairs(SEAT_TORQUE) do
			if write(originals, handles.seat, field, torque) then
				touched = touched + 1
			end
		end
	end

	-- 2) las carpetas de tuning
	for _, entry in ipairs(handles.numbers) do
		local value = plan.speed
		if not entry.isSpeed then
			value = plan.speed * plan.scale
		end
		if write(originals, entry.object, "Value", value) then
			touched = touched + 1
		end
	end

	-- 3) los motores: sin par no hay fuerza, aunque el techo sea alto
	for _, motor in ipairs(handles.motors) do
		for _, field in ipairs(MOTOR_TORQUE) do
			if write(originals, motor, field, plan.speed * plan.scale * 20) then
				touched = touched + 1
				break
			end
		end
	end

	-- 4) las ruedas: se les escribe la velocidad hacia adelante del auto.
	--    Es lo que de verdad las hace girar; el par del motor solo abre la
	--    puerta. Se usa el LookVector del asiento, que es el eje del auto
	--    sin importar cómo esté modelado el chasis.
	local forward = safe(function()
		return handles.seat and handles.seat.CFrame.LookVector
	end)
	plan.forward = forward or nil

	if forward then
		local direction = 1
		if plan.reversing then
			direction = -1
		end
		local velocity = forward * (plan.speed * direction)
		plan.velocity = velocity

		for _, wheel in ipairs(handles.wheels) do
			if write(originals, wheel, "Velocity", velocity) then
				touched = touched + 1
			end
		end
	end

	originals.__touched = touched
	return originals
end

--[[
	Devuelve todo a como estaba y limpia la memoria.

	Se llama al apagar, al salir del asiento, al salir del juego y al
	recargar el script. Es idempotente: si ya estaba restaurado, no hace
	nada raro.
]]
function Legacy.restore(originals)
	if not originals then
		return 0
	end

	local restored = 0
	for object, fields in pairs(originals) do
		if type(object) ~= "string" and type(fields) == "table" then
			for field, value in pairs(fields) do
				local ok = pcall(function()
					object[field] = value
				end)
				if ok then
					restored = restored + 1
				end
			end
		end
	end

	-- vaciar el mapa sin reemplazarlo: alguien más puede tener la referencia
	for key in pairs(originals) do
		originals[key] = nil
	end

	return restored
end

-- expuesto para el test: cuántos valores quedaron memorizados
function Legacy.count(originals)
	local total = 0
	if not originals then
		return total
	end
	for object, fields in pairs(originals) do
		if type(object) ~= "string" and type(fields) == "table" then
			for _ in pairs(fields) do
				total = total + 1
			end
		end
	end
	return total
end

return Legacy
end

-- =====================================================
-- Assist
-- =====================================================
__cardrive_modules["Assist"] = function()
--[[
	Assist.lua — empujar el auto con un constraint, sin tocar sus números.

	Por qué existe este camino: cada vez que la propiedad de un auto se
	escribe, el dueño de red del vehículo manda el cambio al servidor.
	Un auto con MaxSpeed 5000 es un número raro en el servidor y se ve
	desde afuera. Un LinearVelocity creado en el cliente que dura unos
	milisegundos y se destruye no deja nada escrito: el auto queda con
	sus números de fábrica y el empujón solo existe en la simulación
	local mientras dura.

	Es el mismo truco que usan los hubs que siguen vivos, y también el
	que el propio juego usa para cosas legítimas (rampas, nitro de
	eventos), así que el motor de física lo acepta sin quejarse.

	Se crea y se destruye, nunca se deja colgado: un constraint
	huérfano en el workspace es la razón por la que "apagué el script y
	seguía volando".
]]

local Assist = {}

local ATTACHMENT_NAME = "DriveEmpireTurboAttachment"
local VELOCITY_NAME = "DriveEmpireTurboVelocity"

local function safe(fn, ...)
	local ok, value = pcall(fn, ...)
	if ok then
		return value
	end
	return nil
end

-- ¿este executor deja crear constraints en el cliente?
function Assist.supported()
	local ok = safe(function()
		return (Instance and Instance.new) ~= nil and (Vector3 and Vector3.new) ~= nil
	end)
	return ok == true
end

local function partOf(handle)
	if not handle then
		return nil
	end
	if handle.seat then
		return handle.seat
	end
	if handle.car then
		return safe(function()
			return handle.car.PrimaryPart
		end)
	end
	return nil
end

--[[
	Empuja el auto. Devuelve true si quedó activo.

	`forward` puede venir nil (auto sin asiento legible): en ese caso se
	usa el eje del propio auto.
]]
function Assist.push(handle, forward, speed, scale)
	if not handle or not speed then
		return false
	end
	if not Assist.supported() then
		return false
	end

	local part = partOf(handle)
	if not part then
		return false
	end

	local direction = forward
	if not direction then
		direction = safe(function()
			return part.CFrame.LookVector
		end)
	end
	if not direction then
		return false
	end

	local attachment = safe(function()
		local existing = part:FindFirstChild(ATTACHMENT_NAME)
		if existing then
			existing:Destroy()
		end
		local new = Instance.new("Attachment")
		new.Name = ATTACHMENT_NAME
		new.Parent = part
		return new
	end)
	if not attachment then
		return false
	end

	local multiplier = scale or 1
	if multiplier < 1 then
		multiplier = 1
	end

	local velocity = safe(function()
		local existing = part:FindFirstChild(VELOCITY_NAME)
		if existing then
			existing:Destroy()
		end
		local new = Instance.new("LinearVelocity")
		new.Name = VELOCITY_NAME
		new.Attachment0 = attachment
		new.MaxForce = math.huge
		new.VectorVelocity = direction * (speed * multiplier)
		-- MaxAxesForce solo se respeta en ForceLimitMode.PerAxis; se deja
		-- puesto por si el executor arranca el constraint en ese modo.
		-- ForceLimitMode no se toca: es un Enum y escribirle un string
		-- tira error en Roblox.
		new.MaxAxesForce = Vector3.new(math.huge, math.huge, math.huge)
		new.Parent = part
		return new
	end)

	return velocity ~= nil
end

--[[
	Corta el empujón. Se llama al apagar, al soltar el pedal, al cambiar
	de auto y al salir. Es barato y seguro de llamar aunque no haya nada.
]]
function Assist.release(handle)
	local released = 0
	local doomed = {}

	-- Solo se destruyen las instancias que creó este módulo, buscadas por
	-- nombre. NUNCA la parte del auto: si la parte entra en esta lista, el
	-- Destroy se lleva el asiento y el vehículo desaparece del juego. Ese
	-- fue un bug real, no una precaución teórica.
	local function collect(container)
		if not container then
			return
		end
		local items = safe(function()
			return container:GetDescendants()
		end) or {}
		for _, item in ipairs(items) do
			local name = safe(function()
				return item.Name
			end)
			if name == VELOCITY_NAME or name == ATTACHMENT_NAME then
				table.insert(doomed, item)
			end
		end
	end

	if handle then
		collect(partOf(handle))
		-- por si el auto cambió de PrimaryPart entre push y release
		collect(handle.car)
	end

	for _, item in ipairs(doomed) do
		local destroyed = safe(function()
			item:Destroy()
			return true
		end)
		if destroyed then
			released = released + 1
		end
	end

	return released
end

-- para la GUI: ¿está empujando ahora?
function Assist.isActive(handle)
	if not handle then
		return false
	end
	local part = partOf(handle)
	if not part then
		return false
	end
	local found = safe(function()
		return part:FindFirstChild(VELOCITY_NAME)
	end)
	return found ~= nil
end

return Assist
end

-- =====================================================
-- Drive
-- =====================================================
__cardrive_modules["Drive"] = function()
--[[
	Drive.lua — encontrar el auto del jugador y leer el pedal.

	Driving Empire no expone "mi auto" en un solo lugar. Según la
	temporada y el tipo de vehículo, aparece de una de estas formas:

	  1) el jugador está sentado: character.Humanoid.SeatPart es el
	     VehicleSeat del auto (lo más común, y lo más confiable)
	  2) el script de otro hub movió el personaje adentro del modelo:
	     character.Parent es el auto
	  3) workspace.Vehicles tiene un modelo con Owner/Driver apuntando
	     al jugador (el esquema viejo, que todavía se ve en scripts)

	Se prueban en ese orden y se corta en el primero que dé algo. Leer
	mal el auto es peor que no leerlo: si se escribe la velocidad en el
	modelo de otro jugador, el turbo "no hace nada" y encima molesta.

	El pedal también viene de dos lados: el asiento lo publica
	(ThrottleFloat) y el teclado lo dice (W / flecha arriba). Se usa el
	asiento si está disponible, porque ya interpreta las teclas del
	jugador; el teclado queda como respaldo.
]]

local Drive = {}

-- el mock y el juego real no comparten Enum: se compara por nombre
local function keyName(keyCode)
	if keyCode == nil then
		return nil
	end
	local ok, name = pcall(function()
		return keyCode.Name
	end)
	if ok then
		return name
	end
	return nil
end

local function isForwardKey(keyCode)
	local name = keyName(keyCode)
	if not name then
		return false
	end
	return name == "W" or name == "Up"
end

local function isBackKey(keyCode)
	local name = keyName(keyCode)
	if not name then
		return false
	end
	return name == "S" or name == "Down"
end

Drive.isForwardKey = isForwardKey
Drive.isBackKey = isBackKey

local function safe(fn, ...)
	local ok, value = pcall(fn, ...)
	if ok then
		return value
	end
	return nil
end

--------------------------------------------------------------------------
-- detección
--------------------------------------------------------------------------

local function modelOf(instance)
	local current = instance
	for _ = 1, 8 do
		if not current then
			return nil
		end
		local isModel = safe(function()
			return current:IsA("Model")
		end)
		if isModel then
			return current
		end
		current = safe(function()
			return current.Parent
		end)
	end
	return nil
end

local function seatFromCharacter(character)
	local humanoid = safe(function()
		return character:FindFirstChildWhichIsA("Humanoid")
	end)
	if not humanoid then
		return nil
	end
	local seat = safe(function()
		return humanoid.SeatPart
	end)
	if not seat then
		return nil
	end
	local isSeat = safe(function()
		return seat:IsA("VehicleSeat")
	end)
	if not isSeat then
		return nil
	end
	return seat
end

local function seatInModel(model)
	if not model then
		return nil
	end
	return safe(function()
		return model:FindFirstChildWhichIsA("VehicleSeat", true)
	end)
end

local function ownedInVehicles(workspace, player)
	local folder = safe(function()
		return workspace:FindFirstChild("Vehicles")
	end)
	if not folder then
		return nil
	end
	local children = safe(function()
		return folder:GetChildren()
	end) or {}

	for _, vehicle in ipairs(children) do
		local owner = safe(function()
			return vehicle:FindFirstChild("Owner")
		end)
		if owner then
			local value = safe(function()
				return owner.Value
			end)
			if value == player or value == player.Name then
				return vehicle
			end
		end
		local driver = safe(function()
			return vehicle:FindFirstChild("Driver")
		end)
		if driver then
			local value = safe(function()
				return driver.Value
			end)
			if value == player or value == player.Name then
				return vehicle
			end
		end
		-- el esquema más viejo todavía usa el nombre del jugador como nombre
		local name = safe(function()
			return vehicle.Name
		end)
		if name == player.Name then
			return vehicle
		end
	end

	return nil
end

--[[
	Devuelve { seat, car, source } o nil.

	source dice de dónde salió, que es lo que muestra la GUI: si el
	jugador reporta "no detecta", con eso se sabe qué rama falló.
]]
function Drive.find(player, workspace)
	if not player or not workspace then
		return nil
	end

	local character = safe(function()
		return player.Character
	end)

	-- 1) sentado
	if character then
		local seat = seatFromCharacter(character)
		if seat then
			return {
				seat = seat,
				car = modelOf(seat) or safe(function()
					return seat.Parent
				end),
				source = "asiento",
			}
		end
	end

	-- 2) el personaje quedó adentro del modelo
	if character then
		local parent = safe(function()
			return character.Parent
		end)
		local isModel = parent and safe(function()
			return parent:IsA("Model")
		end)
		if isModel then
			local seat = seatInModel(parent)
			if seat then
				return {
					seat = seat,
					car = parent,
					source = "personaje en el modelo",
				}
			end
		end
	end

	-- 3) workspace.Vehicles con Owner/Driver
	local vehicle = ownedInVehicles(workspace, player)
	if vehicle then
		return {
			seat = seatInModel(vehicle),
			car = vehicle,
			source = "workspace.Vehicles",
		}
	end

	return nil
end

--------------------------------------------------------------------------
-- pedal y velocidad
--------------------------------------------------------------------------

--[[
	Cuánto está pisando el jugador, de -1 a 1.

	Se prefiere el asiento porque ya viene interpretado; el teclado es
	el respaldo para cuando el auto no expone ThrottleFloat.
]]
function Drive.throttle(seat, inputState)
	local throttle = 0

	if seat then
		local float = safe(function()
			return seat.ThrottleFloat
		end)
		if type(float) == "number" then
			throttle = float
		else
			local raw = safe(function()
				return seat.Throttle
			end)
			if type(raw) == "number" then
				throttle = raw
			end
		end
	end

	if throttle == 0 and inputState then
		if inputState.forward then
			throttle = 1
		elseif inputState.back then
			throttle = -1
		end
	end

	if throttle ~= throttle then
		throttle = 0
	end
	if throttle > 1 then
		throttle = 1
	elseif throttle < -1 then
		throttle = -1
	end

	return throttle
end

--[[
	Velocidad actual del auto en studs/s.

	AssemblyLinearVelocity es la propiedad buena; Velocity es la vieja y
	sigue existiendo. Si no hay asiento (detección por Owner), se mide el
	modelo, que es lo que la GUI puede mostrar igual.
]]
function Drive.speed(handle)
	if not handle then
		return 0
	end

	local target = handle.seat or handle.car
	local linear = safe(function()
		return target.AssemblyLinearVelocity
	end)
	if linear then
		local magnitude = safe(function()
			return linear.Magnitude
		end)
		if type(magnitude) == "number" then
			return magnitude
		end
	end

	local velocity = safe(function()
		return target.Velocity
	end)
	if velocity then
		local magnitude = safe(function()
			return velocity.Magnitude
		end)
		if type(magnitude) == "number" then
			return magnitude
		end
	end

	return 0
end

--------------------------------------------------------------------------
-- estado del teclado
--------------------------------------------------------------------------

local function emptyInput()
	return { forward = false, back = false }
end

--[[
	Envoltorio de UserInputService. Devuelve handle, inputState.

	Si no hay UserInputService (o el executor lo bloquea), el estado se
	queda quieto y el turbo solo obedece al asiento. Nunca se cae por eso.
]]
function Drive.bindInput()
	local input = emptyInput()
	local connections = {}

	local service = safe(function()
		return game:GetService("UserInputService")
	end)
	if not service then
		service = safe(function()
			return game.UserInputService
		end)
	end
	if not service then
		return {
			state = input,
			destroy = function() end,
		}
	end

	local function update()
		input.forward = false
		input.back = false
		local pressed = safe(function()
			return service:GetKeysPressed()
		end) or {}
		for _, keyCode in ipairs(pressed) do
			if isForwardKey(keyCode) then
				input.forward = true
			elseif isBackKey(keyCode) then
				input.back = true
			end
		end
	end

	local began = safe(function()
		return service.InputBegan:Connect(update)
	end)
	local ended = safe(function()
		return service.InputEnded:Connect(update)
	end)
	if began then
		table.insert(connections, began)
	end
	if ended then
		table.insert(connections, ended)
	end
	update()

	return {
		state = input,
		destroy = function()
			for _, connection in ipairs(connections) do
				safe(function()
					connection:Disconnect()
				end)
			end
			for index = #connections, 1, -1 do
				connections[index] = nil
			end
		end,
	}
end

return Drive
end

-- =====================================================
-- Input
-- =====================================================
__cardrive_modules["Input"] = function()
--[[
	Input.lua — atajos del turbo.

	Dos teclas, ninguna de las cuales usa el juego para manejar:

		RightCtrl  prender / apagar
		RightAlt   cambiar de modo (Suave <-> Turbo)

	Se evitan a propósito W, A, S, D, las flechas, el espacio y las
	numericas: en un juego de carreras, cualquier tecla cerca del
	volante es un accidente. También se evita K, que es el atajo de la
	ventana de Rayfield.

	Los atajos se pueden rebindear (el motor expone SetKey) y se
	suspenden mientras hay un TextBox enfocado, para que escribir un
	número en la GUI no prenda el turbo.
]]

local Input = {}

-- tecla por defecto; el nombre es lo que se compara, no el Enum
Input.DEFAULT_TOGGLE = "RightControl"
Input.DEFAULT_MODE = "RightAlt"

local function keyName(keyCode)
	if keyCode == nil then
		return nil
	end
	local ok, name = pcall(function()
		return keyCode.Name
	end)
	if ok then
		return name
	end
	return nil
end

Input.keyName = keyName

local function safe(fn, ...)
	local ok, value = pcall(fn, ...)
	if ok then
		return value
	end
	return nil
end

--[[
	¿hay un TextBox con foco? Si lo hay, el atajo no debe dispararse.
	Devuelve clave falsa si el executor no deja preguntarlo.
]]
function Input.isTyping()
	local focused = safe(function()
		return game:GetService("UserInputService").GetFocusedTextBox()
	end)
	if focused ~= nil then
		return true
	end
	-- algunos executors exponen la versión vieja como boolean
	local legacy = safe(function()
		return game:GetService("UserInputService").GetFocusedTextBox ~= nil
	end)
	return legacy == false
end

--[[
	Enlaza los atajos.

	handlers = { toggle = fn, mode = fn }
	keys     = { toggle = "RightControl", mode = "RightAlt" }  (opcional)

	Devuelve handle, con:
		handle.keys          estado actual de las teclas
		handle.setKey(which, name)   rebindea en caliente
		handle.destroy()
]]
function Input.bind(handlers, keys)
	local state = {
		toggle = (keys and keys.toggle) or Input.DEFAULT_TOGGLE,
		mode = (keys and keys.mode) or Input.DEFAULT_MODE,
	}
	local connections = {}

	local function fire(which)
		if Input.isTyping() then
			return
		end
		local handler = handlers and handlers[which]
		if type(handler) == "function" then
			local ok, err = pcall(handler)
			if not ok then
				warn("[turbo] atajo " .. tostring(which) .. ": " .. tostring(err))
			end
		end
	end

	local service = safe(function()
		return game:GetService("UserInputService")
	end)
	if service then
		local connection = safe(function()
			return service.InputBegan:Connect(function(input, processed)
				-- processed = el juego ya se comió la tecla (menú abierto)
				if processed then
					return
				end
				local name = keyName(input and input.KeyCode)
				if not name then
					return
				end
				if name == state.toggle then
					fire("toggle")
				elseif name == state.mode then
					fire("mode")
				end
			end)
		end)
		if connection then
			table.insert(connections, connection)
		end
	end

	return {
		keys = state,
		setKey = function(which, name)
			if type(name) ~= "string" or name == "" then
				return false
			end
			if which ~= "toggle" and which ~= "mode" then
				return false
			end
			state[which] = name
			return true
		end,
		destroy = function()
			for index = #connections, 1, -1 do
				safe(function()
					connections[index]:Disconnect()
				end)
				connections[index] = nil
			end
		end,
	}
end

return Input
end

-- =====================================================
-- Store
-- =====================================================
__cardrive_modules["Store"] = function()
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

local Rules = __cardrive_require("Rules")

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
end

-- =====================================================
-- Turbo
-- =====================================================
__cardrive_modules["Turbo"] = function()
--[[
	Turbo.lua — el bucle y el ciclo de vida.

	Un solo bucle, atado a RenderStepped, que cada frame:

		1) busca el auto del jugador (y se da cuenta si cambió)
		2) lee el pedal
		3) pide un plan a Rules (velocidad, techo, tono, presión)
		4) si el pedal está pisado y el turbo está prendido:
		     - canal "assist": empuja con LinearVelocity (nada escrito)
		     - canal "legacy": abre MaxSpeed/Torque y las ruedas
		5) si no: suelta el empujón y restaura lo que tocó

	Reglas de convivencia que el bucle respeta a rajatabla:

	  - sin pedal no hay empujón: el turbo no es un auto que se maneja solo
	  - al salir del asiento se restaura TODO, aunque el turbo siga prendido
	  - al cambiar de auto se restaura el anterior antes de tocar el nuevo
	  - Destroy deja el juego exactamente como estaba

	`Diagnostics` es solo lectura para la GUI: la GUI no puede romper el
	bucle ni dejarlo a medias.
]]

local Rules = __cardrive_require("Rules")
local Store = __cardrive_require("Store")
local Drive = __cardrive_require("Drive")
local Legacy = __cardrive_require("Legacy")
local Assist = __cardrive_require("Assist")
local Input = __cardrive_require("Input")

local Turbo = {}
Turbo.__index = Turbo

local function safe(fn, ...)
	local ok, value = pcall(fn, ...)
	if ok then
		return value
	end
	return nil
end

local function now()
	local ok, clock = pcall(function()
		return os.clock()
	end)
	if ok then
		return clock
	end
	return 0
end

--------------------------------------------------------------------------
-- construcción
--------------------------------------------------------------------------

--[[
	Turbo.new(opts)

	opts = {
		rules, store, drive, legacy, assist, input   -- inyección para tests
		warn = function(texto) end                   -- log
	}
]]
function Turbo.new(deps)
	deps = deps or {}

	local self = setmetatable({}, Turbo)

	self.rules = deps.rules or Rules
	self.store = deps.store or Store
	self.drive = deps.drive or Drive
	self.legacy = deps.legacy or Legacy
	self.assist = deps.assist or Assist
	self.input = deps.input or Input
	self.log = deps.warn or function() end

	self.players = safe(function()
		return game:GetService("Players")
	end)
	self.workspace = safe(function()
		return game:GetService("Workspace")
	end)
	self.runService = safe(function()
		return game:GetService("RunService")
	end)

	self.settings = self.store.defaults()
	self.enabled = false
	self.originals = {}
	self.handles = nil
	self.car = nil
	self.source = nil
	self.connection = nil
	self.inputHandle = nil
	self.listeners = {}
	self.running = false

	self.stats = {
		speed = 0,
		throttle = 0,
		tone = "offline",
		pressure = 0,
		pushing = false,
		channel = "auto",
		detections = 0,
		released = 0,
		lastError = nil,
	}

	-- arranca con lo que quedó guardado, ya saneado
	local loaded, repaired, source = self.store.load(self.rules)
	self.settings = loaded
	self.repaired = repaired
	self.loadedFrom = source

	-- si la sesión pasada quedó armado, arranca armado. Sin pedal no hace
	-- nada, así que no hay sorpresa al entrar; y el log lo dice.
	self.enabled = loaded.enabled == true

	return self
end

--------------------------------------------------------------------------
-- avisos
--------------------------------------------------------------------------

function Turbo:onChange(listener)
	if type(listener) ~= "function" then
		return function() end
	end
	table.insert(self.listeners, listener)
	return function()
		for index = #self.listeners, 1, -1 do
			if self.listeners[index] == listener then
				self.listeners[index] = nil
			end
		end
	end
end

function Turbo:notify()
	for _, listener in ipairs(self.listeners) do
		local ok, err = pcall(listener, self:snapshot())
		if not ok then
			self.log("[turbo] listener: " .. tostring(err))
		end
	end
end

function Turbo:snapshot()
	return {
		enabled = self.enabled,
		speed = self.settings.speed,
		scale = self.settings.scale,
		mode = self.settings.mode,
		channel = self.settings.channel,
		car = self.car and safe(function()
			return self.car.Name
		end) or nil,
		source = self.source,
		stats = {
			speed = self.stats.speed,
			throttle = self.stats.throttle,
			tone = self.stats.tone,
			pressure = self.stats.pressure,
			pushing = self.stats.pushing,
			detections = self.stats.detections,
			released = self.stats.released,
		},
		keys = self.inputHandle and self.inputHandle.keys or nil,
	}
end

--------------------------------------------------------------------------
-- configuración
--------------------------------------------------------------------------

function Turbo:setSpeed(value)
	local speed, note = self.rules.clampSpeed(value, self.rules.HARD_CAP)
	self.settings.speed = speed
	if note then
		self.log("[turbo] velocidad " .. note)
	end
	self:save()
	self:notify()
	return speed
end

function Turbo:setScale(value)
	local scale, note = self.rules.clampScale(value)
	self.settings.scale = scale
	if note then
		self.log("[turbo] multiplicador " .. note)
	end
	self:save()
	self:notify()
	return scale
end

function Turbo:setMode(mode)
	if not self.rules.isMode(mode) then
		return self.settings.mode
	end
	self.settings.mode = mode
	-- si el techo nuevo es más bajo, la velocidad guardada se recorta sola
	if mode == "Suave" and self.settings.speed > self.rules.SOFT_CAP then
		self.settings.speed = self.rules.SOFT_CAP
	end
	self:save()
	self:notify()
	return self.settings.mode
end

function Turbo:setChannel(channel)
	local valid = { auto = true, assist = true, legacy = true }
	if not valid[channel] then
		return self.settings.channel
	end
	self.settings.channel = channel
	-- cambiar de canal con el turbo prendido: se suelta lo del canal viejo
	self:release()
	self:save()
	self:notify()
	return channel
end

function Turbo:save()
	if self.store.save then
		self.store.save(self.settings)
	end
end

--------------------------------------------------------------------------
-- prendido / apagado
--------------------------------------------------------------------------

function Turbo:setEnabled(value)
	local wanted = value == true
	if wanted == self.enabled then
		return self.enabled
	end

	self.enabled = wanted
	self.settings.enabled = wanted

	if not wanted then
		self:release()
	end

	self:save()
	self:notify()
	return self.enabled
end

function Turbo:toggle()
	return self:setEnabled(not self.enabled)
end

function Turbo:cycleMode()
	if self.settings.mode == "Turbo" then
		return self:setMode("Suave")
	end
	return self:setMode("Turbo")
end

--------------------------------------------------------------------------
-- empujón
--------------------------------------------------------------------------

-- ¿este canal se puede usar? si el elegido no sirve, se prueba el otro
function Turbo:channelFor(handle)
	local wanted = self.settings.channel

	if wanted == "assist" then
		if self.assist.supported() then
			return "assist"
		end
		return "legacy"
	end

	if wanted == "legacy" then
		return "legacy"
	end

	-- auto: el moderno primero, el de propiedades como respaldo
	if self.assist.supported() then
		return "assist"
	end
	return "legacy"
end

function Turbo:release()
	if self.assist and self.assist.release then
		self.assist.release(self.handles)
	end
	if self.legacy and self.legacy.restore then
		local restored = self.legacy.restore(self.originals)
		self.stats.released = restored or 0
	end
	self.originals = {}
	self.stats.pushing = false
end

--------------------------------------------------------------------------
-- un frame
--------------------------------------------------------------------------

--[[
	step() hace un frame completo. Es público a propósito: el test llama a
	step a mano, sin física ni reloj.
]]
function Turbo:step(inputState)
	if not self.running then
		return
	end

	local ok, err = pcall(self.tick, self, inputState)
	if not ok then
		self.stats.lastError = tostring(err)
		-- un error en un frame no puede dejar el auto a medio tocar
		self:release()
	end
end

function Turbo:tick(inputState)
	local player = self.players and safe(function()
		return self.players.LocalPlayer
	end)

	local handle = self.drive.find(player, self.workspace)

	-- cambió el auto (o se bajó): se restaura el anterior antes que nada
	local changed = false
	if handle and self.car and handle.car ~= self.car then
		changed = true
	elseif not handle and self.car then
		changed = true
	end

	if changed then
		self:release()
		self.handles = nil
	end

	if handle and (not self.handles or changed) then
		self.car = handle.car
		self.source = handle.source
		self.handles = self.legacy.inspect(handle.car)
		self.handles.seat = handle.seat or self.handles.seat
		self.stats.detections = self.stats.detections + 1
		self:notify()
	elseif not handle then
		self.car = nil
		self.source = nil
		self.handles = nil
	end

	local throttle = self.drive.throttle(handle and handle.seat, inputState)

	-- el pedal manda: sin pedal no hay empujón (ni siquiera "prendido")
	local pressing = throttle > 0.05 or throttle < -0.05
	local speed = self.drive.speed(handle)

	local plan = self.rules.plan({
		speed = self.settings.speed,
		scale = self.settings.scale,
		mode = self.settings.mode,
		pressing = pressing,
		reversing = throttle < 0,
	})

	local channel = self:channelFor(self.handles)

	if self.enabled and handle and pressing then
		if channel == "assist" then
			local forward = safe(function()
				return handle.seat and handle.seat.CFrame.LookVector
			end)
			local pushed = self.assist.push(self.handles, forward, plan.speed, plan.scale)
			self.stats.pushing = pushed == true
			self.stats.tone = plan.tone
			self.stats.pressure = plan.pressure
		else
			local applied = self.legacy.apply(self.handles, plan, self.originals)
			self.stats.pushing = applied and applied.__touched and applied.__touched > 0 or false
			self.stats.tone = plan.tone
			self.stats.pressure = plan.pressure
		end
	else
		if self.stats.pushing then
			self:release()
		end
		self.stats.tone = plan.tone
		self.stats.pressure = plan.pressure
	end

	self.stats.speed = speed
	self.stats.throttle = throttle
	self.stats.channel = channel
end

--------------------------------------------------------------------------
-- ciclo de vida
--------------------------------------------------------------------------

function Turbo:start()
	if self.running then
		return self
	end
	self.running = true

	-- atajos
	self.inputHandle = self.input.bind({
		toggle = function()
			self:toggle()
		end,
		mode = function()
			self:cycleMode()
		end,
	})

	-- respaldo del pedal: el teclado. Sin esto, un auto que no publica
	-- ThrottleFloat se queda sin lectura de acelerador y el turbo no
	-- empuja nunca (fue un bug real: el handle existía pero nadie lo
	-- consultaba).
	self.pedalInput = self.drive.bindInput()

	-- bucle
	if self.runService then
		local connection = safe(function()
			return self.runService.RenderStepped:Connect(function()
				self:step(self.pedalInput and self.pedalInput.state or nil)
			end)
		end)
		self.connection = connection
	end

	-- primer tick: la GUI y el reporte tienen estado válido desde el frame 0
	self:step(self.pedalInput and self.pedalInput.state or nil)

	-- aviso de bienvenida con estado real, no con deseos
	local loaded = self.loadedFrom == "disco"
	local text = "Turbo listo - RightCtrl prende, RightAlt cambia de modo"
	if loaded then
		text = text .. " (configuracion recuperada del disco)"
	end
	if self.repaired and #self.repaired > 0 then
		text = text .. " | arregle: " .. table.concat(self.repaired, ", ")
	end
	self.log("[turbo] " .. text)
	self:notify()

	return self
end

function Turbo:destroy()
	self.running = false

	if self.connection then
		safe(function()
			self.connection:Disconnect()
		end)
		self.connection = nil
	end

	if self.inputHandle then
		safe(function()
			self.inputHandle.destroy()
		end)
		self.inputHandle = nil
	end

	if self.pedalInput then
		safe(function()
			self.pedalInput.destroy()
		end)
		self.pedalInput = nil
	end

	self:release()

	self.handles = nil
	self.car = nil
	self.source = nil
	self.listeners = {}
	self.stats.pushing = false
	self.stats.tone = "offline"
end

function Turbo:isRunning()
	return self.running
end

--[[
	?diagnostico — imprime todo lo que hace falta para reportar un fallo.

	Esto es lo primero que hay que pedirle a alguien que dice "no me
	anda": dice si detectó el auto, de dónde, qué canal eligió, qué
	pedal leyó y si el empujón está activo.
]]
function Turbo:report()
	local lines = {}
	local function add(text)
		table.insert(lines, text)
	end

	add("== Drive Empire Turbo ==")
	add("encendido: " .. tostring(self.enabled))
	add("modo: " .. tostring(self.settings.mode) .. "  velocidad: " .. tostring(self.settings.speed) .. "  escala: " .. tostring(self.settings.scale))
	add("canal pedido: " .. tostring(self.settings.channel) .. "  canal usado: " .. tostring(self.stats.channel))
	add("auto: " .. tostring(self.car and safe(function()
		return self.car.Name
	end) or "ninguno"))
	add("detectado por: " .. tostring(self.source or "-"))
	add("pedal: " .. string.format("%.2f", self.stats.throttle or 0))
	add("velocidad: " .. string.format("%.0f", self.stats.speed or 0) .. " studs/s")
	add("empujando: " .. tostring(self.stats.pushing) .. "  tono: " .. tostring(self.stats.tone))
	add("autos detectados: " .. tostring(self.stats.detections) .. "  valores restaurados: " .. tostring(self.stats.released))
	if self.stats.lastError then
		add("ultimo error: " .. self.stats.lastError)
	end

	local text = table.concat(lines, "\n")
	self.log(text)
	return text
end

--------------------------------------------------------------------------
-- módulo
--------------------------------------------------------------------------

--[[
	El bundle llama Turbo.install() una vez y devuelve la instancia.
	La segunda llamada devuelve la MISMA instancia: recargar el script
	con loadstring no debe dejar dos bucles empujando el mismo auto.
]]
function Turbo.install(deps)
	-- acceso dinámico por nombre: el compilador de Luau rechaza _G.getgenv
	-- (lint IncorrectGlobalReference) y en Lua 5.4 el global no existe.
	-- Buscarlo en runtime hace que el mismo código sirva en los dos.
	local env = _G
	local getter = env["getgenv"]
	if type(getter) == "function" then
		env = getter() or env
	end
	local slot = "_DE_TURBO"

	local existing = env[slot]
	if existing and type(existing) == "table" and existing.running then
		return existing
	end

	local instance = Turbo.new(deps)
	env[slot] = instance
	return instance
end

return Turbo
end

-- =====================================================
-- TURBO
-- =====================================================
__cardrive_modules["TURBO"] = function()
--[[
	CARDRIVE/init.lua — punto de entrada del turbo.

	Una vez cargado, el turbo vive en getgenv().DE_TURBO y arranca solo.
	Desde cualquier lado:

		local T = getgenv().DE_TURBO
		T:toggle()             -- prender / apagar
		T:setSpeed(450)        -- cambiar el objetivo
		T:setMode("Suave")     -- Suave (480) o Turbo (512)
		T:setChannel("legacy") -- "auto" | "assist" | "legacy"
		T:destroy()            -- apagar todo y dejar el juego como estaba
		T:report()             -- diagnóstico en la consola

	Recargar el script NO crea un segundo turbo: install() devuelve la
	instancia viva. Si querés empezar de cero, T:destroy() y volvé a cargar.

	El arranque deja un comando en la barra: escribí ?diagnostico para ver
	qué auto detectó, por qué canal y qué está leyendo del pedal.
]]

-- el bundle inyecta cada módulo por factory: acá se pide el núcleo y listo
local Turbo = __cardrive_require("Turbo")

local instance = Turbo.install()

-- ya estaba corriendo: no se reinicia nada, solo se informa
if instance:isRunning() then
	return instance
end

instance:start()

--[[
	Comando de diagnóstico.

	En los juegos de carreras el 90% de los "no me anda" es que el auto
	no se detectó o que el pedal no se está leyendo. Tener esto a mano
	ahorra tres vueltas de preguntas.
]]
-- mismo criterio que install(): sin acceso directo al global
local env = _G
local getter = env["getgenv"]
if type(getter) == "function" then
	env = getter() or env
end
env.DE_TURBO = instance

local command = env.getcommand or getcommand
if type(command) == "function" then
	pcall(function()
		command("diagnostico"):SetCallback(function()
			instance:report()
		end)
	end)
end

return instance
end

-- =====================================================
-- entrada
-- =====================================================

return __cardrive_require("TURBO")
