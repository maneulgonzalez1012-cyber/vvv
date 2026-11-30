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
