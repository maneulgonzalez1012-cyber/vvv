-- SIMPLE SPY | Espia y buscador universal para cualquier juego (Rayfield Gen2).
-- Tres herramientas simples para encontrar lo que se busca sin complicarse:
--   1) Buscar instancias: nombre/atributo -> rutas en ReplicatedStorage,
--      Workspace y PlayerGui (Roblox estandar, funciona en cualquier executor).
--   2) Buscar tablas (GC): tablas vivientes cuyas claves contengan la palabra
--      (encuentra chasis/modulos tipo GearSpeeds en cualquier juego).
--      Usa getgc: si el executor no lo tiene, se avisa y queda desactivado.
--   3) Espia de remotes:
--      - servidor->cliente: RemoteEvent.OnClientEvent (Roblox estandar).
--      - cliente->servidor: hook __namecall (hookmetamethod) para ver
--        FireServer/InvokeServer. Si el executor no lo tiene, modo parcial.
-- Filtro por palabra clave: vacio = imprime todo.
--
-- Loadstring:
-- loadstring(game:HttpGet("https://raw.githubusercontent.com/maneulgonzalez1012-cyber/vvv/arena/13c29f42-vvv/roblox/simple_spy.lua"))()

if getgenv().SIMPLESPY_LOADED then
	warn("[SPY] SimpleSpy ya esta cargado.")
	return
end

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local LocalPlayer = Players.LocalPlayer

-- Estado compartido.
local Palabra = ""
local Espia = false
local EspiaLoop = false
local hookInstalado = false
local EventosLog = 0
local BusqInstancias = 0
local BusqTablas = 0
local RemotesListados = 0

local conectados = {}
local conexiones = {}

local kwRemote = {
	"seat", "spawn", "flip", "light", "drive", "throttle", "gear", "shift",
	"speed", "torque", "engine", "brake", "turbo", "upgrade", "tune",
	"stats", "control", "velocity", "jump", "race", "collect",
}

-- ============================================================
-- Formato compacto de valores/argumentos
-- ============================================================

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
	end
	return t
end

local function fmtArgs(...)
	local partes = {}
	local n = select("#", ...)
	for i = 1, math.min(n, 8) do
		table.insert(partes, fmtValor((select(i, ...))))
	end
	if n > 8 then
		table.insert(partes, "... +" .. (n - 8))
	end
	return table.concat(partes, ", ")
end

-- ============================================================
-- Rayfield Gen2 + Notify (definido ANTES de las funciones que lo usan)
-- ============================================================

local Rayfield
do
	local ok, result = pcall(function()
		return loadstring(game:HttpGet("https://sirius.menu/gen2"))()
	end)
	if not ok or not result then
		warn("[SPY] No se pudo cargar Rayfield Gen2: " .. tostring(result))
		return
	end
	Rayfield = result
end
getgenv().SIMPLESPY_LOADED = true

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
			name = "SimpleSpy",
			subtitle = "Buscar + espiar cualquier juego",
			sidebarLayout = true,
			theme = "cobalt",
		})
	end)
	if not ok or not Window then
		warn("[SPY] CreateWindow fallo: " .. tostring(err))
		getgenv().SIMPLESPY_LOADED = nil
		return
	end
end

-- ============================================================
-- 1) Buscar instancias (Roblox estandar)
-- ============================================================

local function contieneNombre(d, low)
	local match = false
	pcall(function()
		if string.find(string.lower(d.Name), low, 1, true) then
			match = true
		end
		if not match then
			for k in pairs(d:GetAttributes()) do
				if string.find(string.lower(k), low, 1, true) then
					match = true
					break
				end
			end
		end
	end)
	return match
end

