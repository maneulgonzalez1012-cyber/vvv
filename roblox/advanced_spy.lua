-- ============================================================================
-- ADVANCEDSPY v1.0 — Espia de remotes + ESP para Roblox (executor)
--
-- AVISO ETICO: Uso EXCLUSIVO para pruebas en entornos propios y educativos
-- (juego propio o lugar privado del Creator Hub). No incluye bypass de
-- anti-cheat, robo de cuentas, ejecucion remota de codigo malicioso ni
-- persistencia no autorizada. Sin evasiones de anti-cheats.
--
-- Unica dependencia: la GUI Rayfield Gen2 (carga oficial de sirius.menu).
-- No descarga codigo de terceros.
--
-- Limitaciones conocidas (y alternativa segura):
--   * getrawmetatable+setreadonly: permite RESTAURAR metatablas al desinstalar.
--     Si no existen, se usa hookmetamethod: no expone "deshook", asi que al
--     desinstalar los hooks quedan inerciales (passthrough puro) — alternativa
--     segura: reiniciar el executor para liberarlos.
--   * Sin getnamecallmethod no se intercepta namecall (quedaria solo index).
--   * Sin setclipboard: los textos se colocan en la caja de la GUI para copiar.
--   * Sin identifyexecutor: el titulo muestra "Desconocido".
--   * Tracers con Frames (instancias estandar): no necesita la API Drawing.
--
-- Loadstring:
-- loadstring(game:HttpGet("https://raw.githubusercontent.com/maneulgonzalez1012-cyber/vvv/arena/13c29f42-vvv/roblox/advanced_spy.lua"))()
-- ============================================================================

-- ===== CANARY: senal visible desde la PRIMERA linea del archivo =====
-- Si NO ves esta etiqueta al ejecutar, el archivo no arranco (problema de
-- descarga/compilacion del loadstring, no del script).
local function Canary(texto)
	pcall(function()
		local core = game:GetService("CoreGui")
		local sg = core:FindFirstChild("AS_Canary")
		if not sg then
			sg = Instance.new("ScreenGui")
			sg.Name = "AS_Canary"
			sg.ResetOnSpawn = false
			sg.DisplayOrder = 999999
			sg.Parent = core
			local l = Instance.new("TextLabel")
			l.Name = "Estado"
			l.Size = UDim2.fromOffset(680, 56)
			l.Position = UDim2.new(0.5, -340, 0, 6)
			l.BackgroundColor3 = Color3.fromRGB(15, 15, 20)
			l.BackgroundTransparency = 0.15
			l.BorderSizePixel = 0
			l.Font = Enum.Font.Code
			l.TextSize = 14
			l.TextColor3 = Color3.fromRGB(120, 255, 170)
			l.TextWrapped = true
			l.Parent = sg
		end
		local l = sg:FindFirstChild("Estado")
		l.Text = "[AdvancedSpy] " .. tostring(texto)
	end)
end
Canary("1/6 arranco - el archivo SI se esta ejecutando")

-- Guarda de doble carga.
if getgenv().AdvancedSpy and not getgenv().AdvancedSpy.Desinstalado then
	Canary("2/6 ya estaba cargado - mostrando panel")
	if type(getgenv().AdvancedSpy.Mostrar) == "function" then
		pcall(getgenv().AdvancedSpy.Mostrar)
	end
	return
end
Canary("2/6 guard OK - definiendo utilidades")

-- ============================================================================
-- Configuracion
-- ============================================================================

local Config = {
	MaxRegistros = 500,          -- tope de registros en memoria y en la lista
	RateMax = 24,                -- maximo de filas nuevas por segundo (anti-flood)
	MaxDistanciaESP = 1500,      -- studs de alcance del ESP
	ColorESP = Color3.fromRGB(0, 205, 255),
	RellenoESP = 0.72,           -- transparencia del Highlight
	ComandoChat = "/spy",        -- alterna el ESP por chat
	ErroresCriticos = false,     -- si true, warn() opcional a F9 en fallos graves
	RescanSegundos = 10,         -- reescaneo de remotes cuando no hay hook index
}

-- Estado compartido.
local NombreEjecutor = "Desconocido"
local Busqueda = ""
local Seleccionado = nil
local Desinstalado = false

-- Upvalues de la GUI (se asignan en la seccion GUI).
local Window = nil
local Panel = nil
local MarcoPanel = nil
local PanelScroll = nil
local StatusLabel = nil
local ScriptBox = nil
local BotonESP = nil
local Desinstalar = nil
local AgregarFilaRegistro = nil  -- asignada en GUI; la usa RemoteSpy
local RefrescarLista = nil       -- asignada en GUI; la usan input/botones
local Aviso = nil                -- asignada en Utilidades

-- ============================================================================
-- Utilidades
-- ============================================================================

-- Detecta el executor (sin imprimir en consola).
local function DetectarExecutor()
	if type(identifyexecutor) == "function" then
		local ok, nombre, version = pcall(identifyexecutor)
		if ok and type(nombre) == "string" then
			if type(version) == "string" and version ~= "" then
				return nombre .. " " .. version
			end
			return nombre
		end
	end
	return "Desconocido"
end
NombreEjecutor = DetectarExecutor()

-- Critico: warn() SOLO si Config.ErroresCriticos (modo sigilo por defecto).
local function Critico(msg)
	if Config.ErroresCriticos then
		warn("[AdvancedSpy] " .. tostring(msg))
	end
end

-- Formato compacto de valores (con function info si debug.getinfo existe).
local function fmtValor(v)
	local t = typeof(v)
	if t == "number" or t == "boolean" then
		return tostring(v)
	elseif t == "string" then
		if #v > 60 then
			return string.format("%q", v:sub(1, 60) .. "...")
		end
		return string.format("%q", v)
	elseif t == "table" then
		local ok, n = pcall(function()
			return #v
		end)
		return "tabla[" .. (ok and tostring(n) or "?") .. "]"
	elseif t == "Instance" then
		local ok, fn = pcall(function()
			return v:GetFullName()
		end)
		return ok and fn or "Instance"
	elseif t == "function" then
		local ok, info = pcall(function()
			return debug.getinfo(v, "nS")
		end)
		if ok and type(info) == "table" then
			return "func(" .. tostring(info.name or "?") .. " @" .. tostring(info.linedefined or "?") .. ")"
		end
		return "func"
	end
	return t
end

local function fmtPack(pack)
	local partes = {}
	for i = 1, math.min(pack.n, 8) do
		table.insert(partes, fmtValor(pack[i]))
	end
	if pack.n > 8 then
		table.insert(partes, "... +" .. (pack.n - 8))
	end
	return table.concat(partes, ", ")
end

-- Texto de tipos: "number, string, table"...
local function TiposDe(pack)
	local partes = {}
	for i = 1, math.min(pack.n, 8) do
		table.insert(partes, typeof(pack[i]))
	end
	if pack.n > 8 then
		table.insert(partes, "... +" .. (pack.n - 8))
	end
	return table.concat(partes, ", ")
end

