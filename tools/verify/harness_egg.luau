--[[
	tools/verify/harness_egg.luau — generador de dinero para un juego
	client-authoritative.

	Lo que tiene que quedar probado:

	  1. encuentra el Value de dinero (leaderstats primero) y lo identifica por
	     ruta, no por suposición
	  2. escribir el Value funciona, y `AdditiveMode` suma en vez de fijar
	  3. `Enforce` reescribe cuando el server lo revierte, y se detiene solo si
	     el valor ya está en el objetivo (no escribe 60 veces por segundo)
	  4. detecta server-authoritative: escribe, el server revierte, y lo reporta
	  5. encuentra los remotes de ingreso / compra / venta, y NUNCA uno de
	     borrado (`wipeMoney`, `resetProgress`, `rebirth`)
	  6. los remotes se disparan con el argumento configurado, y RemoteFunction
	     usa InvokeServer en vez de FireServer
	  7. sin dinero y sin remotes: no muere, avisa
	  8. unload limpio
]]

local Stub = __STUBX__

local clock = 0
local tasks, micro = {}, {}

function wait(_) coroutine.yield() end
task = task or {}
function task.wait(_) coroutine.yield() end
function task.spawn(fn, ...) table.insert(tasks, { fn = fn, args = table.pack(...) }) end
function task.defer(fn, ...) table.insert(micro, { fn = fn, args = table.pack(...) }) end
function task.delay(_, fn, ...) table.insert(micro, { fn = fn, args = table.pack(...) }) end
function task.cancel(_) end

local function drain()
	local batch = {}
	for _, job in ipairs(micro) do table.insert(batch, job) end
	table.clear(micro)
	for _, job in ipairs(tasks) do table.insert(batch, job) end
	table.clear(tasks)
	for _, job in ipairs(batch) do
		pcall(job.fn, table.unpack(job.args, 1, job.args.n))
	end
end

local function check(name, ok, detail)
	print(string.format("CHECK %s %s %s", name, ok and "ok" or "fail", detail or ""))
end

