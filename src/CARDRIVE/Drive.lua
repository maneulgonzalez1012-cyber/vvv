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
