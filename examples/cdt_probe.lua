--[[
	cdt_probe.lua — sonda de estructura. SOLO LEE.

	Sirve para saber cómo está armado un juego de autos hoy, sin adivinar
	con scripts de 2022. Imprime:

		- qué carpeta de autos existe (Cars / Vehicles / otra)
		- el auto que estás manejando
		- las propiedades del asiento (MaxSpeed, Torque, ThrottleFloat)
		- el StatsModule, si existe, con sus números
		- los RemoteEvents que cuelgan del chasis (solo nombres)
		- el contenido de ReplicatedStorage.Remotes (solo nombres)

	NO dispara ningún remote, NO escribe ninguna propiedad y NO toca
	ningún ModuleScript. Es lectura y print. Si algo no existe, lo dice
	y sigue.

	Para qué: con esta salida se sabe si el canal "legacy" del turbo
	tiene algo que tocar en ese juego, o si hay que escribir otro canal.
	Sin esto, cualquier script que te dé es una apuesta.

	Uso: pegarlo en el executor con el juego abierto, subido a un auto.
	Copiá la salida de la consola.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer
local MAX_LINES = 40

local function out(text)
	print(text)
end

local function safe(fn, ...)
	local ok, value = pcall(fn, ...)
	if ok then
		return value
	end
	return nil
end

local function line(label, value)
	out(string.format("%-22s %s", label .. ":", tostring(value)))
end

out("=========================================")
out(" sonda de estructura - solo lectura")
out("=========================================")
line("juego", safe(function()
	return game.Name
end) or "?")
line("place id", game.PlaceId)
out("")

--------------------------------------------------------------------------
-- 1) dónde viven los autos
--------------------------------------------------------------------------

out("-- carpetas de autos --")

local FOLDERS = { "Cars", "Vehicles", "PlayerCars", "SpawnedCars" }
local carFolder = nil
local carFolderName = nil

for _, name in ipairs(FOLDERS) do
	local found = safe(function()
		return Workspace:FindFirstChild(name)
	end)
	if found then
		carFolder = found
		carFolderName = name
		break
	end
end

if carFolder then
	line("carpeta", carFolderName)
	local children = safe(function()
		return carFolder:GetChildren()
	end) or {}
	line("autos ahora", #children)
	for index, car in ipairs(children) do
		if index > 10 then
			out("   ... y " .. (#children - 10) .. " más")
			break
		end
		out("   " .. car.Name .. "  (" .. car.ClassName .. ")")
	end
else
	out("   ninguna de las carpetas conocidas existe en Workspace")
	out("   hijas de Workspace con 'car' o 'veh' en el nombre:")
	local count = 0
	for _, child in ipairs(safe(function()
		return Workspace:GetChildren()
	end) or {}) do
		local lower = string.lower(child.Name)
		if string.find(lower, "car") or string.find(lower, "veh") then
			out("   " .. child.Name .. "  (" .. child.ClassName .. ")")
			count = count + 1
			if count >= 10 then
				break
			end
		end
	end
end
out("")

--------------------------------------------------------------------------
-- 2) el auto que estás manejando
--------------------------------------------------------------------------

out("-- tu auto --")

local character = safe(function()
	return player.Character
end)
local humanoid = character and safe(function()
	return character:FindFirstChildWhichIsA("Humanoid")
end)
local seat = humanoid and safe(function()
	return humanoid.SeatPart
end)

if not seat then
	out("   no estás sentado: subite a un auto y volvé a correr la sonda")
else
	line("asiento", seat:GetFullName())
	local parent = safe(function()
		return seat.Parent
	end)
	line("padre", parent and parent.Name or "?")

	-- propiedades del asiento que importan para la velocidad
	for _, field in ipairs({ "MaxSpeed", "Torque", "Throttle", "ThrottleFloat", "SteerFloat", "TurnSpeed" }) do
		local value = safe(function()
			return seat[field]
		end)
		if value ~= nil then
			line("seat." .. field, value)
		end
	end

	-- qué constraints hay en el auto
	local model = safe(function()
		return seat:FindFirstAncestorOfClass("Model")
	end)
	if model then
		line("modelo", model.Name)
		local counts = {}
		for _, item in ipairs(safe(function()
			return model:GetDescendants()
		end) or {}) do
			local class = safe(function()
				return item.ClassName
			end)
			if class then
				counts[class] = (counts[class] or 0) + 1
			end
		end
		local interesting = {
			"HingeConstraint",
			"CylindricalConstraint",
			"LinearVelocity",
			"AlignVelocity",
			"BodyVelocity",
			"Motor6D",
			"ModuleScript",
			"RemoteEvent",
		}
		for _, class in ipairs(interesting) do
			if counts[class] then
				line(class, counts[class])
			end
		end
	end
end
out("")

--------------------------------------------------------------------------
-- 3) el StatsModule
--
-- Es la tabla de números que algunos juegos de autos usan para la física
-- del lado del cliente. Si existe, se listan sus números: eso dice si hay
-- algo que tocar localmente sin mandar nada al servidor.
--------------------------------------------------------------------------

out("-- StatsModule (si existe) --")

local function dumpStats(car)
	if not car then
		return false
	end

	local module = safe(function()
		return car:FindFirstChild("StatsModule", true)
	end)
	if not module then
		module = safe(function()
			return car:FindFirstChildWhichIsA("ModuleScript", true)
		end)
	end
	if not module then
		return false
	end

	line("encontrado", module:GetFullName())
	local ok, result = pcall(require, module)
	if not ok then
		line("require falló", tostring(result))
		return true
	end
	if type(result) ~= "table" then
		line("no es tabla", type(result))
		return true
	end

	local printed = 0
	for key, value in pairs(result) do
		if printed >= MAX_LINES then
			out("   ... más campos")
			break
		end
		if type(value) == "number" then
			line("   " .. tostring(key), value)
			printed = printed + 1
		elseif type(value) == "table" then
			local preview = {}
			for index = -1, 3 do
				if value[index] ~= nil then
					table.insert(preview, tostring(index) .. "=" .. tostring(value[index]))
				end
			end
			if #preview > 0 then
				line("   " .. tostring(key), "{" .. table.concat(preview, ", ") .. "}")
				printed = printed + 1
			end
		end
	end

	-- se leen GearSpeeds/GearTorques si están con el nombre clásico
	for _, field in ipairs({ "GearSpeeds", "GearTorques", "MaxSpeed", "TurnSpeed", "BrakePower", "ShiftTime", "StartTime" }) do
		local value = result[field]
		if value ~= nil then
			line("   " .. field, value)
		end
	end

	return true
end

local statsCar = nil
if seat then
	statsCar = safe(function()
		return seat:FindFirstAncestorOfClass("Model")
	end)
end
if not statsCar and carFolder then
	statsCar = safe(function()
		return carFolder:GetChildren()[1]
	end)
end

if not dumpStats(statsCar) then
	out("   no hay StatsModule en el auto")
end
out("")

--------------------------------------------------------------------------
-- 4) remotes: SOLO nombres
--
-- Nada de esto se dispara. Saber que existe X no sirve de mucho; lo que
-- sirve es el script del servidor que lo escucha, y ese no está acá.
--------------------------------------------------------------------------

out("-- RemoteEvents (solo nombres, no se dispara ninguno) --")

local function listRemotes(container, label)
	if not container then
		out("   " .. label .. ": no existe")
		return
	end
	local items = safe(function()
		return container:GetChildren()
	end) or {}
	local count = 0
	for _, item in ipairs(items) do
		local class = safe(function()
			return item.ClassName
		end)
		if class == "RemoteEvent" or class == "RemoteFunction" then
			if count < MAX_LINES then
				out("   " .. item.Name .. "  (" .. class .. ")")
			end
			count = count + 1
		end
	end
	if count == 0 then
		out("   " .. label .. ": ninguno")
	elseif count > MAX_LINES then
		out("   ... y " .. (count - MAX_LINES) .. " más")
	end
end

listRemotes(safe(function()
	return ReplicatedStorage:FindFirstChild("Remotes")
end), "ReplicatedStorage.Remotes")

if seat then
	local model = safe(function()
		return seat:FindFirstAncestorOfClass("Model")
	end)
	local chassis = model and safe(function()
		return model:FindFirstChild("ChassisMain")
	end)
	listRemotes(chassis, "ChassisMain")
end

out("")
out("-- fin de la sonda --")
out("no se disparó ningún remote, no se escribió ninguna propiedad")
