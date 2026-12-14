--[[
	hitbox_loader.lua — un solo loadstring: Rayfield Gen 2 + hitbox expander.

		loadstring(game:HttpGet("<URL>/roblox/hitbox_loader.lua"))()

	Mismo esqueleto que volt_esp_loader.lua: tres transportes, validación antes
	de compilar, fallback de rama y caja de error en pantalla. Un loader que
	falla en silencio es indistinguible de un script que no existe.
]]

local Config = {
	Owner = "maneulgonzalez1012-cyber",
	Repo = "vvv",
	Branch = "arena/55585de6-vvv",
	Path = "roblox/hitbox_expander.lua",
	Commit = "",
	FallbackBranch = "main",
	Tag = "HITBOX",
}

local function getgenvSafe()
	return (type(getgenv) == "function" and getgenv()) or _G
end

local function showError(message)
	warn("[" .. Config.Tag .. "] " .. message)
	print("[" .. Config.Tag .. "] " .. message)
	pcall(function()
		local Players = game:GetService("Players")
		local lp = Players.LocalPlayer
		local gui = lp and lp:FindFirstChild("PlayerGui")
		if not gui then
			return
		end
		local old = gui:FindFirstChild("HITBOX_Error")
		if old then
			old:Destroy()
		end
		local screen = Instance.new("ScreenGui")
		screen.Name = "HITBOX_Error"
		screen.ResetOnSpawn = false

		local frame = Instance.new("Frame")
		frame.Size = UDim2.fromOffset(420, 130)
		frame.Position = UDim2.fromOffset(24, 24)
		frame.BackgroundColor3 = Color3.fromRGB(24, 12, 20)
		frame.BorderSizePixel = 0
		frame.Parent = screen
		Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 8)
		local stroke = Instance.new("UIStroke", frame)
		stroke.Color = Color3.fromRGB(255, 88, 168)

		local title = Instance.new("TextLabel")
		title.BackgroundTransparency = 1
		title.Size = UDim2.new(1, -24, 0, 26)
		title.Position = UDim2.fromOffset(12, 8)
		title.Font = Enum.Font.GothamBold
		title.TextSize = 13
		title.TextColor3 = Color3.fromRGB(255, 140, 200)
		title.TextXAlignment = Enum.TextXAlignment.Left
		title.Text = "HITBOX — no cargó"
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
		body.TextColor3 = Color3.fromRGB(230, 210, 225)
		body.Text = message
		body.Parent = frame

		local close = Instance.new("TextButton")
		close.Size = UDim2.fromOffset(60, 22)
		close.Position = UDim2.new(1, -72, 1, -30)
		close.BackgroundColor3 = Color3.fromRGB(48, 24, 40)
		close.BorderSizePixel = 0
		close.Font = Enum.Font.GothamMedium
		close.TextSize = 11
		close.TextColor3 = Color3.fromRGB(255, 190, 220)
		close.Text = "cerrar"
		close.Parent = frame
		Instance.new("UICorner", close).CornerRadius = UDim.new(0, 5)
		close.Activated:Connect(function()
			screen:Destroy()
		end)

		screen.Parent = gui
		task.delay(20, function()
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
	if #body < 256 then
		return nil, string.format("respuesta de %d bytes", #body)
	end
	local head = body:sub(1, 200):lower()
	if head:find("<!doctype", 1, true) or head:find("<html", 1, true) then
		return nil, "404/HTML (rama o path inexistente)"
	end
	if not (body:find("local ", 1, true) or body:find("function", 1, true)) then
		return nil, "la respuesta no parece Lua"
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

local function transportGameHttpGet(url)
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

local function fetch(url)
	local lastError = "sin transporte disponible"
	for _, attempt in ipairs({
		{ name = "request", fn = transportRequest },
		{ name = "HttpGet", fn = transportGameHttpGet },
		{ name = "HttpService", fn = transportHttpService },
	}) do
		local raw = attempt.fn(url)
		if raw then
			local body, reason = cleanBody(raw)
			if body then
				return body, nil, attempt.name
			end
			lastError = attempt.name .. ": " .. tostring(reason)
		else
			lastError = attempt.name .. ": sin respuesta"
		end
	end
	return nil, lastError
end

local function urlFor(ref)
	return string.format(
		"https://raw.githubusercontent.com/%s/%s/%s/%s",
		Config.Owner, Config.Repo, ref, Config.Path
	)
end

local function killPrevious()
	local env = getgenvSafe()
	local old = env[Config.Tag]
	if old and type(old.Unload) == "function" then
		pcall(old.Unload)
		print("[" .. Config.Tag .. "] instancia anterior apagada")
	end
	if env[Config.Tag .. "_FALLBACK"] then
		pcall(env[Config.Tag .. "_FALLBACK"].Unload)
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

local refs = { Config.Branch }
if Config.Commit ~= "" then
	table.insert(refs, 1, Config.Commit)
else
	table.insert(refs, Config.FallbackBranch)
end

local body, lastError, via
local tried = {}
for _, ref in ipairs(refs) do
	local ok, result, reason, transport = pcall(fetch, urlFor(ref))
	if ok and result then
		body, via = result, ref .. " · " .. tostring(transport)
		break
	end
	local detail = ok and tostring(reason) or tostring(result)
	table.insert(tried, ref .. " → " .. detail)
	lastError = detail
end

if not body then
	showError(table.concat({
		"no se pudo descargar el payload.",
		"",
		"probado:",
		table.concat(tried, "\n"),
		"",
		"último error: " .. tostring(lastError),
	}, "\n"))
	return
end

local chunk, compileError = loadstring(body, "@" .. Config.Path)
if type(chunk) ~= "function" then
	showError("sintaxis inválida en el payload:\n" .. tostring(compileError))
	return
end

killPrevious()

if not ensureRayfield() then
	print("[" .. Config.Tag .. "] Rayfield Gen2 no disponible — panel mínimo del payload")
end

local ok, runtimeError = pcall(chunk)
if not ok then
	showError("error al ejecutar el payload:\n" .. tostring(runtimeError))
	return
end

print(string.format("[%s] live — %d bytes · %s", Config.Tag, #body, via))
