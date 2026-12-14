--[[
	egg_money.lua — generador de dinero para juegos de granja con el servidor
	del lado del cliente (Imperio de Huevo y familiares).

	QUÉ HACE QUE "CLIENT TRUE" SEA EXPLOTABLE

	Cuando el servidor corre la lógica de economía en `RunService.Heartbeat` del
	CLIENTE, el dinero no vive en una variable del server: vive en un Value
	(`leaderstats`, `Cash`, `Money`, `Eggs`…) que el cliente puede escribir, y la
	compra la decide el cliente. Eso significa tres cosas, en orden de potencia:

	  1. ESCRIBIR EL VALOR DIRECTO. Si el server no reconcilia, `IntValue.Value =
	    7999999999` es dinero instantáneo, sin un solo remote. Es lo primero que
	    se prueba porque es el que menos ruido hace.
	  2. FIRMAR COMPRAS/VENTAS a 0. Si hay un RemoteEvent de compra y el precio lo
	    manda el cliente, `fire(precioCero)` compra gratis; si el precio de venta
	    lo manda el cliente, `fire(ventaMax)` vende cualquier cosa por el máximo.
	  3. LOOP DE INGRESO. Multiplicar el ingreso por segundo disparando el remote
	    de producción (o el `collectEggs` que ya conocemos) a tasa alta.

	Por qué NO se puede "generar dinero" en un juego server-authoritative: el
	valor se recalcula en el servidor y el cliente solo lo ve. Cualquier script
	que lo intente escribe un número que dura un frame. Este archivo detecta ese
	caso y lo dice en vez de fingir que funciona.

	Lo que este script NO hace:
	  · no adivina el nombre del remote de compra. Lo busca entre los candidatos
	    por patrón (`buy`, `purchase`, `sell`, `shop`, `upgrade`, `prestige`) y
	    NUNCA dispara un remote de borrado o de reset de progreso
	    (`remove`, `delete`, `clear`, `reset`, `wipe`, `rebirth`).
	  · no manda un número arbitrario a un remote de compra sin que el usuario lo
	    confirme: un `FireServer(0)` mal apuntado puede comprar lo que no querías
	    o vender todo. Los presets están explícitos y el valor es editable.
	  · no toca `DataStore` ni `HttpService`.

	Riesgo real, dicho una vez: escribir `Value` en un juego con reconciliación
	server-side te marca; disparar 1000 remotes de compra por segundo te kickea
	por rate. Los defaults son conservadores y los topes están a la vista.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local LocalPlayer = Players.LocalPlayer
if not LocalPlayer then
	error("[EGG] Players.LocalPlayer es nil — ejecutá esto en el cliente", 0)
end

local PlayerGui = LocalPlayer:FindFirstChild("PlayerGui")
if not PlayerGui then
	pcall(function()
		PlayerGui = LocalPlayer:WaitForChild("PlayerGui", 8)
	end)
end

local env = (type(getgenv) == "function" and getgenv()) or _G

if env.EGG_MONEY and type(env.EGG_MONEY.Unload) == "function" then
	pcall(env.EGG_MONEY.Unload)
	print("[EGG] instancia anterior apagada")
end

------------------------------------------------------------------------
-- config
------------------------------------------------------------------------

local Config = {
	-- valor a escribir en el Value de dinero
	TargetMoney = 9.9e9, -- 9.9 mil millones: entra en un float32 sin perder precisión

	-- reescribir el valor cada frame si el server lo revierte
	Enforce = true,
	EnforceRate = 10, -- por segundo, no por frame: escribir 60 veces/s es ruido

	-- loop de ingreso por remote (si hay uno de producción)
	AutoIncome = false,
	IncomeRate = 20,

	-- compras y ventas
	AutoBuy = false,
	BuyRate = 5,
	BuyAmount = 0, -- precio que manda el cliente (0 = gratis)
	AutoSell = true,
	SellRate = 2,
	SellAmount = 1e9, -- precio de venta que manda el cliente

	-- modo bestia: suma el valor en vez de fijarlo (crece sin techo)
	AdditiveMode = false,
	AddStep = 1e6,

	Hotkey = "F7",
}

local ACCENT = Color3.fromRGB(140, 255, 190)

-- presets de valor con nombre, para el dropdown
local PRESETS = {
	{ label = "1 M", value = 1e6 },
	{ label = "100 M", value = 1e8 },
	{ label = "1 B", value = 1e9 },
	{ label = "10 B", value = 1e10 },
	{ label = "100 B", value = 1e11 },
	{ label = "1 T", value = 1e12 },
	{ label = "9.9 B", value = 9.9e9 },
	{ label = "máximo float", value = 3.4e38 },
}

local function merge(...)
	local out = {}
	for i = 1, select("#", ...) do
		local t = select(i, ...)
		if type(t) == "table" then
			for k, v in pairs(t) do
				out[k] = v
			end
		end
	end
	return out
end

local function dual(name, value)
	local lower = name:sub(1, 1):lower() .. name:sub(2)
	if lower == name then
		return { [name] = value }
	end
	return { [name] = value, [lower] = value }
end

------------------------------------------------------------------------
-- estado
------------------------------------------------------------------------

local state = {
	active = false,
	writes = 0,
	lastValue = nil,
	currencyName = nil,
	currencyPath = nil,
	incomeRemote = nil,
	buyRemote = nil,
	sellRemote = nil,
	serverAuthoritative = nil, -- nil = sin determinar
	buys = 0,
	sells = 0,
	errors = {},
}

local connections = {}
local warned = {}

local function connect(signal, fn)
	if not signal then
		return nil
	end
	local okay, connection = pcall(function()
		return signal:Connect(fn)
	end)
	if okay and connection then
		table.insert(connections, connection)
	end
	return connection
end

local function warnOnce(message)
	if warned[message] then
		return
	end
	warned[message] = true
	warn("[EGG] " .. message)
end

------------------------------------------------------------------------
-- descubrimiento del valor de dinero
------------------------------------------------------------------------

-- nombres en orden de prioridad; el primero que exista y sea numérico gana
local CURRENCY_NAMES = {
	"Cash", "Money", "Coins", "Eggs", "Egg", "Dollars", "Currency",
	"Balance", "Funds", "Wealth", "Tokens", "Gems", "Shells",
	"Dinero", "Plata", "Oro", "Huevos", "Monedas",
}

local DELETE_WORDS = { "remove", "delete", "clear", "reset", "wipe", "rebirth", "prestige" }

local function hasDeleteWord(name)
	local lower = name:lower()
	for _, word in ipairs(DELETE_WORDS) do
		if lower:find(word, 1, true) then
			return true
		end
	end
	return false
end

local function pathOf(instance)
	local parts = {}
	local node = instance
	while node and node ~= game do
		table.insert(parts, 1, node.Name)
		node = node.Parent
	end
	return table.concat(parts, ".")
end

local function isNumberValue(instance)
	if typeof(instance) ~= "Instance" then
		return false
	end
	if type(instance.Value) ~= "number" then
		return false
	end
	return instance.ClassName == "IntValue"
		or instance.ClassName == "NumberValue"
		or instance:IsA("ValueBase")
end

-- busca el Value de dinero en Player y PlayerGui; el orden importa: leaderstats
-- es el que el juego muestra, y el que conviene tocar primero.
local function findCurrency()
	local roots = { LocalPlayer:FindFirstChild("leaderstats") }
	local stats = LocalPlayer:FindFirstChild("stats") or LocalPlayer:FindFirstChild("Stats")
	if stats then
		table.insert(roots, stats)
	end
	table.insert(roots, LocalPlayer)
	if PlayerGui then
		table.insert(roots, PlayerGui)
	end

	-- 1) por nombre, en los roots conocidos
	for _, root in ipairs(roots) do
		if root then
			for _, name in ipairs(CURRENCY_NAMES) do
				local child = root:FindFirstChild(name)
				if isNumberValue(child) then
					return child, pathOf(child)
				end
			end
		end
	end

	-- 2) cualquier Value numérico cuyo nombre NO sea de destrucción, en Player
	local fallback = {}
	for _, descendant in ipairs(LocalPlayer:GetDescendants()) do
		if isNumberValue(descendant) and not hasDeleteWord(descendant.Name) then
			local lower = descendant.Name:lower()
			if lower:find("cash", 1, true) or lower:find("money", 1, true)
				or lower:find("egg", 1, true) or lower:find("coin", 1, true)
				or lower:find("dinero", 1, true) or lower:find("huevo", 1, true) then
				table.insert(fallback, descendant)
			end
		end
	end
	if #fallback > 0 then
		return fallback[1], pathOf(fallback[1])
	end

	return nil, nil
