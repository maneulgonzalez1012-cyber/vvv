-- CDT TUNER | Car Dealership Tycoon — torque, velocidad punta, aceleracion,
-- freno y marcha de activacion (Rayfield Gen2).
--
-- Estructura investigada en scripts publicados del juego (2021-2026):
--   1) Modulo por carro: workspace.Cars/<carro>.StatsModule (ModuleScript) que
--      devuelve una tabla con: GearSpeeds[marcha], GearAccels[marcha],
--      GearTorques[marcha], BrakePower, TurnSpeed, ShiftTime, StartTime.
--      Las marchas van 1..N; la clave -1 es la reversa (velocidad negativa).
--      Fuente: script "ModCar" (2022, requiere StatsModule) y scripts
--      GearSpeeds/GearAccels via getgc (2025-2026).
--   2) Version antigua: workspace["<Nombre>'s car"].Stats con ValueObjects
--      (Owner, MaxSpeed, Torque, TurnSpeed, TurmRadius).
--   3) Fallback: escaneo getgc(true) de tablas que contienen GearSpeeds.
-- Los valores por defecto (999/50/5000/6000) salen de esos scripts reales.
-- Nada se inventa: lo que no encuentre lo reporta el boton Diagnostico.
--
-- Loadstring:
-- loadstring(game:HttpGet("https://raw.githubusercontent.com/maneulgonzalez1012-cyber/vvv/arena/13c29f42-vvv/roblox/cdt_tuner.lua"))()

local Players = game:GetService("Players")
local LocalPlayer = Players.LocalPlayer

-- Config: todo valor dependiente del juego vive aqui.
local CONFIG = {
	VELOCIDAD_PUNTA = 999,   -- GearSpeeds por marcha (default de scripts publicados)
	TORQUE = 5000,           -- GearTorques por marcha (script ModCar 2022)
	ACELERACION = 50,        -- GearAccels por marcha (scripts 2025-2026)
	FRENO = 6000,            -- BrakePower (script ModCar 2022)
	MARCHA_ACTIVA = 1,       -- desde esta marcha (1..N) se aplican los cambios
	INCLUIR_REVERSA = false, -- tambien la clave -1 (reversa)
	REAPLICAR_CADA = 2,      -- segundos: el juego puede sobreescribir los valores
}

local LastMsg = "Tuner apagado"
local Originales = {} -- { {container, campo, k, v}, ... } para Restaurar

-- ============================================================
-- Utilidades
-- ============================================================

local function SafeGet(t, k)
	local ok, v = pcall(function()
		return t[k]
	end)
	if ok then
		return v
	end
	return nil
end

local function GuardarOriginal(container, campo, k, v)
	for _, r in ipairs(Originales) do
		if r.container == container and r.campo == campo and r.k == k then
			return
		end
	end
	table.insert(Originales, { container = container, campo = campo, k = k, v = v })
end

local function RestaurarTodo()
	local n = 0
	for _, r in ipairs(Originales) do
		local ok = pcall(function()
			if r.k == nil then
				r.container[r.campo] = r.v
			else
				local t = r.container[r.campo]
				if type(t) == "table" then
					t[r.k] = r.v
				end
			end
		end)
		if ok then
			n = n + 1
		end
	end
	table.clear(Originales)
	return n
end

-- ============================================================
-- Buscar el carro del jugador (patrones documentados + genericos)
-- ============================================================

local function ModeloConEstructura(desde)
	-- Sube por ancestros hasta encontrar un modelo con marcadores conocidos:
	-- StatsModule, Stats o ChassisMain.
	local m = desde
	while m and m ~= workspace do
		if m:IsA("Model") then
			if m:FindFirstChild("StatsModule") or m:FindFirstChild("Stats") or m:FindFirstChild("ChassisMain") then
				return m
			end
		end
		m = m.Parent
	end
	return nil
end

local function OwnerCoincide(stats)
	local owner = stats:FindFirstChild("Owner")
	if not owner or not owner:IsA("ValueBase") then
		return false
	end
	local v = owner.Value
	return v == LocalPlayer.Name or v == LocalPlayer
