--[[
	esp_loader_short.lua — carga corta del motor ESP.

	LA LÍNEA MÁS CORTA QUE SIRVE (pegar y ejecutar):

		loadstring(game:HttpGet("https://raw.githubusercontent.com/maneulgonzalez1012-cyber/vvv/381d3d9/roblox/esp_hitbox.lua"))()

	Esa línea no avisa nada si falla: si el script no carga, no vas a saber
	si fue la red, el DNS o el propio script. Para eso está la versión de
	abajo, que además te dice qué pasó.

	Formas de URL corta que funcionan con este repo:

		https://raw.githubusercontent.com/OWNER/REPO/SHA7/ruta   (directa)
		https://github.com/OWNER/REPO/raw/SHA7/ruta            (misma largo,
		                                                        redirige)
		https://raw.githubusercontent.com/OWNER/REPO/RAMA/ruta   (más corta
		                                                        todavía, pero
		                                                        se mueve)

	El SHA abreviado a 7 caracteres es el que resuelve GitHub: el resto
	del commit no hace falta para el raw.
]]

local REPO = "https://raw.githubusercontent.com/maneulgonzalez1012-cyber/vvv/381d3d9"

local function load(path)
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

-- 1) motor (se autostartea: dibuja el ESP y arma su panel)
load("/roblox/esp_hitbox.lua")

-- 2) si hay NOVA UI cargado, el panel se controla desde el framework
local env = (type(getgenv) == "function" and getgenv()) or _G
if env.NOVA then
	load("/examples/esp_nova_demo.lua")
end

print("[ESP] listo — F: ESP · G: hitbox · RightShift: panel")