-- Copiar al portapapeles con fallback seguro (caja de la GUI + aviso).
local function CopiarTexto(txt)
	if type(setclipboard) == "function" then
		local ok = pcall(setclipboard, txt)
		if ok then
			if Aviso then
				Aviso("Copiado al portapapeles.")
			end
			return true
		end
	end
	if type(toclipboard) == "function" then
		local ok = pcall(toclipboard, txt)
		if ok then
			if Aviso then
				Aviso("Copiado al portapapeles.")
			end
			return true
		end
	end
	-- Sin portapapeles: el texto queda en la caja de la GUI para copiarlo a mano.
	if ScriptBox then
		ScriptBox.Text = txt
	end
	if Aviso then
		Aviso("Sin setclipboard: texto colocado en la caja inferior para copiar.")
	end
	return false
end

-- Expresion Lua de una ruta "A.B.C" para generar scripts de ejemplo.
local SERVICIOS = {
	ReplicatedStorage = true, Workspace = true, Players = true, Lighting = true,
	ServerStorage = true, ServerScriptService = true, StarterGui = true,
	StarterPack = true, SoundService = true, Teams = true,
}

local function ExprDeRuta(path)
	local segs = {}
	for s in string.gmatch(path, "[^%.]+") do
		table.insert(segs, (s:gsub('"', "")))
	end
	local expr = "game"
	local inicio = 1
	if #segs > 0 and SERVICIOS[segs[1]] then
		expr = 'game:GetService("' .. segs[1] .. '")'
		inicio = 2
	end
	for i = inicio, #segs do
		expr = expr .. ':FindFirstChild("' .. segs[i] .. '")'
	end
	return expr
end

-- Convierte un valor a literal Lua (para el script de ejemplo).
local function ValorLua(v, prof)
	prof = prof or 0
	local t = typeof(v)
	if t == "string" then
		return string.format("%q", v)
	elseif t == "number" or t == "boolean" then
		return tostring(v)
	elseif t == "nil" then
		return "nil"
	elseif t == "Instance" then
		local ok, ruta = pcall(function()
			return v:GetFullName()
		end)
		if ok and ruta then
			return ExprDeRuta(ruta)
		end
		return "nil"
	elseif t == "table" then
		if prof >= 2 then
			return "{}"
		end
		local ok, s = pcall(function()
			local partes = {}
			for k, val in pairs(v) do
				local kk
				if type(k) == "string" then
					kk = string.format("[%q]", k)
				elseif type(k) == "number" then
					kk = "[" .. tostring(k) .. "]"
				else
					return nil
				end
				table.insert(partes, kk .. "=" .. ValorLua(val, prof + 1))
			end
			return "{" .. table.concat(partes, ", ") .. "}"
		end)
		if ok and s then
			return s
		end
		return "{}"
	elseif t == "function" then
		return "function(...) end --[=[func]=]"
	end
	return "--[=[" .. t .. "]=]"
end

-- URL cruda de ESTE archivo (para el boton Reintentar).
local URL_CRUDA = "https://raw.githubusercontent.com/maneulgonzalez1012-cyber/vvv/arena/13c29f42-vvv/roblox/advanced_spy.lua"

-- Ventana de error VISIBLE (nunca consola F9): aparece si algo impide iniciar.
local function MostrarErrorCarga(msg)
	pcall(function()
		local sg = Instance.new("ScreenGui")
		sg.Name = "AdvancedSpyError"
		sg.ResetOnSpawn = false
		sg.DisplayOrder = 999999
		-- FindFirstChild (sin yield): si PlayerGui no existe aun, va a CoreGui.
		local lp = game:GetService("Players").LocalPlayer
		local destino = (lp and lp:FindFirstChild("PlayerGui")) or nil
		sg.Parent = destino or game:GetService("CoreGui")
		local marco = Instance.new("Frame")
		marco.Size = UDim2.fromOffset(460, 160)
		marco.Position = UDim2.new(0.5, -230, 0.12, 0)
		marco.BackgroundColor3 = Color3.fromRGB(25, 25, 30)
		marco.BorderSizePixel = 0
		marco.Parent = sg
		Instance.new("UICorner", marco).CornerRadius = UDim.new(0, 8)
		local titulo = Instance.new("TextLabel")
		titulo.BackgroundTransparency = 1
		titulo.Position = UDim2.fromOffset(12, 8)
		titulo.Size = UDim2.new(1, -24, 0, 22)
		titulo.Font = Enum.Font.GothamBold
		titulo.TextSize = 15
		titulo.TextColor3 = Color3.fromRGB(255, 90, 90)
		titulo.TextXAlignment = Enum.TextXAlignment.Left
		titulo.Text = "AdvancedSpy no pudo iniciar"
		titulo.Parent = marco
		local cuerpo = Instance.new("TextLabel")
		cuerpo.BackgroundTransparency = 1
		cuerpo.Position = UDim2.fromOffset(12, 34)
		cuerpo.Size = UDim2.new(1, -24, 1, -78)
		cuerpo.Font = Enum.Font.Code
		cuerpo.TextSize = 13
		cuerpo.TextColor3 = Color3.fromRGB(235, 235, 235)
		cuerpo.TextWrapped = true
		cuerpo.TextXAlignment = Enum.TextXAlignment.Left
		cuerpo.TextYAlignment = Enum.TextYAlignment.Top
		cuerpo.Text = tostring(msg)
		cuerpo.Parent = marco
		local btn = Instance.new("TextButton")
		btn.Position = UDim2.new(0.5, -100, 1, -34)
		btn.Size = UDim2.fromOffset(200, 26)
		btn.BackgroundColor3 = Color3.fromRGB(60, 110, 220)
		btn.Font = Enum.Font.GothamBold
		btn.TextSize = 13
		btn.TextColor3 = Color3.new(1, 1, 1)
		btn.Text = "Reintentar (vuelve a cargar)"
		btn.Parent = marco
		Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 6)
		btn.MouseButton1Click:Connect(function()
			pcall(function()
				sg:Destroy()
			end)
			local ok, err = pcall(function()
				return loadstring(game:HttpGet(URL_CRUDA))()
			end)
			if not ok then
				MostrarErrorCarga("El reintento fallo: " .. tostring(err))
			end
		end)
	end)
end

-- Carga Rayfield Gen2 (unica dependencia). CON TIMEOUT: si sirius.menu se
-- queda colgado (no responde), a los 8s aparece la caja visible en vez de
-- esperar para siempre en silencio.
Canary("3/6 cargando Rayfield via sirius.menu (max 8s de espera)...")
local Rayfield
do
	local resultado, fallo, listo = nil, nil, false
	task.spawn(function()
		local ok, val = pcall(function()
			return loadstring(game:HttpGet("https://sirius.menu/gen2"))()
		end)
		if ok then
			resultado = val
		else
			fallo = val
		end
		listo = true
	end)
	local t0 = os.clock()
	while not listo and (os.clock() - t0) < 8 do
		task.wait(0.1)
	end
	if not listo then
		local msg = "sirius.menu NO respondio en 8 segundos."
			.. "\n\nSignifica que tu executor/red no alcanza sirius.menu (caido o bloqueado)."
			.. "\nEspera unos minutos y pulsa Reintentar. Sin Rayfield no hay GUI: no es un fallo del spy."
		Critico(msg)
		Canary("FALLO 3/6: sirius.menu no respondio en 8s (bloqueado/caido)")
		MostrarErrorCarga(msg)
		return
	end
	if not resultado then
		local msg = "Rayfield Gen2 no cargo: " .. tostring(fallo)
		Critico(msg)
		Canary("FALLO 3/6: " .. tostring(fallo))
		MostrarErrorCarga(msg)
		return
	end
	Rayfield = resultado
	Canary("4/6 Rayfield OK - creando ventana")