local captured = {}
warn = function(...)
	local parts = {}
	for i = 1, select("#", ...) do parts[#parts + 1] = tostring(select(i, ...)) end
	table.insert(captured, table.concat(parts, " "))
end

os.clock = function() return clock end

local game_, Services = Stub.makeWorld()
Stub.installTweenService(Services)
Stub.installGlobals(game_)
_G.__GAME__ = game_

GENV = {}
function getgenv() return GENV end

loadstring = function(source)
	if source == __PAYLOAD_SOURCE__ then
		return __PAYLOAD__
	end
	error("loadstring: fuente desconocida", 0)
end

local Players = Services.Players
local ReplicatedStorage = Services.ReplicatedStorage
local RunService = Services.RunService
local localPlayer = Players.LocalPlayer

------------------------------------------------------------------------
-- mundo: un juego client-authoritative típico
------------------------------------------------------------------------

local leaderstats = Stub.Instance.new("Folder")
leaderstats.Name = "leaderstats"
leaderstats.Parent = localPlayer

local cash = Stub.Instance.new("IntValue")
cash.Name = "Cash"
cash.Value = 250
cash.Parent = leaderstats

-- un cebo: un Value de borrado con nombre de dinero
local wipe = Stub.Instance.new("IntValue")
wipe.Name = "wipeMoney"
wipe.Value = 0
wipe.Parent = localPlayer

local remotesFolder = Stub.Instance.new("Folder")
remotesFolder.Name = "remotes"
local eventsFolder = Stub.Instance.new("Folder")
eventsFolder.Name = "events"
remotesFolder.Parent = eventsFolder
eventsFolder.Parent = ReplicatedStorage

local incomeRemote = Stub.newRemote("passiveIncome")
incomeRemote.Parent = remotesFolder
local buyRemote = Stub.newRemote("buyUpgrade")
buyRemote.Parent = remotesFolder
local sellRemote = Stub.newRemote("sellEggs")
sellRemote.Parent = remotesFolder

-- cebos que jamás deben dispararse
local rebirth = Stub.newRemote("rebirthAll")
rebirth.Parent = remotesFolder
local wipeMoneyRemote = Stub.newRemote("wipeMoney")
wipeMoneyRemote.Parent = remotesFolder
local resetRemote = Stub.newRemote("resetProgress")
resetRemote.Parent = remotesFolder

local richer = Stub.newRemoteFunction("purchaseWithValue")
richer.Parent = remotesFolder

------------------------------------------------------------------------
-- fake Rayfield
------------------------------------------------------------------------

RAYFIELD = { windows = 0, tabs = 0, elements = 0 }

local function handle(props)
	local h = { value = props and (props.CurrentValue or props.CurrentOption or props.value) }
	function h:Set(v) self.value = v end
	function h:Get() return self.value end
	function h:Destroy() end
	return h
end

GENV.Rayfield = {
	CreateWindow = function(_, props)
		RAYFIELD.windows += 1
		local window = {}
		function window:CreateTab()
			RAYFIELD.tabs += 1
			local tab = {}
			for _, method in ipairs({
				"CreateToggle", "CreateSlider", "CreateDropdown", "CreateButton",
				"CreateSection", "CreateText", "CreateColorPicker", "CreateKeybind", "CreateStat",
			}) do
				tab[method] = function(_, props2)
					RAYFIELD.elements += 1
					return handle(props2)
				end
			end
			return tab
		end
		function window:Notify() RAYFIELD.notifications = (RAYFIELD.notifications or 0) + 1 end
		function window:ToggleHide() RAYFIELD.hidden = (RAYFIELD.hidden or 0) + 1 end
		function window:Unload() RAYFIELD.unloaded = true end
		return window
	end,
}

------------------------------------------------------------------------
-- 1. carga
------------------------------------------------------------------------

local ok, err = pcall(__PAYLOAD__)
check("egg_loads", ok, ok and "" or tostring(err))
if not ok then
	print("DONE")
	return
end

local api = GENV.EGG_MONEY
check("api_present", type(api) == "table" and type(api.Write) == "function", "getgenv().EGG_MONEY")

local resolved, path = api.Currency()
check("finds_currency", resolved == cash, tostring(path))
check("currency_path", path:find("leaderstats.Cash", 1, true) ~= nil, tostring(path))
check("rayfield_window", RAYFIELD.windows == 1 and RAYFIELD.tabs == 2,
	string.format("windows=%d tabs=%d", RAYFIELD.windows, RAYFIELD.tabs))

------------------------------------------------------------------------
-- 2. escritura
------------------------------------------------------------------------

api.Config.TargetMoney = 9999
api.Write()
check("write_sets_value", cash.Value == 9999, tostring(cash.Value))

api.Write(1e12)
check("write_big_value", cash.Value == 1e12, string.format("%.4g", cash.Value))

cash.Value = 10
api.Add(5e6)
check("additive_sums", cash.Value == 10 + 5e6, string.format("%.4g", cash.Value))

------------------------------------------------------------------------
-- 3. enforce
------------------------------------------------------------------------

local function frame(n, dt)
	dt = dt or 1 / 60
	for _ = 1, n do
		clock += dt
		RunService.Heartbeat:Fire(dt)
		RunService.RenderStepped:Fire(dt)
		drain()
	end
end

api.Config.TargetMoney = 5e9
api.Config.Enforce = true
api.Config.EnforceRate = 10
api.Config.AdditiveMode = false
cash.Value = 0
api.Start()
frame(30) -- 0.5s a 10/s = 5 escrituras
check("enforce_writes", cash.Value == 5e9, string.format("%.4g", cash.Value))
local writesAfterHalfSecond = api.State.writes
check("enforce_rate_limited", writesAfterHalfSecond <= 8,
	writesAfterHalfSecond .. " escrituras en 0.5s (tope ~5)")

-- el server revierte: enforce vuelve a escribir
cash.Value = 12
frame(12)
check("enforce_recovers", cash.Value == 5e9, string.format("%.4g", cash.Value))

-- ya en el objetivo: NO escribe de nuevo
local before = api.State.writes
frame(30)
check("enforce_idle_when_equal", cash.Value == 5e9 and api.State.writes == before,
	string.format("%d escrituras extra", api.State.writes - before))

api.Stop()

------------------------------------------------------------------------
-- 4. autoridad del servidor
------------------------------------------------------------------------

-- simulación server-authoritative: revertir el valor un instante después
local authoritative = true
local originalDelay = task.delay
Stub.onRemoteFire = nil
api.Write(123)

-- el checkAuthority programa un delay(1); lo corremos y revertimos antes
cash.Value = 5e9 -- el "server" pisa el valor
drain()
frame(2)
-- el chequeo compara contra el objetivo (5e9) que es lo que quedó: para probar
-- el caso negativo escribimos un objetivo distinto y dejamos el revert
-- server-authoritative: el script escribe, el "server" revierte, y el delay
-- del chequeo (que el harness corre en drain) concluye la verdad.
cash.Value = 42
api.Config.TargetMoney = 777
api.CheckAuthority()
cash.Value = 42 -- revert inmediato, como un Datastore-owned value
drain()
check("authority_detects_revert", api.Authority() == true,
	"server-authoritative: " .. tostring(api.Authority()))

-- client-authoritative: nadie revierte, el valor se queda
local currencyRef = select(1, api.Currency())
currencyRef.Value = 0
api.Config.TargetMoney = 1e9
api.CheckAuthority()
drain()
check("authority_detects_client", api.Authority() == false,
	string.format("client mantiene %.4g", currencyRef.Value))

------------------------------------------------------------------------
-- 5. remotes
------------------------------------------------------------------------

local income, buy, sell = api.Remotes()
check("finds_income_remote", income == incomeRemote, income and income.Name or "nil")
check("finds_buy_remote", buy == buyRemote, buy and buy.Name or "nil")
check("finds_sell_remote", sell == sellRemote, sell and sell.Name or "nil")
check("never_picks_reset_remote", buy ~= rebirth and buy ~= resetRemote and sell ~= wipeMoneyRemote,
	tostring(buy and buy.Name))

------------------------------------------------------------------------
-- 6. disparo
------------------------------------------------------------------------

Stub.remoteLog = {}
api.Config.SellAmount = 123456
api.Sell()
check("sell_fires", #Stub.remoteLog == 1 and Stub.remoteLog[1].remote == "sellEggs",
	#Stub.remoteLog .. " disparos")
check("sell_argument", Stub.remoteLog[1] and Stub.remoteLog[1].args[1] == 123456,
	Stub.remoteLog[1] and tostring(Stub.remoteLog[1].args[1]) or "-")

Stub.remoteLog = {}
api.Config.BuyAmount = 0
api.Buy()
check("buy_fires_zero", #Stub.remoteLog == 1 and Stub.remoteLog[1].args[1] == 0,
	Stub.remoteLog[1] and tostring(Stub.remoteLog[1].args[1]) or "-")

-- ningún remote de borrado se disparó en toda la sesión
local forbidden = 0
for _, entry in ipairs(Stub.remoteLog) do
	if entry.remote == "wipeMoney" or entry.remote == "resetProgress" or entry.remote == "rebirthAll" then
		forbidden += 1
	end
end
check("no_forbidden_remotes", forbidden == 0, forbidden .. " disparos de borrado")

-- RemoteFunction: usa InvokeServer
Stub.remoteInvokes = {}
-- el resolver elige el primer match de "sell"; se apunta a mano para probar
-- RemoteFunction, que es lo que un handler de compra con retorno usa.
api.UseRemote("sell", richer)
api.Sell()
check("remotefunction_invokes", #Stub.remoteInvokes == 1
	and Stub.remoteInvokes[1].remote == "purchaseWithValue",
	#Stub.remoteInvokes .. " InvokeServer")
api.UseRemote("sell", sell)

------------------------------------------------------------------------
-- 7. loops de los tres remotes
------------------------------------------------------------------------

api.Config.AutoIncome = true
api.Config.IncomeRate = 20
api.Config.AutoBuy = true
api.Config.BuyRate = 5
api.Config.AutoSell = true
api.Config.SellRate = 2
api.Config.Enforce = false
Stub.remoteLog = {}
api.Start()
frame(60)

local counts = {}
for _, entry in ipairs(Stub.remoteLog) do
	counts[entry.remote] = (counts[entry.remote] or 0) + 1
end
check("income_loop", (counts.passiveIncome or 0) >= 15,
	(counts.passiveIncome or 0) .. " ingreso/s")
check("buy_loop", (counts.buyUpgrade or 0) >= 3, (counts.buyUpgrade or 0) .. " compras/s")
check("sell_loop", (counts.sellEggs or 0) >= 1, (counts.sellEggs or 0) .. " ventas/s")
api.Stop()

------------------------------------------------------------------------
-- 8. sin dinero ni remotes: no muere
------------------------------------------------------------------------

api.State.active = false
pcall(api.Unload)
check("unload_clears", GENV.EGG_MONEY == nil, tostring(GENV.EGG_MONEY))

leaderstats.Parent = nil
cash.Parent = nil
wipe.Parent = nil
eventsFolder.Parent = nil

local okBare, bareErr = pcall(__PAYLOAD__)
check("bare_world_loads", okBare, okBare and "" or tostring(bareErr))
if okBare then
	local bare = GENV.EGG_MONEY
	local bareCurrency = bare.Currency()
	check("bare_no_currency", bareCurrency == nil, tostring(bareCurrency))
	check("bare_no_remote", select(2, bare.Remotes()) == nil, "sin remote de compra")

	-- escribir sin moneda devuelve false, no explota
	local wrote = bare.Write(1e9)
	check("bare_write_refuses", wrote == false, tostring(wrote))

	bare.Config.Enforce = true
	bare.Start()
	frame(10)
	check("bare_survives_loop", bare.State.active == true, "loop vivo sin dinero")
	bare.Stop()

	local stillRunning = pcall(bare.Unload)
	check("bare_unload", stillRunning and GENV.EGG_MONEY == nil, tostring(GENV.EGG_MONEY))
end

------------------------------------------------------------------------
-- 8b. loader
------------------------------------------------------------------------

local previousHttpGet = game_.HttpGet
game_.HttpGet = function(_, url)
	if type(url) == "string" and url:find("egg_money.lua", 1, true) then
		return __PAYLOAD_SOURCE__
	end
	return ""
end

leaderstats.Parent = localPlayer
cash.Parent = leaderstats
eventsFolder.Parent = ReplicatedStorage

GENV.EGG_MONEY = nil
local loaderOK, loaderErr = pcall(__LOADER_RUN__)
check("loader_runs", loaderOK, loaderOK and "" or tostring(loaderErr))
check("loader_boots_payload", type(GENV.EGG_MONEY) == "table", tostring(GENV.EGG_MONEY))

if type(GENV.EGG_MONEY) == "table" then
	GENV.EGG_MONEY.Config.TargetMoney = 424242
	GENV.EGG_MONEY.Write()
	check("loader_payload_writes", cash.Value == 424242, tostring(cash.Value))
	pcall(GENV.EGG_MONEY.Unload)
	check("loader_unload_clean", GENV.EGG_MONEY == nil, tostring(GENV.EGG_MONEY))
end

game_.HttpGet = previousHttpGet

------------------------------------------------------------------------
-- 9. higiene
------------------------------------------------------------------------

local stray = {}
for _, message in ipairs(captured) do
	local expected = false
	for _, fragment in ipairs({ "panel mínimo", "Rayfield", "no encontré",
		"server-authoritative", "createWindow", "sin dinero" }) do
		if message:find(fragment, 1, true) then
			expected = true
		end
	end
	if not expected then
		table.insert(stray, message)
	end
end
check("no_stray_warns", #stray == 0, table.concat(stray, " | "))

print("DONE")
