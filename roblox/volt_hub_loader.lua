--[[
	volt_hub_loader.lua — un solo loadstring para todo el hub.

		loadstring(game:HttpGet("<URL>/roblox/volt_hub_loader.lua"))()

	Qué hace distinto a un loader tonto:
	  · trae los módulos ANTES de ejecutar el hub y los deja en
	    _G.__MODULE_SOURCES__, así el hub no hace 8 requests encadenados ni se
	    cae si raw.githubusercontent empieza a fallar a mitad de carga.
	  · si un módulo no baja, aborta con el nombre exacto del que faltó, en vez
	    de reventar en un índice nil dentro del módulo siguiente.
	  · mismo esquema de 3 transportes + fallback de rama que los otros loaders
	    del repo. La rama de Config es la fuente de verdad; Commit la pinea.
]]

local Config = {
	Owner = "maneulgonzalez1012-cyber",
	Repo = "vvv",
	Branch = "arena/55585de6-vvv",
	Commit = "",
	FallbackBranch = "main",
	HubPath = "roblox/volt_hub.lua",
	ModuleDir = "roblox/volt/core/",
	Modules = { "util", "config", "aim", "move", "esp", "hitbox", "misc", "ui" },
	Tag = "VOLT",
}

local function getgenvSafe()
	return (type(getgenv) == "function" and getgenv()) or _G
end

local function showError(message, detail)
	warn("[" .. Config.Tag .. "] " .. message)
	print("[" .. Config.Tag .. "] " .. message)
	pcall(function()
		local Players = game:GetService("Players")
		local lp = Players.LocalPlayer
		local gui = lp and lp:FindFirstChild("PlayerGui")
		if not gui then
			return
		end
		local old = gui:FindFirstChild("VOLT_Error")
		if old then
			old:Destroy()
		end

		local screen = Instance.new("ScreenGui")
		screen.Name = "VOLT_Error"
		screen.ResetOnSpawn = false

		local frame = Instance.new("Frame")
		frame.Size = UDim2.fromOffset(460, 170)
		frame.Position = UDim2.fromOffset(24, 24)
		frame.BackgroundColor3 = Color3.fromRGB(18, 16, 26)
		frame.BorderSizePixel = 0
		frame.Parent = screen
		Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 8)
		local stroke = Instance.new("UIStroke", frame)
		stroke.Color = Color3.fromRGB(180, 140, 255)

		local title = Instance.new("TextLabel")
		title.BackgroundTransparency = 1
		title.Size = UDim2.new(1, -24, 0, 26)
		title.Position = UDim2.fromOffset(12, 8)
		title.Font = Enum.Font.GothamBold
		title.TextSize = 13
		title.TextColor3 = Color3.fromRGB(200, 180, 255)
		title.TextXAlignment = Enum.TextXAlignment.Left
		title.Text = "VOLT — no cargó"
		title.Parent = frame

		local body = Instance.new("TextLabel")
		body.BackgroundTransparency = 1
		body.Size = UDim2.new(1, -24, 1, -44)
		body.Position = UDim2.fromOffset(12, 34)
		body.Font = Enum.Font.Code
		body.TextSize = 11
		body.TextWrapped = true
		body.TextYAlignment = Enum.TextYAlignment.Top
		body.TextXAlignment = Enum.TextXAlignment.Left
		body.TextColor3 = Color3.fromRGB(230, 222, 245)
		body.Text = message .. (detail and ("\n\n" .. detail) or "")
		body.Parent = frame

		local close = Instance.new("TextButton")
		close.Size = UDim2.fromOffset(60, 22)
		close.Position = UDim2.new(1, -72, 1, -30)
		close.BackgroundColor3 = Color3.fromRGB(38, 32, 54)
		close.BorderSizePixel = 0
		close.Font = Enum.Font.GothamMedium
		close.TextSize = 11
		close.TextColor3 = Color3.fromRGB(210, 196, 255)
		close.Text = "cerrar"
		close.Parent = frame
		Instance.new("UICorner", close).CornerRadius = UDim.new(0, 5)
		close.Activated:Connect(function()
			screen:Destroy()
		end)

		screen.Parent = gui
		task.delay(30, function()
			pcall(function()
				screen:Destroy()
			end)
		end)
	end)
end

