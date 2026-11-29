--[[
	NOVA Hub Loader — tema Hub + demo tipo referencia (Headless / Korblox)

	Pega esto completo en tu executor.
]]

local REPO = "https://raw.githubusercontent.com/maneulgonzalez1012-cyber/vvv/fix/hub-reference"

-- Fallback: si el branch aún no tiene el artefacto rebuild, usa el commit estable
local FALLBACK_REPO = "https://raw.githubusercontent.com/maneulgonzalez1012-cyber/vvv/abfb90f8d4e640e82bf3e12f9c8537e4d02d5c91"

local function httpGet(url)
	local ok, body = pcall(game.HttpGet, game, url)
	if not ok or type(body) ~= "string" or #body < 32 then
		return nil, tostring(body)
	end
	-- GitHub 404 pages are HTML
	if body:sub(1, 15):lower():find("<!DOCTYPE") or body:sub(1, 9):lower():find("<html") then
		return nil, "404 HTML"
	end
	return body
end

local function loadFrom(url)
	local src, err = httpGet(url)
	if not src then
		error("[NOVA] HttpGet falló: " .. tostring(err) .. "\nURL: " .. url, 0)
	end
	local fn, err2 = loadstring(src)
	if not fn then
		error("[NOVA] loadstring falló: " .. tostring(err2) .. "\nURL: " .. url, 0)
	end
	local ok, result = pcall(fn)
	if not ok then
		error("[NOVA] error al ejecutar: " .. tostring(result) .. "\nURL: " .. url, 0)
	end
	return result
end

-- 1) Framework (nova.lua)
local NOVA
do
	local src = httpGet(REPO .. "/roblox/nova.lua")
	if not src then
		src = httpGet(FALLBACK_REPO .. "/roblox/nova.lua")
	end
	if not src then
		error("[NOVA] no se pudo descargar roblox/nova.lua", 0)
	end
	local fn, err = loadstring(src)
	if not fn then
		error("[NOVA] loadstring nova.lua: " .. tostring(err), 0)
	end
	local ok, result = pcall(fn)
	if not ok then
		error("[NOVA] ejecutar nova.lua: " .. tostring(result), 0)
	end
	NOVA = result
end

-- 2) Global
local env = (type(getgenv) == "function" and getgenv()) or _G
env.NOVA = NOVA

-- 3) Demo de referencia (Hub + Headless/Korblox)
do
	local src = httpGet(REPO .. "/examples/hub_reference_demo.lua")
	if not src then
		warn("[NOVA] hub_reference_demo no encontrado en branch, usando nova_demo del commit estable")
		src = httpGet(FALLBACK_REPO .. "/examples/nova_demo.lua")
	end
	if not src then
		error("[NOVA] no hay demo para cargar", 0)
	end
	local fn, err = loadstring(src)
	if not fn then
		error("[NOVA] loadstring demo: " .. tostring(err), 0)
	end
	local ok, result = pcall(fn)
	if not ok then
		error("[NOVA] ejecutar demo: " .. tostring(result), 0)
	end
end

print("[NOVA] Hub loader listo · RightShift = ocultar · Ctrl+K = palette")
