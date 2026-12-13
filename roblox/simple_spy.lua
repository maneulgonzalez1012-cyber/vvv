-- SIMPLE SPY COMPLETO v2 | Espia universal estilo SimpleSpy real (Rayfield Gen2).
-- SIN nada en la consola de Roblox (F9): todo va a la consola propia de la GUI.
--
-- GUI custom "SimpleSpy" (arrastrable + minimizable + ocultable):
--   Pestana "Remotes": lista en vivo de eventos (click = copiar linea).
--   Pestana "Consola": TODO el output del script (busquedas, descompilar,
--                      R2S, estado, eventos...), click = copiar linea.
-- Controles en la ventana Rayfield Gen2 (pestanas Spy).
--
-- Features:
--   1) Espia: FireServer/InvokeServer (hook __namecall, con resultados de
--      InvokeServer) + OnClientEvent (Roblox estandar).
--   2) Remote-to-Script (R2S), repetir ultimo remote, excluir remote.
--   3) Descompilar scripts (decompile gated) + guardar en SimpleSpy/ (writefile).
--   4) Buscar instancias / buscar tablas GC / listar remotes / guardar log.
--   5) Function info en args (debug.getinfo, gated).
-- Gating: cada API del executor se comprueba antes de usarse.
-- Anti-flood: la llamada original SIEMPRE pasa primero con sus args intactos;
-- el log va diferido (task.defer) con rate-limit para no frenar el juego.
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
local UserInputService = game:GetService("UserInputService")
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

local Eventos = {}
local Excluidos = {}
local conectados = {}
local conexiones = {}
local MAX_EVENTOS = 200
local MAX_CONSOLA = 500

-- Anti-flood: el spy NUNCA debe frenar el juego (rate-limit + dedupe).
local RATE_MAX = 24          -- como maximo 24 filas nuevas por segundo
local rateUsados = 0
local rateVentanaT = 0
local OmitidosRate = 0
local UltimaLinea = ""
local UltimaLineaT = 0

local ANCHO = 480
local ALTO = 360
local ALTO_TITULO = 30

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
-- Formato de valores (function info si debug.getinfo existe)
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
-- Copiar (sin dependencias: usa Log mas abajo via buffer)
-- ============================================================

local Log -- forward: se define tras crear el panel

local function CopiarTexto(txt)
	if type(setclipboard) == "function" then
		local ok = pcall(setclipboard, txt)
		if ok then
			if Log then
				Log("[copy] Copiado al portapapeles.")
			end
			return
		end
	end
	if type(toclipboard) == "function" then
		local ok = pcall(toclipboard, txt)
		if ok then
			if Log then
				Log("[copy] Copiado al portapapeles.")
			end
			return
		end
	end
	if Log then
		Log("[copy] Sin portapapeles. Texto:")
		for linea in string.gmatch(txt, "[^\n]+") do
			Log("  " .. linea)
		end
	else
		warn("[SPY] Sin portapapeles y sin panel para mostrar el texto.")
	end
end

-- ============================================================
-- Panel custom: arrastrable, minimizable, pestanas Remotes/Consola
-- ============================================================

local Panel = nil        -- ScreenGui
local Marco = nil        -- Frame principal
local Barra = nil        -- barra de titulo (drag + botones)
local ScrollRemotes = nil
local ScrollConsola = nil
local BotonRemotes = nil
local BotonConsola = nil
local TituloBar = nil
local FilaRefs = {}
local BotonMinUI = nil
local ConsolaBuffer = {}
local PaginaActual = "remotes"
local Minimizado = false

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

-- Fila generica (TextButton con click = copiar).
local function NuevaFila(parent, texto, orden, alCopiar)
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
		fila.LayoutOrder = orden
		fila.Text = "  " .. texto
		fila.Parent = parent
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0, 4)
		c.Parent = fila
		if alCopiar then
			fila.MouseButton1Click:Connect(function()
				CopiarTexto(alCopiar)
			end)
		end
	end)
	return ok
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
			local ny = math.clamp(inicioPos.Y + dy, 0, math.max(vs.Y - ALTO_TITULO, 0))
			marco.Position = UDim2.fromOffset(nx, ny)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			arrastrando = false
		end
	end)
end