end

local function BuscarEnContenedor(contenedor)
	if not contenedor then
		return nil
	end
	for _, m in ipairs(contenedor:GetChildren()) do
		if m:IsA("Model") then
			local stats = m:FindFirstChild("Stats")
			if stats and OwnerCoincide(stats) then
				return m
			end
			if m:FindFirstChild("StatsModule") and stats then
				return m
			end
		end
	end
	return nil
end

local function FindCarModel()
	-- 1) El personaje esta sentado: subimos desde el asiento.
	local char = LocalPlayer.Character
	if char then
		local hum = char:FindFirstChildOfClass("Humanoid")
		local seat = hum and hum.SeatPart
		if seat then
			local m = ModeloConEstructura(seat)
			if m then
				return m, "asiento"
			end
			m = seat:FindFirstAncestorWhichIsA("Model")
			if m and m ~= workspace then
				return m, "asiento(modelo)"
			end
		end
	end
	-- 2) Patron documentado 2021: workspace["<Nombre>'s car"].
	local m = workspace:FindFirstChild(LocalPlayer.Name .. "'s car")
	if m and m:IsA("Model") then
		return m, "nombre's car"
	end
	-- 3) Patron documentado 2022: workspace.Cars con Stats.Owner.
	local cars = workspace:FindFirstChild("Cars")
	if cars then
		m = BuscarEnContenedor(cars)
		if m then
			return m, "Cars/Owner"
		end
	end
	-- 4) Genericos: hijos directos de workspace.
	m = BuscarEnContenedor(workspace)
	if m then
		return m, "workspace/Owner"
	end
	return nil, nil
end

-- ============================================================
-- Obtener la estructura de potencia del carro
-- ============================================================

local function GetChassis(car)
	-- A) StatsModule via require (patrón 2022): la tabla que usa el juego.
	local sm = car:FindFirstChild("StatsModule")
	if sm and sm:IsA("ModuleScript") then
		local ok, res = pcall(function()
			return require(sm)
		end)
		if ok and type(res) == "table" and SafeGet(res, "GearSpeeds") ~= nil then
			return res, "StatsModule(require)"
		end
	end
	-- B) getgc: tablas con GearSpeeds (scripts 2025-2026). Solo si existe.
	if type(getgc) == "function" then
		local ok, list = pcall(getgc, true)
		if ok and type(list) == "table" then
			local encontradas = {}
			for _, v in pairs(list) do
				if type(v) == "table" and rawget(v, "GearSpeeds") ~= nil then
					table.insert(encontradas, v)
				end
			end
			if #encontradas == 1 then
				return encontradas[1], "getgc(1 tabla)"
			elseif #encontradas > 1 then
				return encontradas, "getgc(" .. #encontradas .. " tablas)"
			end
		end
	end
	-- C) Version antigua: Stats con ValueObjects (patrón 2021).
	local stats = car:FindFirstChild("Stats")
	if stats and stats:FindFirstChild("MaxSpeed") and stats:FindFirstChild("Torque") then
		return stats, "Stats(ValueObjects)"
	end
	return nil, nil
end

-- ============================================================
-- Aplicar valores
-- ============================================================

-- Aplica value a las claves de marcha de tbl: >= MARCHA_ACTIVA (y >= 1),
-- mas la reversa (-1) si INCLUIR_REVERSA. Guarda el original la primera vez.
local function ApplyPerGear(container, campo, tbl, value, negate)
	if type(tbl) ~= "table" then
		return 0
	end
	local n = 0
	local ok = pcall(function()
		for k, v in pairs(tbl) do
			if type(k) == "number" then
				local aplicar = false
				if k >= 1 and k >= CONFIG.MARCHA_ACTIVA then
					aplicar = true
				elseif CONFIG.INCLUIR_REVERSA and k == -1 then
					aplicar = true
				end
				if aplicar then
					GuardarOriginal(container, campo, k, v)
					if negate then
						tbl[k] = -value
					else
						tbl[k] = value
					end
					n = n + 1
				end
			end
		end
	end)
	if not ok then
		return 0
	end
	return n
