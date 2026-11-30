--[[
	esp_loader_short.lua — carga corta: Rayfield Gen2 + motor ESP + GUI.

	LA LÍNEA MÁS CORTA QUE SIRVE (pegar y ejecutar):

		loadstring(game:HttpGet("https://sirius.menu/gen2"))();loadstring(game:HttpGet("https://raw.githubusercontent.com/maneulgonzalez1012-cyber/vvv/b4e2e0d/roblox/esp_hitbox.lua"))();loadstring(game:HttpGet("https://raw.githubusercontent.com/maneulgonzalez1012-cyber/vvv/b4e2e0d/examples/esp_rayfield.lua"))()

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

local REPO = "https://raw.githubusercontent.com/maneulgonzalez1012-cyber/vvv/b4e2e0d"
local RAYFIELD = "https://sirius.menu/gen2"

local function load(url, label, strict)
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

local env = (type(getgenv) == "function" and getgenv()) or _G

-- 1) Rayfield Gen2 (la GUI real): si falla, el motor sigue igual
local Rayfield = load(RAYFIELD, "Rayfield", false)
if type(Rayfield) == "table" and type(Rayfield.CreateWindow) == "function" then
	env.Rayfield = Rayfield
else
	Rayfield = nil
	warn("[Rayfield] no se pudo cargar la GUI — el ESP sigue funcionando con los atajos")
end

-- 2) motor (se autostartea: ESP + hitbox)
env.ESP = load(REPO .. "/roblox/esp_hitbox.lua", "ESP", true)

-- 3) GUI sobre el motor
if Rayfield then
	load(REPO .. "/examples/esp_rayfield.lua", "GUI", true)
end

print("[ESP] listo — F: ESP · G: hitbox · RightShift: panel")