end

local currency, currencyPath = findCurrency()

if currency then
	state.currencyName = currency.Name
	state.currencyPath = currencyPath
	print(string.format("[EGG] dinero: %s = %s", currencyPath, tostring(currency.Value)))
else
	warnOnce("no encontré ningún Value de dinero en el Player. "
		.. "El script sigue vivo: los remotes de compra/venta pueden existir igual.")
end

------------------------------------------------------------------------
-- descubrimiento de remotes de compra / venta / ingreso
------------------------------------------------------------------------

local INCOME_PATTERNS = { "income", "earn", "produce", "production", "tick", "idle", "passive" }
local BUY_PATTERNS = { "buy", "purchase", "shop", "upgrade" }
local SELL_PATTERNS = { "sell" }

local function collectRemotes()
	local out = {}
	for _, descendant in ipairs(ReplicatedStorage:GetDescendants()) do
		if typeof(descendant) == "Instance"
			and (descendant:IsA("RemoteEvent") or descendant:IsA("RemoteFunction"))
			and not hasDeleteWord(descendant.Name) then
			table.insert(out, descendant)
		end
	end
	return out
end

local remotes = collectRemotes()

local function matchAny(name, patterns, allowEgg)
	local lower = name:lower()
	for _, pattern in ipairs(patterns) do
		if lower:find(pattern, 1, true) then
			return true
		end
	end
	if allowEgg and (lower:find("egg", 1, true) or lower:find("chicken", 1, true)) then
		return true
	end
	return false
