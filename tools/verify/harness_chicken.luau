--[[
	tools/verify/harness_chicken.luau — el exploit de `addChickens`.

	Lo que tiene que quedar probado, en orden de importancia:

	  1. encuentra el remote en el path EXACTO que se le pasó
	  2. manda la cantidad y el slot en el orden correcto (si los invertís, el
	     handler recibe slot=500 y cantidad=0 y te quedás sin pollos)
	  3. Stream respeta la tasa: 20 inv/s no puede volverse 200
	  4. Chunk manda UN paquete con la cantidad grande
	  5. Burst manda BurstCount paquetes y frena
	  6. el tope MaxTotal corta el loop solo
	  7. el descubrimiento por escaneo funciona si el path cambió, y NUNCA
	     agarra un remote de borrado
	  8. sin remote: error con nombre, no un índice nil
	  9. Unload deja de disparar
]]

local Stub = __STUBX__

local clock = 0
local tasks = {}
local micro = {}

function wait(_) coroutine.yield() end
task = task or {}
function task.wait(_) coroutine.yield() end
function task.spawn(fn, ...)
	table.insert(tasks, { fn = fn, args = table.pack(...) })
end
function task.defer(fn, ...) table.insert(micro, { fn = fn, args = table.pack(...) }) end
function task.delay(_, fn, ...) table.insert(micro, { fn = fn, args = table.pack(...) }) end
function task.cancel(_) end

local function drain()
	local batch = {}
	for _, j in ipairs(micro) do table.insert(batch, j) end
	table.clear(micro)
	for _, j in ipairs(tasks) do table.insert(batch, j) end
	table.clear(tasks)
	for _, j in ipairs(batch) do
		pcall(j.fn, table.unpack(j.args, 1, j.args.n))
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

local ReplicatedStorage = Services.ReplicatedStorage
local RunService = Services.RunService
local Players = Services.Players

------------------------------------------------------------------------
-- mundo: el path exacto
------------------------------------------------------------------------

local events = Stub.Instance.new("Folder")
events.Name = "events"
local remotes = Stub.Instance.new("Folder")
remotes.Name = "remotes"
remotes.Parent = events
events.Parent = ReplicatedStorage

local addChickens = Stub.newRemote("addChickens")
addChickens.Parent = remotes

local collectEggs = Stub.newRemote("collectEggs")
collectEggs.Parent = remotes
local depositEggs = Stub.newRemote("depositEggs")
depositEggs.Parent = remotes

-- un cebo: remote de borrado con "chicken" en el nombre. un escaneo ingenuo lo
-- elige y borra el inventario del usuario.
local removeChickens = Stub.newRemote("removeChickens")
removeChickens.Parent = remotes

-- también un remote de pollos con otro path, para el caso de escaneo
local otherFolder = Stub.Instance.new("Folder")
otherFolder.Name = "systems"
otherFolder.Parent = ReplicatedStorage
local spawnChickens = Stub.newRemote("spawnChickens")
spawnChickens.Parent = otherFolder

------------------------------------------------------------------------
-- 1. carga con el path exacto
------------------------------------------------------------------------

local ok, err = pcall(__PAYLOAD__)
check("chicken_loads", ok, ok and "" or tostring(err))
if not ok then
	print("DONE")
	return
end

local api = GENV.CHICKEN
check("api_present", type(api) == "table" and type(api.Start) == "function", "getgenv().CHICKEN")
check("remote_resolved", api.Remote() == addChickens,
	tostring(api.Path()))
check("remote_path_printed", api.Path() == "ReplicatedStorage.events.remotes.addChickens", api.Path())

------------------------------------------------------------------------
-- 2. argumentos en el orden correcto
------------------------------------------------------------------------

Stub.remoteLog = {}
api.Config.Amount = 7
api.Config.Slot = 3
api.FireOnce()

local first = Stub.remoteLog[1]
check("fires_remote", first ~= nil and first.remote == "addChickens", first and first.remote or "nada")
check("args_amount_first", first and first.args[1] == 7, first and tostring(first.args[1]) or "-")
check("args_slot_second", first and first.args[2] == 3, first and tostring(first.args[2]) or "-")
check("args_count_two", first and first.n == 2, first and tostring(first.n) or "-")

------------------------------------------------------------------------
-- 3. nunca toca el remote de borrado
------------------------------------------------------------------------

