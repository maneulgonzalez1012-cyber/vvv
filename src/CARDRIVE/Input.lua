--[[
	Input.lua — atajos del turbo.

	Dos teclas, ninguna de las cuales usa el juego para manejar:

		RightCtrl  prender / apagar
		RightAlt   cambiar de modo (Suave <-> Turbo)

	Se evitan a propósito W, A, S, D, las flechas, el espacio y las
	numericas: en un juego de carreras, cualquier tecla cerca del
	volante es un accidente. También se evita K, que es el atajo de la
	ventana de Rayfield.

	Los atajos se pueden rebindear (el motor expone SetKey) y se
	suspenden mientras hay un TextBox enfocado, para que escribir un
	número en la GUI no prenda el turbo.
]]

local Input = {}

-- tecla por defecto; el nombre es lo que se compara, no el Enum
Input.DEFAULT_TOGGLE = "RightControl"
Input.DEFAULT_MODE = "RightAlt"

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

Input.keyName = keyName

local function safe(fn, ...)
	local ok, value = pcall(fn, ...)
	if ok then
		return value
	end
	return nil
end

--[[
	¿hay un TextBox con foco? Si lo hay, el atajo no debe dispararse.
	Devuelve clave falsa si el executor no deja preguntarlo.
]]
function Input.isTyping()
	local focused = safe(function()
		return game:GetService("UserInputService").GetFocusedTextBox()
	end)
	if focused ~= nil then
		return true
	end
	-- algunos executors exponen la versión vieja como boolean
	local legacy = safe(function()
		return game:GetService("UserInputService").GetFocusedTextBox ~= nil
	end)
	return legacy == false
end

--[[
	Enlaza los atajos.

	handlers = { toggle = fn, mode = fn }
	keys     = { toggle = "RightControl", mode = "RightAlt" }  (opcional)

	Devuelve handle, con:
		handle.keys          estado actual de las teclas
		handle.setKey(which, name)   rebindea en caliente
		handle.destroy()
]]
function Input.bind(handlers, keys)
	local state = {
		toggle = (keys and keys.toggle) or Input.DEFAULT_TOGGLE,
		mode = (keys and keys.mode) or Input.DEFAULT_MODE,
	}
	local connections = {}

	local function fire(which)
		if Input.isTyping() then
			return
		end
		local handler = handlers and handlers[which]
		if type(handler) == "function" then
			local ok, err = pcall(handler)
			if not ok then
				warn("[turbo] atajo " .. tostring(which) .. ": " .. tostring(err))
			end
		end
	end

	local service = safe(function()
		return game:GetService("UserInputService")
	end)
	if service then
		local connection = safe(function()
			return service.InputBegan:Connect(function(input, processed)
				-- processed = el juego ya se comió la tecla (menú abierto)
				if processed then
					return
				end
				local name = keyName(input and input.KeyCode)
				if not name then
					return
				end
				if name == state.toggle then
					fire("toggle")
				elseif name == state.mode then
					fire("mode")
				end
			end)
		end)
		if connection then
			table.insert(connections, connection)
		end
	end

	return {
		keys = state,
		setKey = function(which, name)
			if type(name) ~= "string" or name == "" then
				return false
			end
			if which ~= "toggle" and which ~= "mode" then
				return false
			end
			state[which] = name
			return true
		end,
		destroy = function()
			for index = #connections, 1, -1 do
				safe(function()
					connections[index]:Disconnect()
				end)
				connections[index] = nil
			end
		end,
	}
end

return Input
