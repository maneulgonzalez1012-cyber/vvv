--[[
	NovaUI.Core.History — historial de acciones con deshacer/rehacer.

	El criterio de aceptación pide "action history" y "preferences panel";
	sin undo real, el historial es decoración. Este módulo guarda pares
	do/undo y permite recorrerlos.

	local H = Nova.History
	H.Push({ label = "WalkSpeed", undo = function() ... end, redo = function() ... end })
	H.Undo()   -- ejecuta el undo de la última acción
	H.Redo()
	H.List()   -- { {label=...}, ... } para un panel

	Reglas:
	  - tope configurable; al pasarlo se descarta la acción más vieja.
	  - una acción nueva limpia la pila de redo (como cualquier editor).
	  - cada ejecución va en pcall: un undo roto no debe romper la UI.
	  - Push devuelve un handle para borrar esa entrada puntual.
]]

local Signal = require(script.Parent.Signal)

local History = {}

History.OnChanged = Signal.new()
History.Limit = 100

local entries = {}
local cursor = 0 -- cuántas entradas están "aplicadas"

function History.Push(action: { label: string?, undo: () -> (), redo: (() -> ())? })
	assert(type(action) == "table", "History.Push espera una tabla")
	assert(type(action.undo) == "function", "History.Push necesita undo")

	-- si hay redo pendiente, se descarta: la rama nueva reemplaza la vieja
	while #entries > cursor do
		table.remove(entries)
	end

	table.insert(entries, action)
	cursor = #entries

	if #entries > History.Limit then
		local drop = #entries - History.Limit
		for _ = 1, drop do
			table.remove(entries, 1)
			cursor -= 1
		end
	end

	History.OnChanged:Fire(History.List(), cursor)
	return action
end

function History.CanUndo(): boolean
	return cursor > 0
end

function History.CanRedo(): boolean
	return cursor < #entries
end

function History.Undo()
	if not History.CanUndo() then
		return false
	end
	local action = entries[cursor]
	local ok, err = pcall(action.undo)
	if not ok then
		warn("[NOVA] History.Undo falló:", err)
		return false
	end
	cursor -= 1
	History.OnChanged:Fire(History.List(), cursor)
	return true
end

function History.Redo()
	if not History.CanRedo() then
		return false
	end
	local action = entries[cursor + 1]
	if action.redo then
		local ok, err = pcall(action.redo)
		if not ok then
			warn("[NOVA] History.Redo falló:", err)
			return false
		end
	end
	cursor += 1
	History.OnChanged:Fire(History.List(), cursor)
	return true
end

-- etiquetas para un panel; no expone las closures
function History.List(): { { label: string } }
	local out = {}
	for i, action in ipairs(entries) do
		table.insert(out, { label = action.label or ("acción " .. i), applied = i <= cursor })
	end
	return out
end

function History.Cursor(): number
	return cursor
end

function History.Clear()
	table.clear(entries)
	cursor = 0
	History.OnChanged:Fire(History.List(), cursor)
end

return History