local function BuscarInstancias()
	if Palabra == "" then
		Notify("SimpleSpy", "Escribe una palabra clave en el campo primero.", 5)
		return
	end
	local low = string.lower(Palabra)
	local hits = {}
	local contenedores = { ReplicatedStorage, Workspace }
	local pg = LocalPlayer:FindFirstChild("PlayerGui")
	if pg then
		table.insert(contenedores, pg)
	end
	local ok = pcall(function()
		for _, cont in ipairs(contenedores) do
			for _, d in ipairs(cont:GetDescendants()) do
				if contieneNombre(d, low) then
					table.insert(hits, d)
				end
			end
		end
	end)
	if not ok then
		Notify("SimpleSpy", "Error al escanear instancias (consola).", 6)
		return
	end
	BusqInstancias = #hits
	print("[SPY] Instancias con '" .. Palabra .. "': " .. #hits)
	local tope = math.min(#hits, 60)
	for i = 1, tope do
		local d = hits[i]
		local okF, ruta = pcall(function()
			return d:GetFullName()
		end)
		print("  " .. (okF and ruta or tostring(d)) .. "  [" .. d.ClassName .. "]")
	end
	if #hits > tope then
		print("  ... +" .. (#hits - tope) .. " mas")
	end
	Notify("SimpleSpy", "Instancias: " .. #hits .. " (detalle en consola F9)", 6)
end

-- ============================================================
-- 2) Buscar tablas vivientes por claves (getgc, con gating)
-- ============================================================

local function BuscarTablas()
	if type(getgc) ~= "function" then
		Notify("SimpleSpy", "getgc no disponible: busqueda de tablas desactivada en este executor.", 7)
		return
	end
	if Palabra == "" then
		Notify("SimpleSpy", "Escribe una palabra clave en el campo primero.", 5)
		return
	end
	local low = string.lower(Palabra)
	local ok, lista = pcall(getgc, true)
	if not ok or type(lista) ~= "table" then
		Notify("SimpleSpy", "getgc fallo (consola).", 6)
		return
	end
	local n = 0
	local impresos = 0
	for _, v in pairs(lista) do
		if type(v) == "table" then
			local okT, claves = pcall(function()
				local ks = {}
				local total = 0
				for k, val in pairs(v) do
					if type(k) == "string" and string.find(string.lower(k), low, 1, true) then
						total = total + 1
						if #ks < 10 then
							table.insert(ks, k .. "=" .. fmtValor(val))
						end
					end
				end
				if total > #ks then
					table.insert(ks, "... +" .. (total - #ks))
				end
				return ks
			end)
			if okT and #claves > 0 then
				n = n + 1
				if impresos < 40 then
					impresos = impresos + 1
					print("[SPY] tabla " .. tostring(v) .. " :: " .. table.concat(claves, ", "))
				end
			end
		end
	end
	BusqTablas = n
	print("[SPY] Tablas con claves '" .. Palabra .. "': " .. n .. (n > impresos and (" (impresas " .. impresos .. ")") or ""))
	Notify("SimpleSpy", "Tablas GC: " .. n .. " (detalle en consola F9)", 6)
end

-- ============================================================
-- 3) Listar remotes + Espia de remotes
-- ============================================================

local function marcarRemote(nombre)
	local low = string.lower(nombre)
	for _, k in ipairs(kwRemote) do
		if string.find(low, k, 1, true) then
			return "  <-- " .. k
		end
	end
	return ""
end

local function ListarRemotes()
	local rutas = { ReplicatedStorage, Workspace }
	local n = 0
	print("[SPY] == Remotes (ReplicatedStorage + Workspace) ==")
	local ok = pcall(function()
		for _, cont in ipairs(rutas) do
			for _, d in ipairs(cont:GetDescendants()) do
				if d:IsA("RemoteEvent") or d:IsA("RemoteFunction") then
					n = n + 1
					if n <= 80 then
						print("  " .. d.ClassName .. " " .. d:GetFullName() .. marcarRemote(d.Name))
					end
				end
			end
		end
	end)
	if not ok then
		Notify("SimpleSpy", "Error al listar remotes (consola).", 6)
		return
	end
	RemotesListados = n
	print("[SPY] Total remotes: " .. n .. (n > 80 and " (impresos 80)" or ""))
	Notify("SimpleSpy", "Remotes: " .. n .. " (detalle en consola F9)", 6)
end

local function Emitir(linea, paraFiltro)
	local low = string.lower(paraFiltro)
	if Palabra == "" or string.find(low, string.lower(Palabra), 1, true) then
		EventosLog = EventosLog + 1
		print("[SPY] " .. linea)
	end
end

local function Registrar(metodo, rem, ...)
	local path = tostring(rem)
	pcall(function()
		path = rem:GetFullName()
	end)
	local args = fmtArgs(...)
	Emitir(metodo .. " " .. path .. " | " .. args, path .. " " .. args)
end

local function ConectarTodos()
	local n = 0
	pcall(function()
		for _, cont in ipairs({ ReplicatedStorage, Workspace }) do
			for _, d in ipairs(cont:GetDescendants()) do
				if d:IsA("RemoteEvent") and not conectados[d] then
					conectados[d] = true
					local okC, conn = pcall(function()
						return d.OnClientEvent:Connect(function(...)
							if Espia then
								Registrar("OnClientEvent", d, ...)
							end
						end)
					end)
					if okC and conn then
						table.insert(conexiones, conn)
						n = n + 1
					end
				end
			end
		end
	end)
	return n
end

-- Hook cliente->servidor: solo si el executor lo permite.
local function instalarHook()
	if hookInstalado then
		return true
	end
	if type(hookmetamethod) ~= "function" or type(getnamecallmethod) ~= "function" or type(newcclosure) ~= "function" then
		return false
	end
	local ok = pcall(function()
		local old
		old = hookmetamethod(game, "__namecall", newcclosure(function(self, ...)
			local metodo = getnamecallmethod()
			if Espia and (metodo == "FireServer" or metodo == "InvokeServer") then
				local okE, esRemote = pcall(function()
					return self:IsA("RemoteEvent") or self:IsA("RemoteFunction")
				end)
				if okE and esRemote then
					pcall(Registrar, metodo, self, ...)
				end
			end
			return old(self, ...)
		end))
	end)
	hookInstalado = ok
	return ok
end

local function ToggleEspia(estado)
	if estado then
		Espia = true
		EspiaLoop = true
		local n = ConectarTodos()
		local completo = instalarHook()
		local modo = completo and "completo (OnClientEvent + FireServer)" or "parcial (solo OnClientEvent: sin hookmetamethod)"
		Notify("SimpleSpy", "Espia activo: " .. modo .. " | remotes: " .. n, 8)
		print("[SPY] Espia activo. " .. modo .. " | filtro='" .. Palabra .. "' (vacio = todo)")
		task.spawn(function()
			while EspiaLoop do
				ConectarTodos()
				task.wait(5)
			end
		end)
	else
		Espia = false
		EspiaLoop = false
		for _, c in ipairs(conexiones) do
			pcall(function()
				c:Disconnect()
			end)
		end
		table.clear(conexiones)
		table.clear(conectados)
		Notify("SimpleSpy", "Espia apagado. Eventos impresos: " .. EventosLog, 6)
		print("[SPY] Espia apagado. Eventos impresos: " .. EventosLog)
	end
end

local function Estado()
	local modo = hookInstalado and "completo" or "parcial"
	local msg = string.format(
		"palabra='%s' | espia=%s | modo=%s | eventos=%d | instancias=%d | tablas=%d | remotes=%d",
		Palabra,
		tostring(Espia),
		modo,
		EventosLog,
		BusqInstancias,
		BusqTablas,
		RemotesListados
	)
	Notify("SimpleSpy", msg, 8)
	print("[SPY] Estado: " .. msg)
end

local function Descargar()
	ToggleEspia(false)
	getgenv().SIMPLESPY_LOADED = nil
	pcall(function()
		Window:Unload()
	end)
	print("[SPY] Descargado.")
end

-- ============================================================
-- GUI
-- ============================================================

local buildErrors = {}
local function Try(label, fn)
	local ok, err = pcall(fn)
	if not ok then
		table.insert(buildErrors, label .. ": " .. tostring(err))
		warn("[SPY] " .. label .. " fallo: " .. tostring(err))
	end
end

local buildOk, buildErr = xpcall(function()
	local Tab
	Try("CreateTab", function()
		Tab = Window:CreateTab({ name = "Spy" })
	end)

	Try("Input palabra", function()
		Tab:CreateInput({
			name = "Palabra clave",
			description = "Filtra busquedas y el espia (vacio = todo). Ej: gear, stats, torque",
			value = "",
			placeholder = "gear, stats, torque...",
			flag = "SPY_Word",
			callback = function(text)
				Palabra = tostring(text or ""):match("^%s*(.-)%s*$") or ""
				print("[SPY] Palabra clave = '" .. Palabra .. "'")
			end,
		})
	end)

	Try("Section buscar", function()
		Tab:CreateSection({ name = "Buscar" })
	end)
	Try("Btn instancias", function()
		Tab:CreateButton({
			name = "Buscar instancias",
			description = "Nombre/atributo en ReplicatedStorage + Workspace + PlayerGui",
			callback = function()
				BuscarInstancias()
			end,
		})
	end)
	Try("Btn tablas", function()
		Tab:CreateButton({
			name = "Buscar tablas (GC)",
			description = "Tablas vivientes con claves de la palabra (getgc). Encuentra chasis/modulos",
			callback = function()
				BuscarTablas()
			end,
		})
	end)
	Try("Btn remotes", function()
		Tab:CreateButton({
			name = "Listar remotes",
			description = "Todos los RemoteEvent/RemoteFunction con su ruta",
			callback = function()
				ListarRemotes()
			end,
		})
	end)

	Try("Section espia", function()
		Tab:CreateSection({ name = "Espia" })
	end)
	Try("Toggle espia", function()
		Tab:CreateToggle({
			name = "Espiar remotes",
			description = "servidor->cliente siempre; FireServer/InvokeServer si hay hookmetamethod",
			value = false,
			flag = "SPY_On",
			callback = function(value)
				ToggleEspia(value)
			end,
		})
	end)
	Try("Btn estado", function()
		Tab:CreateButton({
			name = "Estado",
			description = "Filtro, modo, contadores",
			callback = function()
				Estado()
			end,
		})
	end)
	Try("Btn descargar", function()
		Tab:CreateButton({
			name = "Descargar",
			description = "Apaga el espia y cierra la interfaz",
			callback = function()
				Descargar()
			end,
		})
	end)
end, debug.traceback)

if not buildOk then
	warn("[SPY] Construccion fallo: " .. tostring(buildErr))
end
if #buildErrors > 0 then
	warn("[SPY] Piezas con error: " .. table.concat(buildErrors, " | "))
else
	print("[SPY] SimpleSpy listo. Palabra clave -> Buscar / activa Espiar remotes.")
end
