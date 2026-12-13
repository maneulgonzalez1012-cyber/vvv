-- SIMPLE SPY COMPLETO | Espia universal estilo SimpleSpy real (Rayfield Gen2).
-- Features:
--   1) Lista GUI de eventos en vivo (panel a la derecha, click = copiar linea).
--   2) Espia de remotes: FireServer/InvokeServer (hook __namecall, con
--      resultados de InvokeServer) + OnClientEvent (Roblox estandar).
--   3) Remote-to-Script (R2S): genera el script del ultimo evento y lo copia.
--   4) Repetir el ultimo remote (FireServer/InvokeServer con los args logueados).
--   5) Descompilar: busca scripts por palabra clave y llama a decompile
--      (gated); si hay writefile, guarda en SimpleSpy/*.lua.
--   6) Buscar instancias / buscar tablas GC / listar remotes / excluir remote /
--      guardar log / function info en los args (debug.getinfo, gated).
-- Filtro por palabra clave (vacio = todo). Gating: cada API del executor se
-- comprueba antes de usarse y se avisa si falta.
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
local Descompilados = 0

local Eventos = {}       -- {metodo, path, pack, linea, copiable}
local Excluidos = {}     -- path -> true (ExcludeRemote estilo SimpleSpy)
local conectados = {}
local conexiones = {}
local MAX_EVENTOS = 200

local kwRemote = {
	"seat", "spawn", "flip", "light", "drive", "throttle", "gear", "shift",
	"speed", "torque", "engine", "brake", "turbo", "upgrade", "tune",
	"stats", "control", "velocity", "jump", "race", "collect",
}

local SERVICIOS = {
	ReplicatedStorage = true, Workspace = true, Players = true, Lighting = true,
	ServerStorage = true, ServerScriptService = true, StarterGui = true,
	StarterPack = true, SoundService = true, Teams = true,
}

-- ============================================================
-- Formato de valores (con function info si debug.getinfo existe)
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
			subtitle = "Espia completo + descompilador",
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
-- Panel GUI de eventos (instancias estandar de Roblox)
-- ============================================================

local Panel = nil
local PanelScroll = nil
local PanelTitulo = nil
local FilaRefs = {}

local function GetPanelParent()
	if type(gethui) == "function" then
		local ok, r = pcall(gethui)
		if ok and r then
			return r
		end
	end
	local ok, cg = pcall(function()
		return game:GetService("CoreGui")
	end)
	if ok and cg then
		return cg
	end
	return LocalPlayer:FindFirstChild("PlayerGui")
end

local function CopiarTexto(txt)
	if type(setclipboard) == "function" then
		local ok = pcall(setclipboard, txt)
		if ok then
			Notify("SimpleSpy", "Copiado al portapapeles", 3)
			return
		end
	end
	if type(toclipboard) == "function" then
		local ok = pcall(toclipboard, txt)
		if ok then
			Notify("SimpleSpy", "Copiado al portapapeles", 3)
			return
		end
	end
	print("[SPY] (sin portapapeles) texto:\n" .. txt)
	Notify("SimpleSpy", "Sin setclipboard: texto en consola (F9)", 5)
end

local function CrearPanel()
	if Panel then
		return Panel
	end
	local ok, err = pcall(function()
		local sg = Instance.new("ScreenGui")
		sg.Name = "SIMPLESPY_PANEL"
		sg.ResetOnSpawn = false
		sg.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
		sg.Parent = GetPanelParent()

		local frame = Instance.new("Frame")
		frame.AnchorPoint = Vector2.new(1, 0)
		frame.Position = UDim2.new(1, -10, 0, 80)
		frame.Size = UDim2.new(0, 470, 0, 330)
		frame.BackgroundColor3 = Color3.fromRGB(16, 16, 22)
		frame.BackgroundTransparency = 0.12
		frame.BorderSizePixel = 0
		frame.Parent = sg
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 8)
		corner.Parent = frame

		local titulo = Instance.new("TextLabel")
		titulo.Size = UDim2.new(1, -12, 0, 24)
		titulo.Position = UDim2.new(0, 12, 0, 5)
		titulo.BackgroundTransparency = 1
		titulo.Font = Enum.Font.GothamBold
		titulo.TextSize = 14
		titulo.TextColor3 = Color3.fromRGB(120, 200, 255)
		titulo.TextXAlignment = Enum.TextXAlignment.Left
		titulo.Text = "SimpleSpy - eventos (click = copiar)"
		titulo.Parent = frame

		local scroll = Instance.new("ScrollingFrame")
		scroll.Position = UDim2.new(0, 8, 0, 32)
		scroll.Size = UDim2.new(1, -16, 1, -40)
		scroll.BackgroundTransparency = 1
		scroll.BorderSizePixel = 0
		scroll.ScrollBarThickness = 6
		scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
		scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
		scroll.Parent = frame

		local layout = Instance.new("UIListLayout")
		layout.SortOrder = Enum.SortOrder.LayoutOrder
		layout.Padding = UDim.new(0, 2)
		layout.Parent = scroll

		Panel = sg
		PanelScroll = scroll
		PanelTitulo = titulo
	end)
	if not ok then
		warn("[SPY] Panel fallo: " .. tostring(err))
		return nil
	end
	return Panel
end

local function AgregarFila(ev)
	if not Panel or not PanelScroll then
		return
	end
	local ok = pcall(function()
		local fila = Instance.new("TextButton")
		fila.Size = UDim2.new(1, -4, 0, 20)
		fila.BackgroundColor3 = Color3.fromRGB(28, 28, 38)
		fila.BorderSizePixel = 0
		fila.Font = Enum.Font.Code
		fila.TextSize = 13
		fila.TextColor3 = Color3.fromRGB(230, 230, 230)
		fila.TextXAlignment = Enum.TextXAlignment.Left
		fila.TextTruncate = Enum.TextTruncate.AtEnd
		fila.LayoutOrder = -EventosLog
		fila.Text = "  " .. ev.linea
		fila.Parent = PanelScroll
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0, 4)
		c.Parent = fila
		fila.MouseButton1Click:Connect(function()
			CopiarTexto(ev.linea)
		end)
		table.insert(FilaRefs, fila)
		while #FilaRefs > MAX_EVENTOS do
			local vieja = table.remove(FilaRefs, 1)
			pcall(function()
				vieja:Destroy()
			end)
		end
		if PanelTitulo then
			PanelTitulo.Text = "SimpleSpy - " .. EventosLog .. " eventos (click = copiar)"
		end
	end)
	if not ok then
		warn("[SPY] Fila fallo.")
	end
end

-- ============================================================
-- Rutas y Remote-to-Script (R2S)
-- ============================================================

local function ResolverRuta(path)
	local actual = game
	for s in string.gmatch(path, "[^%.]+") do
		local ok, hijo = pcall(function()
			return actual:FindFirstChild(s)
		end)
		if not ok or not hijo then
			return nil
		end
		actual = hijo
	end
	if actual ~= game then
		return actual
	end
	return nil
end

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

local function ScriptDeEvento(ev)
	local args = {}
	for i = 1, ev.pack.n do
		table.insert(args, ValorLua(ev.pack[i], 0))
	end
	return "local r = " .. ExprDeRuta(ev.path) .. "\n"
		.. "if r then r:" .. ev.metodo .. "(" .. table.concat(args, ", ") .. ") end"
		.. " --[=[ " .. ev.path .. " ]=]"
end

-- ============================================================
-- Registro de eventos (filtro + excluidos + cap + panel)
-- ============================================================

local function Emitir(linea, paraFiltro, ev)
	if Excluidos[ev.path] then
		return
	end
	local low = string.lower(paraFiltro)
	if Palabra ~= "" and not string.find(low, string.lower(Palabra), 1, true) then
		return
	end
	EventosLog = EventosLog + 1
	table.insert(Eventos, ev)
	while #Eventos > MAX_EVENTOS do
		table.remove(Eventos, 1)
	end
	print("[SPY] " .. linea)
	AgregarFila(ev)
end

local function Registrar(metodo, rem, pack)
	local path = tostring(rem)
	pcall(function()
		path = rem:GetFullName()
	end)
	local args = fmtPack(pack)
	local linea = metodo .. " " .. path .. " | " .. args
	Emitir(linea, path .. " " .. args, {
		metodo = metodo,
		path = path,
		pack = pack,
		linea = linea,
	})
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
		Notify("SimpleSpy", "getgc no disponible: busqueda de tablas desactivada.", 7)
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
								local pack = table.pack(...)
								local path = tostring(d)
								pcall(function()
									path = d:GetFullName()
								end)
								local args = fmtPack(pack)
								local linea = "OnClientEvent " .. path .. " | " .. args
								Emitir(linea, path .. " " .. args, {
									metodo = "OnClientEvent",
									path = path,
									pack = pack,
									linea = linea,
								})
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
-- InvokeServer devuelve resultados capturados en el log.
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
					if metodo == "InvokeServer" then
						local pack = table.pack(old(self, ...))
						pcall(Registrar, metodo, self, pack)
						return table.unpack(pack, 1, pack.n)
					end
					pcall(Registrar, metodo, self, table.pack(...))
					return old(self, ...)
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
		CrearPanel()
		if Panel then
			Panel.Enabled = true
		end
		local n = ConectarTodos()
		local completo = instalarHook()
		local modo = completo and "completo (OnClientEvent + FireServer + resultados Invoke)" or "parcial (solo OnClientEvent: sin hookmetamethod)"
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
		if Panel then
			Panel.Enabled = false
		end
		Notify("SimpleSpy", "Espia apagado. Eventos: " .. EventosLog, 6)
		print("[SPY] Espia apagado. Eventos: " .. EventosLog)
	end
end

-- ============================================================
-- 4) Acciones sobre el ultimo evento: repetir / R2S / excluir
-- ============================================================

local function UltimoEvento()
	return Eventos[#Eventos]
end

local function RepetirUltimo()
	local ev = UltimoEvento()
	if not ev then
		Notify("SimpleSpy", "No hay eventos todavia.", 5)
		return
	end
	if ev.metodo ~= "FireServer" and ev.metodo ~= "InvokeServer" then
		Notify("SimpleSpy", "Solo se repiten FireServer/InvokeServer (ultimo: " .. ev.metodo .. ").", 6)
		return
	end
	local inst = ResolverRuta(ev.path)
	if not inst then
		Notify("SimpleSpy", "Ruta no encontrada: " .. ev.path, 6)
		return
	end
	local ok, res = pcall(function()
		return inst[ev.metodo](inst, table.unpack(ev.pack, 1, ev.pack.n))
	end)
	if ok then
		Notify("SimpleSpy", "Repetido: " .. ev.metodo .. " " .. ev.path, 5)
		if ev.metodo == "InvokeServer" then
			print("[SPY] InvokeServer resultados: " .. fmtPack(table.pack(res)))
		end
	else
		Notify("SimpleSpy", "Error al repetir: " .. tostring(res):sub(1, 90), 6)
	end
end

local function CopiarUltimoScript()
	local ev = UltimoEvento()
	if not ev then
		Notify("SimpleSpy", "No hay eventos todavia.", 5)
		return
	end
	if ev.metodo ~= "FireServer" and ev.metodo ~= "InvokeServer" then
		Notify("SimpleSpy", "R2S solo para FireServer/InvokeServer (ultimo: " .. ev.metodo .. ").", 6)
		return
	end
	local src = ScriptDeEvento(ev)
	print("[SPY] R2S:\n" .. src)
	CopiarTexto(src)
end

local function ExcluirUltimo()
	local ev = UltimoEvento()
	if not ev then
		Notify("SimpleSpy", "No hay eventos todavia.", 5)
		return
	end
	Excluidos[ev.path] = true
	local n = 0
	for _ in pairs(Excluidos) do
		n = n + 1
	end
	Notify("SimpleSpy", "Excluido: " .. ev.path .. " (" .. n .. " en total)", 6)
end

local function GuardarLog()
	if type(makefolder) ~= "function" or type(writefile) ~= "function" then
		Notify("SimpleSpy", "Sin makefolder/writefile: no se puede guardar archivo.", 7)
		return
	end
	local lineas = {}
	for _, ev in ipairs(Eventos) do
		table.insert(lineas, ev.linea)
	end
	pcall(makefolder, "SimpleSpy")
	local ok = pcall(writefile, "SimpleSpy/log.txt", table.concat(lineas, "\n"))
	if ok then
		Notify("SimpleSpy", "Guardado SimpleSpy/log.txt (" .. #Eventos .. " eventos)", 6)
	else
		Notify("SimpleSpy", "Error al escribir log.txt", 6)
	end
end

-- ============================================================
-- 5) Descompilador (decompile gated + guardado writefile)
-- ============================================================

local function Descompilar()
	if type(decompile) ~= "function" then
		Notify("SimpleSpy", "decompile no disponible en este executor.", 7)
		return
	end
	if Palabra == "" then
		Notify("SimpleSpy", "Escribe una palabra clave (nombre del script) primero.", 6)
		return
	end
	local low = string.lower(Palabra)
	local encontrados = {}
	local contenedores = { ReplicatedStorage, Workspace }
	local pg = LocalPlayer:FindFirstChild("PlayerGui")
	if pg then
		table.insert(contenedores, pg)
	end
	local okScan = pcall(function()
		for _, cont in ipairs(contenedores) do
			for _, d in ipairs(cont:GetDescendants()) do
				if (d:IsA("ModuleScript") or d:IsA("LocalScript") or d:IsA("Script"))
					and string.find(string.lower(d.Name), low, 1, true) then
					table.insert(encontrados, d)
				end
			end
		end
	end)
	if not okScan then
		Notify("SimpleSpy", "Error al escanear scripts (consola).", 6)
		return
	end
	if #encontrados == 0 then
		Notify("SimpleSpy", "0 scripts con '" .. Palabra .. "'.", 6)
		return
	end
	local guardar = type(makefolder) == "function" and type(writefile) == "function"
	if guardar then
		pcall(makefolder, "SimpleSpy")
	end
	local okCount = 0
	local failCount = 0
	local tope = math.min(#encontrados, 10)
	for i = 1, tope do
		local d = encontrados[i]
		local okD, src = pcall(decompile, d)
		if okD and type(src) == "string" then
			okCount = okCount + 1
			local ruta = d:GetFullName()
			print("[SPY] ===== " .. ruta .. " (" .. #src .. " chars) =====")
			if #src > 6000 then
				print(src:sub(1, 6000))
				print("[SPY] ... [+truncado en consola" .. (guardar and ", completo en archivo" or "") .. "]")
			else
				print(src)
			end
			if guardar then
				local nombre = (ruta:gsub("[^%w_%-]", "_")) .. ".lua"
				local okW = pcall(writefile, "SimpleSpy/" .. nombre, src)
				if okW then
					print("[SPY] guardado: SimpleSpy/" .. nombre)
				end
			end
		else
			failCount = failCount + 1
		end
	end
	Descompilados = Descompilados + okCount
	local msg = string.format(
		"Descompilados: %d/%d%s%s%s",
		okCount,
		tope,
		failCount > 0 and (" | fallos " .. failCount) or "",
		guardar and " | en SimpleSpy/" or " | en consola",
		#encontrados > tope and (" | +" .. (#encontrados - tope) .. " mas (sube el tope o maspecifico)") or ""
	)
	print("[SPY] " .. msg)
	Notify("SimpleSpy", msg, 8)
end

local function Estado()
	local modo = hookInstalado and "completo" or "parcial"
	local nExcl = 0
	for _ in pairs(Excluidos) do
		nExcl = nExcl + 1
	end
	local msg = string.format(
		"palabra='%s' | espia=%s | modo=%s | eventos=%d | excluidos=%d | instancias=%d | tablas=%d | remotes=%d | decomp=%d",
		Palabra,
		tostring(Espia),
		modo,
		EventosLog,
		nExcl,
		BusqInstancias,
		BusqTablas,
		RemotesListados,
		Descompilados
	)
	Notify("SimpleSpy", msg, 9)
	print("[SPY] Estado: " .. msg)
end

local function Descargar()
	ToggleEspia(false)
	if Panel then
		pcall(function()
			Panel:Destroy()
		end)
		Panel = nil
		PanelScroll = nil
		PanelTitulo = nil
		FilaRefs = {}
	end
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
			description = "Filtra busquedas, descompilar y el espia (vacio = todo). Ej: gear, stats",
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

	Try("Section descompilar", function()
		Tab:CreateSection({ name = "Descompilador" })
	end)
	Try("Btn descompilar", function()
		Tab:CreateButton({
			name = "Descompilar scripts",
			description = "Busca Module/Local/Script por la palabra y los decompile (writefile guarda en SimpleSpy/)",
			callback = function()
				Descompilar()
			end,
		})
	end)

	Try("Section espia", function()
		Tab:CreateSection({ name = "Espia" })
	end)
	Try("Toggle espia", function()
		Tab:CreateToggle({
			name = "Espiar remotes",
			description = "Lista GUI en vivo; FireServer/InvokeServer si hay hookmetamethod",
			value = false,
			flag = "SPY_On",
			callback = function(value)
				ToggleEspia(value)
			end,
		})
	end)
	Try("Btn repetir", function()
		Tab:CreateButton({
			name = "Repetir ultimo remote",
			description = "Vuelve a disparar el ultimo FireServer/InvokeServer con sus argumentos",
			callback = function()
				RepetirUltimo()
			end,
		})
	end)
	Try("Btn r2s", function()
		Tab:CreateButton({
			name = "Copiar ultimo (R2S)",
			description = "Genera el script del ultimo evento (Remote-to-Script) y lo copia",
			callback = function()
				CopiarUltimoScript()
			end,
		})
	end)
	Try("Btn excluir", function()
		Tab:CreateButton({
			name = "Excluir ultimo remote",
			description = "Deja de logear ese remote (estilo ExcludeRemote)",
			callback = function()
				ExcluirUltimo()
			end,
		})
	end)
	Try("Btn guardar log", function()
		Tab:CreateButton({
			name = "Guardar log",
			description = "Escribe SimpleSpy/log.txt con los eventos (writefile)",
			callback = function()
				GuardarLog()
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
			description = "Apaga el espia, borra el panel y cierra la interfaz",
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
	print("[SPY] SimpleSpy completo listo.")
	print("[SPY] Flujo: palabra -> Buscar/Descompilar | toggle Espiar -> click en fila = copiar | R2S/Repetir sobre el ultimo.")
end
