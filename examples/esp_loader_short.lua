--[[
	esp_loader_short.lua — carga corta: Rayfield Gen2 + motor ESP + GUI.

	LA LÍNEA MÁS CORTA QUE SIRVE (pegar y ejecutar):

		loadstring(game:HttpGet("https://sirius.menu/gen2"))();loadstring(game:HttpGet("https://raw.githubusercontent.com/maneulgonzalez1012-cyber/vvv/627f488/roblox/esp_hitbox.lua"))();loadstring(game:HttpGet("https://raw.githubusercontent.com/maneulgonzalez1012-cyber/vvv/627f488/examples/esp_rayfield.lua"))()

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

local REPO = "https://raw.githubusercontent.com/maneulgonzalez1012-cyber/vvv/627f488"
local RAYFIELD = "https://sirius.menu/gen2"

local function load(url, label)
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

local env = (type(getgenv) == "function" and getgenv()) or _G

-- 1) Rayfield Gen2 (la GUI real)
env.Rayfield = load(RAYFIELD, "Rayfield")

-- 2) motor (se autostartea: ESP + hitbox)
env.ESP = load(REPO .. "/roblox/esp_hitbox.lua", "ESP")

-- 3) GUI sobre el motor
load(REPO .. "/examples/esp_rayfield.lua", "GUI")

print("[ESP] listo — F: ESP · G: hitbox · RightShift: panel")