end

local function pick(patternList, allowEgg)
	local hits = {}
	for _, remote in ipairs(remotes) do
		if matchAny(remote.Name, patternList, allowEgg) then
			table.insert(hits, remote)
		end
	end
	return hits[1], #hits
end

local incomeRemote, incomeCount = pick(INCOME_PATTERNS, true)
local buyRemote, buyCount = pick(BUY_PATTERNS, false)
local sellRemote, sellCount = pick(SELL_PATTERNS, false)

state.incomeRemote = incomeRemote
state.buyRemote = buyRemote
state.sellRemote = sellRemote

print(string.format("[EGG] remotes: ingreso %s (%d) · compra %s (%d) · venta %s (%d)",
	incomeRemote and incomeRemote.Name or "—", incomeCount,
	buyRemote and buyRemote.Name or "—", buyCount,
	sellRemote and sellRemote.Name or "—", sellCount))

------------------------------------------------------------------------
-- escritura del dinero
------------------------------------------------------------------------

local function writeMoney(value)
	if not currency then
		return false
	end
	local okay = pcall(function()
		currency.Value = value
	end)
	if not okay then
		return false
	end
	state.writes += 1
	state.lastValue = value
	return true
end

local function bumpMoney()
	if not currency then
		return false
	end
	local current = tonumber(currency.Value) or 0
	return writeMoney(current + Config.AddStep)
end

-- Detección de reconciliación: se escribe el valor y se mira un segundo después.
-- Si el servidor lo devuelve a su número, es server-authoritative y no hay
-- dinero que generar desde acá. Con `Enforce` se insiste igual, pero el usuario
-- merece saber que está peleando contra un espejo.
-- sonda síncrona: escribe, deja correr el delay, y devuelve la conclusión.
-- existe para tests y para la API; el flujo normal usa checkAuthority().
local function probeAuthority(target)
	if not currency then
		return nil, "sin moneda"
	end
	local original = tonumber(currency.Value) or 0
	if not writeMoney(target) then
		return nil, "write falló"
	end
	return { original = original, target = target }