end

-- Notificacion dentro de la GUI (nunca a la consola de Roblox).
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

Aviso = function(txt)
	if StatusLabel then
		StatusLabel.Text = tostring(txt)
	end
	Notify("AdvancedSpy", tostring(txt), 5)
end

-- ============================================================================
-- RemoteSpy
-- ============================================================================

local Registros = {}
local Excluidos = {}           -- (reservado: filtro de rutas si se necesita)
local SpyActivo = true         -- el spy queda activo tras cargar
local Conexiones = {}          -- todas las conexiones propias
local OnClientConectados = {}  -- [remote] = true (OnClientEvent ya conectado)
local CacheIndex = {}          -- [remote] = { [key] = {orig=, fn=} } wrappers
local CacheNew = {}            -- [remote] = { [key] = {orig=, fn=} } (OnClientInvoke)

-- Anti-flood: el spy nunca debe frenar el juego.
local rateUsados = 0
local rateVentanaT = 0
local OmitidosRate = 0
local UltimaLinea = ""
local UltimaLineaT = 0

local function PasarRate()
	local ahora = os.clock()
	if ahora - rateVentanaT >= 1 then
		rateVentanaT = ahora
		rateUsados = 0
	end
	if rateUsados >= Config.RateMax then
		OmitidosRate = OmitidosRate + 1
		return false
	end
	rateUsados = rateUsados + 1
	return true
end

-- Crea y guarda un registro; refresca la lista de la GUI de forma incremental.
local function Registrar(metodo, inst, pack, packRet, direccion)
	if not SpyActivo or Desinstalado then
		return
	end
	local path = tostring(inst)
	pcall(function()
		path = inst:GetFullName()
	end)
	if Excluidos[path] then
		return
	end
	-- Nombre = ultimo segmento de la ruta.
	local nombre = path
	local ultimo = nil
	for seg in string.gmatch(path, "[^%.]+") do
		ultimo = seg
	end
	if ultimo then
		nombre = ultimo
	end
	local argsTexto = fmtPack(pack)
	local tipos = TiposDe(pack)
	local linea = string.format("[%s] %s %s %s | %s (%s)",
		os.date("%H:%M:%S"),
		direccion == "cliente→servidor" and "C→S" or "S→C",
		metodo,
		path,
		argsTexto,
		tipos
	)
	if packRet then
		linea = linea .. " => " .. fmtPack(packRet)
	end

	-- Dedupe + rate-limit (consola propia, no F9).
	local ahora = os.clock()
	if linea == UltimaLinea and (ahora - UltimaLineaT) < 1 then
		UltimaLineaT = ahora
		OmitidosRate = OmitidosRate + 1
		return
	end
	UltimaLinea = linea
	UltimaLineaT = ahora
	if not PasarRate() then
		return
	end

	local reg = {
		timestamp = os.date("%H:%M:%S"),
		nombre = nombre,
		ruta = path,
		metodo = metodo,
		direccion = direccion,
		tipos = tipos,
		args = pack,
		resultados = packRet,
		texto = linea,
		fila = nil,
	}
	table.insert(Registros, reg)
	while #Registros > Config.MaxRegistros do
		local viejo = table.remove(Registros, 1)
		if viejo.fila then
			pcall(function()
				viejo.fila:Destroy()
			end)
		end
	end

	if AgregarFilaRegistro then
		pcall(AgregarFilaRegistro, reg)
	end
end

-- Diferido: el log nunca bloquea la llamada del juego.
local function RegistrarDiferido(metodo, inst, pack, packRet, direccion)
	task.defer(function()
		pcall(Registrar, metodo, inst, pack, packRet, direccion)
	end)
end

-- ============================================================================
-- Hooks: namecall + index + newindex (ruta preferida: getrawmetatable,
-- restaurable; alternativa: hookmetamethod, inercial al desinstalar).
-- Patron comprobado: la llamada original pasa PRIMERO con args intactos.
-- ============================================================================

local RawMT = nil              -- metatable cruda modificada (para restaurar)
local NamecallOriginal = nil
local IndexOriginal = nil
local NewIndexOriginal = nil
local NamecallInstalado = false
local IndexInstalado = false
local NewIndexInstalado = false
local RescanCorriendo = false

local function PrepararFn(fn)
	if type(newcclosure) == "function" then
		local ok, r = pcall(newcclosure, fn)
		if ok and r then
			return r
		end
	end
	return fn
end

-- Body compartido del namecall (FireServer/InvokeServer cliente→servidor).
local function ConstruirNamecall(orig)
	return function(self, ...)
		local metodo = nil
		if type(getnamecallmethod) == "function" then
			metodo = getnamecallmethod()
		end
		if SpyActivo and (metodo == "FireServer" or metodo == "InvokeServer") then
			local pack = table.pack(...)
			if metodo == "InvokeServer" then
				local packRet = table.pack(orig(self, ...))
				RegistrarDiferido("InvokeServer", self, pack, packRet, "cliente→servidor")
				return table.unpack(packRet, 1, packRet.n)
			end
			orig(self, ...)
			RegistrarDiferido("FireServer", self, pack, nil, "cliente→servidor")
			return
		end
		return orig(self, ...)
	end
end

-- Body del index: intercepta FireServer/InvokeServer estilo punto (dot-call),
-- detecta accesos a OnClientEvent (conecta nuestro logger) y prepara
-- OnClientInvoke. Rapido: solo comparaciones de clave.
local function ConstruirIndex(orig)
	return function(self, key)
		if key == "FireServer" or key == "InvokeServer" then
			local fnOriginal = orig(self, key)
			if type(fnOriginal) ~= "function" then
				return fnOriginal
			end
			local cache = CacheIndex[self]
			if not cache then
				cache = {}
				CacheIndex[self] = cache
			end
			local c = cache[key]
			if not c or c.orig ~= fnOriginal then
				local metodo = key
				local fn = function(...)
					local pack = table.pack(...)
					-- dot-call: el primer argumento suele ser el remoto mismo.
					local logPack = pack
					if pack.n > 0 and pack[1] == self then
						local t = { n = pack.n - 1 }
						for i = 2, pack.n do
							t[i - 1] = pack[i]
						end
						logPack = t
					end
					if metodo == "InvokeServer" then
						local packRet = table.pack(fnOriginal(...))
						RegistrarDiferido("InvokeServer", self, logPack, packRet, "cliente→servidor")
						return table.unpack(packRet, 1, packRet.n)
					end
					local packRet = table.pack(fnOriginal(...))
					RegistrarDiferido("FireServer", self, logPack, nil, "cliente→servidor")
					return table.unpack(packRet, 1, packRet.n)
				end
				c = { orig = fnOriginal, fn = fn }
				cache[key] = c
			end
			return c.fn
		elseif key == "OnClientEvent" then
			local sig = orig(self, key)
			if sig == nil then
				return sig
			end
			-- Conecta nuestro logger una sola vez por remoto.
			if not OnClientConectados[self] then
				OnClientConectados[self] = true
				pcall(function()
					local conn = sig:Connect(function(...)
						if not SpyActivo then
							return
						end
						local pack = table.pack(...)
						RegistrarDiferido("OnClientEvent", self, pack, nil, "servidor→cliente")
					end)
					table.insert(Conexiones, conn)
				end)
			end
			return sig
		elseif key == "OnClientInvoke" then
			local fnOriginal = orig(self, key)
			if type(fnOriginal) ~= "function" then
				return fnOriginal
			end
			local cache = CacheNew[self]
			if not cache then
				cache = {}
				CacheNew[self] = cache
			end
			local c = cache[key]
			if not c or c.orig ~= fnOriginal then
				local fn = function(...)
					local pack = table.pack(...)
					local packRet = table.pack(fnOriginal(...))
					RegistrarDiferido("OnClientInvoke", self, pack, packRet, "servidor→cliente")
					return table.unpack(packRet, 1, packRet.n)
				end
				c = { orig = fnOriginal, fn = fn }
				cache[key] = c
			end
			return c.fn
		end
		return orig(self, key)
	end