end

local function ApplyBrake(container, chassis)
	local bp = SafeGet(chassis, "BrakePower")
	if type(bp) == "number" then
		GuardarOriginal(container, "BrakePower", nil, bp)
		local ok = pcall(function()
			chassis.BrakePower = CONFIG.FRENO
		end)
		return ok
	elseif type(bp) == "table" then
		return ApplyPerGear(container, "BrakePower", bp, CONFIG.FRENO, false) > 0
	end
	return false
end

local function ApplyValues(stats)
	local n = 0
	local function set(nombre, valor)
		local v = stats:FindFirstChild(nombre)
		if v and v:IsA("ValueBase") then
			GuardarOriginal(v, "Value", nil, v.Value)
			local ok = pcall(function()
				v.Value = valor
			end)
			if ok then
				n = n + 1
			end
		end
	end
	set("MaxSpeed", CONFIG.VELOCIDAD_PUNTA)
	set("Torque", CONFIG.TORQUE)
	set("BrakePower", CONFIG.FRENO)
	set("Brake", CONFIG.FRENO)
	return n
end

-- Devuelve un mensaje con lo aplicado. Nunca lanza error hacia el loop.
local function ApplyOnce()
	local car, origen = FindCarModel()
	if not car then
		return "Sin carro: spawna tu carro o subete a el"
	end
	local chassis, estrategia = GetChassis(car)
	if not chassis then
		return "Carro '" .. car.Name .. "' sin estructura reconocida. Pulsa Diagnostico."
	end

	if estrategia == "Stats(ValueObjects)" then
		local n = ApplyValues(chassis)
		return string.format("Values (%s): %d campos. Sin marchas en esta estructura.", estrategia, n)
	end

	local list = chassis
	local cuantas = 1
	if type(chassis) == "table" and SafeGet(chassis, "GearSpeeds") == nil then
		-- lista de tablas (getgc multiples)
		list = chassis
		cuantas = #chassis
	end

	local totalSpeed, totalAccel, totalTorque, brakeOK = 0, 0, 0, false
	local partes = {}
	for i = 1, cuantas do
		local t = (cuantas == 1) and list or list[i]
		if type(t) == "table" then
			totalSpeed = totalSpeed + ApplyPerGear(t, "GearSpeeds", SafeGet(t, "GearSpeeds"), CONFIG.VELOCIDAD_PUNTA, true)
			totalAccel = totalAccel + ApplyPerGear(t, "GearAccels", SafeGet(t, "GearAccels"), CONFIG.ACELERACION, false)
			totalTorque = totalTorque + ApplyPerGear(t, "GearTorques", SafeGet(t, "GearTorques"), CONFIG.TORQUE, false)
			if ApplyBrake(t, t) then
				brakeOK = true
			end
		end
	end

	if totalSpeed == 0 and totalAccel == 0 and totalTorque == 0 and not brakeOK then
		return "Carro '" .. car.Name .. "' (" .. estrategia .. "): 0 campos. Pulsa Diagnostico."
	end

	local marcha = CONFIG.MARCHA_ACTIVA
	local rev = CONFIG.INCLUIR_REVERSA and " + reversa" or ""
	local msg = string.format(
		"OK %s | marcha %d%s | vel:%d tor:%d ace:%d freno:%s%s",
		estrategia,
		marcha,
		rev,
		totalSpeed,
		totalTorque,
		totalAccel,
		brakeOK and "si" or "no",
		cuantas > 1 and (" | " .. cuantas .. " tablas getgc") or ""
	)
	return msg
end

-- ============================================================
-- Diagnostico: imprime la estructura real encontrada
-- ============================================================