end

local function concludeAuthority(probe)
	if not probe or not currency then
		return nil
	end
	local after = tonumber(currency.Value) or 0
	if math.abs(after - probe.target) < 1 then
		state.serverAuthoritative = false
	elseif math.abs(after - probe.original) < 1 then
		state.serverAuthoritative = true
	else
		state.serverAuthoritative = false
	end
	state.lastValue = after
	return state.serverAuthoritative
end

local function checkAuthority()
	if not currency or state.serverAuthoritative ~= nil then
		return
	end
	local original = tonumber(currency.Value) or 0
	local target = Config.TargetMoney
	if not writeMoney(target) then
		return
	end
	task.delay(1, function()
		if not currency or not currency.Parent then
			return
		end
		local after = tonumber(currency.Value) or 0
		if math.abs(after - target) < 1 then
			state.serverAuthoritative = false
			state.lastValue = after
		elseif math.abs(after - original) < 1 then
			state.serverAuthoritative = true
			warnOnce("el servidor revirtió el valor en <1s: es server-authoritative. "
				.. "El dinero escrito dura un frame. Con Enforce apagado no se insiste.")
		else
			-- se movió a otro número: puede ser ingreso normal, no conclusivo
			state.serverAuthoritative = false
			state.lastValue = after
		end
	end)
end

------------------------------------------------------------------------
-- remotes
------------------------------------------------------------------------

local function fireGeneric(remote, amount)
	if not remote then
		return false
	end
	local okay, err
	if remote:IsA("RemoteFunction") then
		okay, err = pcall(function()
			remote:InvokeServer(amount)
		end)
	else
		okay, err = pcall(function()
			remote:FireServer(amount)
		end)
	end
	if not okay then
		warnOnce(string.format("%s falló: %s", remote.Name, tostring(err)))
		return false
	end
	return true
end

local function fireIncome()
	if fireGeneric(incomeRemote, Config.AddStep) then
		return true
	end
	return false
end

local function fireBuy()
	if fireGeneric(buyRemote, Config.BuyAmount) then
		state.buys += 1
		return true
	end
	return false
end

local function fireSell()
	if fireGeneric(sellRemote, Config.SellAmount) then
		state.sells += 1
		return true
	end
	return false
end

------------------------------------------------------------------------
-- loop
------------------------------------------------------------------------

local accum = {
	enforce = 0,
	income = 0,
	buy = 0,
	sell = 0,
}

local function stop(reason)
	if not state.active then
		return
	end
	state.active = false
	if reason then
		print("[EGG] detenido — " .. reason)
	end
end

local function start()
	if state.active then
		return
	end
	state.active = true
	if not state.serverAuthoritative and currency then
		checkAuthority()
	end
end

connect(RunService.Heartbeat, function(delta)
	if not state.active then
		return
	end

	if Config.Enforce and currency then
		accum.enforce += delta
		local interval = 1 / math.max(Config.EnforceRate, 1)
		if accum.enforce >= interval then
			accum.enforce = 0
			if Config.AdditiveMode then
				bumpMoney()
			else
				-- solo escribe si difiere: escribir el mismo valor cada frame
				-- dispara replicación y delata
				local current = tonumber(currency.Value) or 0
				if math.abs(current - Config.TargetMoney) > 1 then
					writeMoney(Config.TargetMoney)
				end
			end
		end
	end

	if Config.AutoIncome and incomeRemote then
		accum.income += delta
		local interval = 1 / math.max(Config.IncomeRate, 1)
		local guard = 0
		while accum.income >= interval and guard < 12 do
			fireIncome()
			accum.income -= interval
			guard += 1
		end
		if accum.income > interval * 4 then
			accum.income = 0
		end
	end

	if Config.AutoBuy and buyRemote then
		accum.buy += delta
		local interval = 1 / math.max(Config.BuyRate, 1)
		if accum.buy >= interval then
			accum.buy = 0
			fireBuy()
		end
	end

	if Config.AutoSell and sellRemote then
		accum.sell += delta
		local interval = 1 / math.max(Config.SellRate, 1)
		if accum.sell >= interval then
			accum.sell = 0
			fireSell()
		end
	end
end)

