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
