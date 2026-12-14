--[[
	volt/core/config.lua — persistencia del hub sobre la capa de disco de util.

	el config del hub es anidado (aim/esp/move/hitbox/misc), y un save plano de
	`key=value` escribiría cero líneas porque ningún valor de primer nivel es
	escalar. Se aplana a `seccion.clave=valor` y se vuelve a armar al cargar.

	lo que NO se guarda, a propósito:
	  · Color3 y tablas: necesitan un serializador propio. guardar "Enemy=table"
	    y restaurarlo como string rompe el ESP en silencio.
	  · Enabled/Active/Silent: un cheat que arranca armado porque así quedó la
	    sesión anterior es una forma de que el usuario se coma un ban sin tocar
	    nada.
]]

return function(ctx)
	local U = ctx.modules.util
	local M = {}

	local BOOLEAN_KEYS = { Enabled = true, Active = true, Silent = true, Trigger = true }

	local function flatten(config)
		local out = {}
		for section, values in pairs(config) do
			if type(values) == "table" then
				for key, value in pairs(values) do
					local kind = typeof(value)
					if kind == "boolean" or kind == "number" or kind == "string" then
						out[section .. "." .. key] = value
					end
				end
			end
		end
		return out
	end

	local function unflatten(config, flat)
		local applied = 0
		for compound, value in pairs(flat) do
			local section, key = compound:match("^([%w_]+)%.([%w_]+)$")
			if section and key then
				local target = config[section]
				if type(target) == "table" and target[key] ~= nil then
					-- no revivir toggles peligrosos sin que el usuario los toque
					if BOOLEAN_KEYS[key] then
						value = false
					end
					if typeof(target[key]) == typeof(value) then
						target[key] = value
						applied += 1
					end
				end
			end
		end
		return applied
	end

	function M.save(file, config)
		local flat = flatten(config)
		local ok, reason = U.saveTable(file, flat)
		return ok, reason
	end

	function M.load(file, config)
		local flat, count = U.readFlat(file)
		if type(flat) ~= "table" or (count or 0) == 0 then
			return 0
		end
		return unflatten(config, flat)
	end

	function M.flatten(config)
		return flatten(config)
	end

	return M
end