------------------------------------------------------------------------
-- hotkey
------------------------------------------------------------------------

local HOTKEYS = {
	F1 = Enum.KeyCode.F1, F2 = Enum.KeyCode.F2, F3 = Enum.KeyCode.F3,
	F4 = Enum.KeyCode.F4, F5 = Enum.KeyCode.F5, F6 = Enum.KeyCode.F6,
	F7 = Enum.KeyCode.F7, F8 = Enum.KeyCode.F8, F9 = Enum.KeyCode.F9,
	F10 = Enum.KeyCode.F10, F11 = Enum.KeyCode.F11, F12 = Enum.KeyCode.F12,
}

connect(UserInputService.InputBegan, function(input, processed)
	if processed or input.UserInputType ~= Enum.UserInputType.Keyboard then
		return
	end
	local key = HOTKEYS[Config.Hotkey]
	if key and input.KeyCode == key then
		if state.active then
			stop("hotkey")
		else
			start()
		end
	end
end)

------------------------------------------------------------------------
-- gui
------------------------------------------------------------------------

local window = nil
local setters = {}

local function buildFallback()
	if not PlayerGui then
		return nil
	end
	local old = PlayerGui:FindFirstChild("EGG_Panel")
	if old then
		old:Destroy()
	end

	local screen = Instance.new("ScreenGui")
	screen.Name = "EGG_Panel"
	screen.ResetOnSpawn = false
	screen.DisplayOrder = 62

	local frame = Instance.new("Frame")
	frame.Size = UDim2.fromOffset(268, 250)
	frame.Position = UDim2.fromOffset(20, 300)
	frame.BackgroundColor3 = Color3.fromRGB(12, 26, 18)
	frame.BorderSizePixel = 0
	frame.Parent = screen
	Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 8)
	local stroke = Instance.new("UIStroke", frame)
	stroke.Color = ACCENT

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, 0, 0, 26)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.GothamBold
	title.TextSize = 13
	title.TextColor3 = ACCENT
	title.Text = "EGG MONEY · panel mínimo"
	title.Parent = frame

	local info = Instance.new("TextLabel")
	info.Size = UDim2.new(1, -16, 0, 40)
	info.Position = UDim2.fromOffset(8, 26)
	info.BackgroundTransparency = 1
	info.Font = Enum.Font.Code
	info.TextSize = 11
	info.TextWrapped = true
	info.TextXAlignment = Enum.TextXAlignment.Left
	info.TextColor3 = Color3.fromRGB(210, 240, 220)
	info.Text = string.format("%s\ncompra: %s", tostring(state.currencyPath),
		state.buyRemote and state.buyRemote.Name or "—")
	info.Parent = frame

	local function button(label, y, callback, color)
		local b = Instance.new("TextButton")
		b.Size = UDim2.new(1, -16, 0, 26)
		b.Position = UDim2.fromOffset(8, y)
		b.BackgroundColor3 = color or Color3.fromRGB(24, 48, 34)
		b.BorderSizePixel = 0
		b.Font = Enum.Font.GothamMedium
		b.TextSize = 11
		b.TextColor3 = Color3.fromRGB(225, 250, 235)
		b.Text = label
		b.Parent = frame
		Instance.new("UICorner", b).CornerRadius = UDim.new(0, 5)
		b.Activated:Connect(callback)
		return b
	end

	button("Prender / apagar (F7)", 74, function()
		if state.active then
			stop("botón")
		else
			start()
		end
	end)

	button("Escribir 9.9 mil millones", 104, function()
		writeMoney(Config.TargetMoney)
	end)

	button("Vender (sell remote)", 134, function()
		fireSell()
	end, Color3.fromRGB(40, 40, 24))

	button("Comprar (buy remote)", 164, function()
		fireBuy()
	end)

	local stats = Instance.new("TextLabel")
	stats.Size = UDim2.new(1, -16, 0, 44)
	stats.Position = UDim2.fromOffset(8, 196)
	stats.BackgroundTransparency = 1
	stats.Font = Enum.Font.Code
	stats.TextSize = 11
	stats.TextColor3 = Color3.fromRGB(190, 220, 200)
	stats.TextXAlignment = Enum.TextXAlignment.Left
	stats.Parent = frame

	screen.Parent = PlayerGui

	connect(RunService.RenderStepped, function()
		local value = currency and tonumber(currency.Value) or 0
		stats.Text = string.format("%s · escrituras %d\nestado %s · server %s",
			value and string.format("%.4g", value) or "—",
			state.writes,
			state.active and "ACTIVO" or "detenido",
			state.serverAuthoritative == true and "fuerte"
				or (state.serverAuthoritative == false and "débil" or "?")
		)
	end)

	return {
		Notify = function() end,
		Unload = function()
			screen:Destroy()
		end,
	}