local touchedRemove = false
for _, entry in ipairs(Stub.remoteLog) do
	if entry.remote == "removeChickens" then touchedRemove = true end
end
check("never_fires_remove", not touchedRemove, "removeChickens intacto")

------------------------------------------------------------------------
-- 4. stream respeta la tasa
------------------------------------------------------------------------

local function frame(n, dt)
	dt = dt or 1 / 60
	for _ = 1, n do
		clock += dt
		RunService.Heartbeat:Fire(dt)
		drain()
	end
end

api.Reset()
Stub.remoteLog = {}
api.Config.Mode = "Stream"
api.Config.Amount = 1
api.Config.Rate = 20
api.Config.MaxTotal = 0
api.Start()
check("stream_active", api.State.active == true, "activo")

-- 1 segundo a 60 fps: 20 inv/s ± el frame en curso
frame(60)
local streamed = #Stub.remoteLog
local addCount = 0
for _, entry in ipairs(Stub.remoteLog) do
	if entry.remote == "addChickens" then addCount += 1 end
end
check("stream_one_second", math.abs(addCount - 20) <= 2,
	string.format("%d addChickens + %d collectEggs en 1s", addCount, streamed - addCount))

-- el acumulador no debe crecer si un frame dura 1s de golpe
Stub.remoteLog = {}
frame(1, 1.0)
local spikedAdds = 0
for _, entry in ipairs(Stub.remoteLog) do
	if entry.remote == "addChickens" then spikedAdds += 1 end
end
check("stream_no_debt_explosion", spikedAdds <= api.Config.BruteFrameCap,
	string.format("%d addChickens tras un frame de 1s (techo %d)",
		spikedAdds, api.Config.BruteFrameCap))

