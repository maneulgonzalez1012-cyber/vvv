--[[
	NovaUI.Core.Config — exportar, importar y persistir.

	El formato es texto plano por líneas, no JSON: HttpService:JSONEncode no
	está disponible en clientes fuera de Studio, y NOVA corre en LocalScripts.
	El cielo no cae por no usar JSON; la serialización es explícita.

	local cfg = Nova.Config
	cfg.Attach(store)         -- enlaza el State.Store de la ventana
	cfg.Save()                -- devuelve string
	cfg.Load(str)             -- aplica
	cfg.Write("MyFlags")      -- escribe a disco si el ejecutor lo permite
	cfg.AutoSave(30)          -- guarda cada 30s
]]

local Util = require(script.Parent.Util)
local Signal = require(script.Parent.Signal)

local Config = {}

Config.OnSave = Signal.new()
Config.OnLoad = Signal.new()

local store = nil
local autoSaveConn = nil
local currentName = "NovaConfig"

function Config.Attach(stateStore)
	store = stateStore
end

function Config.SetName(name: string)
	currentName = name:gsub("[^%w_%-]", "")
end

------------------------------------------------------------------------
-- serialización por líneas
--
-- key=type:value
--   "Main.speed=n:16"
--   "Main.glass=b:true"
--   "Main.color=c:7C9CFF"
--   "Main.label=s:hola mundo"
-- ------------------------------------------------------------------------

local function encodeValue(v): (string?, string?)
	local tv = typeof(v)
	if tv == "number" then
		return "n", tostring(v)
	elseif tv == "boolean" then
		return "b", tostring(v)
	elseif tv == "Color3" then
		return "c", Util.colorToHex(v)
	elseif tv == "string" then
		-- no se permiten saltos de línea dentro de un valor serializado
		return "s", (v:gsub("\n", "\\n"))
	elseif tv == "EnumItem" then
		return "e", tostring(v)
	elseif tv == "table" then
		-- lista plana de escalares: multiselect, atajos, grupos de tags.
		-- No es JSON (HttpService no existe en un LocalScript normal); el
		-- separador \30 no puede aparecer en un valor escrito a mano.
		local parts = {}
		for _, item in ipairs(v) do
			local it = typeof(item)
			if it == "string" then
				table.insert(parts, "s" .. tostring(item))
			elseif it == "number" then
				table.insert(parts, "n" .. tostring(item))
			elseif it == "boolean" then
				table.insert(parts, "b" .. tostring(item))
			else
				return nil, nil
			end
		end
		return "l", table.concat(parts, "\30")
	end
	return nil, nil
end

local function decodeValue(t: string, raw: string)
	if t == "n" then
		return tonumber(raw)
	elseif t == "b" then
		return raw == "true"
	elseif t == "c" then
		return Util.hexToColor(raw)
	elseif t == "s" then
		return (raw:gsub("\\n", "\n"))
	elseif t == "l" then
		local out = {}
		for item in raw:gmatch("[^\30]+") do
			local tag, rest = item:sub(1, 1), item:sub(2)
			if tag == "n" then
				table.insert(out, tonumber(rest))
			elseif tag == "b" then
				table.insert(out, rest == "true")
			else
				table.insert(out, rest)
			end
		end
		return out
	elseif t == "e" then
		local parts = raw:gmatch("Enum%.(%w+)%.(%w+)")
		local enumName, itemName = parts()
		if enumName and itemName then
			local ok, item = pcall(function()
				return Enum[enumName][itemName]
			end)
			if ok then
				return item
			end
		end
	end
	return nil
end

function Config.Save(): string?
	if not store then
		warn("[NOVA] Config.Save sin Store enlazado")
		return nil
	end

	local snapshot = store:Snapshot()
	local body = {}

	for key, value in pairs(snapshot) do
		local t, encoded = encodeValue(value)
		if t and encoded then
			table.insert(body, key .. "=" .. t .. ":" .. encoded)
		end
	end

	-- orden estable para que el archivo sea diffeable. Se ordena SOLO el
	-- cuerpo: si entra la cabecera, el comentario termina en medio del archivo.
	table.sort(body)

	local out = "-- NOVA CONFIG v1 name=" .. currentName .. "\n" .. table.concat(body, "\n")
	Config.OnSave:Fire(out)
	return out
end

function Config.Load(str: string): (number, number)
	if not store then
		warn("[NOVA] Config.Load sin Store enlazado")
		return 0, 0
	end
	if type(str) ~= "string" or str == "" then
		return 0, 0
	end

	local applied, skipped = 0, 0

	for line in str:gmatch("[^\n]+") do
		if not line:match("^%-%-") then
			local key, t, raw = line:match("^([%w%._%-]+)=([nbcsle]):(.+)$")
			if key and t then
				local value = decodeValue(t, raw)
				if value ~= nil then
					local node = store.nodes[key]
					if node then
						node:Set(value)
						applied += 1
					else
						skipped += 1
					end
				else
					skipped += 1
				end
			end
		end
	end

	Config.OnLoad:Fire(applied)
	return applied, skipped
end

------------------------------------------------------------------------
-- disco
--
-- writefile/readfile son APIs de ejecutor, no de Roblox. Se detectan en
-- runtime y el framework sigue funcionando sin ellas: en Studio, Config.Save
-- devuelve el string y ya está.
-- ------------------------------------------------------------------------

local hasFileApi = (typeof(writefile) == "function" and typeof(readfile) == "function")

function Config.SupportsDisk(): boolean
	return hasFileApi
end

function Config.Write(customName: string?): boolean
	if not hasFileApi then
		return false
	end
	local data = Config.Save()
	if not data then
		return false
	end
	local ok, err = pcall(function()
		writefile((customName or currentName) .. ".nova", data)
	end)
	if not ok then
		warn("[NOVA] no se pudo escribir config:", err)
	end
	return ok
end

-- Luau no tiene tipo para tupla opcional; se documenta en el comentario
-- Devuelve (applied, skipped) o nil si no hay archivo.
function Config.Read(customName: string?)
	if not hasFileApi then
		return nil
	end
	local name = (customName or currentName) .. ".nova"
	local exists = false
	pcall(function()
		exists = isfile(name)
	end)
	if not exists then
		return nil
	end

	local data
	local ok = pcall(function()
		data = readfile(name)
	end)
	if not ok or not data then
		return nil
	end
	return Config.Load(data)
end

function Config.AutoSave(interval: number?)
	-- autoSaveConn es un hilo de task.spawn, no un RBXScriptConnection
	if autoSaveConn then
		task.cancel(autoSaveConn)
		autoSaveConn = nil
	end
	if not hasFileApi then
		return false
	end
	local every = interval or 60
	autoSaveConn = task.spawn(function()
		while true do
			task.wait(every)
			Config.Write()
		end
	end)
	return true
end

function Config.StopAutoSave()
	if autoSaveConn then
		task.cancel(autoSaveConn)
		autoSaveConn = nil
	end
end

return Config