end

-- Body del newindex: intercepta la ASIGNACION de OnClientInvoke para que el
-- motor del juego invoque nuestro wrapper (el motor no pasa por __index).
local function ConstruirNewIndex(orig)
	return function(self, key, value)
		if SpyActivo and key == "OnClientInvoke" and type(value) == "function" then
			local cache = CacheNew[self]
			if not cache then
				cache = {}
				CacheNew[self] = cache
			end
			local c = cache[key]
			if not c or c.orig ~= value then
				local fn = function(...)
					local pack = table.pack(...)
					local packRet = table.pack(value(...))
					RegistrarDiferido("OnClientInvoke", self, pack, packRet, "servidor→cliente")
					return table.unpack(packRet, 1, packRet.n)
				end
				c = { orig = value, fn = fn }
				cache[key] = c
			end
			return orig(self, key, c.fn)
		end
		return orig(self, key, value)
	end
end

local function InstalarHooks()
	local rutas = {}

	-- Ruta A preferida: getrawmetatable + setreadonly (RESTAURABLE en cleanup).
	local function IntentarRaw()
		if type(getrawmetatable) ~= "function" or type(setreadonly) ~= "function" then
			return false
		end
		local okMT, mt = pcall(getrawmetatable, game)
		if not okMT or type(mt) ~= "table" then
			return false
		end
		pcall(setreadonly, mt, false)
		local okTodo = true
		if type(getnamecallmethod) == "function" and mt.__namecall and not NamecallInstalado then
			local orig = mt.__namecall
			local fn = PrepararFn(ConstruirNamecall(orig))
			mt.__namecall = fn
			if mt.__namecall == fn then
				NamecallOriginal = orig
				NamecallInstalado = true
				table.insert(rutas, "namecall(raw)")
			else
				okTodo = false
			end
		end
		if mt.__index and not IndexInstalado then
			local orig = mt.__index
			local fn = PrepararFn(ConstruirIndex(orig))
			mt.__index = fn
			if mt.__index == fn then
				IndexOriginal = orig
				IndexInstalado = true
				table.insert(rutas, "index(raw)")
			else
				okTodo = false
			end
		end
		if mt.__newindex and not NewIndexInstalado then
			local orig = mt.__newindex
			local fn = PrepararFn(ConstruirNewIndex(orig))
			mt.__newindex = fn
			if mt.__newindex == fn then
				NewIndexOriginal = orig
				NewIndexInstalado = true
				table.insert(rutas, "newindex(raw)")
			else
				okTodo = false
			end
		end
		RawMT = mt
		pcall(setreadonly, mt, true)
		return okTodo
	end

	local function IntentarHookMeta()
		if type(hookmetamethod) ~= "function" then
			return false
		end
		-- El original se captura en un upvalue declarado ANTES de instalar:
		-- hookmetamethod retorna el original despues de crear el hook.
		if type(getnamecallmethod) == "function" and not NamecallInstalado then
			local original
			local ok, devuelto = pcall(hookmetamethod, game, "__namecall", PrepararFn(ConstruirNamecall(function(self, ...)
				return original(self, ...)
			end)))
			if ok and type(devuelto) == "function" then
				original = devuelto
				NamecallOriginal = devuelto
				NamecallInstalado = true
				table.insert(rutas, "namecall(hookmetamethod)")
			end
		end
		if not IndexInstalado then
			local original
			local ok, devuelto = pcall(hookmetamethod, game, "__index", PrepararFn(ConstruirIndex(function(self, key)
				return original(self, key)
			end)))
			if ok and type(devuelto) == "function" then
				original = devuelto
				IndexOriginal = devuelto
				IndexInstalado = true
				table.insert(rutas, "index(hookmetamethod)")
			end
		end
		if not NewIndexInstalado then
			local original
			local ok, devuelto = pcall(hookmetamethod, game, "__newindex", PrepararFn(ConstruirNewIndex(function(self, key, value)
				return original(self, key, value)
			end)))
			if ok and type(devuelto) == "function" then
				original = devuelto
				NewIndexOriginal = devuelto
				NewIndexInstalado = true
				table.insert(rutas, "newindex(hookmetamethod)")
			end
		end
		return #rutas > 0
	end

	IntentarRaw()
	if not (NamecallInstalado or IndexInstalado or NewIndexInstalado) then
		IntentarHookMeta()
	elseif not NamecallInstalado or not IndexInstalado then
		-- Complementa lo que falto con hookmetamethod.
		IntentarHookMeta()
	end

	-- Si namecall no esta, al menos index cubre dot-call; si no hay NINGUNO,
	-- el spy deje solo OnClientEvent via escaneo (limitacion explicada).
	if not NamecallInstalado and not IndexInstalado then
		table.insert(rutas, "solo OnClientEvent (sin hooks: limitacion del executor)")
	end
	return table.concat(rutas, ", ")
end

-- Conecta OnClientEvent de un remoto (via original de index si existe).
local function ConectarOnClient(inst)
	if OnClientConectados[inst] then
		return
	end
	OnClientConectados[inst] = true
	local ok = pcall(function()
		local sig
		if IndexOriginal then
			sig = IndexOriginal(inst, "OnClientEvent")
		else
			sig = inst.OnClientEvent
		end
		if not sig then
			return
		end
		local conn = sig:Connect(function(...)
			if not SpyActivo then
				return
			end
			local pack = table.pack(...)
			RegistrarDiferido("OnClientEvent", inst, pack, nil, "servidor→cliente")
		end)
		table.insert(Conexiones, conn)
	end)
	if not ok then
		OnClientConectados[inst] = nil
	end
end

-- Escaneo de respaldo: cubre remotes dinamicos/tempranos sin depender de index.
local function EscanearRemotes()
	pcall(function()
		for _, cont in ipairs({ game:GetService("ReplicatedStorage"), workspace }) do
			for _, d in ipairs(cont:GetDescendants()) do
				if d:IsA("RemoteEvent") then
					ConectarOnClient(d)
				end
			end
		end
	end)
