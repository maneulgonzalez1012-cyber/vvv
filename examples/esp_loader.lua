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

local REPO = "https://raw.githubusercontent.com/maneulgonzalez1012-cyber/vvv/381d3d9"
local RAYFIELD_URL = "https://sirius.menu/gen2"

local env = (type(getgenv) == "function" and getgenv()) or _G

if type(env.ESP_RAYFIELD_URL) == "string" and env.ESP_RAYFIELD_URL ~= "" then
	RAYFIELD_URL = env.ESP_RAYFIELD_URL
end

local function loadFrom(url, label)
	local ok, src = pcall(game.HttpGet, game, url)
	if not ok then
		error("[" .. label .. "] HttpGet falló: " .. tostring(src) .. "\nURL: " .. url, 0)
	end

	local chunk, err = loadstring(src)
	if not chunk then
		error("[" .. label .. "] loadstring falló: " .. tostring(err) .. "\nURL: " .. url, 0)
	end

	local ok2, result = pcall(chunk)
	if not ok2 then
		error("[" .. label .. "] error al ejecutar: " .. tostring(result) .. "\nURL: " .. url, 0)
	end

	return result
end

-- 1) Rayfield Gen2
local Rayfield = loadFrom(RAYFIELD_URL, "Rayfield")
if type(Rayfield) ~= "table" or type(Rayfield.CreateWindow) ~= "function" then
	error("[Rayfield] la librería no tiene CreateWindow — ¿URL cambiada? " .. RAYFIELD_URL, 0)
end
env.Rayfield = Rayfield

-- 2) motor
local ESP = loadFrom(REPO .. "/roblox/esp_hitbox.lua", "ESP")
if type(ESP) ~= "table" then
	error("[ESP] el script no devolvió el motor", 0)
end
env.ESP = ESP

-- 3) GUI
loadFrom(REPO .. "/examples/esp_rayfield.lua", "GUI")

print("[ESP] listo — F: ESP · G: hitbox · RightShift: panel")
print("[ESP] render: " .. tostring(ESP:Get("esp.renderMode")) .. " (Auto usa Drawing si el executor lo tiene)")