local function LogMulti(texto)
	for linea in string.gmatch(tostring(texto), "[^\n]+") do
		Log(linea)
	end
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

		local vs = ViewportSize()
		local x0 = math.clamp(vs.X - ANCHO - 16, 8, math.max(vs.X - ANCHO, 8))
		local marco = Instance.new("Frame")
		marco.Size = UDim2.fromOffset(ANCHO, ALTO)
		marco.Position = UDim2.fromOffset(x0, 80)
		marco.BackgroundColor3 = Color3.fromRGB(16, 16, 22)
		marco.BackgroundTransparency = 0.08
		marco.BorderSizePixel = 0
		marco.Parent = sg
		local cornerM = Instance.new("UICorner")
		cornerM.CornerRadius = UDim.new(0, 8)
		cornerM.Parent = marco

		-- Barra de titulo: drag + pestanas + minimizar + ocultar.
		local barra = Instance.new("Frame")
		barra.Size = UDim2.new(1, 0, 0, ALTO_TITULO)
		barra.BackgroundColor3 = Color3.fromRGB(24, 24, 32)
		barra.BorderSizePixel = 0
		barra.Parent = marco
		local cornerB = Instance.new("UICorner")
		cornerB.CornerRadius = UDim.new(0, 8)
		cornerB.Parent = barra

		local titulo = Instance.new("TextLabel")
		titulo.Size = UDim2.new(0, 96, 1, 0)
		titulo.Position = UDim2.new(0, 10, 0, 0)
		titulo.BackgroundTransparency = 1
		titulo.Font = Enum.Font.GothamBold
		titulo.TextSize = 14
		titulo.TextColor3 = Color3.fromRGB(120, 200, 255)
		titulo.TextXAlignment = Enum.TextXAlignment.Left
		titulo.Text = "SimpleSpy"
		titulo.Parent = barra

		local function BotonTab(nombre, x)
			local b = Instance.new("TextButton")
			b.Size = UDim2.new(0, 84, 0, 22)
			b.Position = UDim2.new(0, x, 0, 4)
			b.BackgroundColor3 = Color3.fromRGB(45, 45, 58)
			b.BorderSizePixel = 0
			b.Font = Enum.Font.GothamSemibold
			b.TextSize = 13
			b.TextColor3 = Color3.fromRGB(220, 220, 220)
			b.Text = nombre
			b.Parent = barra
			local c = Instance.new("UICorner")
			c.CornerRadius = UDim.new(0, 6)
			c.Parent = b
			return b
		end
		local botonRemotes = BotonTab("Remotes", 112)
		local botonConsola = BotonTab("Consola", 204)

		local botonMin = Instance.new("TextButton")
		BotonMinUI = botonMin
		botonMin.AnchorPoint = Vector2.new(1, 0)
		botonMin.Position = UDim2.new(1, -34, 0, 4)
		botonMin.Size = UDim2.new(0, 26, 0, 22)
		botonMin.BackgroundColor3 = Color3.fromRGB(45, 45, 58)
		botonMin.BorderSizePixel = 0
		botonMin.Font = Enum.Font.GothamBold
		botonMin.TextSize = 16
		botonMin.TextColor3 = Color3.fromRGB(220, 220, 220)
		botonMin.Text = "–"
		botonMin.Parent = barra
		local cMin = Instance.new("UICorner")
		cMin.CornerRadius = UDim.new(0, 6)
		cMin.Parent = botonMin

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
		local cHide = Instance.new("UICorner")
		cHide.CornerRadius = UDim.new(0, 6)
		cHide.Parent = botonHide

		-- Contenido con dos paginas.
		local contenido = Instance.new("Frame")
		contenido.Name = "Contenido"
		contenido.Position = UDim2.new(0, 8, 0, ALTO_TITULO + 4)
		contenido.Size = UDim2.new(1, -16, 1, -(ALTO_TITULO + 12))
		contenido.BackgroundTransparency = 1
		contenido.Parent = marco

		local scrollRemotes = Instance.new("ScrollingFrame")
		scrollRemotes.Size = UDim2.new(1, 0, 1, 0)
		scrollRemotes.BackgroundTransparency = 1
		scrollRemotes.BorderSizePixel = 0
		scrollRemotes.ScrollBarThickness = 6
		scrollRemotes.AutomaticCanvasSize = Enum.AutomaticSize.Y
		scrollRemotes.CanvasSize = UDim2.new(0, 0, 0, 0)
		scrollRemotes.Parent = contenido
		local layoutR = Instance.new("UIListLayout")
		layoutR.SortOrder = Enum.SortOrder.LayoutOrder
		layoutR.Padding = UDim.new(0, 2)
		layoutR.Parent = scrollRemotes

		local scrollConsola = Instance.new("ScrollingFrame")
		scrollConsola.Size = UDim2.new(1, 0, 1, 0)
		scrollConsola.BackgroundTransparency = 1
		scrollConsola.BorderSizePixel = 0
		scrollConsola.ScrollBarThickness = 6
		scrollConsola.AutomaticCanvasSize = Enum.AutomaticSize.Y
		scrollConsola.CanvasSize = UDim2.new(0, 0, 0, 0)
		scrollConsola.Visible = false
		scrollConsola.Parent = contenido
		local layoutC = Instance.new("UIListLayout")
		layoutC.SortOrder = Enum.SortOrder.LayoutOrder
		layoutC.Padding = UDim.new(0, 2)
		layoutC.Parent = scrollConsola

		-- Pestañas.
		local function IrA(pagina)
			PaginaActual = pagina
			scrollRemotes.Visible = pagina == "remotes"
			scrollConsola.Visible = pagina == "consola"
			botonRemotes.BackgroundColor3 = pagina == "remotes" and Color3.fromRGB(40, 90, 160) or Color3.fromRGB(45, 45, 58)
			botonConsola.BackgroundColor3 = pagina == "consola" and Color3.fromRGB(40, 90, 160) or Color3.fromRGB(45, 45, 58)
		end
		botonRemotes.MouseButton1Click:Connect(function()
			IrA("remotes")
		end)
		botonConsola.MouseButton1Click:Connect(function()
			IrA("consola")
		end)

		-- Minimizar.
		botonMin.MouseButton1Click:Connect(function()
			Minimizado = not Minimizado
			contenido.Visible = not Minimizado
			marco.Size = Minimizado and UDim2.fromOffset(ANCHO, ALTO_TITULO) or UDim2.fromOffset(ANCHO, ALTO)
			botonMin.Text = Minimizado and "+" or "–"
		end)

		-- Ocultar (se recupera con "Mostrar panel" en Rayfield).
		botonHide.MouseButton1Click:Connect(function()
			marco.Visible = false
		end)

		HacerDraggable(barra, marco)

		Panel = sg
		Marco = marco
		Barra = barra
		TituloBar = titulo
		ScrollRemotes = scrollRemotes
		ScrollConsola = scrollConsola
		BotonRemotes = botonRemotes
		BotonConsola = botonConsola

		-- Reproduce el buffer acumulado antes de que el panel existiera.
		for i, linea in ipairs(ConsolaBuffer) do
			NuevaFila(scrollConsola, linea, i, linea)
		end
	end)
	if not ok then
		warn("[SPY] Panel fallo: " .. tostring(err))
		return nil
	end
	return Panel