local function Diagnosticar()
	local lines = {}
	local car, origen = FindCarModel()
	if not car then
		table.insert(lines, "NO se encontro carro. Patrones probados:")
		table.insert(lines, "  asiento del personaje, '" .. LocalPlayer.Name .. "'s car', workspace.Cars, hijos de workspace.")
		table.insert(lines, "Subete o spawna tu carro y vuelve a pulsar.")
	else
		table.insert(lines, "Carro: " .. car:GetFullName() .. " (via " .. tostring(origen) .. ")")
		table.insert(lines, "Hijos directos:")
		for _, c in ipairs(car:GetChildren()) do
			table.insert(lines, "  " .. c.ClassName .. " " .. c.Name)
		end
		local chassis, estrategia = GetChassis(car)
		if not chassis then
			table.insert(lines, "Sin StatsModule/Stats/GearSpeeds. Pega esta salida para ajustar.")
		elseif estrategia == "Stats(ValueObjects)" then
			table.insert(lines, "Estrategia: " .. estrategia)
			for _, c in ipairs(chassis:GetChildren()) do
				local extra = ""
				if c:IsA("ValueBase") then
					extra = " = " .. tostring(c.Value)
				end
				table.insert(lines, "  " .. c.ClassName .. " " .. c.Name .. extra)
			end
			table.insert(lines, "Sin tabla de marchas: marcha activa no aplica en esta estructura.")
		else
			local lista = (type(chassis) == "table" and SafeGet(chassis, "GearSpeeds") == nil) and chassis or { chassis }
			for i, t in ipairs(lista) do
				table.insert(lines, "Estrategia: " .. estrategia .. (i > 1 and (" #" .. i) or ""))
				-- Volcado COMPLETO de la tabla: todas las claves, no solo las conocidas,
				-- para ver tambien mejoras (engine/turbo/brake) u otros campos nuevos.
				local claves = {}
				local omitidas = 0
				local okDump = pcall(function()
					for k, v in pairs(t) do
						if type(v) == "function" then
							omitidas = omitidas + 1
						elseif type(v) == "table" then
							local partes = {}
							for kk, vv in pairs(v) do
								table.insert(partes, tostring(kk) .. "=" .. tostring(vv))
							end
							table.sort(partes)
							table.insert(claves, tostring(k) .. "={" .. table.concat(partes, ", ") .. "}")
						else
							table.insert(claves, tostring(k) .. "=" .. tostring(v))
						end
					end
				end)
				if not okDump then
					table.insert(lines, "  (no se pudo volcar la tabla)")
				end
				table.sort(claves)
				local tope = #claves
				if tope > 60 then
					tope = 60
				end
				for j = 1, tope do
					table.insert(lines, "  " .. claves[j])
				end
				if #claves > tope then
					table.insert(lines, "  ... +" .. (#claves - tope) .. " claves mas")
				end
				if omitidas > 0 then
					table.insert(lines, "  (" .. omitidas .. " funciones omitidas)")
				end
			end
		end
	end
	if type(getgc) == "function" then
		local ok, list = pcall(getgc, true)
		if ok and type(list) == "table" then
			local n = 0
			for _, v in pairs(list) do
				if type(v) == "table" and rawget(v, "GearSpeeds") ~= nil then
					n = n + 1
				end
			end
			table.insert(lines, "getgc tablas con GearSpeeds: " .. n)
		end
	else
		table.insert(lines, "getgc no disponible en este executor (estrategia B desactivada).")
	end
	local texto = table.concat(lines, "\n")
	print("[CDT DIAG]\n" .. texto)
	return texto
end

-- ============================================================
-- Explorar remotes: mapa completo de canales cliente->servidor.
-- Remotes documentados en scripts publicados de CDT (2022-2026):
--   ReplicatedStorage.Remotes.Seat      -> FireServer(asiento)
--   ReplicatedStorage.Remotes.Spawn     -> FireServer(nombreAuto)
--   <carro>.ChassisMain.Flip            -> FireServer()
--   <carro>.ChassisMain.Lights          -> FireServer(bool, bool)
--   ReplicatedStorage.Remotes.Collectibles.TryToCollect -> FireServer(objeto)
-- Ninguno de ellos controla torque/velocidad/freno: la potencia va por
-- StatsModule/GearSpeeds (lo que ya maneja el tuner). Este volcado sirve
-- para ver si la version actual del juego agrego remotes nuevos
-- (upgrade, tune, drive...) y confirmarlo en vivo, sin disparar ninguno.
-- ============================================================

local function ExplorarRemotes()
	local lines = {}
	local rs = game:GetService("ReplicatedStorage")
	local pref = "ReplicatedStorage."
	local kw = {
		"seat", "spawn", "flip", "light", "drive", "throttle", "gear", "shift",
		"speed", "torque", "engine", "brake", "turbo", "upgrade", "tune",
		"stats", "control", "velocity", "jump", "race",
	}
	-- Keywords de logica de carro/potencia para candidatos a modulo.
	local kwMod = {
		"stats", "chassis", "vehicle", "gear", "engine", "upgrade", "tune",
		"brake", "turbo", "drive", "handling", "motor",
	}
	local function contiene(nombre, lista)
		local low = string.lower(nombre)
		for _, k in ipairs(lista) do
			if string.find(low, k, 1, true) then
				return k
			end
		end
		return nil
	end
	local function marcar(nombre)
		local k = contiene(nombre, kw)
		if k then
			return "   <-- coincide: " .. k
		end
		return ""
	end
	-- El juego esta reconstruido en roblox-ts: node_modules/@rbxts inundan todo.
	local function esRuido(path)
		return string.find(path, "node_modules", 1, true) ~= nil
			or string.find(path, ".include.", 1, true) ~= nil
			or string.find(path, "polyfill", 1, true) ~= nil
			or string.find(path, "@rbxts", 1, true) ~= nil
	end

	-- 1) Carpeta Remotes (la documentada).
	local remotes = rs:FindFirstChild("Remotes")
	local nombresRemotes = {}
	if remotes then
		table.insert(lines, "== ReplicatedStorage.Remotes ==")
		local n = 0
		for _, c in ipairs(remotes:GetDescendants()) do
			if c:IsA("RemoteEvent") or c:IsA("RemoteFunction") then
				n = n + 1
				table.insert(nombresRemotes, c.Name)
				table.insert(lines, "  " .. c.ClassName .. " " .. c.Name .. marcar(c.Name))
			end
		end
		if n == 0 then
			table.insert(lines, "  (vacia)")
			table.insert(nombresRemotes, "(vacia)")
		end
	else
		table.insert(lines, "== ReplicatedStorage.Remotes: no existe en esta version ==")
		table.insert(nombresRemotes, "(no existe)")
	end

	-- 2) Otros remotes fuera de esa carpeta (aqui estarian Knit/tsluau si los hay).
	table.insert(lines, "== Otros remotes en ReplicatedStorage ==")
	local n2 = 0
	local otrosMatch = {}
	local ok2 = pcall(function()
		for _, c in ipairs(rs:GetDescendants()) do
			if (c:IsA("RemoteEvent") or c:IsA("RemoteFunction")) and (not remotes or not c:IsDescendantOf(remotes)) then
				n2 = n2 + 1
				local path = c:GetFullName():sub(#pref + 1)
				local k = contiene(c.Name, kw)
				if k then
					table.insert(otrosMatch, path .. " [" .. k .. "]")
				end
				if n2 <= 40 then
					table.insert(lines, "  " .. c.ClassName .. " " .. path .. marcar(c.Name))
				end
			end
		end
	end)
	if not ok2 then
		table.insert(lines, "  (error al recorrer ReplicatedStorage)")
	elseif n2 == 0 then
		table.insert(lines, "  (ninguno)")
	elseif n2 > 40 then
		table.insert(lines, "  ... +" .. (n2 - 40) .. " mas")
	end

	-- 3) Remotes del carro (ChassisMain documentado) + atributos del carro.
	local car = FindCarModel()
	local carroRemotes = {}
	local attrsTexto = "(sin carro)"
	if car then
		table.insert(lines, "== Remotes del carro: " .. car.Name .. " ==")
		local n3 = 0
		local ok3 = pcall(function()
			for _, c in ipairs(car:GetDescendants()) do
				if c:IsA("RemoteEvent") or c:IsA("RemoteFunction") then
					n3 = n3 + 1
					table.insert(carroRemotes, c.Name)
					table.insert(lines, "  " .. c.ClassName .. " " .. c.Name .. marcar(c.Name))
				end
			end
		end)
		if not ok3 then
			table.insert(lines, "  (error al recorrer el carro)")
		elseif n3 == 0 then
			table.insert(lines, "  (ninguno)")
		end
		local attrs = car:GetAttributes()
		local partes = {}
		for k, v in pairs(attrs) do
			table.insert(partes, tostring(k) .. "=" .. tostring(v))
		end
		table.sort(partes)
		if #partes > 0 then
			attrsTexto = table.concat(partes, ", ")
			table.insert(lines, "== Atributos del carro (mejoras visibles?) ==")
			table.insert(lines, "  " .. attrsTexto)
		else
			table.insert(lines, "== Atributos del carro: ninguno ==")
			attrsTexto = "(ninguno)"
		end
	else
		table.insert(lines, "== Sin carro: subete/spawna para ver sus remotes ==")
	end

	-- 4) ModuleScripts: se filtra el ruido rbxts/node_modules y se listan
	--    solo candidatos con keywords de carro/potencia.
	table.insert(lines, "== ModuleScripts en ReplicatedStorage ==")
	local n4, ruido4 = 0, 0
	local candidatos = {}
	local ok4 = pcall(function()
		for _, c in ipairs(rs:GetDescendants()) do
			if c:IsA("ModuleScript") then
				n4 = n4 + 1
				local path = c:GetFullName():sub(#pref + 1)
				if esRuido(path) then
					ruido4 = ruido4 + 1
				else
					local k = contiene(path, kwMod)
					if k and #candidatos < 25 then
						table.insert(candidatos, path .. " [" .. k .. "]")
					end
				end
			end
		end
	end)
	if not ok4 then
		table.insert(lines, "  (error)")
	else
		table.insert(lines, "  total: " .. n4 .. " | ruido rbxts/node_modules: " .. ruido4 .. " | sin ruido: " .. (n4 - ruido4))
		if #candidatos == 0 then
			table.insert(lines, "  candidatos de carro/potencia: (ninguno)")
		else
			for _, p in ipairs(candidatos) do
				table.insert(lines, "  " .. p)
			end
		end
	end

	table.insert(lines, "== Resumen ==")
	table.insert(lines, "Documentado: Seat/Spawn (asiento/auto), Flip/Lights (chasis).")
	table.insert(lines, "Potencia (torque/velocidad/freno/marchas): por StatsModule/GearSpeeds, no por remote.")
	table.insert(lines, "Si aparece algun remote de mejora o control nuevo aqui, mandame esta salida.")

	-- Bloque final compacto: es el que se debe capturar (la cola de la consola).
	if #attrsTexto > 200 then
		attrsTexto = attrsTexto:sub(1, 200) .. "..."
	end
	local rtxt
	if #nombresRemotes > 15 then
		local parte = {}
		for i = 1, 15 do
			table.insert(parte, nombresRemotes[i])
		end
		rtxt = table.concat(parte, ", ") .. " ... +" .. (#nombresRemotes - 15)
	else
		rtxt = #nombresRemotes > 0 and table.concat(nombresRemotes, ", ") or "ninguno"
	end
	local otxt
	if #otrosMatch > 8 then
		local parte = {}
		for i = 1, 8 do
			table.insert(parte, otrosMatch[i])
		end
		otxt = table.concat(parte, " | ") .. " ... +" .. (#otrosMatch - 8)
	else
		otxt = #otrosMatch > 0 and table.concat(otrosMatch, " | ") or "ninguno"
	end
	local ctxt
	if #candidatos > 10 then
		local parte = {}
		for i = 1, 10 do
			table.insert(parte, candidatos[i])
		end
		ctxt = table.concat(parte, " | ") .. " ... +" .. (#candidatos - 10)
	else
		ctxt = #candidatos > 0 and table.concat(candidatos, " | ") or "ninguno"
	end
	table.insert(lines, "== COPIA ESTA PARTE ==")
	table.insert(lines, "Carro: " .. (car and car.Name or "no encontrado") .. " | remotes: " .. (#carroRemotes > 0 and table.concat(carroRemotes, ", ") or "ninguno"))
	table.insert(lines, "Atributos: " .. attrsTexto)
	table.insert(lines, "Otros remotes: " .. n2 .. " total | keywords: " .. otxt)
	table.insert(lines, "Remotes folder (" .. #nombresRemotes .. "): " .. rtxt)
	table.insert(lines, "Modulos utiles: " .. ctxt .. " (de " .. math.max(n4 - ruido4, 0) .. " sin ruido)")

	local texto = table.concat(lines, "\n")
	print("[CDT REMOTES]\n" .. texto)
	return texto
end

-- ============================================================
-- Rayfield Gen2
-- ============================================================

local Rayfield
do
	local ok, result = pcall(function()
		return loadstring(game:HttpGet("https://sirius.menu/gen2"))()
	end)
	if not ok or not result then
		warn("[CDT] No se pudo cargar Rayfield Gen2: " .. tostring(result))
		return
	end
	Rayfield = result
end

local Window
local function Notify(title, content, duration)
	if not Window then
		return
	end
	pcall(function()
		Window:Notify({
			title = title,
			content = content,
			duration = duration or 4,
		})
	end)
end

do
	local ok, err = pcall(function()
		Window = Rayfield:CreateWindow({
			name = "CDT Tuner",
			subtitle = "Car Dealership Tycoon",
			sidebarLayout = true,
			theme = "cobalt",
		})
	end)
	if not ok or not Window then
		warn("[CDT] CreateWindow fallo: " .. tostring(err))
		return
	end
end

local buildErrors = {}
local function Try(label, fn)
	local ok, err = pcall(fn)
	if not ok then
		table.insert(buildErrors, label .. ": " .. tostring(err))
		warn("[CDT] " .. label .. " fallo: " .. tostring(err))
	end
end

local Active = false

local function ReaplicarYa()
	if not Active then
		return
	end
	local ok, msg = pcall(ApplyOnce)
	local final = ok and msg or ("Error: " .. tostring(msg))
	local cambio = final ~= LastMsg
	LastMsg = final
	if cambio then
		print("[CDT] " .. LastMsg)
	end
end

local function ArrancarLoop()
	if Active then
		return
	end
	Active = true
	task.spawn(function()
		while Active do
			ReaplicarYa()
			task.wait(CONFIG.REAPLICAR_CADA)
		end
	end)
end

local function PararLoop()
	Active = false
end

local buildOk, buildErr = xpcall(function()
	local Tab
	Try("CreateTab", function()
		Tab = Window:CreateTab({ name = "Tuner" })
	end)

	Try("Section potencia", function()
		Tab:CreateSection({ name = "Potencia" })
	end)
	Try("Toggle activar", function()
		Tab:CreateToggle({
			name = "Activar tuner",
			description = "Aplica los valores y los re-aplica cada " .. CONFIG.REAPLICAR_CADA .. " s (el juego puede sobreescribirlos)",
			value = false,
			flag = "CDT_Active",
			callback = function(value)
				if value then
					ArrancarLoop()
					ReaplicarYa()
					Notify("CDT Tuner", "Activo. " .. LastMsg, 6)
				else
					PararLoop()
					LastMsg = "Tuner apagado (valores sin restaurar; usa Restaurar)"
					Notify("CDT Tuner", LastMsg, 5)
				end
			end,
		})
	end)
	Try("Slider velocidad", function()
		Tab:CreateSlider({
			name = "Velocidad punta",
			description = "GearSpeeds por marcha (valor interno del juego)",
			range = { 100, 15000 },
			increment = 50,
			value = CONFIG.VELOCIDAD_PUNTA,
			flag = "CDT_Speed",
			callback = function(value)
				CONFIG.VELOCIDAD_PUNTA = value
				ReaplicarYa()
			end,
		})
	end)
	Try("Slider torque", function()
		Tab:CreateSlider({
			name = "Torque",
			description = "GearTorques por marcha (la potencia)",
			range = { 500, 50000 },
			increment = 500,
			value = CONFIG.TORQUE,
			flag = "CDT_Torque",
			callback = function(value)
				CONFIG.TORQUE = value
				ReaplicarYa()
			end,
		})
	end)
	Try("Slider aceleracion", function()
		Tab:CreateSlider({
			name = "Aceleracion",
			description = "GearAccels por marcha",
			range = { 10, 500 },
			increment = 5,
			value = CONFIG.ACELERACION,
			flag = "CDT_Accel",
			callback = function(value)
				CONFIG.ACELERACION = value
				ReaplicarYa()
			end,
		})
	end)
	Try("Slider freno", function()
		Tab:CreateSlider({
			name = "Freno",
			description = "BrakePower",
			range = { 1000, 50000 },
			increment = 500,
			value = CONFIG.FRENO,
			flag = "CDT_Brake",
			callback = function(value)
				CONFIG.FRENO = value
				ReaplicarYa()
			end,
		})
	end)

	Try("Section marchas", function()
		Tab:CreateSection({ name = "Marchas" })
	end)
	Try("Slider marcha activa", function()
		Tab:CreateSlider({
			name = "Marcha de activacion",
			description = "Los cambios solo se aplican desde esta marcha (1 = todas)",
			range = { 1, 8 },
			increment = 1,
			value = CONFIG.MARCHA_ACTIVA,
			flag = "CDT_Gear",
			callback = function(value)
				CONFIG.MARCHA_ACTIVA = value
				ReaplicarYa()
			end,
		})
	end)
	Try("Toggle reversa", function()
		Tab:CreateToggle({
			name = "Incluir reversa",
			description = "Tambien la marcha -1 (clave de reversa)",
			value = false,
			flag = "CDT_Reverse",
			callback = function(value)
				CONFIG.INCLUIR_REVERSA = value
				ReaplicarYa()
			end,
		})
	end)

	Try("Section mantenimiento", function()
		Tab:CreateSection({ name = "Mantenimiento" })
	end)
	Try("Button diagnostico", function()
		Tab:CreateButton({
			name = "Diagnosticar carro",
			description = "Imprime la estructura real (asiento, StatsModule, marchas) en la consola",
			callback = function()
				local texto = Diagnosticar()
				Notify("CDT Tuner", "Diagnostico en consola (F9). Linea 1: " .. (texto:sub(1, 60) or ""), 8)
			end,
		})
	end)
	Try("Button explorar remotes", function()
		Tab:CreateButton({
			name = "Explorar remotes",
			description = "Lista remotes de ReplicatedStorage y del carro (Seat/Spawn/Flip/Lights...) en consola",
			callback = function()
				ExplorarRemotes()
				Notify("CDT Tuner", "Consola F9: captura el bloque == COPIA ESTA PARTE ==", 8)
			end,
		})
	end)
	Try("Button restaurar", function()
		Tab:CreateButton({
			name = "Restaurar originales",
			description = "Devuelve torque/velocidad/freno a los valores originales del carro",
			callback = function()
				PararLoop()
				local n = RestaurarTodo()
				LastMsg = "Restaurados " .. n .. " valores originales"
				Notify("CDT Tuner", LastMsg, 5)
				print("[CDT] " .. LastMsg)
			end,
		})
	end)
	Try("Button estado", function()
		Tab:CreateButton({
			name = "Estado",
			description = "Ultimo resultado del tuner",
			callback = function()
				Notify("CDT Tuner", LastMsg, 6)
				print("[CDT] Estado: " .. LastMsg)
			end,
		})
	end)
end, debug.traceback)

if not buildOk then
	warn("[CDT] Construccion de la GUI fallo: " .. tostring(buildErr))
end
if #buildErrors > 0 then
	warn("[CDT] Piezas con error: " .. table.concat(buildErrors, " | "))
	print("[CDT] La GUI quedo funcional con las piezas sanas.")
else
	print("[CDT] Tuner listo. Activa 'Activar tuner' con el carro spawnado.")
end