end

-- ============================================================================
-- ESP (Highlight + BillboardGui + tracers con Frames: sin API Drawing)
-- ============================================================================

local ESPActivo = false
local ContenedorESP = nil
local ObjetosESP = {}
local ConnRender = nil

local function DestruirObjetoESP(plr)
	local obj = ObjetosESP[plr]
	if not obj then
		return
	end
	pcall(function()
		if obj.highlight then
			obj.highlight:Destroy()
		end
		if obj.billboard then
			obj.billboard:Destroy()
		end
		if obj.tracer then
			obj.tracer:Destroy()
		end
	end)
	ObjetosESP[plr] = nil
end

local function CrearObjetoESP(plr)
	local obj = {}
	pcall(function()
		-- Highlight a traves de paredes.
		local hl = Instance.new("Highlight")
		hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		hl.FillColor = Config.ColorESP
		hl.OutlineColor = Color3.fromRGB(255, 255, 255)
		hl.FillTransparency = Config.RellenoESP
		hl.Enabled = false
		hl.Parent = ContenedorESP
		obj.highlight = hl

		-- BillboardGui: nombre, salud y distancia.
		local bb = Instance.new("BillboardGui")
		bb.Name = "ADVSPY_ESP"
		bb.Size = UDim2.new(0, 170, 0, 46)
		bb.StudsOffset = Vector3.new(0, 3.2, 0)
		bb.AlwaysOnTop = true
		bb.Enabled = false
		bb.Parent = ContenedorESP

		local nombre = Instance.new("TextLabel")
		nombre.Size = UDim2.new(1, 0, 0, 18)
		nombre.BackgroundTransparency = 1
		nombre.Font = Enum.Font.GothamBold
		nombre.TextSize = 14
		nombre.TextColor3 = Color3.fromRGB(255, 255, 255)
		nombre.TextStrokeTransparency = 0.4
		nombre.Text = plr.Name
		nombre.Parent = bb

		local info = Instance.new("TextLabel")
		info.Name = "Info"
		info.Position = UDim2.new(0, 0, 0, 18)
		info.Size = UDim2.new(1, 0, 0, 14)
		info.BackgroundTransparency = 1
		info.Font = Enum.Font.Gotham
		info.TextSize = 12
		info.TextColor3 = Color3.fromRGB(230, 230, 230)
		info.TextStrokeTransparency = 0.5
		info.Text = "..."
		info.Parent = bb

		local barraFondo = Instance.new("Frame")
		barraFondo.Name = "BarraFondo"
		barraFondo.Position = UDim2.new(0, 10, 0, 34)
		barraFondo.Size = UDim2.new(1, -20, 0, 6)
		barraFondo.BackgroundColor3 = Color3.fromRGB(40, 40, 40)
		barraFondo.BorderSizePixel = 0
		barraFondo.Parent = bb
		local cf = Instance.new("UICorner")
		cf.CornerRadius = UDim.new(0, 3)
		cf.Parent = barraFondo

		local barraFill = Instance.new("Frame")
		barraFill.Name = "BarraFill"
		barraFill.Size = UDim2.new(1, 0, 1, 0)
		barraFill.BackgroundColor3 = Color3.fromRGB(80, 220, 100)
		barraFill.BorderSizePixel = 0
		barraFill.Parent = barraFondo
		local cf2 = Instance.new("UICorner")
		cf2.CornerRadius = UDim.new(0, 3)
		cf2.Parent = barraFill

		obj.billboard = bb
		obj.nombre = nombre
		obj.info = info
		obj.barraFill = barraFill

		-- Tracer: Frame desde el centro inferior de la pantalla hasta el jugador.
		local tr = Instance.new("Frame")
		tr.AnchorPoint = Vector2.new(0.5, 0.5)
		tr.Size = UDim2.fromOffset(2, 0)
		tr.BackgroundColor3 = Config.ColorESP
		tr.BackgroundTransparency = 0.25
		tr.BorderSizePixel = 0
		tr.ZIndex = 5
		tr.Visible = false
		tr.Parent = ContenedorESP
		obj.tracer = tr
	end)
	ObjetosESP[plr] = obj
	return obj
end

local function ActualizarESP()
	if not ESPActivo or Desinstalado then
		return
	end
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	local camPos = cam.CFrame.Position
	local vpSize = cam.ViewportSize
	local inicio = Vector2.new(vpSize.X / 2, vpSize.Y) -- centro inferior

	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= LocalPlayer then
			local char = plr.Character
			local root = char and char:FindFirstChild("HumanoidRootPart")
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			local obj = ObjetosESP[plr]
			if root and hum and hum.Health > 0 then
				if not obj or not obj.highlight then
					obj = CrearObjetoESP(plr)
				end
				local dist = (root.Position - camPos).Magnitude
				local visible = dist <= Config.MaxDistanciaESP
				-- Highlight
				obj.highlight.Enabled = visible
				obj.highlight.Adornee = char
				-- Billboard
				obj.billboard.Enabled = visible
				local head = char:FindFirstChild("Head") or root
				obj.billboard.Adornee = head
				obj.nombre.Text = plr.Name
				local hp = math.floor(hum.Health)
				local hpMax = math.floor(hum.MaxHealth)
				obj.info.Text = hp .. "/" .. hpMax .. " HP · " .. math.floor(dist) .. " studs"
				local ratio = 0
				if hpMax > 0 then
					ratio = math.clamp(hum.Health / hpMax, 0, 1)
				end
				obj.barraFill.Size = UDim2.new(ratio, 0, 1, 0)
				if ratio > 0.5 then
					obj.barraFill.BackgroundColor3 = Color3.fromRGB(80, 220, 100)
				elseif ratio > 0.25 then
					obj.barraFill.BackgroundColor3 = Color3.fromRGB(255, 180, 60)
				else
					obj.barraFill.BackgroundColor3 = Color3.fromRGB(255, 70, 70)
				end
				-- Tracer
				local vp, onScreen = cam:WorldToViewportPoint(root.Position)
				if onScreen and vp.Z > 0 then
					local fin = Vector2.new(vp.X, vp.Y)
					local delta = fin - inicio
					obj.tracer.Visible = true
					obj.tracer.Position = UDim2.fromOffset((inicio.X + fin.X) / 2, (inicio.Y + fin.Y) / 2)
					obj.tracer.Size = UDim2.fromOffset(2, delta.Magnitude)
					obj.tracer.Rotation = math.deg(math.atan2(-delta.X, delta.Y))
				else
					obj.tracer.Visible = false
				end
			else
				if obj then
					DestruirObjetoESP(plr)
				end
			end
		end
	end
	-- Limpia objetos de jugadores que salieron.
	for plr in pairs(ObjetosESP) do
		if not Players:PlayerFromUserId(plr.UserId) then
			DestruirObjetoESP(plr)
		end
	end
end

