--[[
	volt_esp_loader.lua — un solo loadstring para todo: Rayfield Gen 2 + VOLT ESP.

		loadstring(game:HttpGet("<URL>/roblox/volt_esp_loader.lua"))()

	Qué resuelve que un loader de una línea no:
	  · descarga con fallback (game:HttpGet → request → HttpService)
	  · detecta 404/HTML antes de compilar, así el error dice "no existe" y no
	    "expected '=' near '<'"
	  · compila con loadstring(chunk, "@nombre") para que el traceback apunte al
	    script real
	  · mata la instancia anterior antes de montar la nueva (re-ejecutar no deja
	    dos ESP encima)
	  · si Rayfield no carga, el ESP arranca igual con su panel mínimo
	  · imprime bytes, tiempo de descarga y tiempo de ejecución

	*raw.githubusercontent sirve text/plain y cachea por URL. Con Commit vacío la
	URL es la rama viva (cambia con cada push); con un SHA de 40 la URL es
	inmutable y no depende del CDN.*
]]

local Config = {
	Owner = "maneulgonzalez1012-cyber",
	Repo = "vvv",
	Branch = "arena/55585de6-vvv",
	Path = "roblox/volt_esp.lua",
	Commit = "", -- SHA de 40 caracteres para congelar versión
	Tag = "VOLT_ESP",
}

local function httpGet(url)
	if type(game) == "table" or type(game) == "userdata" then
		local get = game.HttpGet or game.HttpGetAsync
		if get then
			local ok, body = pcall(get, game, url)
			if ok and type(body) == "string" then
				return body
			end
		end
	end
	local req = (syn and syn.request) or (fluxus and fluxus.request) or (http and http.request) or request
	if req then
		local ok, res = pcall(req, { Url = url, Method = "GET" })
		if ok and res and (res.StatusCode == 200 or res.StatusCode == 0) and res.Body then
			return res.Body
		end
		error(string.format("HTTP %s en %s", tostring(ok and res and res.StatusCode), url), 0)
	end
	return game:GetService("HttpService"):GetAsync(url)
end

local function resolveUrl()
	if Config.Commit ~= "" then
		return string.format(
			"https://raw.githubusercontent.com/%s/%s/%s/%s",
			Config.Owner, Config.Repo, Config.Commit, Config.Path
		)
	end
	return string.format(
		"https://raw.githubusercontent.com/%s/%s/%s/%s",
		Config.Owner, Config.Repo, Config.Branch, Config.Path
	)
end

local function looksLikeHtml(body)
	local head = body:sub(1, 64):lower()
	return head:find("<!doctype", 1, true) ~= nil or head:find("<html", 1, true) ~= nil
end

local function killPrevious()
	local env = (type(getgenv) == "function" and getgenv()) or _G
	local old = env[Config.Tag]
	if old and type(old.Unload) == "function" then
		pcall(old.Unload)
		print("[" .. Config.Tag .. "] instancia anterior apagada")
	end
	local fallback = env[Config.Tag .. "_FALLBACK"]
	if fallback and type(fallback.Unload) == "function" then
		pcall(fallback.Unload)
	end
end

-- Rayfield: se intenta una vez y se deja en el entorno. Si falla, el payload
-- arma su panel mínimo; el loader no aborta por la UI.
local function ensureRayfield()
	local env = (type(getgenv) == "function" and getgenv()) or _G
	if env.Rayfield then
		return env.Rayfield
	end
	local ok, result = pcall(function()
		return loadstring(game:HttpGet("https://sirius.menu/gen2"))()
	end)
	if ok and type(result) == "table" then
		env.Rayfield = result
		return result
	end
	return nil
end

local url = resolveUrl()
local t0 = os.clock and os.clock() or 0
local okFetch, body = pcall(httpGet, url)
if not okFetch then
	return warn(string.format("[%s] descarga fallida: %s", Config.Tag, tostring(body)))
end
if type(body) ~= "string" or #body < 256 then
	return warn(string.format("[%s] respuesta vacía desde %s", Config.Tag, url))
end
if looksLikeHtml(body) then
	return warn(string.format("[%s] 404/HTML en %s — revisá Path y Branch", Config.Tag, url))
end
local fetchMs = math.floor(((os.clock and os.clock() or 0) - t0) * 1000)

local chunk, compileError = loadstring(body, "@" .. Config.Path)
if not chunk then
	return warn(string.format("[%s] error de sintaxis: %s", Config.Tag, tostring(compileError)))
end

killPrevious()

local rayfieldOk, rayfield = pcall(ensureRayfield)
if not (rayfieldOk and rayfield) then
	warn("[" .. Config.Tag .. "] Rayfield Gen2 no disponible — panel mínimo del payload")
end

local t1 = os.clock and os.clock() or 0
local ran, runtimeError = pcall(chunk)
local runMs = math.floor(((os.clock and os.clock() or 0) - t1) * 1000)
if not ran then
	return warn(string.format("[%s] error de runtime: %s", Config.Tag, tostring(runtimeError)))
end

print(string.format(
	"[%s] live — %d bytes · fetch %dms · run %dms · %s",
	Config.Tag, #body, fetchMs, runMs, url
))
