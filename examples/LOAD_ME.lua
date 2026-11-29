--[[ NOVA — loader a prueba de balas ]]

local FRAMEWORK = "https://raw.githubusercontent.com/maneulgonzalez1012-cyber/vvv/abfb90f8d4e640e82bf3e12f9c8537e4d02d5c91/roblox/nova.lua"
local DEMO = "https://raw.githubusercontent.com/maneulgonzalez1012-cyber/vvv/fix/hub-reference/examples/hub_reference_demo.lua"
local DEMO_FALLBACK = "https://raw.githubusercontent.com/maneulgonzalez1012-cyber/vvv/abfb90f8d4e640e82bf3e12f9c8537e4d02d5c91/examples/nova_demo.lua"

local function fetch(url)
	local ok, body = pcall(function()
		return game:HttpGet(url)
	end)
	if not ok then return nil, body end
	if type(body) ~= "string" or #body < 50 then return nil, "respuesta vacía" end
	if body:find("404: Not Found", 1, true) then return nil, "404" end
	if body:sub(1, 9):lower() == "<!doctype" or body:sub(1, 5):lower() == "<html" then
		return nil, "HTML (no es lua)"
	end
	return body
end

local function run(url, label)
	local src, err = fetch(url)
	if not src then
		error("[NOVA] no se pudo bajar " .. label .. ": " .. tostring(err) .. "\n" .. url, 0)
	end
	local fn, err2 = loadstring(src)
	if not fn then
		error("[NOVA] loadstring " .. label .. ": " .. tostring(err2), 0)
	end
	local ok, res = pcall(fn)
	if not ok then
		error("[NOVA] runtime " .. label .. ": " .. tostring(res), 0)
	end
	return res
end

print("[NOVA] cargando framework…")
local NOVA = run(FRAMEWORK, "nova.lua")

local env = (type(getgenv) == "function" and getgenv()) or _G
env.NOVA = NOVA

print("[NOVA] cargando demo…")
local demoSrc = fetch(DEMO)
if not demoSrc then
	warn("[NOVA] demo referencia falló, usando nova_demo clásico")
	run(DEMO_FALLBACK, "nova_demo.lua")
else
	local fn, err = loadstring(demoSrc)
	if not fn then
		warn("[NOVA] demo loadstring falló:", err)
		run(DEMO_FALLBACK, "nova_demo.lua")
	else
		local ok, res = pcall(fn)
		if not ok then
			warn("[NOVA] demo runtime falló:", res)
			run(DEMO_FALLBACK, "nova_demo.lua")
		end
	end
end

print("[NOVA] OK — RightShift oculta · Ctrl+K palette")