end

-- Log: TODO el output del script va aqui (nada de print a F9).
Log = function(linea)
	linea = tostring(linea)
	if not Panel then
		-- Sin panel no hay donde mostrar: unico caso con salida externa.
		print("[SPY] " .. linea)
		return
	end
	table.insert(ConsolaBuffer, linea)
	while #ConsolaBuffer > MAX_CONSOLA do
		table.remove(ConsolaBuffer, 1)
	end
	if not ScrollConsola then
		return
	end
	NuevaFila(ScrollConsola, linea, #ConsolaBuffer, linea)
	-- cap de filas + auto-scroll al final:
	pcall(function()
		local cuenta = 0
		local ultima
		for _, h in ipairs(ScrollConsola:GetChildren()) do
			if h:IsA("TextButton") then
				cuenta = cuenta + 1
				ultima = h
			end
		end
		if cuenta > MAX_CONSOLA then
			-- destruye la mas vieja (menor LayoutOrder)
			local vieja, ordenViejo
			for _, h in ipairs(ScrollConsola:GetChildren()) do
				if h:IsA("TextButton") and (not ordenViejo or h.LayoutOrder < ordenViejo) then
					vieja = h
					ordenViejo = h.LayoutOrder
				end
			end
			if vieja then
				vieja:Destroy()
			end
		end
		task.defer(function()
			if ScrollConsola then
				ScrollConsola.CanvasPosition = Vector2.new(0, 999999)
			end
		end)
	end)
end

local function LogMultiWrap(texto)
	LogMulti(texto)
end

-- El panel se crea ANTES de cargar Rayfield: asi ningun mensaje (incluso un
-- fallo de Rayfield) se va a la consola de Roblox.
CrearPanel()

-- ============================================================
-- Rayfield Gen2 + Notify
-- ============================================================

local Rayfield
do
	local ok, result = pcall(function()
		return loadstring(game:HttpGet("https://sirius.menu/gen2"))()
	end)
	if not ok or not result then
		Log("[error] No se pudo cargar Rayfield Gen2: " .. tostring(result))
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
		Log("[error] CreateWindow fallo: " .. tostring(err))
		getgenv().SIMPLESPY_LOADED = nil
		return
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
-- Registro de eventos (filtro + excluidos + cap + panel + consola)
-- ============================================================

local function PasarRate()
	local ahora = os.clock()
	if ahora - rateVentanaT >= 1 then
		rateVentanaT = ahora
		rateUsados = 0
	end
	if rateUsados >= RATE_MAX then
		OmitidosRate = OmitidosRate + 1
		return false
	end
	rateUsados = rateUsados + 1
	return true
end

local function Emitir(linea, paraFiltro, ev)
	if Excluidos[ev.path] then
		return
	end
	local low = string.lower(paraFiltro)
	if Palabra ~= "" and not string.find(low, string.lower(Palabra), 1, true) then
		return
	end
	-- Dedupe: la misma linea en menos de 1 s solo se cuenta (tycoon spam).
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
	if OmitidosRate > 0 then
		local extra = OmitidosRate
		OmitidosRate = 0
		Log("[spy] (+" .. extra .. " eventos omitidos por anti-flood)")
	end
	EventosLog = EventosLog + 1
	table.insert(Eventos, ev)
	while #Eventos > MAX_EVENTOS do
		table.remove(Eventos, 1)
	end
	Log("[spy] " .. linea)
	if Panel and ScrollRemotes then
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
			fila.Parent = ScrollRemotes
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
			if TituloBar then
				TituloBar.Text = "SimpleSpy · " .. EventosLog .. " eventos"
			end
			task.defer(function()
				if ScrollRemotes then
					ScrollRemotes.CanvasPosition = Vector2.new(0, 0)
				end
			end)
		end)
		if not ok then
			Log("[error] Fila de remotes fallo.")
		end
	end