local function ToggleESP(estado)
	if estado then
		if ESPActivo then
			return
		end
		ESPActivo = true
		pcall(function()
			if not ContenedorESP then
				local sg = Instance.new("ScreenGui")
				sg.Name = "ADVANCEDSPY_ESP"
				sg.ResetOnSpawn = false
				sg.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
				local parent = nil
				if type(gethui) == "function" then
					local ok, r = pcall(gethui)
					if ok and r then
						parent = r
					end
				end
				if not parent then
					parent = game:GetService("CoreGui")
				end
				sg.Parent = parent
				ContenedorESP = sg
			end
			ContenedorESP.Enabled = true
		end)
		if not ConnRender then
			ConnRender = RunService.RenderStepped:Connect(function()
				pcall(ActualizarESP)
			end)
			table.insert(Conexiones, ConnRender)
		end
		Aviso("ESP activado (o usa " .. Config.ComandoChat .. " en el chat).")
	elseif ESPActivo then
		ESPActivo = false
		if ConnRender then
			pcall(function()
				ConnRender:Disconnect()
			end)
			ConnRender = nil
		end
		for plr in pairs(ObjetosESP) do
			DestruirObjetoESP(plr)
		end
		if ContenedorESP then
			ContenedorESP.Enabled = false
		end
		Aviso("ESP desactivado.")
	end
	if BotonESP then
		pcall(function()
			BotonESP:Set(ESPActivo, true)
		end)
	end
end

-- Comando de chat /spy.
table.insert(Conexiones, LocalPlayer.Chatted:Connect(function(msg)
	if string.lower(tostring(msg)) == Config.ComandoChat then
		ToggleESP(not ESPActivo)
	end
end))

-- ============================================================================
-- GUI (Rayfield Gen2 + panel propio de registros)
-- ============================================================================

local function GetPanelParent()
	if type(gethui) == "function" then
		local ok, r = pcall(gethui)
		if ok and r then
			return r
		end
	end
	return game:GetService("CoreGui")
end

local function ViewportSize()
	local ok, vs = pcall(function()
		local cam = workspace.CurrentCamera
		return cam and cam.ViewportSize or Vector2.new(1200, 800)
	end)
	if ok and vs then
		return vs
	end
	return Vector2.new(1200, 800)
end

local function HacerDraggable(barra, marco)
	local arrastrando = false
	local inicioRaton = Vector2.zero
	local inicioPos = Vector2.zero
	barra.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			arrastrando = true
			inicioRaton = Vector2.new(input.Position.X, input.Position.Y)
			inicioPos = marco.AbsolutePosition
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if not arrastrando then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
			local vs = ViewportSize()
			local dx = input.Position.X - inicioRaton.X
			local dy = input.Position.Y - inicioRaton.Y
			local nx = math.clamp(inicioPos.X + dx, 0, math.max(vs.X - marco.AbsoluteSize.X, 0))
			local ny = math.clamp(inicioPos.Y + dy, 0, math.max(vs.Y - 30, 0))
			marco.Position = UDim2.fromOffset(nx, ny)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			arrastrando = false
		end
	end)
end

-- Fila de registro (click = seleccionar para Generar script).
local function CrearFila(reg, orden)
	if not PanelScroll then
		return
	end
	local ok = pcall(function()
		local fila = Instance.new("TextButton")
		fila.Size = UDim2.new(1, -4, 0, 20)
		fila.BackgroundColor3 = (Seleccionado == reg) and Color3.fromRGB(40, 90, 160) or Color3.fromRGB(28, 28, 38)
		fila.BorderSizePixel = 0
		fila.Font = Enum.Font.Code
		fila.TextSize = 13
		fila.TextColor3 = Color3.fromRGB(230, 230, 230)
		fila.TextXAlignment = Enum.TextXAlignment.Left
		fila.TextTruncate = Enum.TextTruncate.AtEnd
		fila.LayoutOrder = orden
		fila.Text = (Seleccionado == reg and "▶ " or "  ") .. reg.texto
		fila.Parent = PanelScroll
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0, 4)
		c.Parent = fila
		fila.MouseButton1Click:Connect(function()
			Seleccionado = reg
			if RefrescarLista then
				RefrescarLista()
			end
		end)
		reg.fila = fila
	end)
	if not ok then
		Critico("CrearFila fallo")
	end
end

