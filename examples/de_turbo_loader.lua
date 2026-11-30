--[[
	de_turbo_loader.lua — carga segura: Rayfield Gen2 + motor + panel.

	Pegá este script entero en el executor, con el juego abierto y
	subido a un auto.

	Qué carga, en orden:
		1) Rayfield Gen2   → https://sirius.menu/gen2 (preview: /gen2-preview)
		2) motor           → roblox/de_turbo.lua
		3) panel           → examples/de_turbo_rayfield.lua

	El panel es opcional: si Rayfield no carga, el turbo funciona igual
	con los atajos. El motor NO es opcional.

	Atajos:
		RightCtrl   prender / apagar el turbo
		RightAlt    cambiar Suave / Turbo
		?diagnostico (barra de comandos) imprime el estado completo

	La URL está pineada a un commit: un force-push no cambia lo que
	descarga el loader.

	Antes de usarlo, leé el README de este script. El turbo está
	diseñado para quedarse debajo de los umbrales que el juego detecta,
	pero ningún script de este tipo es invisible, y la cuenta es tuya.
]]

local REPO = "https://raw.githubusercontent.com/maneulgonzalez1012-cyber/vvv/d641d4c"
local RAYFIELD_URL = "https://sirius.menu/gen2"

local env = (type(getgenv) == "function" and getgenv()) or _G

if type(env.DE_RAYFIELD_URL) == "string" and env.DE_RAYFIELD_URL ~= "" then
	RAYFIELD_URL = env.DE_RAYFIELD_URL
end

--[[
	Carga una URL. Con strict = false devuelve nil y un aviso: así el
	motor sigue andando aunque la GUI no exista.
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

-- 1) Rayfield Gen2: opcional
local Rayfield = loadFrom(RAYFIELD_URL, "Rayfield", false)
if type(Rayfield) == "table" and type(Rayfield.CreateWindow) == "function" then
	env.Rayfield = Rayfield
else
	Rayfield = nil
	warn("[turbo] no se pudo cargar Rayfield - el turbo sigue con los atajos (RightCtrl / RightAlt)")
end

-- 2) motor: obligatorio
local T = loadFrom(REPO .. "/roblox/de_turbo.lua", "turbo", true)
if type(T) ~= "table" then
	error("[turbo] el script no devolvió el motor", 0)
end
env.DE_TURBO = T

-- 3) panel
if Rayfield then
	loadFrom(REPO .. "/examples/de_turbo_rayfield.lua", "panel", false)
end

-- estado real, no un "listo" optimista: si el auto no se detectó todavía,
-- el jugador tiene que enterarse ahora y no después de tres carreras
print("[turbo] listo - RightCtrl prende/apaga - RightAlt cambia de modo")
local snapshot = T:snapshot()
if snapshot.car then
	print("[turbo] auto detectado: " .. tostring(snapshot.car) .. " (" .. tostring(snapshot.source) .. ")")
else
	print("[turbo] todavía no hay auto: subite a un vehículo y el turbo lo engancha solo")
end
print("[turbo] objetivo: " .. tostring(snapshot.speed) .. " studs/s en modo " .. tostring(snapshot.mode))