local function cleanBody(body)
	if type(body) ~= "string" then
		return nil, "respuesta no-string"
	end
	if #body < 128 then
		return nil, string.format("respuesta de %d bytes", #body)
	end
	local head = body:sub(1, 200):lower()
	if head:find("<!doctype", 1, true) or head:find("<html", 1, true) then
		return nil, "404/HTML"
	end
	return body
end

local function transportRequest(url)
	local req = (syn and syn.request) or (fluxus and fluxus.request)
		or (http and http.request) or request
	if type(req) ~= "function" then
		return nil
	end
	local ok, res = pcall(req, { Url = url, Method = "GET" })
	if ok and res and res.Body and (res.StatusCode == 200 or res.StatusCode == 0) then
		return res.Body
	end
	return nil
end

local function transportHttpGet(url)
	local get = game and (game.HttpGet or game.HttpGetAsync)
	if not get then
		return nil
	end
	local ok, body = pcall(get, game, url)
	if ok and type(body) == "string" and #body > 0 then
		return body
	end
	return nil
end

local function transportHttpService(url)
	local ok, body = pcall(function()
		return game:GetService("HttpService"):GetAsync(url)
	end)
	if ok and type(body) == "string" and #body > 0 then
		return body
	end
	return nil
end

local transports = {
	{ name = "request", fn = transportRequest },
	{ name = "HttpGet", fn = transportHttpGet },
	{ name = "HttpService", fn = transportHttpService },
}

local function fetch(url)
	local lastError = "sin transporte"
	for _, attempt in ipairs(transports) do
		local raw = attempt.fn(url)
		if raw then
			local body, reason = cleanBody(raw)
			if body then
				return body, nil, attempt.name
			end
			lastError = attempt.name .. ": " .. tostring(reason)
		end
	end
	return nil, lastError
end

local function urlFor(ref, path)
	return string.format("https://raw.githubusercontent.com/%s/%s/%s/%s",
		Config.Owner, Config.Repo, ref, path)
end

local refs = { Config.Branch }
if Config.Commit ~= "" then
	table.insert(refs, 1, Config.Commit)
	table.insert(refs, Config.FallbackBranch)
else
	table.insert(refs, Config.FallbackBranch)
end

-- trae un path probando cada ref; devuelve body, ref usada, error
local function fetchAnywhere(path)
	local firstError = nil
	for _, ref in ipairs(refs) do
		local body, reason = fetch(urlFor(ref, path))
		if body then
			return body, ref
		end
		firstError = firstError or (ref .. ": " .. tostring(reason))
	end
	return nil, nil, firstError
end

local function killPrevious()
	local env = getgenvSafe()
	local old = env[Config.Tag]
	if old and type(old.Unload) == "function" then
		pcall(old.Unload)
		print("[" .. Config.Tag .. "] instancia anterior apagada")
	end
end

local function ensureRayfield()
	local env = getgenvSafe()
	if type(env.Rayfield) == "table" and type(env.Rayfield.CreateWindow) == "function" then
		return env.Rayfield
	end
	local ok, result = pcall(function()
		return loadstring(game:HttpGet("https://sirius.menu/gen2"))()
	end)
	if ok and type(result) == "table" and type(result.CreateWindow) == "function" then
		env.Rayfield = result
		return result
	end
	return nil
end

------------------------------------------------------------------------
-- 1. módulos
------------------------------------------------------------------------

local moduleSources = {}
local fetchErrors = {}

for _, name in ipairs(Config.Modules) do
	local body, ref, reason = fetchAnywhere(Config.ModuleDir .. name .. ".lua")
	if body then
		moduleSources[name] = body
	else
		table.insert(fetchErrors, string.format("%s.lua → %s", name, tostring(reason)))
	end
end

if #fetchErrors > 0 then
	showError(
		"no se pudieron traer " .. #fetchErrors .. "/" .. #Config.Modules .. " módulos.",
		table.concat(fetchErrors, "\n")
	)
	return
end

-- el hub lee _G.__MODULE_SOURCES__: se publica antes de compilar el payload
rawset(_G, "__MODULE_SOURCES__", moduleSources)

------------------------------------------------------------------------
-- 2. hub
------------------------------------------------------------------------

local hubSource, hubRef, hubReason = fetchAnywhere(Config.HubPath)
if not hubSource then
	showError("no se pudo descargar " .. Config.HubPath, tostring(hubReason))
	return
end

local chunk, compileError = loadstring(hubSource, "@" .. Config.HubPath)
if type(chunk) ~= "function" then
	showError("sintaxis inválida en el hub:", tostring(compileError))
	return
end

killPrevious()

if not ensureRayfield() then
	print("[" .. Config.Tag .. "] Rayfield Gen2 no disponible — panel mínimo del hub")
end

local ok, runtimeError = pcall(chunk)
if not ok then
	showError("error al ejecutar el hub:", tostring(runtimeError))
	return
end

print(string.format("[%s] live — %d módulos · hub %d bytes · rama %s",
	Config.Tag, #Config.Modules, #hubSource, tostring(hubRef)))