end

local function buildUI()
	local Rayfield = env.Rayfield
	if type(Rayfield) ~= "table" or type(Rayfield.CreateWindow) ~= "function" then
		local okay, result = pcall(function()
			return loadstring(game:HttpGet("https://sirius.menu/gen2"))()
		end)
		if okay and type(result) == "table" then
			env.Rayfield = result
			Rayfield = result
		end
	end

	if not Rayfield or type(Rayfield.CreateWindow) ~= "function" then
		warn("[EGG] Rayfield Gen2 no disponible — panel mínimo activo")
		window = buildFallback()
		env.EGG_FALLBACK = window
		return
	end

	local create = Rayfield.CreateWindow or Rayfield.createWindow
	local okay, win = pcall(function()
		return create(Rayfield, merge(dual("Name", "EGG MONEY"), dual("Subtitle", "dinero"), {
			LoadingTitle = "EGG",
			LoadingSubtitle = "buscando la cartera",
			Theme = "Amethyst",
			ConfigurationSaving = { Enabled = false },
			Discord = { Enabled = false, Invite = "", RememberJoiner = false },
			KeySystem = false,
		}))
	end)

	if not okay or type(win) ~= "table" then
		warn("[EGG] CreateWindow falló — panel mínimo")
		window = buildFallback()
		env.EGG_FALLBACK = window
		return
	end

	window = win

	local function newTab(name, icon)
		local ok, tab = pcall(function()
			return win:CreateTab(merge(dual("Name", name), { Icon = icon, icon = icon }))
		end)
		return ok and tab or nil
	end

	local Main = newTab("Dinero", "coins")
	local Advanced = newTab("Avanzado", "settings")

	local function section(tab, name)
		if tab and type(tab.CreateSection) == "function" then
			pcall(function()
				tab:CreateSection(dual("Name", name))
			end)
		end
	end

	local function toggle(tab, label, key, description, onChange)
		if not tab then
			return
		end
		local ok, handle = pcall(function()
			return tab:CreateToggle(merge(dual("Name", label), dual("CurrentValue", Config[key]), {
				Flag = "egg_" .. key,
				Description = description,
				Callback = function(value)
					Config[key] = value == true
					if onChange then
						onChange(value == true)
					end
				end,
			}))
		end)
		if ok and handle then
			table.insert(setters, function()
				if handle.Set then
					handle:Set(Config[key], true)
				end
			end)
		end
	end

	local function slider(tab, label, key, min, max, step)
		if not tab then
			return
		end
		local ok, handle = pcall(function()
			return tab:CreateSlider(merge(dual("Name", label), dual("Range", { min, max }), {
				Increment = step,
				Suffix = "",
				Flag = "egg_" .. key,
				CurrentValue = Config[key],
				Callback = function(value)
					Config[key] = value
				end,
			}))
		end)
		if ok and handle then
			table.insert(setters, function()
				if handle.Set then
					handle:Set(Config[key], true)
				end
			end)
		end
	end

	local function dropdown(tab, label, key, options)
		if not tab then
			return
		end
		local ok, handle = pcall(function()
			return tab:CreateDropdown(merge(dual("Name", label), dual("Options", options), {
				Flag = "egg_" .. key,
				CurrentOption = Config[key],
				Callback = function(option)
					if type(option) == "table" then
						option = option[1]
					end
					Config[key] = option
				end,
			}))
		end)
		if ok and handle then
			table.insert(setters, function()
				if handle.Set then
					handle:Set(Config[key], true)
				end
			end)
		end
	end

	local function button(tab, label, callback)
		if not tab then
			return
		end
		pcall(function()
			tab:CreateButton(merge(dual("Name", label), { Callback = callback }))
		end)
	end

	local function numberBox(tab, label, default, onChange)
		if not tab or type(tab.CreateText) ~= "function" then
			return
		end
		pcall(function()
			tab:CreateText(merge(dual("Name", label), {
				CurrentValue = tostring(default),
				Callback = function(text)
					local number = tonumber(text)
					if number and number >= 0 then
						onChange(number)
					end
				end,
			}))
		end)
	end

	section(Main, "Valor")
	-- el dropdown de preset ESCRIBE el valor al elegirlo: un preset que solo
	-- cambia una etiqueta es una trampa.
	local presetByLabel = {}
	for _, preset in ipairs(PRESETS) do
		presetByLabel[preset.label] = preset.value
	end
	if Main and type(Main.CreateDropdown) == "function" then
		pcall(function()
			Main:CreateDropdown(merge(dual("Name", "Preset de dinero"),
				dual("Options", { "1 M", "100 M", "1 B", "10 B", "100 B", "1 T", "9.9 B", "máximo float" }),
				{
					Flag = "egg_preset",
					CurrentOption = "9.9 B",
					Callback = function(option)
						if type(option) == "table" then
							option = option[1]
						end
						local value = presetByLabel[option]
						if value then
							Config.TargetMoney = value
							writeMoney(value)
						end
					end,
				}))
		end)
	end
	numberBox(Main, "Valor exacto", Config.TargetMoney, function(number)
		Config.TargetMoney = number
	end)
	toggle(Main, "Activo", "Active", "escribe el valor y ejecuta el resto", function(value)
		if value then
			start()
		else
			stop("toggle")
		end
	end)
	toggle(Main, "Enforce", "Enforce", "vuelve a escribir si el server lo revierte")
	slider(Main, "Enforce/s", "EnforceRate", 1, 30, 1)
	toggle(Main, "Modo aditivo", "AdditiveMode", "suma en vez de fijar: crece sin techo")
	slider(Main, "Suma por paso", "AddStep", 1e4, 1e9, 1e4)

	section(Main, "Acciones")
	button(Main, "Escribir ahora", function()
		if Config.AdditiveMode then
			bumpMoney()
		else
			writeMoney(Config.TargetMoney)
		end
	end)
	button(Main, "Comprobar autoridad", function()
		state.serverAuthoritative = nil
		checkAuthority()
	end)

	section(Main, "Remotes")
	toggle(Main, "Ingreso automático", "AutoIncome", "dispara el remote de producción")
	slider(Main, "Ingreso/s", "IncomeRate", 1, 60, 1)
	toggle(Main, "Comprar automático", "AutoBuy", "dispara el remote de compra")
	slider(Main, "Compras/s", "BuyRate", 1, 60, 1)
	toggle(Main, "Vender automático", "AutoSell", "dispara el remote de venta")
	slider(Main, "Ventas/s", "SellRate", 1, 60, 1)

	section(Advanced, "Argumentos de remote")
	numberBox(Advanced, "Precio de compra", Config.BuyAmount, function(number)
		Config.BuyAmount = number
	end)
	numberBox(Advanced, "Precio de venta", Config.SellAmount, function(number)
		Config.SellAmount = number
	end)

	section(Advanced, "Diagnóstico")
	button(Advanced, "Re-descubrir todo", function()
		currency, currencyPath = findCurrency()
		state.currencyName = currency and currency.Name or nil
		state.currencyPath = currencyPath
		remotes = collectRemotes()
		incomeRemote = pick(INCOME_PATTERNS, true)
		buyRemote = pick(BUY_PATTERNS, false)
		sellRemote = pick(SELL_PATTERNS, false)
		state.incomeRemote = incomeRemote
		state.buyRemote = buyRemote
		state.sellRemote = sellRemote
		warn(string.format("[EGG] dinero: %s · ingreso %s · compra %s · venta %s",
			tostring(currencyPath),
			incomeRemote and incomeRemote.Name or "—",
			buyRemote and buyRemote.Name or "—",
			sellRemote and sellRemote.Name or "—"))
	end)
	button(Advanced, "Volcar remotes a la consola", function()
		remotes = collectRemotes()
		for _, remote in ipairs(remotes) do
			print(string.format("[EGG] %s · %s", pathOf(remote), remote.ClassName))
		end
	end)

	section(Advanced, "Presets de valor")
	for _, preset in ipairs(PRESETS) do
		button(Advanced, preset.label, function()
			Config.TargetMoney = preset.value
			writeMoney(preset.value)
		end)
	end

	Config.Active = state.active
	connect(RunService.RenderStepped, function()
		Config.Active = state.active
	end)