-- Asignacion usada por RemoteSpy: agrega la fila si coincide con la busqueda.
AgregarFilaRegistro = function(reg)
	if not PanelScroll then
		return
	end
	if Busqueda ~= "" then
		local low = string.lower(reg.texto)
		if not string.find(low, string.lower(Busqueda), 1, true) then
			return
		end
	end
	CrearFila(reg, #Registros)
end

-- Reconstruccion completa (busqueda, limpiar, cambios).
RefrescarLista = function()
	if not PanelScroll then
		return
	end
	pcall(function()
		for _, h in ipairs(PanelScroll:GetChildren()) do
			if h:IsA("TextButton") then
				h:Destroy()
			end
		end
	end)
	local n = 0
	for _, reg in ipairs(Registros) do
		local visible = true
		if Busqueda ~= "" then
			local low = string.lower(reg.texto)
			visible = string.find(low, string.lower(Busqueda), 1, true) ~= nil
		end
		if visible then
			n = n + 1
			CrearFila(reg, n)
		end
	end
	if StatusLabel then
		StatusLabel.Text = string.format("Registros: %d visibles / %d total · omitidos anti-flood: %d · buscar: '%s'",
			n, #Registros, OmitidosRate, Busqueda)
	end
end

local function CrearPanel()
	if Panel then
		return
	end
	local ok, err = pcall(function()
		local sg = Instance.new("ScreenGui")
		sg.Name = "ADVANCEDSPY_PANEL"
		sg.ResetOnSpawn = false
		sg.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
		sg.Parent = GetPanelParent()

		local vs = ViewportSize()
		local x0 = math.clamp(vs.X - 560, 8, math.max(vs.X - 540, 8))
		local marco = Instance.new("Frame")
		marco.Size = UDim2.fromOffset(540, 420)
		marco.Position = UDim2.fromOffset(x0, 90)
		marco.BackgroundColor3 = Color3.fromRGB(16, 16, 22)
		marco.BackgroundTransparency = 0.06
		marco.BorderSizePixel = 0
		marco.Parent = sg
		local cm = Instance.new("UICorner")
		cm.CornerRadius = UDim.new(0, 8)
		cm.Parent = marco

		local barra = Instance.new("Frame")
		barra.Size = UDim2.new(1, 0, 0, 30)
		barra.BackgroundColor3 = Color3.fromRGB(24, 24, 32)
		barra.BorderSizePixel = 0
		barra.Parent = marco
		local cb = Instance.new("UICorner")
		cb.CornerRadius = UDim.new(0, 8)
		cb.Parent = barra

		local titulo = Instance.new("TextLabel")
		titulo.Size = UDim2.new(1, -80, 1, 0)
		titulo.Position = UDim2.new(0, 10, 0, 0)
		titulo.BackgroundTransparency = 1
		titulo.Font = Enum.Font.GothamBold
		titulo.TextSize = 13
		titulo.TextColor3 = Color3.fromRGB(120, 200, 255)
		titulo.TextXAlignment = Enum.TextXAlignment.Left
		titulo.Text = "AdvancedSpy · " .. NombreEjecutor .. " · registros"
		titulo.Parent = barra

		local botonHide = Instance.new("TextButton")
		botonHide.AnchorPoint = Vector2.new(1, 0)
		botonHide.Position = UDim2.new(1, -4, 0, 4)
		botonHide.Size = UDim2.new(0, 26, 0, 22)
		botonHide.BackgroundColor3 = Color3.fromRGB(45, 45, 58)
		botonHide.BorderSizePixel = 0
		botonHide.Font = Enum.Font.GothamBold
		botonHide.TextSize = 13
		botonHide.TextColor3 = Color3.fromRGB(220, 220, 220)
		botonHide.Text = "X"
		botonHide.Parent = barra
		local ch = Instance.new("UICorner")
		ch.CornerRadius = UDim.new(0, 6)
		ch.Parent = botonHide
		botonHide.MouseButton1Click:Connect(function()
			marco.Visible = false
		end)

		local scroll = Instance.new("ScrollingFrame")
		scroll.Position = UDim2.new(0, 8, 0, 34)
		scroll.Size = UDim2.new(1, -16, 1, -140)
		scroll.BackgroundTransparency = 1
		scroll.BorderSizePixel = 0
		scroll.ScrollBarThickness = 6
		scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
		scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
		scroll.Parent = marco
		local layout = Instance.new("UIListLayout")
		layout.SortOrder = Enum.SortOrder.LayoutOrder
		layout.Padding = UDim.new(0, 2)
		layout.Parent = scroll

		-- Caja de script de ejemplo / fallback de copia.
		local scriptBox = Instance.new("TextBox")
		scriptBox.Position = UDim2.new(0, 8, 1, -100)
		scriptBox.Size = UDim2.new(1, -16, 0, 74)
		scriptBox.BackgroundColor3 = Color3.fromRGB(22, 22, 30)
		scriptBox.BorderSizePixel = 0
		scriptBox.Font = Enum.Font.Code
		scriptBox.TextSize = 12
		scriptBox.TextColor3 = Color3.fromRGB(200, 230, 200)
		scriptBox.TextXAlignment = Enum.TextXAlignment.Left
		scriptBox.TextYAlignment = Enum.TextYAlignment.Top
		scriptBox.TextWrapped = true
		scriptBox.MultiLine = true
		scriptBox.PlaceholderText = "Script de ejemplo (se genera con 'Generar script' desde un registro seleccionado)"
		scriptBox.Text = ""
		scriptBox.Parent = marco
		local cs = Instance.new("UICorner")
		cs.CornerRadius = UDim.new(0, 6)
		cs.Parent = scriptBox

		local status = Instance.new("TextLabel")
		status.Position = UDim2.new(0, 8, 1, -22)
		status.Size = UDim2.new(1, -16, 0, 18)
		status.BackgroundTransparency = 1
		status.Font = Enum.Font.Gotham
		status.TextSize = 12
		status.TextColor3 = Color3.fromRGB(255, 210, 120)
		status.TextXAlignment = Enum.TextXAlignment.Left
		status.Text = "Listo. Buscar/Filtros en la ventana Rayfield."
		status.Parent = marco

		HacerDraggable(barra, marco)

		Panel = sg
		MarcoPanel = marco
		PanelScroll = scroll
		ScriptBox = scriptBox
		StatusLabel = status
	end)
	if not ok then
		Critico("CrearPanel fallo: " .. tostring(err))
	end
end

local function MostrarPanel()
	if MarcoPanel then
		MarcoPanel.Visible = true
	end
end

local function OcultarPanel()
	if MarcoPanel then
		MarcoPanel.Visible = false
	end
end

-- Script de ejemplo desde el registro seleccionado.
local function GenerarScript()
	if not Seleccionado then
		Aviso("Selecciona un registro primero (click en una fila).")
		return
	end
	local reg = Seleccionado
	local args = {}
	for i = 1, reg.args.n do
		table.insert(args, ValorLua(reg.args[i], 0))
	end
	local metodo = (reg.metodo == "OnClientEvent" or reg.metodo == "OnClientInvoke") and "FireServer" or reg.metodo
	if metodo ~= "FireServer" and metodo ~= "InvokeServer" then
		metodo = "FireServer"
	end
	local src = "-- Ejemplo generado por AdvancedSpy (" .. reg.timestamp .. ")\n"
		.. "local r = " .. ExprDeRuta(reg.ruta) .. "\n"
		.. "if r and r." .. metodo .. " then r:" .. metodo .. "(" .. table.concat(args, ", ") .. ") end"
	if ScriptBox then
		ScriptBox.Text = src
	end
	Aviso("Script de ejemplo generado (caja inferior).")
end

local function CopiarRegistros()
	local lineas = {}
	for _, reg in ipairs(Registros) do
		local visible = true
		if Busqueda ~= "" then
			local low = string.lower(reg.texto)
			visible = string.find(low, string.lower(Busqueda), 1, true) ~= nil
		end
		if visible then
			table.insert(lineas, reg.texto)
		end
	end
	if #lineas == 0 then
		Aviso("No hay registros para copiar.")
		return
	end
	CopiarTexto(table.concat(lineas, "\n"))
end

local function LimpiarRegistros()
	for _, reg in ipairs(Registros) do
		if reg.fila then
			pcall(function()
				reg.fila:Destroy()
			end)
		end
	end
	table.clear(Registros)
	Seleccionado = nil
	OmitidosRate = 0
	Aviso("Registros limpiados.")
end

-- Construccion de la ventana Rayfield Gen2 (controles).
local buildErrors = {}
local function Try(label, fn)
	local ok, err = pcall(fn)
	if not ok then
		table.insert(buildErrors, label .. ": " .. tostring(err))
		Critico(label .. ": " .. tostring(err))
	end
end

do
	local ok, err, listo = nil, nil, false
	task.spawn(function()
		ok, err = pcall(function()
			Window = Rayfield:CreateWindow({
				name = "AdvancedSpy",
				subtitle = "Executor: " .. NombreEjecutor,
				sidebarLayout = true,
				theme = "cobalt",
			})
		end)
		listo = true
	end)
	local t0 = os.clock()
	while not listo and (os.clock() - t0) < 12 do
		task.wait(0.1)
	end
	if not listo then
		local msg = "Rayfield:CreateWindow no respondio en 12 segundos (se colgo)."
			.. "\n\nEl loader de Rayfield Gen2 se traba construyendo la ventana en TU executor."
			.. "\nCorre la Prueba A (ventana minima) del mensaje de diagnostico para confirmarlo."
		Critico(msg)
		Canary("FALLO 5/6: CreateWindow COLGADO 12s (Gen2 + tu executor)")
		MostrarErrorCarga(msg)
		return
	end
	if not ok or not Window then
		local msg = "CreateWindow de Rayfield fallo: " .. tostring(err)
		Critico(msg)
		Canary("FALLO 5/6: " .. tostring(err))
		MostrarErrorCarga(msg)
		return
	end
	Canary("5/6 ventana OK - construyendo GUI y hooks")
end

local buildOk, buildErr = xpcall(function()
	local Tab
	Try("CreateTab", function()
		Tab = Window:CreateTab({ name = "Spy" })
	end)

	Try("Input buscar", function()
		Tab:CreateInput({
			name = "Buscar en registros",
			description = "Filtra por nombre, ruta, argumentos o tipos",
			value = "",
			placeholder = "FireServer, Remote, number...",
			flag = "AS_Buscar",
			callback = function(text)
				Busqueda = tostring(text or ""):match("^%s*(.-)%s*$") or ""
				if RefrescarLista then
					RefrescarLista()
				end
			end,
		})
	end)

	Try("Section registros", function()
		Tab:CreateSection({ name = "Registros" })
	end)
	Try("Btn limpiar", function()
		Tab:CreateButton({
			name = "Limpiar lista",
			description = "Borra todos los registros y la seleccion",
			callback = function()
				LimpiarRegistros()
			end,
		})
	end)
	Try("Btn copiar", function()
		Tab:CreateButton({
			name = "Copiar registros",
			description = "Copia los registros visibles (setclipboard; si falta, van a la caja)",
			callback = function()
				CopiarRegistros()
			end,
		})
	end)
	Try("Btn generar", function()
		Tab:CreateButton({
			name = "Generar script",
			description = "Genera un script de ejemplo desde el registro seleccionado",
			callback = function()
				GenerarScript()
			end,
		})
	end)
	Try("Btn mostrar panel", function()
		Tab:CreateButton({
			name = "Mostrar/Ocultar panel",
			description = "Muestra u oculta la ventana de registros",
			callback = function()
				if MarcoPanel then
					if MarcoPanel.Visible then
						OcultarPanel()
					else
						MostrarPanel()
					end
				end
			end,
		})
	end)

	Try("Section esp", function()
		Tab:CreateSection({ name = "ESP" })
	end)
	Try("Toggle esp", function()
		BotonESP = Tab:CreateToggle({
			name = "ESP jugadores",
			description = "Highlight + nombre/salud/distancia + tracers. Tambien con " .. Config.ComandoChat .. " en el chat",
			value = false,
			flag = "AS_ESP",
			callback = function(value)
				ToggleESP(value)
			end,
		})
	end)

	Try("Section sistema", function()
		Tab:CreateSection({ name = "Sistema" })
	end)
	Try("Btn estado", function()
		Tab:CreateButton({
			name = "Estado",
			description = "Resumen en el panel (executor, hooks, registros, ESP)",
			callback = function()
				local rutas = (NamecallInstalado and "namecall" or "")
					.. (IndexInstalado and "+index" or "")
					.. (NewIndexInstalado and "+newindex" or "")
				local msg = string.format(
					"Executor: %s | hooks: %s | registros: %d | omitidos: %d | ESP: %s",
					NombreEjecutor,
					rutas ~= "" and rutas or "solo OnClientEvent",
					#Registros,
					OmitidosRate,
					ESPActivo and "ON" or "OFF"
				)
				Aviso(msg)
			end,
		})
	end)
	Try("Btn desinstalar", function()
		Tab:CreateButton({
			name = "Desinstalar",
			description = "Restaura metatablas, desconecta todo y elimina las GUIs",
			callback = function()
				Desinstalar()
			end,
		})
	end)
end, debug.traceback)

if not buildOk then
	Critico("Construccion fallo: " .. tostring(buildErr))
	Canary("AVISO 5/6: GUI parcial - " .. tostring(buildErr))
end
if #buildErrors > 0 then
	Aviso("Piezas con error: " .. table.concat(buildErrors, " | "))
end

-- ============================================================================
-- Cleanup: desinstalacion completa
-- ============================================================================

Desinstalar = function()
	if Desinstalado then
		return
	end
	Desinstalado = true
	SpyActivo = false
	ESPActivo = false

	-- Desconecta todas las conexiones propias.
	for _, c in ipairs(Conexiones) do
		pcall(function()
			c:Disconnect()
		end)
	end
	table.clear(Conexiones)

	-- Destruye objetos y GUIs.
	for plr in pairs(ObjetosESP) do
		DestruirObjetoESP(plr)
	end
	if ContenedorESP then
		pcall(function()
			ContenedorESP:Destroy()
		end)
		ContenedorESP = nil
	end
	if Panel then
		pcall(function()
			Panel:Destroy()
		end)
		Panel = nil
		PanelScroll = nil
		ScriptBox = nil
		StatusLabel = nil
	end

	-- Restaura metatablas (solo si se uso la ruta getrawmetatable).
	if RawMT then
		pcall(setreadonly, RawMT, false)
		if NamecallOriginal then
			pcall(function()
				RawMT.__namecall = NamecallOriginal
			end)
		end
		if IndexOriginal then
			pcall(function()
				RawMT.__index = IndexOriginal
			end)
		end
		if NewIndexOriginal then
			pcall(function()
				RawMT.__newindex = NewIndexOriginal
			end)
		end
		pcall(setreadonly, RawMT, true)
	end
	-- Si se uso hookmetamethod: no existe API de deshook en el executor;
	-- los hooks quedan inerciales (SpyActivo=false => passthrough puro).
	-- Alternativa segura: reiniciar el executor para liberarlos.

	if Window then
		pcall(function()
			Window:Unload()
		end)
		Window = nil
	end

	local api = getgenv().AdvancedSpy
	if api then
		api.Desinstalado = true
	end
end

-- ============================================================================
-- API getgenv + arranque
-- ============================================================================

local okApi, errApi = pcall(function()
	getgenv().AdvancedSpy = {
		Version = "1.0.0",
		Executor = NombreEjecutor,
		Config = Config,
		Registros = Registros,
		Desinstalado = false,
		Limpiar = LimpiarRegistros,
		CopiarRegistros = CopiarRegistros,
		GenerarScript = GenerarScript,
		ToggleESP = ToggleESP,
		Mostrar = MostrarPanel,
		Ocultar = OcultarPanel,
		Desinstalar = Desinstalar,
	}
end)
if not okApi then
	Critico("getgenv().AdvancedSpy fallo: " .. tostring(errApi))
	Canary("FALLO API getgenv: " .. tostring(errApi))
	MostrarErrorCarga("getgenv().AdvancedSpy fallo: " .. tostring(errApi))
end

-- Crear panel de registros y arrancar el spy (bajo pcall: ningun fallo
-- silencioso; si algo revienta, caja visible en vez de nada).
local okArranque, errArranque = pcall(function()
	CrearPanel()
	local rutasHooks = InstalarHooks()
	EscanearRemotes()
	if not RescanCorriendo then
		RescanCorriendo = true
		task.spawn(function()
			while not Desinstalado do
				task.wait(Config.RescanSegundos)
				if not Desinstalado and not IndexInstalado then
					-- Sin hook index: escaneo de respaldo para remotes nuevos.
					EscanearRemotes()
				end
			end
		end)
	end

	Aviso("AdvancedSpy cargado · executor: " .. NombreEjecutor .. " · hooks: " .. rutasHooks)
	RefrescarLista()
end)
if okArranque then
	Canary("6/6 LISTO - AdvancedSpy corriendo · executor: " .. NombreEjecutor .. " · (esta etiqueta se puede ignorar)")
else
	Critico("arranque final fallo: " .. tostring(errArranque))
	Canary("FALLO 6/6: " .. tostring(errArranque))
	MostrarErrorCarga("Error al iniciar paneles/hooks: " .. tostring(errArranque))
end
