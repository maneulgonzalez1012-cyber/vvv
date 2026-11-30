--[[
	esp_loader.lua — carga segura del motor ESP + hitbox expander.

	Copiá y pegá este script entero en tu executor.

	El motor se autostartea: dibuja el ESP y arma su panel propio (con
	tabs ESP / Hitbox / Teclas). Si ya tenés NOVA UI cargado, el motor no
	arma su panel: el loader carga también el demo de NOVA para que el
	control quede ahí.

	Teclas por defecto:
		F           ESP on/off
		G           hitbox expander on/off
		RightShift  mostrar/ocultar el panel

	La URL está pineada a un commit abreviado (7 caracteres): sobrevive a
	un force-push y siempre sirve el mismo contenido.
]]

local REPO = "https://raw.githubusercontent.com/maneulgonzalez1012-cyber/vvv/381d3d9"

local function loadFrom(path)
	local url = REPO .. path

	local ok, src = pcall(game.HttpGet, game, url)
	if not ok then
		error("[ESP] HttpGet falló: " .. tostring(src) .. "\nURL: " .. url, 0)
	end

	local chunk, err = loadstring(src)
	if not chunk then
		error("[ESP] loadstring falló: " .. tostring(err) .. "\nURL: " .. url, 0)
	end

	local ok2, result = pcall(chunk)
	if not ok2 then
		error("[ESP] error al ejecutar: " .. tostring(result) .. "\nURL: " .. url, 0)
	end

	return result
end

local ESP = loadFrom("/roblox/esp_hitbox.lua")
if type(ESP) ~= "table" then
	error("[ESP] el script no devolvió el motor", 0)
end

local env = (type(getgenv) == "function" and getgenv()) or _G
env.ESP = ESP

-- si NOVA UI ya está cargado, el control pasa al framework
if env.NOVA then
	loadFrom("/examples/esp_nova_demo.lua")
end

print("[ESP] listo — F: ESP · G: hitbox · RightShift: panel")
print("[ESP] render: " .. tostring(ESP:Get("esp.renderMode")) .. " (Auto usa Drawing si el executor lo tiene)")