api.Stop()
check("stream_stops", api.State.active == false, "detenido")
local after = #Stub.remoteLog
frame(10)
check("stream_silent_after_stop", #Stub.remoteLog == after, "no dispara apagado")

------------------------------------------------------------------------
-- 5. chunk
------------------------------------------------------------------------

api.Reset()
Stub.remoteLog = {}
api.Config.Mode = "Chunk"
api.Config.ChunkSize = 500
api.Config.Slot = 0
api.Start()
frame(3)

check("chunk_single_packet", #Stub.remoteLog == 1, #Stub.remoteLog .. " paquetes")
check("chunk_carries_count", Stub.remoteLog[1] and Stub.remoteLog[1].args[1] == 500,
	Stub.remoteLog[1] and tostring(Stub.remoteLog[1].args[1]) or "-")
check("chunk_stops_itself", api.State.active == false, "se detuvo solo")

-- FireChunk directo, sin loop
Stub.remoteLog = {}
api.FireChunk()
check("chunk_manual", #Stub.remoteLog == 1 and Stub.remoteLog[1].args[1] == 500, "una llamada")

------------------------------------------------------------------------
-- 6. burst
------------------------------------------------------------------------

api.Reset()
Stub.remoteLog = {}
api.Config.Mode = "Burst"
api.Config.BurstCount = 40
api.Config.Amount = 2
api.Start()
frame(3)

check("burst_count", #Stub.remoteLog == 40, #Stub.remoteLog .. " llamadas")
check("burst_amount", Stub.remoteLog[1] and Stub.remoteLog[1].args[1] == 2, "cantidad 2")
check("burst_stops", api.State.active == false, "una sola ráfaga")

------------------------------------------------------------------------
-- 7. tope total
------------------------------------------------------------------------

api.Reset()
Stub.remoteLog = {}
api.Config.Mode = "Stream"
api.Config.Amount = 10
api.Config.Rate = 60
api.Config.MaxTotal = 50
api.Start()
frame(120)

local totalChickens = 0
for _, entry in ipairs(Stub.remoteLog) do
	if entry.remote == "addChickens" and type(entry.args[1]) == "number" then
		totalChickens += entry.args[1]
	end
end
check("max_total_capped", totalChickens >= 50 and totalChickens <= 60,
	string.format("%d pedidos con tope 50", totalChickens))
check("max_total_stops", api.State.active == false, "loop cortado por tope")

-- limpiar el tope para el resto de los tests
api.Config.MaxTotal = 0

------------------------------------------------------------------------
-- 7b. collectEggs / depositEggs
------------------------------------------------------------------------

api.Reset()
Stub.remoteLog = {}
api.Config.Mode = "Stream"
api.Config.Amount = 1
api.Config.Rate = 20
api.Config.AutoCollect = true
api.Config.CollectRate = 10
api.Config.AutoDeposit = true
api.Config.DepositRate = 5
api.Config.Order = "add-first"
api.Start()
frame(60)

local counts = {}
for _, entry in ipairs(Stub.remoteLog) do
	counts[entry.remote] = (counts[entry.remote] or 0) + 1
end
check("collect_fires", (counts.collectEggs or 0) > 0, (counts.collectEggs or 0) .. " llamadas")
check("deposit_fires", (counts.depositEggs or 0) > 0, (counts.depositEggs or 0) .. " llamadas")
check("side_rates_respected",
	math.abs((counts.collectEggs or 0) - 10) <= 2 and math.abs((counts.depositEggs or 0) - 5) <= 2,
	string.format("collect %d (esperado 10) · deposit %d (esperado 5)",
		counts.collectEggs or 0, counts.depositEggs or 0))

local zeroArg = true
for _, entry in ipairs(Stub.remoteLog) do
	if entry.remote ~= "addChickens" and entry.n ~= 0 then
		zeroArg = false
	end
end
check("side_remotes_no_args", zeroArg, "collect/deposit se llaman vacíos")

-- orden: con add-first, el primer remote de cada ciclo es addChickens
check("order_add_first", Stub.remoteLog[1].remote == "addChickens", Stub.remoteLog[1].remote)

-- toggles: apagar una fase la silencia sin matar el ciclo
api.Stop()
api.Reset()
Stub.remoteLog = {}
api.Config.AutoCollect = false
api.Config.AutoDeposit = false
api.Start()
frame(30)
local silenced = { add = 0, collect = 0, deposit = 0 }
for _, entry in ipairs(Stub.remoteLog) do
	if entry.remote == "addChickens" then
		silenced.add += 1
	elseif entry.remote == "collectEggs" then
		silenced.collect += 1
	elseif entry.remote == "depositEggs" then
		silenced.deposit += 1
	end
end
check("phase_toggles_work",
	silenced.add > 0 and silenced.collect == 0 and silenced.deposit == 0,
	string.format("add %d · collect %d · deposit %d", silenced.add, silenced.collect, silenced.deposit))
api.Stop()

-- manual: api.Collect / api.Deposit, y con collect-first el orden cambia
Stub.remoteLog = {}
local collectBefore, depositBefore = api.Counters()
api.Collect()
api.Deposit()
check("manual_side_calls", #Stub.remoteLog == 2
	and Stub.remoteLog[1].remote == "collectEggs"
	and Stub.remoteLog[2].remote == "depositEggs", #Stub.remoteLog .. " llamadas")

local collectAfter, depositAfter = api.Counters()
check("counters_track_phases",
	collectAfter == collectBefore + 1 and depositAfter == depositBefore + 1,
	string.format("collect %d→%d · deposit %d→%d",
		collectBefore, collectAfter, depositBefore, depositAfter))

Stub.remoteLog = {}
api.Config.AutoCollect = true
api.Config.AutoDeposit = true
api.Config.Order = "collect-first"
api.Config.CollectRate = 60
api.Config.DepositRate = 60
api.Config.Rate = 60
api.Start()
frame(2)
check("order_collect_first",
	Stub.remoteLog[1] ~= nil and Stub.remoteLog[1].remote ~= "addChickens",
	Stub.remoteLog[1] and Stub.remoteLog[1].remote or "nada")
api.Stop()
api.Config.Order = "add-first"
api.Config.CollectRate = 20
api.Config.DepositRate = 20
api.Config.Rate = 20

-- fases ausentes: el script sigue vivo con addChickens
local held = { collect = api.SideRemotes().collect, deposit = api.SideRemotes().deposit }
api.SideRemotes().collect = nil
api.SideRemotes().deposit = nil
api.Reset()
Stub.remoteLog = {}
api.Start()
frame(30)
local stillAdds = 0
for _, entry in ipairs(Stub.remoteLog) do
	if entry.remote == "addChickens" then stillAdds += 1 end
end
check("missing_phases_degrade", stillAdds > 0, stillAdds .. " addChickens sin las otras fases")
api.Stop()
api.SideRemotes().collect = held.collect
api.SideRemotes().deposit = held.deposit
api.Config.MaxTotal = 0

------------------------------------------------------------------------
-- 7c. modo bestia y adaptativo
------------------------------------------------------------------------

-- bestia sin rampa: la tasa efectiva tiene que acercarse a BruteRate
api.Stop()
api.Reset()
api.Config.Mode = "Stream"
api.Config.Brute = true
api.Config.BruteRamp = false
api.Config.BrutePacket = 100
api.Config.BruteRate = 300
api.Config.BruteFrameCap = 20
api.Config.Adaptive = false
api.Config.AutoCollect = false
api.Config.AutoDeposit = false
api.Config.MaxTotal = 0
Stub.remoteLog = {}
api.Start()
frame(60)

local bruteAdds = 0
for _, entry in ipairs(Stub.remoteLog) do
	if entry.remote == "addChickens" then bruteAdds += 1 end
end
check("brute_rate_high", bruteAdds >= 200, bruteAdds .. " paquetes en 1s (esperado ~300)")
check("brute_packet_size", Stub.remoteLog[1] and Stub.remoteLog[1].args[1] == 100,
	Stub.remoteLog[1] and tostring(Stub.remoteLog[1].args[1]) or "-")
api.Stop()

-- rampa: en el primer frame no se dispara a tasa máxima
api.Reset()
api.Config.BruteRamp = true
api.Config.RampSecond = 4
api.Config.BruteRate = 600
api.Config.Rate = 20
Stub.remoteLog = {}
api.Start()
frame(1)
local firstFrame = #Stub.remoteLog
frame(120)
Stub.remoteLog = {}
frame(1)
local laterFrame = #Stub.remoteLog
-- el primer frame de la rampa arranca a Rate (20/s → 0-1 paquetes) y a los 2s
-- de RampSecond=4 tiene que ir a la mitad del camino, muy por encima.
check("brute_ramp_climbs", laterFrame > math.max(firstFrame, 2),
	string.format("frame 1: %d · a los 2s: %d", firstFrame, laterFrame))
api.Stop()

-- techo por frame: ningún frame puede pasar de BruteFrameCap
api.Reset()
api.Config.BruteFrameCap = 3
api.Config.BruteRamp = false
Stub.remoteLog = {}
api.Start()
local worstFrame = 0
for _ = 1, 30 do
	Stub.remoteLog = {}
	frame(1)
	if #Stub.remoteLog > worstFrame then worstFrame = #Stub.remoteLog end
end
check("brute_frame_cap", worstFrame <= 3, worstFrame .. " máximo por frame (techo 3)")
api.Stop()

-- adaptativo: con leaderstats subiendo, el multiplicador sube
local stats = Stub.Instance.new("Folder")
stats.Name = "leaderstats"
local chickenStat = Stub.Instance.new("IntValue")
chickenStat.Name = "Chickens"
chickenStat.Value = 0
chickenStat.Parent = stats
stats.Parent = Players.LocalPlayer

api.Reset()
api.Config.Mode = "Stream"
api.Config.Brute = false
api.Config.Rate = 20
api.Config.Amount = 1
api.Config.Adaptive = true
api.Config.AdaptiveWindow = 0.1
api.Config.AdaptiveMax = 8
Stub.onRemoteFire = function(name, args)
	if name == "addChickens" then
		chickenStat.Value += args[1]
	end
end
api.Start()
frame(120)
local multiplier, confirmed = api.Multiplier()
check("adaptive_multiplier_rises", multiplier > 1,
	string.format("×%d con %d confirmados", multiplier, confirmed))
check("adaptive_confirms_units", confirmed > 0, confirmed .. " unidades medidas")
api.Stop()

-- adaptativo: servidor que ignora (clamp a 0) → no escala y avisa
chickenStat.Value = 0
Stub.onRemoteFire = nil
api.Reset()
api.Config.AdaptiveMax = 8
api.Start()
frame(120)
local flatMultiplier = api.Multiplier()
check("adaptive_refuses_to_scale", flatMultiplier == 1,
	string.format("×%d sin ganancia medible", flatMultiplier))
api.Stop()

-- sin ninguna medida: tampoco inventa
stats.Parent = nil
Stub.onRemoteFire = nil
api.Reset()
api.Start()
frame(60)
local blindMultiplier = api.Multiplier()
check("adaptive_blind_no_scale", blindMultiplier == 1,
	string.format("×%d sin leaderstats ni modelos", blindMultiplier))
api.Stop()
api.Config.Brute = false
api.Config.Adaptive = false
api.Config.AdaptiveWindow = 2
api.Config.AdaptiveMax = 16
api.Config.BruteFrameCap = 12
api.Config.AutoCollect = true
api.Config.AutoDeposit = true

------------------------------------------------------------------------
-- 8. descubrimiento por escaneo
------------------------------------------------------------------------

-- el path exacto desaparece; queda `systems.spawnChickens`
remotes.Parent = nil
api.Reset()

local found = nil
local okResolve = pcall(function()
	-- se re-ejecuta el payload: la instancia previa se apaga sola
	__PAYLOAD__()
	found = GENV.CHICKEN
end)

check("rescan_loads", okResolve, okResolve and "" or tostring(found))
check("rescan_finds_by_pattern", found and found.Remote() == spawnChickens,
	found and tostring(found.Path()) or "nil")
check("rescan_skips_remove", found and found.Remote():GetFullName():find("remove") == nil,
	found and found.Remote():GetFullName() or "nil")

if found then
	pcall(found.Unload)
end

------------------------------------------------------------------------
-- 9. sin remote: error con nombre, no un índice nil
------------------------------------------------------------------------

spawnChickens.Parent = nil
otherFolder.Parent = nil
removeChickens.Parent = nil

local okMissing, missingErr = pcall(__PAYLOAD__)
check("missing_remote_errors", not okMissing, okMissing and "no tiró error" or "ok")
check("missing_remote_names_path",
	not okMissing and tostring(missingErr):find("addChickens", 1, true) ~= nil,
	tostring(missingErr))

------------------------------------------------------------------------
-- 10. unload
------------------------------------------------------------------------

-- el remote vuelve para probar el unload de verdad
addChickens.Parent = remotes
remotes.Parent = events

GENV.CHICKEN = nil
local okBack = pcall(__PAYLOAD__)
check("reload_for_unload", okBack and type(GENV.CHICKEN) == "table", tostring(GENV.CHICKEN))

local live = GENV.CHICKEN
live.Config.Mode = "Stream"
live.Config.Rate = 60
live.Start()
frame(5)
local beforeUnload = #Stub.remoteLog
pcall(live.Unload)
frame(30)

check("unload_stops_firing", #Stub.remoteLog == beforeUnload,
	string.format("%d dispares después del unload", #Stub.remoteLog - beforeUnload))
check("unload_clears_env", GENV.CHICKEN == nil, tostring(GENV.CHICKEN))

------------------------------------------------------------------------
-- 11. loader
------------------------------------------------------------------------

-- el loader pide el payload por game:HttpGet: se lo sirve el propio test
local previousHttpGet = game_.HttpGet
game_.HttpGet = function(_, url)
	if type(url) == "string" and url:find("chicken_exploit.lua", 1, true) then
		return __PAYLOAD_SOURCE__
	end
	if type(url) == "string" and url:find("sirius.menu", 1, true) then
		return ""
	end
	return ""
end

GENV.CHICKEN = nil
local loaderOK, loaderErr = pcall(__LOADER_RUN__)
check("loader_runs", loaderOK, loaderOK and "" or tostring(loaderErr))
check("loader_boots_payload", type(GENV.CHICKEN) == "table", tostring(GENV.CHICKEN))

if type(GENV.CHICKEN) == "table" then
	Stub.remoteLog = {}
	GENV.CHICKEN.Config.Mode = "Chunk"
	GENV.CHICKEN.Config.ChunkSize = 300
	GENV.CHICKEN.FireChunk()
	check("loader_payload_fires",
		#Stub.remoteLog == 1 and Stub.remoteLog[1].args[1] == 300,
		#Stub.remoteLog .. " paquetes")
	pcall(GENV.CHICKEN.Unload)
	check("loader_unload_clean", GENV.CHICKEN == nil, tostring(GENV.CHICKEN))
end

game_.HttpGet = previousHttpGet

------------------------------------------------------------------------
-- 12. higiene
------------------------------------------------------------------------

local stray = {}
for _, message in ipairs(captured) do
	local expected = false
	for _, fragment in ipairs({ "panel mínimo", "Rayfield", "no encontré", "no existe en este juego",
		"sin ganancia medible" }) do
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
