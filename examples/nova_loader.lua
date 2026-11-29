--[[
	nova_loader.lua — carga segura de NOVA UI + demo.

	Copia y pega este script completo en tu executor.
	No uses el path roblox/nova_demo.lua (no existe). El demo está en examples/.
]]

local REPO = "https://raw.githubusercontent.com/maneulgonzalez1012-cyber/vvv/abfb90f8d4e640e82bf3e12f9c8537e4d02d5c91"

local function loadFrom(url)
	local ok, src = pcall(game.HttpGet, game, url)
	if not ok then
		error("[NOVA] HttpGet falló: " .. tostring(src) .. "\nURL: " .. url, 0)
	end
	local fn, err = loadstring(src)
	if not fn then
		error("[NOVA] loadstring falló: " .. tostring(err) .. "\nURL: " .. url, 0)
	end
	local ok2, result = pcall(fn)
	if not ok2 then
		error("[NOVA] error al ejecutar: " .. tostring(result) .. "\nURL: " .. url, 0)
	end
	return result
end

-- 1) Framework
local NOVA = loadFrom(REPO .. "/roblox/nova.lua")

-- 2) Garantizar global (por si el executor no propaga getgenv entre scripts)
local env = (type(getgenv) == "function" and getgenv()) or _G
env.NOVA = NOVA

-- 3) Demo
loadFrom(REPO .. "/examples/nova_demo.lua")

print("[NOVA] listo — Ctrl+K = Command Palette · RightShift = ocultar ventana")