end

local function Registrar(metodo, rem, pack, packRet)
	local path = tostring(rem)
	pcall(function()
		path = rem:GetFullName()
	end)
	local args = fmtPack(pack)
	if packRet then
		args = args .. "  => resultados: " .. fmtPack(packRet)
	end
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
		Log("[error] Al escanear instancias.")
		Notify("SimpleSpy", "Error al escanear instancias.", 6)
		return
	end
	BusqInstancias = #hits
	Log("== Instancias con '" .. Palabra .. "': " .. #hits .. " ==")
	local tope = math.min(#hits, 80)
	for i = 1, tope do
		local d = hits[i]
		local okF, ruta = pcall(function()
			return d:GetFullName()
		end)
		Log("  " .. (okF and ruta or tostring(d)) .. "  [" .. d.ClassName .. "]")
	end
	if #hits > tope then
		Log("  ... +" .. (#hits - tope) .. " mas")
	end
	Notify("SimpleSpy", "Instancias: " .. #hits .. " (en Consola)", 6)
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
		Log("[error] getgc fallo.")
		Notify("SimpleSpy", "getgc fallo.", 6)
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
					Log("tabla " .. tostring(v) .. " :: " .. table.concat(claves, ", "))
				end
			end
		end
	end
	BusqTablas = n
	Log("== Tablas con claves '" .. Palabra .. "': " .. n .. (n > impresos and (" (impresas " .. impresos .. ")") or "") .. " ==")
	Notify("SimpleSpy", "Tablas GC: " .. n .. " (en Consola)", 6)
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
	Log("== Remotes (ReplicatedStorage + Workspace) ==")
	local ok = pcall(function()
		for _, cont in ipairs(rutas) do
			for _, d in ipairs(cont:GetDescendants()) do
				if d:IsA("RemoteEvent") or d:IsA("RemoteFunction") then
					n = n + 1
					if n <= 100 then
						Log("  " .. d.ClassName .. " " .. d:GetFullName() .. marcarRemote(d.Name))
					end
				end
			end
		end
	end)
	if not ok then
		Log("[error] Al listar remotes.")
		Notify("SimpleSpy", "Error al listar remotes.", 6)
		return
	end
	RemotesListados = n
	Log("== Total remotes: " .. n .. (n > 100 and " (impresos 100)" or "") .. " ==")
	Notify("SimpleSpy", "Remotes: " .. n .. " (en Consola)", 6)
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
							if not Espia then
								return
							end
							local pack = table.pack(...)
							-- Log diferido: la recepcion del evento no espera al spy.
							task.defer(function()
								if not Espia then
									return
								end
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
							end)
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
				-- Los argumentos NUNCA se tocan para el llamado original.
				-- Primero la llamada real, despues el log (diferido): el juego
				-- no puede verse afectado por el trabajo del spy.
				-- Sin IsA u otras metodos sobre self aqui: evita reentrada.
				local pack = table.pack(...)
				if metodo == "InvokeServer" then
					local packRet = table.pack(old(self, ...))
					task.defer(function()
						if Espia then
							pcall(Registrar, metodo, self, pack, packRet)
						end
					end)
					return table.unpack(packRet, 1, packRet.n)
				end
				old(self, ...)
				task.defer(function()
					if Espia then
						pcall(Registrar, metodo, self, pack, nil)
					end
				end)
				return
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
		if Marco then
			Marco.Visible = true
		end
		local n = ConectarTodos()
		local completo = instalarHook()
		local modo = completo and "completo (OnClientEvent + FireServer + resultados Invoke)" or "parcial (solo OnClientEvent: sin hookmetamethod)"
		Log("[spy] Espia activo. " .. modo .. " | remotes: " .. n .. " | filtro='" .. Palabra .. "'")
		Notify("SimpleSpy", "Espia activo: " .. modo, 8)
		task.spawn(function()
			while EspiaLoop do
				task.wait(10)
				if EspiaLoop then
					ConectarTodos()
				end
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
		Log("[spy] Espia apagado. Eventos: " .. EventosLog)
		Notify("SimpleSpy", "Espia apagado. Eventos: " .. EventosLog, 6)
	end
end

-- ============================================================
-- 4) Acciones sobre el ultimo evento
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
		Log("[error] Ruta no encontrada: " .. ev.path)
		Notify("SimpleSpy", "Ruta no encontrada: " .. ev.path, 6)
		return
	end
	local ok, res = pcall(function()
		return inst[ev.metodo](inst, table.unpack(ev.pack, 1, ev.pack.n))
	end)
	if ok then
		Log("[spy] Repetido: " .. ev.metodo .. " " .. ev.path)
		if ev.metodo == "InvokeServer" then
			Log("[spy] InvokeServer resultados: " .. fmtPack(table.pack(res)))
		end
		Notify("SimpleSpy", "Repetido: " .. ev.metodo, 5)
	else
		Log("[error] Repetir fallo: " .. tostring(res))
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
	Log("== R2S ==")
	LogMultiWrap(src)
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
	Log("[spy] Excluido: " .. ev.path .. " (" .. n .. " en total)")
	Notify("SimpleSpy", "Excluido: " .. ev.path, 6)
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
		Log("[spy] Guardado SimpleSpy/log.txt (" .. #Eventos .. " eventos)")
		Notify("SimpleSpy", "Guardado SimpleSpy/log.txt", 6)
	else
		Log("[error] Al escribir log.txt")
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
		Log("[error] Al escanear scripts.")
		Notify("SimpleSpy", "Error al escanear scripts.", 6)
		return
	end
	if #encontrados == 0 then
		Log("== 0 scripts con '" .. Palabra .. "' ==")
		Notify("SimpleSpy", "0 scripts con '" .. Palabra .. "'.", 6)
		return
	end
	local guardar = type(makefolder) == "function" and type(writefile) == "function"
	if guardar then
		pcall(makefolder, "SimpleSpy")
	end
	local okCount = 0
	local failCount = 0
	local tope = math.min(#encontrados, 8)
	for i = 1, tope do
		local d = encontrados[i]
		local okD, src = pcall(decompile, d)
		if okD and type(src) == "string" then
			okCount = okCount + 1
			local ruta = d:GetFullName()
			Log("===== " .. ruta .. " (" .. #src .. " chars) =====")
			-- Loguea hasta 150 lineas por script en la consola propia.
			local cont = 0
			for linea in string.gmatch(src, "[^\n]+") do
				cont = cont + 1
				if cont > 150 then
					break
				end
				Log("  " .. linea)
			end
			if #src > 0 and cont >= 150 then
				Log("  ... [+truncado en Consola" .. (guardar and ", completo en SimpleSpy/" or "") .. "]")
			end
			if guardar then
				local nombre = (ruta:gsub("[^%w_%-]", "_")) .. ".lua"
				local okW = pcall(writefile, "SimpleSpy/" .. nombre, src)
				if okW then
					Log("  guardado: SimpleSpy/" .. nombre)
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
		guardar and " | en SimpleSpy/" or " | en Consola",
		#encontrados > tope and (" | +" .. (#encontrados - tope) .. " mas") or ""
	)
	Log("== " .. msg .. " ==")
	Notify("SimpleSpy", msg, 8)
end

local function Estado()
	local modo = hookInstalado and "completo" or "parcial"
	local nExcl = 0
	for _ in pairs(Excluidos) do
		nExcl = nExcl + 1
	end
	local msg = string.format(
		"palabra='%s' | espia=%s | modo=%s | eventos=%d | omitidos=%d | excluidos=%d | instancias=%d | tablas=%d | remotes=%d | decomp=%d",
		Palabra,
		tostring(Espia),
		modo,
		EventosLog,
		OmitidosRate,
		nExcl,
		BusqInstancias,
		BusqTablas,
		RemotesListados,
		Descompilados
	)
	Log("[estado] " .. msg)
	Notify("SimpleSpy", msg, 9)
end

local function MostrarPanel()
	if Marco then
		Marco.Visible = true
		Minimizado = false
		local contenido = Marco:FindFirstChild("Contenido")
		if contenido then
			contenido.Visible = true
		end
		Marco.Size = UDim2.fromOffset(ANCHO, ALTO)
		if BotonMinUI then
			BotonMinUI.Text = "–"
		end
	end
end

local function Descargar()
	ToggleEspia(false)
	if Panel then
		pcall(function()
			Panel:Destroy()
		end)
		Panel = nil
		Marco = nil
		Barra = nil
		ScrollRemotes = nil
		ScrollConsola = nil
		BotonRemotes = nil
		BotonConsola = nil
		BotonMinUI = nil
		TituloBar = nil
		FilaRefs = {}
	end
	getgenv().SIMPLESPY_LOADED = nil
	pcall(function()
		Window:Unload()
	end)
end

-- ============================================================
-- GUI Rayfield (controles) + arranque
-- ============================================================

local buildErrors = {}
local function Try(label, fn)
	local ok, err = pcall(fn)
	if not ok then
		table.insert(buildErrors, label .. ": " .. tostring(err))
		Log("[error] " .. label .. ": " .. tostring(err))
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
				Log("[spy] Palabra clave = '" .. Palabra .. "'")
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
	Try("Btn mostrar panel", function()
		Tab:CreateButton({
			name = "Mostrar panel",
			description = "Vuelve a mostrar la ventana del spy (si la ocultaste con X)",
			callback = function()
				MostrarPanel()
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
			description = "Filtro, modo, contadores (en Consola)",
			callback = function()
				Estado()
			end,
		})
	end)
	Try("Btn descargar", function()
		Tab:CreateButton({
			name = "Descargar",
			description = "Apaga el espia, borra la panel y cierra la interfaz",
			callback = function()
				Descargar()
			end,
		})
	end)
end, debug.traceback)

if not buildOk then
	Log("[error] Construccion fallo: " .. tostring(buildErr))
end
if #buildErrors > 0 then
	Log("[error] Piezas con error: " .. table.concat(buildErrors, " | "))
else
	Log("SimpleSpy v2 listo. Pestañas arriba: Remotes (click = copiar) | Consola (todo el output).")
	Log("Flujo: palabra -> Buscar/Descompilar | toggle Espiar -> R2S/Repetir sobre el ultimo.")
end
