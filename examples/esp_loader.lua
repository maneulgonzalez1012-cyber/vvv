--[[
	esp_loader.lua — carga segura: Rayfield Gen2 + motor ESP + GUI.

	Copiá y pegá este script entero en tu executor.

	Qué carga, en orden:
		1) Rayfield Gen2   → https://sirius.menu/gen2 (preview: /gen2-preview)
		2) motor ESP       → roblox/esp_hitbox.lua
		3) GUI Rayfield    → examples/esp_rayfield.lua

	Para usar el canal preview de Rayfield:

		getgenv().ESP_RAYFIELD_URL = "https://sirius.menu/gen2-preview"

	Teclas por defecto:
		F           ESP on/off
		G           hitbox expander on/off
		RightShift  mostrar/ocultar la ventana

	La URL del repo está pineada a un commit abreviado (7 caracteres):
	survive a un force-push y siempre sirve el mismo contenido.
]]

local REPO = "https://raw.githubusercontent.com/maneulgonzalez1012-cyber/vvv/a4133ca"
local RAYFIELD_URL = "https://sirius.menu/gen2"

local env = (type(getgenv) == "function" and getgenv()) or _G

if type(env.ESP_RAYFIELD_URL) == "string" and env.ESP_RAYFIELD_URL ~= "" then
	RAYFIELD_URL = env.ESP_RAYFIELD_URL
end

--[[
	Carga una URL. Si strict es false y algo falla, devuelve nil y un
	mensaje en vez de cortar el script: el motor puede seguir funcionando
	sin GUI.
]]
local function loadFrom(url, label, strict)
	local ok, src = pcall(game.HttpGet, game, url)
	if not ok then
		local message = "[" .. label .. "] HttpGet falló: " .. tostring(src) .. "\nURL: " .. url
		if strict then
			error(message, 0)
		end
		warn(message)
		return nil
	end

	local chunk, err = loadstring(src)
	if not chunk then
		local message = "[" .. label .. "] loadstring falló: " .. tostring(err) .. "\nURL: " .. url
		if strict then
			error(message, 0)
		end
		warn(message)
		return nil
	end

	local ok2, result = pcall(chunk)
	if not ok2 then
		local message = "[" .. label .. "] error al ejecutar: " .. tostring(result) .. "\nURL: " .. url
		if strict then
			error(message, 0)
		end
		warn(message)
		return nil
	end

	return result
end

-- 1) Rayfield Gen2: si no se puede cargar, el motor sigue igual (sin GUI)
local Rayfield = loadFrom(RAYFIELD_URL, "Rayfield", false)
if type(Rayfield) == "table" and type(Rayfield.CreateWindow) == "function" then
	env.Rayfield = Rayfield
else
	Rayfield = nil
	warn("[Rayfield] no se pudo cargar la GUI — el ESP sigue funcionando con los atajos")
end

-- 2) motor: esto sí es obligatorio
local ESP = loadFrom(REPO .. "/roblox/esp_hitbox.lua", "ESP", true)
if type(ESP) ~= "table" then
	error("[ESP] el script no devolvió el motor", 0)
end
env.ESP = ESP

-- 3) GUI
if Rayfield then
	loadFrom(REPO .. "/examples/esp_rayfield.lua", "GUI", true)
end

print("[ESP] listo — F: ESP · G: hitbox · RightShift: panel")
print("[ESP] render: " .. tostring(ESP:Get("esp.renderMode")) .. " (Auto usa Drawing si el executor lo tiene)")
