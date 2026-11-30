--[[
	ESP.Store — persistencia de la configuración.

	Mismo formato que el Core/Config de NOVA: texto plano por líneas, no
	JSON (HttpService no está disponible en todos los clientes y el motor
	corre dentro del executor).

		key=tipo:valor
			"esp.maxDistance=n:400"
			"esp.enabled=b:true"
			"esp.boxColor=c:FFFFFF"
			"esp.boxStyle=s:Full"
			"keys.esp=e:F"

	writefile/readfile son APIs de ejecutor: si no están, el motor funciona
	igual y solo no persiste.
]]

local Config = require(script.Parent.Config)

local Store = {}

Store.FILE_NAME = "vvv_esp.cfg"

local function hasFileApi()
	return type(writefile) == "function" and type(readfile) == "function"
end

--[[
	Lee un campo de un valor sin que la lectura reviente.

	En Roblox, indexar un campo que no existe en un userdata puede
	elevar un error: esto lo envuelve en pcall y devuelve nil.
]]
local function field(value, name)
	local ok, result = pcall(function()
		return value[name]
	end)
	if not ok then
		return nil
	end
	return result
end

--[[
	Detecta el tipo de un valor.

	typeof() no existe fuera de Roblox, así que el chequeo se hace por
	forma: los Color3 tienen R/G/B y los EnumItem tienen Name. En Roblox
	estos tipos son "userdata" para type(), por eso el orden importa:
	primero se pregunta por number/boolean/string, y recién después se
	mira si la cosa es un Color3 o un EnumItem.
]]
local function encodeValue(value)
	local kind = type(value)

	if kind == "number" then
		return "n", tostring(value)
	end
	if kind == "boolean" then
		return "b", tostring(value)
	end
	if kind == "string" then
		-- sin saltos de línea dentro de un valor
		return "s", (value:gsub("\n", "\\n"))
	end

	-- Color3: tres componentes 0..1
	local red = field(value, "R")
	local green = field(value, "G")
	local blue = field(value, "B")
	if type(red) == "number" and type(green) == "number" and type(blue) == "number" then
		return "c", string.format(
			"%02X%02X%02X",
			math.floor(red * 255),
			math.floor(green * 255),
			math.floor(blue * 255)
		)
	end

	-- EnumItem (KeyCode): tiene Name
	local name = field(value, "Name")
	if type(name) == "string" then
		return "e", name
	end

	return nil
end

local function decodeColor(hex)
	if type(hex) ~= "string" or #hex ~= 6 then
		return nil
	end
	local r = tonumber(hex:sub(1, 2), 16)
	local g = tonumber(hex:sub(3, 4), 16)
	local b = tonumber(hex:sub(5, 6), 16)
	if not r or not g or not b then
		return nil
	end
	return Color3.fromRGB(r, g, b)
end

--[[
	Busca un KeyCode por nombre. Enum.KeyCode no se puede indexar con
	strings, así que se recorre la enum.
]]
local function keyCodeFromName(name)
	local enum = Enum and Enum.KeyCode
	if not enum then
		return nil
	end

	if type(enum.GetEnumItems) == "function" then
		for _, item in ipairs(enum:GetEnumItems()) do
			if field(item, "Name") == name then
				return item
			end
		end
		return nil
	end

	for _, item in pairs(enum) do
		if field(item, "Name") == name then
			return item
		end
	end

	return nil
end

local function decodeValue(kind, payload)
	if kind == "n" then
		return tonumber(payload)
	end
	if kind == "b" then
		return payload == "true"
	end
	if kind == "s" then
		return (payload:gsub("\\n", "\n"))
	end
	if kind == "c" then
		return decodeColor(payload)
	end
	if kind == "e" then
		return keyCodeFromName(payload)
	end
	return nil
end

--[[
	Aplana la configuración a rutas con puntos.

	Una hoja es cualquier valor que no sea una tabla de configuración:
	los Color3, los EnumItem y los escalares. En Roblox type() devuelve
	"userdata" para Color3 y EnumItem, así que el chequeo de "tabla"
	no alcanza: se usa la misma detección que en encodeValue.
]]
local function isLeaf(value)
	if type(value) ~= "table" then
		return true
	end

	local red = field(value, "R")
	local green = field(value, "G")
	local blue = field(value, "B")
	if type(red) == "number" and type(green) == "number" and type(blue) == "number" then
		return true
	end

	if type(field(value, "Name")) == "string" then
		return true
	end

	return false
end

local function flatten(node, prefix, out)
	for key, value in pairs(node) do
		local path = prefix and (prefix .. "." .. key) or tostring(key)
		if isLeaf(value) then
			out[path] = value
		else
			flatten(value, path, out)
		end
	end
	return out
end

--[[
	Serializa la configuración completa.
]]
function Store.encode(config)
	local flat = flatten(config, nil, {})
	local lines = {}

	-- orden estable: las claves ordenadas dan un archivo comparable
	local keys = {}
	for path in pairs(flat) do
		table.insert(keys, path)
	end
	table.sort(keys)

	for _, path in ipairs(keys) do
		local kind, payload = encodeValue(flat[path])
		if kind then
			table.insert(lines, path .. "=" .. kind .. ":" .. payload)
		end
	end

	return table.concat(lines, "\n")
end

--[[
	Deserializa un texto en una tabla { ruta = valor }.
]]
function Store.decode(text)
	local values = {}

	for line in string.gmatch(text or "", "[^\n]+") do
		local path, payload = string.match(line, "^([^=]+)=(.-)$")
		if path and payload then
			local kind, body = string.match(payload, "^(.):(.*)$")
			if kind then
				local value = decodeValue(kind, body)
				if value ~= nil then
					values[path] = value
				end
			end
		end
	end

	return values
end

--[[
	Escribe la configuración a disco. Devuelve true/false.
]]
function Store.write(config)
	if not hasFileApi() then
		return false
	end

	local ok, err = pcall(writefile, Store.FILE_NAME, Store.encode(config))
	if not ok then
		warn("[ESP] no se pudo guardar la config:", err)
		return false
	end
	return true
end

--[[
	Lee la configuración de disco. Devuelve una tabla de valores o nil.
]]
function Store.read()
	if not hasFileApi() then
		return nil
	end

	if type(isfile) == "function" and not isfile(Store.FILE_NAME) then
		return nil
	end

	local ok, data = pcall(readfile, Store.FILE_NAME)
	if not ok or type(data) ~= "string" then
		return nil
	end

	return Store.decode(data)
end

--[[
	Aplica los valores leídos sobre la configuración viva.

	El setter se pasa por parámetro para que el motor lo use: escribir
	por el motor dispara los listeners (la GUI se actualiza) y reasigna
	los atajos cuando cambia una tecla. Con un setter propio, la carga
	sería silenciosa.

	Devuelve la cantidad de claves aplicadas.
]]
function Store.apply(values, setter)
	if not values then
		return 0
	end

	local applied = 0
	for path, value in pairs(values) do
		if setter(path, value) then
			applied = applied + 1
		end
	end

	return applied
end

return Store