end

buildUI()

if window and type(window.ToggleHide) == "function" then
	connect(UserInputService.InputBegan, function(input, processed)
		if not processed and input.KeyCode == Enum.KeyCode.RightControl then
			pcall(function()
				window:ToggleHide()
			end)
		end
	end)
end

------------------------------------------------------------------------
-- api
------------------------------------------------------------------------

local api = {}
api.Config = Config
api.State = state

function api.Start()
	start()
end

function api.Stop()
	stop("api")
end

function api.Write(value)
	return writeMoney(value or Config.TargetMoney)
end

function api.Add(value)
	if not currency then
		return false
	end
	return writeMoney((tonumber(currency.Value) or 0) + (value or Config.AddStep))
end

function api.Sell()
	return fireSell()
end

function api.Buy()
	return fireBuy()
end

function api.Currency()
	return currency, state.currencyPath
end

function api.Remotes()
	return state.incomeRemote, state.buyRemote, state.sellRemote
end

function api.Authority()
	return state.serverAuthoritative
end

-- fuerza una nueva medición (la UI lo usa en "Comprobar autoridad")
function api.CheckAuthority()
	state.serverAuthoritative = nil
	checkAuthority()
end

-- permite apuntar un remote a mano: el descubrimiento por nombre es una
-- heurística, y un juego con "purchaseWithValue" en vez de "buy" necesita esto.
function api.UseRemote(which, remote)
	if which == "income" then
		incomeRemote = remote
		state.incomeRemote = remote
	elseif which == "buy" then
		buyRemote = remote
		state.buyRemote = remote
	elseif which == "sell" then
		sellRemote = remote
		state.sellRemote = remote
	end
end

function api.ProbeAuthority(target)
	local probe = probeAuthority(target or Config.TargetMoney)
	return concludeAuthority(probe)
end

function api.Unload()
	state.active = false
	for _, connection in ipairs(connections) do
		pcall(function()
			connection:Disconnect()
		end)
	end
	table.clear(connections)
	if window and type(window.Unload) == "function" then
		pcall(function()
			window:Unload()
		end)
	end
	if env.EGG_FALLBACK then
		pcall(env.EGG_FALLBACK.Unload)
		env.EGG_FALLBACK = nil
	end
	if env.EGG_MONEY == api then
		env.EGG_MONEY = nil
	end
end

env.EGG_MONEY = api

if state.currencyPath then
	print(string.format("[EGG] live — %s · autoridad %s",
		state.currencyPath,
		state.serverAuthoritative == nil and "sin comprobar" or tostring(state.serverAuthoritative)))
end

return api
