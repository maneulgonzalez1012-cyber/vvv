--[[
	NovaUI.Core.State — estado reactivo con suscripciones.

	Un componente no guarda su valor y avisa a mano. Guarda un nodo de estado
	y el resto escucha. Eso permite que un slider mueva un toggle, y que el
	config manager exporte todo sin recorrer la UI.

	local s = State.new("speed", 16)
	s:Get()                  -- 16
	s:Set(32)                -- dispara OnChanged
	s:OnChanged:Connect(fn)
	s:Subscribe(fn)          -- inmediato + cambios
	s:Destroy()
]]

local Signal = require(script.Parent.Signal)

local State = {}
State.__index = State

function State.new(key: string, initial: any)
	return setmetatable({
		key = key,
		value = initial,
		OnChanged = Signal.new(),
		_listeners = 0,
	}, State)
end

function State:Get()
	return self.value
end

-- `force` ignora la comparación: útil cuando el valor es una tabla que se
-- mutó en sitio y la referencia no cambia.
function State:Set(newValue, force: boolean?)
	if not force and self.value == newValue then
		return false
	end
	local old = self.value
	self.value = newValue
	self.OnChanged:Fire(newValue, old, self.key)
	return true
end

function State:Subscribe(fn: (any, any, string) -> ())
	fn(self.value, nil, self.key)
	return self.OnChanged:Connect(fn)
end

-- Toggle para booleanos; devuelve el valor nuevo.
function State:Toggle(): any
	if type(self.value) == "boolean" then
		self:Set(not self.value)
		return self.value
	end
	return self.value
end

function State:Destroy()
	self.OnChanged:DisconnectAll()
end

------------------------------------------------------------------------
-- Store: agrupador con namespace, lo que usa el Config Manager
------------------------------------------------------------------------

local Store = {}
Store.__index = Store

function Store.new()
	return setmetatable({
		nodes = {},
	}, Store)
end

function Store:Create(tabName: string, key: string, initial: any)
	local fullKey = tabName .. "." .. key
	if self.nodes[fullKey] then
		return self.nodes[fullKey]
	end
	local node = State.new(fullKey, initial)
	self.nodes[fullKey] = node
	return node
end

function Store:Get(tabName: string, key: string)
	local node = self.nodes[tabName .. "." .. key]
	return node and node:Get()
end

-- snapshot plano para exportar: { ["Main.speed"] = 16, ... }
function Store:Snapshot(): { [string]: any }
	local out = {}
	for key, node in pairs(self.nodes) do
		out[key] = node:Get()
	end
	return out
end

function Store:Load(snapshot: { [string]: any })
	for key, value in pairs(snapshot) do
		local node = self.nodes[key]
		if node then
			node:Set(value)
		end
	end
end

function Store:Destroy()
	for _, node in pairs(self.nodes) do
		node:Destroy()
	end
	table.clear(self.nodes)
end

State.Store = Store

return State
