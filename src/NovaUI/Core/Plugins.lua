--[[
	NovaUI.Core.Plugins — arquitectura de extensiones.

	Un plugin registra un tipo de componente nuevo. La ventana no sabe que
	existe hasta que alguien hace tab:Create("heatmap", {...}) y el registro
	lo encuentra. Sin tocar el core, sin forkar el framework.

	local Plugins = Nova.Plugins
	Plugins.Register("badge", {
		build = function(tab, opts) ... return handle end,
		validate = function(opts) ... return true, nil end,
	})

	tab:Create("badge", { Name = "Beta" })
]]

local Plugins = {}

local registry = {} -- [name] = { build, validate }
local order = {}

function Plugins.Register(name: string, def)
	assert(type(name) == "string" and name ~= "", "Register necesita nombre")
	assert(type(def) == "table", "Register necesita tabla")
	assert(type(def.build) == "function", "El plugin necesita build(tab, opts) -> handle")

	if registry[name] then
		warn("[NOVA] plugin duplicado, sobreescribiendo:", name)
	else
		table.insert(order, name)
	end

	registry[name] = {
		build = def.build,
		validate = def.validate or function()
			return true, nil
		end,
		defaults = def.defaults or {},
	}

	return {
		Unregister = function()
			registry[name] = nil
			local idx = table.find(order, name)
			if idx then
				table.remove(order, idx)
			end
		end,
	}
end

function Plugins.Get(name: string)
	return registry[name]
end

function Plugins.Has(name: string): boolean
	return registry[name] ~= nil
end

function Plugins.List(): { string }
	local out = {}
	for _, n in ipairs(order) do
		if registry[n] then
			table.insert(out, n)
		end
	end
	return out
end

-- Construye validando primero. Un plugin que falla en build no debe tumbar
-- la ventana: devuelve nil y el error queda en el log.
function Plugins.Build(name: string, tab, opts)
	local def = registry[name]
	if not def then
		warn("[NOVA] plugin inexistente:", name)
		return nil
	end

	local merged = opts or {}
	for k, v in pairs(def.defaults) do
		if merged[k] == nil then
			merged[k] = v
		end
	end

	local ok, err = def.validate(merged)
	if not ok then
		warn("[NOVA] validación de plugin falló (" .. name .. "):", err)
		return nil
	end

	local built, result = pcall(def.build, tab, merged)
	if not built then
		warn("[NOVA] error construyendo plugin " .. name .. ":", result)
		return nil
	end
	return result
end

function Plugins.Clear()
	table.clear(registry)
	table.clear(order)
end

return Plugins
