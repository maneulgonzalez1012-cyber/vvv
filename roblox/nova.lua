--[[
	NOVA UI v1.0.0 — framework de interfaces para Roblox.
	Generado por tools/build_nova.py — NO EDITAR A MANO.
	Fuente: src/NovaUI/ (16 módulos)

	Cargar:
		local NOVA = loadstring(game:HttpGet("<URL>/roblox/nova.lua"))()
		local UI = NOVA:CreateWindow({ Title = "NOVA", Theme = "Midnight" })

	Sin dependencias externas. Solo APIs documentadas de Roblox.
]]

local __nova_modules = {}
local __nova_cache = {}

local function __nova_require(key)
	local cached = __nova_cache[key]
	if cached ~= nil then
		return cached
	end
	local factory = __nova_modules[key]
	if not factory then
		error("[NOVA] módulo inexistente: " .. tostring(key), 2)
	end
	local result = factory()
	__nova_cache[key] = result
	return result
end

-- =====================================================
-- Core.Util
-- =====================================================
__nova_modules["Core.Util"] = function()
--[[
	NovaUI.Core.Util — helpers puros. No depende de nada.
	Ningún otro módulo del framework puede requerir algo antes que este.
]]

local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")

local Util = {}

Util.TweenInfo = TweenInfo

------------------------------------------------------------------------
-- instancias
------------------------------------------------------------------------

-- Crea sin llenar de basura: asigna solo las propiedades pedidas.
function Util.new(class, props, parent: Instance?)
	local inst = Instance.new(class)
	if props then
		for k, v in pairs(props) do
			inst[k] = v
		end
	end
	if parent then
		inst.Parent = parent
	end
	return inst
end

function Util.corner(parent: Instance, radius: number?)
	return Util.new("UICorner", { CornerRadius = UDim.new(0, radius or 8) }, parent)
end

function Util.stroke(parent: Instance, color: Color3?, thickness: number?)
	return Util.new("UIStroke", {
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Color = color or Color3.fromRGB(40, 40, 50),
		Thickness = thickness or 1,
	}, parent)
end

function Util.padding(parent: Instance, px: number)
	return Util.new("UIPadding", {
		PaddingTop = UDim.new(0, px),
		PaddingBottom = UDim.new(0, px),
		PaddingLeft = UDim.new(0, px),
		PaddingRight = UDim.new(0, px),
	}, parent)
end

function Util.gradient(parent: Instance, props)
	return Util.new("UIGradient", props, parent)
end

------------------------------------------------------------------------
-- animación (capa base; Core.Animation la envuelve con presets)
------------------------------------------------------------------------

local activeTweens: { [Instance]: { Tween } } = {}

-- Cancela cualquier tween vivo sobre la instancia antes de empezar uno nuevo.
-- Sin esto, dos Set() seguidos se pelean y el valor final depende del orden
-- en que el scheduler despierte.
function Util.tween(inst: Instance, props, secs: number?, style: Enum.EasingStyle?, dir: Enum.EasingDirection?): Tween
	local bucket = activeTweens[inst]
	if bucket then
		for _, t in ipairs(bucket) do
			t:Cancel()
		end
		bucket = {}
	else
		bucket = {}
		activeTweens[inst] = bucket
	end

	local info = TweenInfo.new(secs or 0.2, style or Enum.EasingStyle.Quint, dir or Enum.EasingDirection.Out)
	local t = TweenService:Create(inst, info, props)
	table.insert(bucket, t)
	t:Play()
	return t
end

function Util.cancelTweens(inst: Instance)
	local bucket = activeTweens[inst]
	if bucket then
		for _, t in ipairs(bucket) do
			t:Cancel()
		end
		activeTweens[inst] = nil
	end
end

------------------------------------------------------------------------
-- matemática
------------------------------------------------------------------------

function Util.lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

function Util.clamp(v: number, lo: number, hi: number): number
	return math.max(lo, math.min(hi, v))
end

function Util.roundTo(v: number, step: number): number
	if step <= 0 then
		return v
	end
	return math.floor(v / step + 0.5) * step
end

-- 0..1 dentro de un rango, con guarda de rango cero
function Util.invLerp(a: number, b: number, v: number): number
	if b == a then
		return 0
	end
	return Util.clamp((v - a) / (b - a), 0, 1)
end

-- easing a mano para el spring, donde TweenService no sirve
function Util.easeOutBack(t: number): number
	local c1, c3 = 1.70158, 2.70158
	return 1 + c3 * (t - 1) ^ 3 + c1 * (t - 1) ^ 2
end

function Util.easeOutExpo(t: number): number
	if t >= 1 then
		return 1
	end
	return 1 - 2 ^ (-10 * t)
end

function Util.easeInOutQuad(t: number): number
	if t < 0.5 then
		return 2 * t * t
	end
	return 1 - (-2 * t + 2) ^ 2 / 2
end

------------------------------------------------------------------------
-- spring
--
-- Oscilador amortiguado integrado por frame. Se usa donde un tween se
-- siente muerto: apertura de ventana, rebote de tarjetas.
-- ------------------------------------------------------------------------

export type Spring = {
	target: number,
	value: number,
	velocity: number,
	stiffness: number,
	damping: number,
	running: boolean,
}

function Util.spring(initial: number?): Spring
	return {
		target = initial or 0,
		value = initial or 0,
		velocity = 0,
		stiffness = 180,
		damping = 18,
		running = false,
	}
end

-- Devuelve una función para cortar. El llamador guarda esa función y la
-- ejecuta al destruir.
function Util.runSpring(s: Spring, onStep: (number) -> ()): () -> ()
	local conn
	conn = RunService.Heartbeat:Connect(function(dt)
		local displacement = s.target - s.value
		local force = s.stiffness * displacement - s.damping * s.velocity
		s.velocity = s.velocity + force * dt
		s.value = s.value + s.velocity * dt

		if math.abs(displacement) < 0.001 and math.abs(s.velocity) < 0.001 then
			s.value = s.target
			s.velocity = 0
			onStep(s.value)
			if conn then
				conn:Disconnect()
				conn = nil
			end
			return
		end
		onStep(s.value)
	end)

	return function()
		if conn then
			conn:Disconnect()
			conn = nil
		end
	end
end

------------------------------------------------------------------------
-- texto y formato
------------------------------------------------------------------------

function Util.formatNumber(v: number, decimals: number?): string
	local d = decimals or 0
	if d <= 0 then
		return string.format("%d", math.floor(v + 0.5))
	end
	local s = string.format("%." .. d .. "f", v)
	-- recorta ceros sobrantes pero deja un decimal significativo
	s = s:gsub("0+$", ""):gsub("%.$", "")
	return s
end

-- hex sin # -> Color3, para importar temas
function Util.hexToColor(hex: string): Color3
	hex = hex:gsub("#", "")
	local r = tonumber(hex:sub(1, 2), 16) or 255
	local g = tonumber(hex:sub(3, 4), 16) or 255
	local b = tonumber(hex:sub(5, 6), 16) or 255
	return Color3.fromRGB(r, g, b)
end

function Util.colorToHex(c: Color3): string
	return string.format("%02X%02X%02X", math.floor(c.R * 255), math.floor(c.G * 255), math.floor(c.B * 255))
end

-- mezcla dos colores en espacio RGB lineal; suficiente para derivar hovers
function Util.mix(a: Color3, b: Color3, t: number): Color3
	return Color3.new(Util.lerp(a.R, b.R, t), Util.lerp(a.G, b.G, t), Util.lerp(a.B, b.B, t))
end

function Util.lighten(c: Color3, amount: number): Color3
	return Util.mix(c, Color3.new(1, 1, 1), amount)
end

function Util.darken(c: Color3, amount: number): Color3
	return Util.mix(c, Color3.new(0, 0, 0), amount)
end

------------------------------------------------------------------------
-- tablas
------------------------------------------------------------------------

function Util.merge(...): {}
	local out = {}
	for i = 1, select("#", ...) do
		local t = select(i, ...)
		if t then
			for k, v in pairs(t) do
				out[k] = v
			end
		end
	end
	return out
end

-- typeof, no type: un EnumItem y un Color3 no son tablas que se puedan recorrer.
-- Con `type` el EnumItem pasa el filtro y deepCopy entra en Enum.Font.Gotham ->
-- .EnumType -> .Gotham -> ... hasta desbordar el stack. Un tema siempre trae
-- fuentes, así que el camino no es raro: es el normal.
function Util.deepCopy(t)
	if typeof(t) ~= "table" then
		return t
	end
	local out = {}
	for k, v in pairs(t) do
		out[k] = Util.deepCopy(v)
	end
	return out
end

function Util.count(t): number
	local n = 0
	for _ in pairs(t) do
		n += 1
	end
	return n
end

------------------------------------------------------------------------
-- debounce: para búsquedas que no deben disparar por cada tecla
------------------------------------------------------------------------

function Util.debounce(fn: (...any) -> (), wait: number): (...any) -> ()
	local last = 0
	return function(...)
		local now = os.clock()
		if now - last >= wait then
			last = now
			fn(...)
		end
	end
end

return Util
end

-- =====================================================
-- Core.Signal
-- =====================================================
__nova_modules["Core.Signal"] = function()
--[[
	NovaUI.Core.Signal — emisor de eventos propio.

	Por qué no BindableEvent: BindableEvent no se puede desconectar de forma
	agrupada, no expone cuántos listeners tiene y filtra los argumentos por
	valor. Un signal Lua puro cuesta menos y se integra al ciclo de vida.

	local s = Signal.new()
	local conn = s:Connect(function(x) print(x) end)
	s:Fire(1)
	conn:Disconnect()

	s:DisconnectAll()   -- se llama en Destroy
	s:Wait()            -- bloquea hasta el próximo Fire
]]

local Signal = {}
Signal.__index = Signal

local Connection = {}
Connection.__index = Connection

function Connection:Disconnect()
	if self.connected then
		self.connected = false
		self.signal._listeners[self] = nil
		self.signal._count -= 1
	end
end

function Connection:IsConnected(): boolean
	return self.connected
end

function Signal.new()
	return setmetatable({
		_listeners = {},
		_count = 0,
	}, Signal)
end

-- Connect acepta (fn) o (fn, owner) donde owner es cualquier objeto con
-- :TrackConnection() — así un componente limpia sus propias conexiones.
function Signal:Connect(fn: (...any) -> ())
	assert(type(fn) == "function", "Signal:Connect espera una función")

	local conn = setmetatable({
		signal = self,
		fn = fn,
		connected = true,
	}, Connection)

	self._listeners[conn] = true
	self._count += 1

	return conn
end

function Signal:Once(fn: (...any) -> ())
	local conn
	conn = self:Connect(function(...)
		conn:Disconnect()
		fn(...)
	end)
	return conn
end

function Signal:Fire(...)
	-- copia: un listener que se desconecte durante el Fire no debe romper
	-- la iteración, y uno que se conecte no debe ejecutarse en el mismo Fire
	local snapshot = {}
	for conn in pairs(self._listeners) do
		if conn.connected then
			table.insert(snapshot, conn)
		end
	end

	for _, conn in ipairs(snapshot) do
		if conn.connected then
			-- pcall por listener: uno roto no puede matar el resto
			local ok, err = pcall(conn.fn, ...)
			if not ok then
				warn("[NOVA] error en listener:", err)
			end
		end
	end
end

function Signal:Wait(): ...any
	local thread = coroutine.running()
	local conn
	conn = self:Connect(function(...)
		conn:Disconnect()
		task.spawn(thread, ...)
	end)
	return coroutine.yield()
end

function Signal:ListenerCount(): number
	return self._count
end

function Signal:DisconnectAll()
	for conn in pairs(self._listeners) do
		conn.connected = false
	end
	self._listeners = {}
	self._count = 0
end

function Signal:Destroy()
	self:DisconnectAll()
end

return Signal
end

-- =====================================================
-- Core.Theme
-- =====================================================
__nova_modules["Core.Theme"] = function()
--[[
	NovaUI.Core.Theme — motor de temas por tokens.

	Ningún componente conoce un color. Piden tokens por nombre y se repintan
	cuando el tema cambia. Eso es lo que hace que cambiar tema en runtime no
	sea un truco sino el caso normal.

	local Theme = Nova.Theme
	Theme.Use("Midnight")
	Theme.Get("Accent")              -- Color3
	Theme.Register("Mine", {...})    -- tema propio
	Theme.Export()                   -- string JSON-ish para compartir
	Theme.Import(str)                -- valida y registra
	Theme.OnChanged:Connect(fn)      -- repintar
]]

local Util = __nova_require("Core.Util")
local Signal = __nova_require("Core.Signal")

local Theme = {}

Theme.OnChanged = Signal.new()

------------------------------------------------------------------------
-- tokens
--
-- Contrato: un tema DEBE definir todos estos. Cualquier faltante se rellena
-- desde Midnight para que un tema importado a medias no deje huecos negros.
-- ------------------------------------------------------------------------

Theme.Tokens = {
	"Background", -- superficie de la ventana
	"Surface", -- tarjeta de elemento
	"SurfaceHover",
	"SurfaceActive",
	"Sidebar", -- rail de pestañas
	"Topbar",
	"Stroke", -- borde de 1px
	"StrokeFocus",
	"Text",
	"TextDim",
	"TextMuted",
	"Accent",
	"AccentHover",
	"AccentGlow", -- para sombras y degradados
	"Success",
	"Warning",
	"Danger",
	"Glass", -- tinte translúcido encima de todo
	"GlassAlpha", -- 0..1, transparencia de las capas de vidrio
	"Shadow",
	"Radius", -- number
	"Spacing", -- number
	"FontBody", -- Enum.Font
	"FontHeading",
}

Theme.Themes = {}

local function mk(t)
	return t
end

Theme.Themes.Midnight = mk({
	Background = Color3.fromRGB(12, 13, 20),
	Surface = Color3.fromRGB(21, 23, 33),
	SurfaceHover = Color3.fromRGB(28, 31, 44),
	SurfaceActive = Color3.fromRGB(35, 39, 55),
	Sidebar = Color3.fromRGB(16, 17, 25),
	Topbar = Color3.fromRGB(16, 17, 25),
	Stroke = Color3.fromRGB(40, 43, 58),
	StrokeFocus = Color3.fromRGB(96, 106, 140),
	Text = Color3.fromRGB(236, 238, 245),
	TextDim = Color3.fromRGB(155, 161, 178),
	TextMuted = Color3.fromRGB(104, 111, 130),
	Accent = Color3.fromRGB(124, 156, 255),
	AccentHover = Color3.fromRGB(150, 176, 255),
	AccentGlow = Color3.fromRGB(88, 118, 220),
	Success = Color3.fromRGB(94, 214, 146),
	Warning = Color3.fromRGB(240, 190, 96),
	Danger = Color3.fromRGB(232, 100, 108),
	Glass = Color3.fromRGB(255, 255, 255),
	GlassAlpha = 0.04,
	Shadow = Color3.fromRGB(0, 0, 0),
	Radius = 10,
	Spacing = 8,
	FontBody = Enum.Font.Gotham,
	FontHeading = Enum.Font.GothamBold,
})

Theme.Themes.Obsidian = mk({
	Background = Color3.fromRGB(8, 8, 9),
	Surface = Color3.fromRGB(16, 16, 18),
	SurfaceHover = Color3.fromRGB(23, 23, 26),
	SurfaceActive = Color3.fromRGB(30, 30, 34),
	Sidebar = Color3.fromRGB(11, 11, 13),
	Topbar = Color3.fromRGB(11, 11, 13),
	Stroke = Color3.fromRGB(33, 33, 38),
	StrokeFocus = Color3.fromRGB(90, 90, 100),
	Text = Color3.fromRGB(240, 240, 242),
	TextDim = Color3.fromRGB(150, 150, 156),
	TextMuted = Color3.fromRGB(98, 98, 104),
	Accent = Color3.fromRGB(216, 216, 224),
	AccentHover = Color3.fromRGB(240, 240, 248),
	AccentGlow = Color3.fromRGB(120, 120, 130),
	Success = Color3.fromRGB(120, 210, 150),
	Warning = Color3.fromRGB(230, 190, 110),
	Danger = Color3.fromRGB(220, 105, 110),
	Glass = Color3.fromRGB(255, 255, 255),
	GlassAlpha = 0.03,
	Shadow = Color3.fromRGB(0, 0, 0),
	Radius = 8,
	Spacing = 8,
	FontBody = Enum.Font.Gotham,
	FontHeading = Enum.Font.GothamBold,
})

Theme.Themes.Aurora = mk({
	Background = Color3.fromRGB(10, 18, 20),
	Surface = Color3.fromRGB(17, 30, 34),
	SurfaceHover = Color3.fromRGB(23, 40, 45),
	SurfaceActive = Color3.fromRGB(29, 50, 56),
	Sidebar = Color3.fromRGB(12, 23, 26),
	Topbar = Color3.fromRGB(12, 23, 26),
	Stroke = Color3.fromRGB(34, 56, 62),
	StrokeFocus = Color3.fromRGB(80, 140, 148),
	Text = Color3.fromRGB(230, 245, 244),
	TextDim = Color3.fromRGB(150, 180, 178),
	TextMuted = Color3.fromRGB(100, 128, 128),
	Accent = Color3.fromRGB(98, 226, 190),
	AccentHover = Color3.fromRGB(130, 244, 210),
	AccentGlow = Color3.fromRGB(60, 170, 145),
	Success = Color3.fromRGB(120, 235, 170),
	Warning = Color3.fromRGB(240, 205, 120),
	Danger = Color3.fromRGB(235, 120, 130),
	Glass = Color3.fromRGB(210, 255, 250),
	GlassAlpha = 0.05,
	Shadow = Color3.fromRGB(0, 0, 0),
	Radius = 12,
	Spacing = 9,
	FontBody = Enum.Font.Gotham,
	FontHeading = Enum.Font.GothamBold,
})

Theme.Themes.Cyberpunk = mk({
	Background = Color3.fromRGB(14, 8, 20),
	Surface = Color3.fromRGB(26, 14, 36),
	SurfaceHover = Color3.fromRGB(36, 20, 50),
	SurfaceActive = Color3.fromRGB(46, 26, 64),
	Sidebar = Color3.fromRGB(18, 10, 26),
	Topbar = Color3.fromRGB(18, 10, 26),
	Stroke = Color3.fromRGB(60, 30, 84),
	StrokeFocus = Color3.fromRGB(255, 70, 190),
	Text = Color3.fromRGB(245, 235, 255),
	TextDim = Color3.fromRGB(180, 150, 205),
	TextMuted = Color3.fromRGB(130, 100, 160),
	Accent = Color3.fromRGB(255, 66, 190),
	AccentHover = Color3.fromRGB(255, 110, 210),
	AccentGlow = Color3.fromRGB(120, 240, 255),
	Success = Color3.fromRGB(80, 240, 180),
	Warning = Color3.fromRGB(255, 210, 80),
	Danger = Color3.fromRGB(255, 80, 100),
	Glass = Color3.fromRGB(255, 120, 240),
	GlassAlpha = 0.06,
	Shadow = Color3.fromRGB(40, 0, 60),
	Radius = 6,
	Spacing = 8,
	FontBody = Enum.Font.Gotham,
	FontHeading = Enum.Font.GothamBold,
})

Theme.Themes.Minimal = mk({
	Background = Color3.fromRGB(250, 250, 251),
	Surface = Color3.fromRGB(255, 255, 255),
	SurfaceHover = Color3.fromRGB(244, 244, 246),
	SurfaceActive = Color3.fromRGB(236, 236, 240),
	Sidebar = Color3.fromRGB(244, 244, 247),
	Topbar = Color3.fromRGB(244, 244, 247),
	Stroke = Color3.fromRGB(226, 226, 232),
	StrokeFocus = Color3.fromRGB(150, 150, 160),
	Text = Color3.fromRGB(24, 24, 28),
	TextDim = Color3.fromRGB(90, 90, 100),
	TextMuted = Color3.fromRGB(140, 140, 150),
	Accent = Color3.fromRGB(32, 32, 36),
	AccentHover = Color3.fromRGB(54, 54, 60),
	AccentGlow = Color3.fromRGB(200, 200, 208),
	Success = Color3.fromRGB(40, 160, 90),
	Warning = Color3.fromRGB(200, 150, 40),
	Danger = Color3.fromRGB(210, 70, 80),
	Glass = Color3.fromRGB(0, 0, 0),
	GlassAlpha = 0.02,
	Shadow = Color3.fromRGB(0, 0, 0),
	Radius = 8,
	Spacing = 8,
	FontBody = Enum.Font.Gotham,
	FontHeading = Enum.Font.GothamBold,
})

Theme.Themes.AMOLED = mk({
	Background = Color3.fromRGB(0, 0, 0),
	Surface = Color3.fromRGB(9, 9, 10),
	SurfaceHover = Color3.fromRGB(16, 16, 18),
	SurfaceActive = Color3.fromRGB(24, 24, 26),
	Sidebar = Color3.fromRGB(0, 0, 0),
	Topbar = Color3.fromRGB(0, 0, 0),
	Stroke = Color3.fromRGB(26, 26, 28),
	StrokeFocus = Color3.fromRGB(120, 120, 126),
	Text = Color3.fromRGB(248, 248, 250),
	TextDim = Color3.fromRGB(160, 160, 166),
	TextMuted = Color3.fromRGB(105, 105, 110),
	Accent = Color3.fromRGB(116, 200, 255),
	AccentHover = Color3.fromRGB(150, 218, 255),
	AccentGlow = Color3.fromRGB(40, 110, 160),
	Success = Color3.fromRGB(100, 230, 150),
	Warning = Color3.fromRGB(245, 200, 100),
	Danger = Color3.fromRGB(240, 95, 105),
	Glass = Color3.fromRGB(255, 255, 255),
	GlassAlpha = 0.02,
	Shadow = Color3.fromRGB(0, 0, 0),
	Radius = 6,
	Spacing = 7,
	FontBody = Enum.Font.Gotham,
	FontHeading = Enum.Font.GothamBold,
})

Theme.Themes.Glass = mk({
	Background = Color3.fromRGB(18, 22, 32),
	Surface = Color3.fromRGB(38, 44, 60),
	SurfaceHover = Color3.fromRGB(48, 55, 74),
	SurfaceActive = Color3.fromRGB(58, 66, 88),
	Sidebar = Color3.fromRGB(28, 33, 46),
	Topbar = Color3.fromRGB(28, 33, 46),
	Stroke = Color3.fromRGB(120, 135, 165),
	StrokeFocus = Color3.fromRGB(180, 200, 240),
	Text = Color3.fromRGB(240, 245, 255),
	TextDim = Color3.fromRGB(175, 190, 215),
	TextMuted = Color3.fromRGB(130, 145, 170),
	Accent = Color3.fromRGB(140, 190, 255),
	AccentHover = Color3.fromRGB(170, 210, 255),
	AccentGlow = Color3.fromRGB(90, 140, 210),
	Success = Color3.fromRGB(130, 230, 180),
	Warning = Color3.fromRGB(250, 215, 130),
	Danger = Color3.fromRGB(250, 130, 140),
	Glass = Color3.fromRGB(255, 255, 255),
	GlassAlpha = 0.12,
	Shadow = Color3.fromRGB(0, 0, 0),
	Radius = 14,
	Spacing = 9,
	FontBody = Enum.Font.Gotham,
	FontHeading = Enum.Font.GothamBold,
})

------------------------------------------------------------------------
-- estado
------------------------------------------------------------------------

local currentName = "Midnight"
local current = Util.deepCopy(Theme.Themes.Midnight)
local isGlass = false

function Theme.Names(): { string }
	local out = {}
	for name in pairs(Theme.Themes) do
		table.insert(out, name)
	end
	table.sort(out)
	return out
end

function Theme.CurrentName(): string
	return currentName
end

-- Valida que un tema no deje tokens sin definir. Rellena desde los default.
local function normalize(def)
	local out = {}
	for _, token in ipairs(Theme.Tokens) do
		local v = def[token]
		if v == nil then
			v = Theme.Themes.Midnight[token]
		end
		out[token] = v
	end
	return out
end

function Theme.Use(name: string): boolean
	local def = Theme.Themes[name]
	if not def then
		warn("[NOVA] tema desconocido:", name)
		return false
	end
	currentName = name
	current = normalize(def)
	isGlass = name == "Glass"
	Theme.OnChanged:Fire(current, name)
	return true
end

function Theme.Get(token: string)
	return current[token]
end

function Theme.All()
	return current
end

-- Colores derivados. Los componentes piden "SurfaceHover" y no calculan nada.
function Theme.Derive(token: string, amount: number, lighten: boolean?): Color3
	local base = current[token]
	if typeof(base) ~= "Color3" then
		return base
	end
	if isGlass then
		-- en vidrio, "aclarar" es subir el alfa del tinte, no quemar el color
		local blend = Util.lighten(base, amount)
		return Util.mix(base, blend, 0.5)
	end
	return lighten and Util.lighten(base, amount) or Util.darken(base, amount)
end

function Theme.Register(name: string, def)
	assert(type(name) == "string" and name ~= "", "Theme.Register necesita un nombre")
	assert(type(def) == "table", "Theme.Register necesita una tabla de tokens")
	Theme.Themes[name] = normalize(def)
	return true
end

function Theme.Set(name: string, token: string, value)
	if not Theme.Themes[name] then
		return false
	end
	if not table.find(Theme.Tokens, token) then
		warn("[NOVA] token inválido:", token)
		return false
	end
	Theme.Themes[name][token] = value
	if Theme.CurrentName() == name then
		current[token] = value
		Theme.OnChanged:Fire(current, name)
	end
	return true
end

------------------------------------------------------------------------
-- compartir temas
--
-- Serialización por líneas "Token=valor", no JSON: no depende de HttpService,
-- que está restringido en scripts de cliente fuera de Studio.
-- ------------------------------------------------------------------------

function Theme.Export(name: string?): string
	local n = name or currentName
	local def = Theme.Themes[n]
	if not def then
		return ""
	end

	local lines = { "-- NOVA THEME v2 name=" .. n }
	for _, token in ipairs(Theme.Tokens) do
		local v = def[token]
		local s
		if typeof(v) == "Color3" then
			-- prefijo obligatorio: "032414" es hex valido Y numero valido.
			-- sin el prefijo, Import leia ese color como 32414.
			s = "c:" .. Util.colorToHex(v)
		elseif typeof(v) == "EnumItem" then
			s = "font:" .. v.Name
		elseif type(v) == "number" then
			s = "n:" .. tostring(v)
		else
			s = "s:" .. tostring(v)
		end
		table.insert(lines, token .. "=" .. s)
	end
	return table.concat(lines, "\n")
end

function Theme.Import(str: string): (boolean, string?)
	local def = {}
	local name

	for line in str:gmatch("[^\n]+") do
		local key, value = line:match("^%s*([%w_]+)%s*=%s*(.+)$")
		if line:match("^%-%-") then
			name = line:match("name=(.+)$") or name
		elseif key and value then
			local tag, rest = value:match("^(%a+):(.+)$")
			if tag == "c" then
				def[key] = Util.hexToColor(rest)
			elseif tag == "n" then
				def[key] = tonumber(rest)
			elseif tag == "s" then
				def[key] = rest
			elseif tag == "font" then
				local ok, font = pcall(function()
					return Enum.Font[rest]
				end)
				if ok then
					def[key] = font
				end
			else
				-- formato v1 sin prefijo: un hex de 6 dígitos que además es número
				-- ("032414" = 32414) es ambiguo. Se prefiere el color solo si
				-- tiene letras A-F; si no, se lee como número.
				if value:match("^#[%x]+$") then
					def[key] = Util.hexToColor(value)
				elseif value:match("^%x%x%x%x%x%x$") and value:match("[A-Fa-f]") then
					def[key] = Util.hexToColor(value)
				elseif tonumber(value) then
					def[key] = tonumber(value)
				end
			end
		end
	end

	if Util.count(def) == 0 then
		return false, "no tokens"
	end

	local finalName = (name and name ~= "") and (name .. "_imported") or "Imported"
	Theme.Register(finalName, def)
	return true, finalName
end

Theme.Use("Midnight")

return Theme
end

-- =====================================================
-- Core.Animation
-- =====================================================
__nova_modules["Core.Animation"] = function()
--[[
	NovaUI.Core.Animation — motor de animaciones.

	Un solo lugar decide duraciones, curvas y si se anima. Los componentes
	piden un preset, no un TweenInfo. Si el usuario activa modo accesibilidad
	o "reducir movimiento", TODO se acorta por acá y ningún componente lo sabe.

	local Anim = Nova.Animation
	Anim.Play(frame, Anim.Preset.FadeIn)
	Anim.Play(frame, Anim.Preset.ScaleIn, { target = 1 })
	Anim.Spin(frame, 1.1)
]]

local Util = __nova_require("Core.Util")

local Anim = {}

Anim.Preset = {
	-- entrada
	FadeIn = { props = { BackgroundTransparency = 0 }, duration = 0.22 },
	TextIn = { props = { TextTransparency = 0 }, duration = 0.22 },
	ScaleIn = { props = { Size = UDim2.fromScale(1, 1) }, duration = 0.28, style = Enum.EasingStyle.Back },
	SlideIn = { props = { Position = UDim2.fromOffset(0, 0) }, duration = 0.26 },

	-- salida
	FadeOut = { props = { BackgroundTransparency = 1 }, duration = 0.18, direction = Enum.EasingDirection.In },
	TextOut = { props = { TextTransparency = 1 }, duration = 0.18, direction = Enum.EasingDirection.In },

	-- interacción
	Hover = { duration = 0.14 },
	Press = { duration = 0.08 },
	Release = { duration = 0.16 },

	-- estructural
	Expand = { duration = 0.24 },
	Collapse = { duration = 0.2 },
	TabIn = { duration = 0.26 },
	TabOut = { duration = 0.16 },
	WindowOpen = { duration = 0.36, style = Enum.EasingStyle.Back },
	WindowClose = { duration = 0.2, direction = Enum.EasingDirection.In },
}

-- 0 = normal, 1 = todo instantáneo
local speedMultiplier = 1
local reducedMotion = false

function Anim.SetReducedMotion(on: boolean)
	reducedMotion = on == true
end

function Anim.GetReducedMotion(): boolean
	return reducedMotion
end

function Anim.SetSpeed(mult: number)
	speedMultiplier = math.clamp(mult, 0.1, 4)
end

function Anim.GetSpeed(): number
	return speedMultiplier
end

local function scaleDuration(d: number): number
	if reducedMotion then
		return 0.001
	end
	return d * speedMultiplier
end

-- Play(inst, preset, overrideProps?)
-- Devuelve el Tween para que el llamador pueda esperar si lo necesita.
function Anim.Play(inst: Instance, preset, overrideProps, onComplete: (() -> ())?)
	local props = overrideProps or preset.props or {}
	local duration = scaleDuration(preset.duration or 0.2)
	local style = preset.style or Enum.EasingStyle.Quint
	local dir = preset.direction or Enum.EasingDirection.Out

	local tween = Util.tween(inst, props, duration, style, dir)

	if onComplete then
		tween.Completed:Connect(function()
			onComplete()
		end)
	end

	return tween
end

-- Espera bloqueante para secuencias (entradas escalonadas).
function Anim.MoveFast(inst: Instance, props, duration: number?)
	return Util.tween(inst, props, scaleDuration(duration or 0.2), Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
end

------------------------------------------------------------------------
-- secuencias
--

-- Ejecuta pasos en orden, cada uno puede esperar al anterior.
--	Cascade.Run(function() ... end, function() ... end)
------------------------------------------------------------------------

local Cascade = {}

function Cascade.New()
	local steps = {}
	local api = {}

	function api.Then(fn, delayAfter: number?)
		table.insert(steps, { fn = fn, delayAfter = delayAfter or 0 })
		return api
	end

	function api.Play(): ()
		task.spawn(function()
			for _, step in ipairs(steps) do
				local ok, err = pcall(step.fn)
				if not ok then
					warn("[NOVA] error en secuencia:", err)
				end
				if step.delayAfter > 0 then
					task.wait(step.delayAfter)
				end
			end
		end)
	end

	return api
end

Anim.Cascade = Cascade

------------------------------------------------------------------------
-- rotación
--

-- Giro infinito sin tween acumulativo: el tween tiene -1 de repeticiones y se
-- cancela al destruir. Los tweens de Rotation con repetición infinita son
-- seguros porque no acumulan error.
------------------------------------------------------------------------

function Anim.Spin(inst: Instance, secondsPerTurn: number?): Tween
	local period = scaleDuration(secondsPerTurn or 1)
	return Util.tween(inst, { Rotation = 360 }, period, Enum.EasingStyle.Linear, Enum.EasingDirection.In)
end

-- "pulso": alfa que sube y baja, usado en el anillo de carga
function Anim.Pulse(inst: Instance, prop: string, minV: number, maxV: number, duration: number?): Tween
	inst[prop] = maxV
	return Util.tween(
		inst,
		{ [prop] = minV },
		scaleDuration(duration or 1.2),
		Enum.EasingStyle.Sine,
		Enum.EasingDirection.InOut
	)
end

------------------------------------------------------------------------
-- transición entre pestañas
--
-- El panel que sale no se destruye: se desplaza y se desvanece. El que entra
-- aparece desde el lado opuesto. Ambas cosas en 0.26s, una sola vez.
------------------------------------------------------------------------

function Anim.TabTransition(oldPage: GuiObject?, newPage: GuiObject, direction: number?)
	local dir = direction or 1

	if oldPage and oldPage.Parent then
		Util.tween(
			oldPage,
			{ BackgroundTransparency = 1, Position = UDim2.fromOffset(-18 * dir, 0) },
			scaleDuration(0.16)
		)
		task.delay(scaleDuration(0.17), function()
			if oldPage.Parent then
				oldPage.Visible = false
				oldPage.Position = UDim2.fromOffset(0, 0)
			end
		end)
	end

	newPage.Visible = true
	newPage.Position = UDim2.fromOffset(18 * dir, 0)
	newPage.BackgroundTransparency = 1
	Util.tween(newPage, { Position = UDim2.fromOffset(0, 0) }, scaleDuration(0.26))
end

return Anim
end

-- =====================================================
-- Core.State
-- =====================================================
__nova_modules["Core.State"] = function()
--[[
	NovaUI.Core.State — estado reactivo con suscripciones.

	Un componente no guarda su valor y avisa a mano. Guarda un nodo de estado
	y el resto escucha. Eso permite que un slider mueva un toggle, y que el
	config manager exporte todo sin recorrer la UI.

	local s = State.new("speed", 16)
	s:Get()                  -- 16
	s:Set(32)                -- dispara OnChanged
	s:OnChanged:Connect(fn)
	s:Subscribe(fn)          -- inmediato + cambios
	s:Destroy()
]]

local Signal = __nova_require("Core.Signal")

local State = {}
State.__index = State

function State.new(key: string, initial: any)
	return setmetatable({
		key = key,
		value = initial,
		OnChanged = Signal.new(),
		_listeners = 0,
	}, State)
end

function State:Get()
	return self.value
end

-- `force` ignora la comparación: útil cuando el valor es una tabla que se
-- mutó en sitio y la referencia no cambia.
function State:Set(newValue, force: boolean?)
	if not force and self.value == newValue then
		return false
	end
	local old = self.value
	self.value = newValue
	self.OnChanged:Fire(newValue, old, self.key)
	return true
end

function State:Subscribe(fn: (any, any, string) -> ())
	fn(self.value, nil, self.key)
	return self.OnChanged:Connect(fn)
end

-- Toggle para booleanos; devuelve el valor nuevo.
function State:Toggle(): any
	if type(self.value) == "boolean" then
		self:Set(not self.value)
		return self.value
	end
	return self.value
end

function State:Destroy()
	self.OnChanged:DisconnectAll()
end

------------------------------------------------------------------------
-- Store: agrupador con namespace, lo que usa el Config Manager
------------------------------------------------------------------------

local Store = {}
Store.__index = Store

function Store.new()
	return setmetatable({
		nodes = {},
	}, Store)
end

function Store:Create(tabName: string, key: string, initial: any)
	local fullKey = tabName .. "." .. key
	if self.nodes[fullKey] then
		return self.nodes[fullKey]
	end
	local node = State.new(fullKey, initial)
	self.nodes[fullKey] = node
	return node
end

function Store:Get(tabName: string, key: string)
	local node = self.nodes[tabName .. "." .. key]
	return node and node:Get()
end

-- snapshot plano para exportar: { ["Main.speed"] = 16, ... }
function Store:Snapshot(): { [string]: any }
	local out = {}
	for key, node in pairs(self.nodes) do
		out[key] = node:Get()
	end
	return out
end

function Store:Load(snapshot: { [string]: any })
	for key, value in pairs(snapshot) do
		local node = self.nodes[key]
		if node then
			node:Set(value)
		end
	end
end

function Store:Destroy()
	for _, node in pairs(self.nodes) do
		node:Destroy()
	end
	table.clear(self.nodes)
end

State.Store = Store

return State
end

-- =====================================================
-- Core.Input
-- =====================================================
__nova_modules["Core.Input"] = function()
--[[
	NovaUI.Core.Input — gestor de entrada.

	Un solo lugar para arrastrar, redimensionar y atajos. Si cada ventana
	conectara UserInputService por su cuenta, habría N conexiones globales
	haciendo el mismo trabajo y ninguna se limpiaría bien.

	local Input = Nova.Input
	Input.Bind("RightShift", function() win:Toggle() end)   -- atajo
	local handle = Input.Drag(win.topbar, win.root, function(x, y) ... end)
	handle:Disconnect()
]]

local UserInputService = game:GetService("UserInputService")
local cam = workspace.CurrentCamera

local Input = {}

Input.Enabled = true

------------------------------------------------------------------------
-- atajos
------------------------------------------------------------------------

local bindings = {} -- [Enum.KeyCode] = { {fn=..., id=...} }

function Input.Bind(key: Enum.KeyCode, fn: () -> (), opts): any
	local entry = {
		fn = fn,
		gameProcessed = opts and opts.gameProcessed or false,
	}
	bindings[key] = bindings[key] or {}
	table.insert(bindings[key], entry)

	return {
		Disconnect = function()
			local list = bindings[key]
			if not list then
				return
			end
			local idx = table.find(list, entry)
			if idx then
				table.remove(list, idx)
			end
			if #list == 0 then
				bindings[key] = nil
			end
		end,
	}
end

-- Un listener global para todos los atajos. Se registra al requerir el módulo
-- y nunca se desconecta: el módulo es singleton y vive lo que vive el juego.
UserInputService.InputBegan:Connect(function(input, processed)
	if not Input.Enabled then
		return
	end
	if processed and not Input.OverrideGameProcessed then
		return
	end
	if input.UserInputType ~= Enum.UserInputType.Keyboard then
		return
	end
	local list = bindings[input.KeyCode]
	if not list then
		return
	end
	for _, entry in ipairs(list) do
		if entry.gameProcessed or not processed then
			task.spawn(entry.fn)
		end
	end
end)

------------------------------------------------------------------------
-- drag
--
-- Devuelve un objeto con Disconnect. El cálculo de posición se hace con
-- AbsolutePosition en vez de guiObject.Position para no pelear con escalas.
-- ------------------------------------------------------------------------

export type DragHandle = {
	Disconnect: () -> (),
}

function Input.Drag(
	grabArea: GuiObject,
	target: GuiObject,
	onMove: ((Vector2) -> ())?,
	clampToViewport: boolean?
): DragHandle
	local dragging = false
	local startMouse: Vector2
	local startPos: Vector2
	local conns = {}

	local function addConn(c)
		table.insert(conns, c)
		return c
	end

	local function stop()
		dragging = false
	end

	addConn(grabArea.InputBegan:Connect(function(input)
		if not Input.Enabled then
			return
		end
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			dragging = true
			startMouse = Vector2.new(input.Position.X, input.Position.Y)
			startPos = Vector2.new(target.AbsolutePosition.X, target.AbsolutePosition.Y)
		end
	end))

	addConn(UserInputService.InputChanged:Connect(function(input)
		if not dragging or not target.Parent then
			return
		end
		if
			input.UserInputType ~= Enum.UserInputType.MouseMovement
			and input.UserInputType ~= Enum.UserInputType.Touch
		then
			return
		end

		local delta = Vector2.new(input.Position.X - startMouse.X, input.Position.Y - startMouse.Y)
		local newX = startPos.X + delta.X
		local newY = startPos.Y + delta.Y

		if clampToViewport ~= false then
			local vp = cam and cam.ViewportSize or Vector2.new(1920, 1080)
			newX = math.clamp(newX, 0, math.max(0, vp.X - target.AbsoluteSize.X))
			newY = math.clamp(newY, 0, math.max(0, vp.Y - target.AbsoluteSize.Y))
		end

		if onMove then
			onMove(Vector2.new(newX, newY))
		else
			target.Position = UDim2.fromOffset(newX, newY)
		end
	end))

	addConn(UserInputService.InputEnded:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			stop()
		end
	end))

	return {
		Disconnect = function()
			stop()
			for _, c in ipairs(conns) do
				c:Disconnect()
			end
			table.clear(conns)
		end,
	}
end

------------------------------------------------------------------------
-- resize por esquina
--
-- Cuatro esquinas invisibles de 12px. Solo se activa si la ventana lo permite.
-- ------------------------------------------------------------------------

function Input.Resize(handle: GuiObject, target: GuiObject, corner: string, onResize: (Vector2) -> ()): DragHandle
	local dragging = false
	local startMouse: Vector2
	local startSize: Vector2
	local signX = (corner == "Right") and 1 or (corner == "Left") and -1 or 0
	local signY = (corner == "Bottom") and 1 or (corner == "Top") and -1 or 0
	local conns = {}

	local function add(c)
		table.insert(conns, c)
	end

	add(handle.InputBegan:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			dragging = true
			startMouse = Vector2.new(input.Position.X, input.Position.Y)
			startSize = target.AbsoluteSize
		end
	end))

	add(UserInputService.InputChanged:Connect(function(input)
		if not dragging or not target.Parent then
			return
		end
		if
			input.UserInputType ~= Enum.UserInputType.MouseMovement
			and input.UserInputType ~= Enum.UserInputType.Touch
		then
			return
		end
		local dx = (input.Position.X - startMouse.X) * signX
		local dy = (input.Position.Y - startMouse.Y) * signY
		local size = Vector2.new(math.max(320, startSize.X + dx), math.max(220, startSize.Y + dy))
		if onResize then
			onResize(size)
		end
	end))

	add(UserInputService.InputEnded:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			dragging = false
		end
	end))

	return {
		Disconnect = function()
			dragging = false
			for _, c in ipairs(conns) do
				c:Disconnect()
			end
			table.clear(conns)
		end,
	}
end

------------------------------------------------------------------------
-- bloqueo de entrada (para modales y loaders)
------------------------------------------------------------------------

function Input.Block(gui: GuiObject): TextButton
	local blocker = Instance.new("TextButton")
	blocker.Name = "InputBlocker"
	blocker.Size = UDim2.fromScale(1, 1)
	blocker.BackgroundTransparency = 1
	blocker.Text = ""
	blocker.AutoButtonColor = false
	blocker.Modal = true
	blocker.Parent = gui
	return blocker
end

return Input
end

-- =====================================================
-- Core.Config
-- =====================================================
__nova_modules["Core.Config"] = function()
--[[
	NovaUI.Core.Config — exportar, importar y persistir.

	El formato es texto plano por líneas, no JSON: HttpService:JSONEncode no
	está disponible en clientes fuera de Studio, y NOVA corre en LocalScripts.
	El cielo no cae por no usar JSON; la serialización es explícita.

	local cfg = Nova.Config
	cfg.Attach(store)         -- enlaza el State.Store de la ventana
	cfg.Save()                -- devuelve string
	cfg.Load(str)             -- aplica
	cfg.Write("MyFlags")      -- escribe a disco si el ejecutor lo permite
	cfg.AutoSave(30)          -- guarda cada 30s
]]

local Util = __nova_require("Core.Util")
local Signal = __nova_require("Core.Signal")

local Config = {}

Config.OnSave = Signal.new()
Config.OnLoad = Signal.new()

local store = nil
local autoSaveConn = nil
local currentName = "NovaConfig"

function Config.Attach(stateStore)
	store = stateStore
end

function Config.SetName(name: string)
	currentName = name:gsub("[^%w_%-]", "")
end

------------------------------------------------------------------------
-- serialización por líneas
--
-- key=type:value
--   "Main.speed=n:16"
--   "Main.glass=b:true"
--   "Main.color=c:7C9CFF"
--   "Main.label=s:hola mundo"
-- ------------------------------------------------------------------------

local function encodeValue(v): (string?, string?)
	local tv = typeof(v)
	if tv == "number" then
		return "n", tostring(v)
	elseif tv == "boolean" then
		return "b", tostring(v)
	elseif tv == "Color3" then
		return "c", Util.colorToHex(v)
	elseif tv == "string" then
		-- no se permiten saltos de línea dentro de un valor serializado
		return "s", (v:gsub("\n", "\\n"))
	elseif tv == "EnumItem" then
		return "e", tostring(v)
	elseif tv == "table" then
		-- lista plana de escalares: multiselect, atajos, grupos de tags.
		-- No es JSON (HttpService no existe en un LocalScript normal); el
		-- separador \30 no puede aparecer en un valor escrito a mano.
		local parts = {}
		for _, item in ipairs(v) do
			local it = typeof(item)
			if it == "string" then
				table.insert(parts, "s" .. tostring(item))
			elseif it == "number" then
				table.insert(parts, "n" .. tostring(item))
			elseif it == "boolean" then
				table.insert(parts, "b" .. tostring(item))
			else
				return nil, nil
			end
		end
		return "l", table.concat(parts, "\30")
	end
	return nil, nil
end

local function decodeValue(t: string, raw: string)
	if t == "n" then
		return tonumber(raw)
	elseif t == "b" then
		return raw == "true"
	elseif t == "c" then
		return Util.hexToColor(raw)
	elseif t == "s" then
		return (raw:gsub("\\n", "\n"))
	elseif t == "l" then
		local out = {}
		for item in raw:gmatch("[^\30]+") do
			local tag, rest = item:sub(1, 1), item:sub(2)
			if tag == "n" then
				table.insert(out, tonumber(rest))
			elseif tag == "b" then
				table.insert(out, rest == "true")
			else
				table.insert(out, rest)
			end
		end
		return out
	elseif t == "e" then
		local parts = raw:gmatch("Enum%.(%w+)%.(%w+)")
		local enumName, itemName = parts()
		if enumName and itemName then
			local ok, item = pcall(function()
				return Enum[enumName][itemName]
			end)
			if ok then
				return item
			end
		end
	end
	return nil
end

function Config.Save(): string?
	if not store then
		warn("[NOVA] Config.Save sin Store enlazado")
		return nil
	end

	local snapshot = store:Snapshot()
	local body = {}

	for key, value in pairs(snapshot) do
		local t, encoded = encodeValue(value)
		if t and encoded then
			table.insert(body, key .. "=" .. t .. ":" .. encoded)
		end
	end

	-- orden estable para que el archivo sea diffeable. Se ordena SOLO el
	-- cuerpo: si entra la cabecera, el comentario termina en medio del archivo.
	table.sort(body)

	local out = "-- NOVA CONFIG v1 name=" .. currentName .. "\n" .. table.concat(body, "\n")
	Config.OnSave:Fire(out)
	return out
end

function Config.Load(str: string): (number, number)
	if not store then
		warn("[NOVA] Config.Load sin Store enlazado")
		return 0, 0
	end
	if type(str) ~= "string" or str == "" then
		return 0, 0
	end

	local applied, skipped = 0, 0

	for line in str:gmatch("[^\n]+") do
		if not line:match("^%-%-") then
			local key, t, raw = line:match("^([%w%._%-]+)=([nbcsle]):(.+)$")
			if key and t then
				local value = decodeValue(t, raw)
				if value ~= nil then
					local node = store.nodes[key]
					if node then
						node:Set(value)
						applied += 1
					else
						skipped += 1
					end
				else
					skipped += 1
				end
			end
		end
	end

	Config.OnLoad:Fire(applied)
	return applied, skipped
end

------------------------------------------------------------------------
-- disco
--
-- writefile/readfile son APIs de ejecutor, no de Roblox. Se detectan en
-- runtime y el framework sigue funcionando sin ellas: en Studio, Config.Save
-- devuelve el string y ya está.
-- ------------------------------------------------------------------------

local hasFileApi = (typeof(writefile) == "function" and typeof(readfile) == "function")

function Config.SupportsDisk(): boolean
	return hasFileApi
end

function Config.Write(customName: string?): boolean
	if not hasFileApi then
		return false
	end
	local data = Config.Save()
	if not data then
		return false
	end
	local ok, err = pcall(function()
		writefile((customName or currentName) .. ".nova", data)
	end)
	if not ok then
		warn("[NOVA] no se pudo escribir config:", err)
	end
	return ok
end

-- Luau no tiene tipo para tupla opcional; se documenta en el comentario
-- Devuelve (applied, skipped) o nil si no hay archivo.
function Config.Read(customName: string?)
	if not hasFileApi then
		return nil
	end
	local name = (customName or currentName) .. ".nova"
	local exists = false
	pcall(function()
		exists = isfile(name)
	end)
	if not exists then
		return nil
	end

	local data
	local ok = pcall(function()
		data = readfile(name)
	end)
	if not ok or not data then
		return nil
	end
	return Config.Load(data)
end

function Config.AutoSave(interval: number?)
	if autoSaveConn then
		autoSaveConn:Disconnect()
		autoSaveConn = nil
	end
	if not hasFileApi then
		return false
	end
	local every = interval or 60
	autoSaveConn = task.spawn(function()
		while true do
			task.wait(every)
			Config.Write()
		end
	end)
	return true
end

function Config.StopAutoSave()
	if autoSaveConn then
		task.cancel(autoSaveConn)
		autoSaveConn = nil
	end
end

return Config
end

-- =====================================================
-- Core.Notify
-- =====================================================
__nova_modules["Core.Notify"] = function()
--[[
	NovaUI.Core.Notify — gestor de notificaciones.

	Una sola pila por ScreenGui. Las notificaciones viejas se apilan hacia
	abajo y se descartan si hay demasiadas: un toast no puede tapar la UI.

	local Notify = Nova.Notify
	Notify.Init(screenGui)
	Notify.Push({ title = "Listo", content = "cargado", duration = 4, kind = "success" })
	Notify.Clear()
]]

local Util = __nova_require("Core.Util")
local Theme = __nova_require("Core.Theme")
local Anim = __nova_require("Core.Animation")

local Notify = {}

local MAX_VISIBLE = 4

local holder: Frame? = nil
local ownerGui: ScreenGui? = nil
local count = 0
local active: { Frame } = {}

local function ensureHolder(screenGui: ScreenGui)
	-- si la gui dueña murió (ventana cerrada), el holder se fue con ella y hay
	-- que rehacerlo en la gui que sí vive
	if holder and holder.Parent then
		return
	end
	ownerGui = screenGui
	holder = Util.new("Frame", {
		Name = "NovaNotifications",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -16, 0, 16),
		Size = UDim2.fromOffset(300, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		ZIndex = 100,
	}, screenGui)

	Util.new("UIListLayout", {
		SortOrder = Enum.SortOrder.LayoutOrder,
		VerticalAlignment = Enum.VerticalAlignment.Top,
		HorizontalAlignment = Enum.HorizontalAlignment.Right,
		Padding = UDim.new(0, 8),
	}, holder)
end

local function kindColor(kind: string?): Color3
	if kind == "success" then
		return Theme.Get("Success")
	elseif kind == "warning" then
		return Theme.Get("Warning")
	elseif kind == "error" then
		return Theme.Get("Danger")
	end
	return Theme.Get("Accent")
end

function Notify.Init(screenGui: ScreenGui)
	ensureHolder(screenGui)
end

function Notify.Push(opts)
	-- si la gui dueña se fue con su ventana, el holder murió con ella: se
	-- rehace en la gui viva que la ventana haya declarado
	if not (holder and holder.Parent) and ownerGui and ownerGui.Parent then
		ensureHolder(ownerGui)
	end
	if not holder then
		warn("[NOVA] Notify.Push antes de Notify.Init")
		return
	end

	count += 1

	local accent = opts.color or kindColor(opts.kind)
	local t = Theme.All()

	local card = Util.new("Frame", {
		Name = "Toast",
		Size = UDim2.fromOffset(300, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = t.Surface,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		LayoutOrder = -count,
		ClipsDescendants = true,
		ZIndex = 100,
	}, holder)
	Util.corner(card, t.Radius - 2)

	local st = Util.stroke(card, t.Stroke, 1)
	st.Transparency = 1

	-- barra de acento: no toca las esquinas porque va con margen vertical
	local edge = Util.new("Frame", {
		Name = "Edge",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 12, 0.5, 0),
		Size = UDim2.new(0, 2, 1, -16),
		BackgroundColor3 = accent,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
	}, card)
	Util.corner(edge, 1)

	local body = Util.new("Frame", {
		Size = UDim2.new(1, -34, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Position = UDim2.fromOffset(24, 0),
		BackgroundTransparency = 1,
	}, card)

	Util.new("UIPadding", {
		PaddingTop = UDim.new(0, 12),
		PaddingBottom = UDim.new(0, 12),
	}, body)

	Util.new("UIListLayout", {
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 3),
	}, body)

	local function addLine(text: string, size: number, color: Color3, bold: boolean, order: number)
		local lbl = Util.new("TextLabel", {
			BackgroundTransparency = 1,
			Font = bold and t.FontHeading or t.FontBody,
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			Text = text,
			TextColor3 = color,
			TextSize = size,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTransparency = 1,
			LayoutOrder = order,
		}, body)
		return lbl
	end

	local title = addLine(opts.title or "Notice", 13, t.Text, true, 1)
	local content = addLine(opts.content or "", 12, t.TextDim, false, 2)

	-- entrada: desliza y aparece. Uno solo, corto, no un circo.
	card.Position = UDim2.fromOffset(28, 0)
	Util.tween(card, { BackgroundTransparency = 0, Position = UDim2.fromOffset(0, 0) }, 0.3)
	Util.tween(st, { Transparency = 0 }, 0.3)
	Util.tween(edge, { BackgroundTransparency = 0 }, 0.3)
	Util.tween(title, { TextTransparency = 0 }, 0.28)
	Util.tween(content, { TextTransparency = 0 }, 0.28)

	table.insert(active, card)

	-- recorte: si hay demasiadas visibles, la más vieja se va de inmediato
	local function evict()
		while #active > MAX_VISIBLE do
			local oldest = table.remove(active, 1)
			if oldest and oldest.Parent then
				oldest:Destroy()
			end
		end
	end
	evict()

	local lifetime = opts.duration or 4
	task.delay(lifetime, function()
		if not card.Parent then
			return
		end
		local idx = table.find(active, card)
		if idx then
			table.remove(active, idx)
		end

		Util.tween(
			card,
			{ BackgroundTransparency = 1, Position = UDim2.fromOffset(24, 0) },
			0.26,
			Enum.EasingStyle.Quint,
			Enum.EasingDirection.In
		)
		Util.tween(title, { TextTransparency = 1 }, 0.2)
		Util.tween(content, { TextTransparency = 1 }, 0.2)
		Util.tween(edge, { BackgroundTransparency = 1 }, 0.2)
		Util.tween(st, { Transparency = 1 }, 0.2)
		task.delay(0.28, function()
			card:Destroy()
		end)
	end)

	return card
end

function Notify.Clear()
	for _, card in ipairs(active) do
		if card.Parent then
			card:Destroy()
		end
	end
	table.clear(active)
end

function Notify.Rebind(screenGui: ScreenGui?)
	ownerGui = screenGui
end

function Notify.Destroy()
	Notify.Clear()
	if holder then
		holder:Destroy()
		holder = nil
	end
end

return Notify
end

-- =====================================================
-- Core.CommandPalette
-- =====================================================
__nova_modules["Core.CommandPalette"] = function()
--[[
	NovaUI.Core.CommandPalette — búsqueda global de acciones.

	Cada tab y cada elemento se registra aquí con su nombre. Ctrl+K (o el
	atajo configurado) abre un overlay que filtra en vivo y ejecuta al Enter.
	Es el índice de la UI, no un buscador de texto: cada entrada sabe qué
	hacer.

	Palette.Init(screenGui)
	Palette.Register({ label = "WalkSpeed", hint = "Movimiento", run = fn })
	Palette.Open()
]]

local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")

local Util = __nova_require("Core.Util")
local Theme = __nova_require("Core.Theme")
local Anim = __nova_require("Core.Animation")

local Palette = {}

local overlay: Frame? = nil
local listFrame: ScrollingFrame? = nil
local query = ""
local entries = {}
local filtered = {}
local selectedIndex = 1
local isOpen = false

------------------------------------------------------------------------
-- registro
------------------------------------------------------------------------

function Palette.Register(entry)
	assert(type(entry.label) == "string", "Palette.Register necesita label")
	assert(type(entry.run) == "function", "Palette.Register necesita run")
	table.insert(entries, entry)
	return {
		Unregister = function()
			local idx = table.find(entries, entry)
			if idx then
				table.remove(entries, idx)
			end
		end,
	}
end

function Palette.Count(): number
	return #entries
end

------------------------------------------------------------------------
-- filtro
--
-- Búsqueda por subcadena y por iniciales: "ws" encuentra "WalkSpeed".
-- No hay fuzzy match completo; con pocas entradas es más rápido y predecible.
------------------------------------------------------------------------

local function matches(label: string, hint: string?, q: string): boolean
	if q == "" then
		return true
	end
	local haystack = label:lower()
	local needle = q:lower()

	if haystack:find(needle, 1, true) then
		return true
	end
	if hint and hint:lower():find(needle, 1, true) then
		return true
	end

	-- iniciales
	local initials = ""
	for word in haystack:gmatch("%a+") do
		initials ..= word:sub(1, 1)
	end
	return initials:find(needle, 1, true) ~= nil
end

------------------------------------------------------------------------
-- UI
------------------------------------------------------------------------

local function buildRow(parent: Instance, entry, index: number)
	local t = Theme.All()

	local row = Util.new("TextButton", {
		Name = "Row",
		Size = UDim2.new(1, 0, 0, 38),
		BackgroundColor3 = t.Surface,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Text = "",
		AutoButtonColor = false,
		LayoutOrder = index,
	}, parent)
	Util.corner(row, 6)

	local lbl = Util.new("TextLabel", {
		BackgroundTransparency = 1,
		Font = t.FontBody,
		Size = UDim2.new(1, -120, 1, 0),
		Position = UDim2.fromOffset(12, 0),
		Text = entry.label,
		TextColor3 = t.Text,
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, row)

	if entry.hint then
		local hint = Util.new("TextLabel", {
			BackgroundTransparency = 1,
			Font = t.FontBody,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -12, 0.5, 0),
			Size = UDim2.fromOffset(100, 16),
			Text = entry.hint,
			TextColor3 = t.TextMuted,
			TextSize = 11,
			TextXAlignment = Enum.TextXAlignment.Right,
		}, row)
	end

	row.MouseEnter:Connect(function()
		selectedIndex = index
		Palette.Highlight(index)
	end)

	row.Activated:Connect(function()
		Palette.Close()
		table.clear(filtered)
		task.spawn(entry.run)
	end)

	return row
end

function Palette.Highlight(index: number)
	if not listFrame then
		return
	end
	local t = Theme.All()
	for i, child in ipairs(listFrame:GetChildren()) do
		if child:IsA("TextButton") and child.Name == "Row" then
			local on = child.LayoutOrder == index
			Util.tween(child, { BackgroundTransparency = on and 0 or 1 }, 0.1)
		end
	end
end

local function rebuildList()
	if not listFrame then
		return
	end
	local t = Theme.All()

	for _, child in ipairs(listFrame:GetChildren()) do
		if child:IsA("TextButton") then
			child:Destroy()
		end
	end

	table.clear(filtered)
	for _, entry in ipairs(entries) do
		if matches(entry.label, entry.hint, query) then
			table.insert(filtered, entry)
		end
	end

	-- orden alfabético: estable y predecible
	table.sort(filtered, function(a, b)
		return a.label:lower() < b.label:lower()
	end)

	for i, entry in ipairs(filtered) do
		buildRow(listFrame, entry, i)
	end

	listFrame.CanvasSize = UDim2.fromOffset(0, #filtered * 42)
	selectedIndex = math.min(selectedIndex, math.max(1, #filtered))
	Palette.Highlight(selectedIndex)
end

local function ensureOverlay(screenGui: ScreenGui)
	if overlay and overlay.Parent then
		return
	end

	local t = Theme.All()

	overlay = Util.new("Frame", {
		Name = "NovaPalette",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = t.Shadow,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Visible = false,
		ZIndex = 200,
	}, screenGui)

	local blocker = Util.new("TextButton", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Text = "",
		ZIndex = 200,
	}, overlay)
	blocker.Activated:Connect(function()
		Palette.Close()
	end)

	local box = Util.new("Frame", {
		Name = "Box",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.2),
		Size = UDim2.fromOffset(520, 400),
		BackgroundColor3 = t.Background,
		BorderSizePixel = 0,
		ZIndex = 201,
		ClipsDescendants = true,
	}, overlay)
	Util.corner(box, t.Radius)
	Util.stroke(box, t.Stroke, 1)

	local input = Util.new("TextBox", {
		Name = "Query",
		Size = UDim2.new(1, -32, 0, 44),
		Position = UDim2.fromOffset(16, 16),
		BackgroundColor3 = t.Surface,
		BorderSizePixel = 0,
		Font = t.FontBody,
		PlaceholderText = "Buscar acción...",
		PlaceholderColor3 = t.TextMuted,
		Text = "",
		TextColor3 = t.Text,
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Left,
		ClearTextOnFocus = false,
		ZIndex = 202,
	}, box)
	Util.corner(input, 8)
	Util.new("UIPadding", { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12) }, input)

	listFrame = Util.new("ScrollingFrame", {
		Name = "Results",
		Size = UDim2.new(1, -32, 1, -84),
		Position = UDim2.fromOffset(16, 68),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		CanvasSize = UDim2.fromOffset(0, 0),
		ScrollBarThickness = 3,
		ScrollBarImageColor3 = t.Stroke,
		ZIndex = 202,
	}, box)

	Util.new("UIListLayout", {
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 4),
	}, listFrame)

	input:GetPropertyChangedSignal("Text"):Connect(function()
		query = input.Text
		selectedIndex = 1
		rebuildList()
	end)

	input.FocusLost:Connect(function(enter)
		if enter and #filtered > 0 then
			local entry = filtered[selectedIndex]
			if entry then
				Palette.Close()
				task.spawn(entry.run)
			end
		end
	end)
end

-- Init se llama desde cada CreateWindow, pero el hotkey es global. Sin este
-- candado, abrir tres ventanas deja tres handlers de Ctrl+K, dos huérfanos.
local hotkeyConn: any = nil
local lastGui: ScreenGui? = nil

function Palette.Init(screenGui: ScreenGui)
	lastGui = screenGui
	ensureOverlay(screenGui)

	if hotkeyConn then
		return
	end

	hotkeyConn = UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if
			input.KeyCode == Enum.KeyCode.K
			and (
				UserInputService:IsKeyDown(Enum.KeyCode.LeftControl)
				or UserInputService:IsKeyDown(Enum.KeyCode.RightControl)
			)
		then
			if isOpen then
				Palette.Close()
			else
				Palette.Open()
			end
		end
	end)
end

function Palette.Open()
	-- si la gui dueña murió con su ventana, se rehace en la última gui que
	-- sí siga viva. Sin esto, Ctrl+K deja de abrir el buscador para siempre
	-- después de cerrar la ventana que lo hospedaba.
	if not (overlay and overlay.Parent) and lastGui and lastGui.Parent then
		ensureOverlay(lastGui)
	end
	if not overlay then
		return
	end
	isOpen = true
	overlay.Visible = true
	local t = Theme.All()

	Util.tween(overlay, { BackgroundTransparency = 0.5 }, 0.18)

	local input = overlay:FindFirstChild("Box"):FindFirstChild("Query")
	if input then
		input.Text = ""
		query = ""
		rebuildList()
		input:CaptureFocus()
	end
end

function Palette.Close()
	if not overlay or not isOpen then
		return
	end
	isOpen = false
	Util.tween(overlay, { BackgroundTransparency = 1 }, 0.16)
	task.delay(0.17, function()
		if overlay then
			overlay.Visible = false
		end
	end)
end

function Palette.IsOpen(): boolean
	return isOpen
end

-- la ventana que hospeda el overlay avisa cuando se va, para que el palette
-- se mude a otra en vez de morir con ella.
function Palette.Rebind(screenGui: ScreenGui?)
	lastGui = screenGui
end

function Palette.Destroy()
	if hotkeyConn then
		hotkeyConn:Disconnect()
		hotkeyConn = nil
	end
	if overlay then
		overlay:Destroy()
		overlay = nil
	end
	table.clear(entries)
	table.clear(filtered)
end

return Palette
end

-- =====================================================
-- Core.History
-- =====================================================
__nova_modules["Core.History"] = function()
--[[
	NovaUI.Core.History — historial de acciones con deshacer/rehacer.

	El criterio de aceptación pide "action history" y "preferences panel";
	sin undo real, el historial es decoración. Este módulo guarda pares
	do/undo y permite recorrerlos.

	local H = Nova.History
	H.Push({ label = "WalkSpeed", undo = function() ... end, redo = function() ... end })
	H.Undo()   -- ejecuta el undo de la última acción
	H.Redo()
	H.List()   -- { {label=...}, ... } para un panel

	Reglas:
	  - tope configurable; al pasarlo se descarta la acción más vieja.
	  - una acción nueva limpia la pila de redo (como cualquier editor).
	  - cada ejecución va en pcall: un undo roto no debe romper la UI.
	  - Push devuelve un handle para borrar esa entrada puntual.
]]

local Signal = __nova_require("Core.Signal")

local History = {}

History.OnChanged = Signal.new()
History.Limit = 100

local entries = {}
local cursor = 0 -- cuántas entradas están "aplicadas"

function History.Push(action: { label: string?, undo: () -> (), redo: (() -> ())? })
	assert(type(action) == "table", "History.Push espera una tabla")
	assert(type(action.undo) == "function", "History.Push necesita undo")

	-- si hay redo pendiente, se descarta: la rama nueva reemplaza la vieja
	while #entries > cursor do
		table.remove(entries)
	end

	table.insert(entries, action)
	cursor = #entries

	if #entries > History.Limit then
		local drop = #entries - History.Limit
		for _ = 1, drop do
			table.remove(entries, 1)
			cursor -= 1
		end
	end

	History.OnChanged:Fire(History.List(), cursor)
	return action
end

function History.CanUndo(): boolean
	return cursor > 0
end

function History.CanRedo(): boolean
	return cursor < #entries
end

function History.Undo()
	if not History.CanUndo() then
		return false
	end
	local action = entries[cursor]
	local ok, err = pcall(action.undo)
	if not ok then
		warn("[NOVA] History.Undo falló:", err)
		return false
	end
	cursor -= 1
	History.OnChanged:Fire(History.List(), cursor)
	return true
end

function History.Redo()
	if not History.CanRedo() then
		return false
	end
	local action = entries[cursor + 1]
	if action.redo then
		local ok, err = pcall(action.redo)
		if not ok then
			warn("[NOVA] History.Redo falló:", err)
			return false
		end
	end
	cursor += 1
	History.OnChanged:Fire(History.List(), cursor)
	return true
end

-- etiquetas para un panel; no expone las closures
function History.List(): { { label: string } }
	local out = {}
	for i, action in ipairs(entries) do
		table.insert(out, { label = action.label or ("acción " .. i), applied = i <= cursor })
	end
	return out
end

function History.Cursor(): number
	return cursor
end

function History.Clear()
	table.clear(entries)
	cursor = 0
	History.OnChanged:Fire(History.List(), cursor)
end

return History
end

-- =====================================================
-- Core.Plugins
-- =====================================================
__nova_modules["Core.Plugins"] = function()
--[[
	NovaUI.Core.Plugins — arquitectura de extensiones.

	Un plugin registra un tipo de componente nuevo. La ventana no sabe que
	existe hasta que alguien hace tab:Create("heatmap", {...}) y el registro
	lo encuentra. Sin tocar el core, sin forkar el framework.

	local Plugins = Nova.Plugins
	Plugins.Register("badge", {
		build = function(tab, opts) ... return handle end,
		validate = function(opts) ... return true, nil end,
	})

	tab:Create("badge", { Name = "Beta" })
]]

local Plugins = {}

local registry = {} -- [name] = { build, validate }
local order = {}

function Plugins.Register(name: string, def)
	assert(type(name) == "string" and name ~= "", "Register necesita nombre")
	assert(type(def) == "table", "Register necesita tabla")
	assert(type(def.build) == "function", "El plugin necesita build(tab, opts) -> handle")

	if registry[name] then
		warn("[NOVA] plugin duplicado, sobreescribiendo:", name)
	else
		table.insert(order, name)
	end

	registry[name] = {
		build = def.build,
		validate = def.validate or function()
			return true, nil
		end,
		defaults = def.defaults or {},
	}

	return {
		Unregister = function()
			registry[name] = nil
			local idx = table.find(order, name)
			if idx then
				table.remove(order, idx)
			end
		end,
	}
end

function Plugins.Get(name: string)
	return registry[name]
end

function Plugins.Has(name: string): boolean
	return registry[name] ~= nil
end

function Plugins.List(): { string }
	local out = {}
	for _, n in ipairs(order) do
		if registry[n] then
			table.insert(out, n)
		end
	end
	return out
end

-- Construye validando primero. Un plugin que falla en build no debe tumbar
-- la ventana: devuelve nil y el error queda en el log.
function Plugins.Build(name: string, tab, opts)
	local def = registry[name]
	if not def then
		warn("[NOVA] plugin inexistente:", name)
		return nil
	end

	local merged = opts or {}
	for k, v in pairs(def.defaults) do
		if merged[k] == nil then
			merged[k] = v
		end
	end

	local ok, err = def.validate(merged)
	if not ok then
		warn("[NOVA] validación de plugin falló (" .. name .. "):", err)
		return nil
	end

	local built, result = pcall(def.build, tab, merged)
	if not built then
		warn("[NOVA] error construyendo plugin " .. name .. ":", result)
		return nil
	end
	return result
end

function Plugins.Clear()
	table.clear(registry)
	table.clear(order)
end

return Plugins
end

-- =====================================================
-- Components.Tooltip
-- =====================================================
__nova_modules["Components.Tooltip"] = function()
--[[
	NovaUI.Components.Tooltip — tooltip flotante independiente.

	Vive en su propio módulo porque Controls y Display se necesitan entre sí;
	un require cruzado ahí sería un ciclo. Tooltip solo depende de Util y
	Theme, así que cualquiera puede usarlo sin arrastrar la librería entera.

	local tip = Tooltip.attach(boton, "texto")
	tip:Set("otro texto")
	tip:Destroy()
]]

local Util = __nova_require("Core.Util")
local Theme = __nova_require("Core.Theme")

local Tooltip = {}

function Tooltip.attach(target: GuiObject, text: string)
	local t = Theme.All()
	local playerGui = game:GetService("Players").LocalPlayer:WaitForChild("PlayerGui")
	local UserInputService = game:GetService("UserInputService")

	local gui = Util.new("ScreenGui", {
		Name = "NovaTooltip",
		IgnoreGuiInset = true,
		ResetOnSpawn = false,
		DisplayOrder = 300,
	}, playerGui)

	local box = Util.new("Frame", {
		Name = "Tip",
		BackgroundColor3 = t.Topbar,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(0, 26),
		AutomaticSize = Enum.AutomaticSize.X,
		Visible = false,
		ZIndex = 10,
	}, gui)
	Util.corner(box, 6)
	local st = Util.stroke(box, t.Stroke, 1)
	st.Transparency = 1
	Util.new("UIPadding", {
		PaddingLeft = UDim.new(0, 9),
		PaddingRight = UDim.new(0, 9),
	}, box)

	local lbl = Util.new("TextLabel", {
		BackgroundTransparency = 1,
		Font = t.FontBody,
		Size = UDim2.fromOffset(0, 26),
		AutomaticSize = Enum.AutomaticSize.X,
		Text = text,
		TextColor3 = t.TextDim,
		TextSize = 11,
	}, box)

	local showTask = nil
	local conns = {}

	local function hide()
		if showTask then
			task.cancel(showTask)
			showTask = nil
		end
		-- Util.tween ya cancela tweens previos sobre la misma instancia
		-- (ver Util.activeTweens), así que entrar y salir rápido no se pelea
		Util.tween(box, { BackgroundTransparency = 1 }, 0.12)
		Util.tween(lbl, { TextTransparency = 1 }, 0.12)
		Util.tween(st, { Transparency = 1 }, 0.12)
		task.delay(0.13, function()
			box.Visible = false
		end)
	end

	table.insert(
		conns,
		target.MouseEnter:Connect(function()
			showTask = task.delay(0.4, function()
				box.Visible = true
				Util.tween(box, { BackgroundTransparency = 0 }, 0.14)
				Util.tween(lbl, { TextTransparency = 0 }, 0.14)
				Util.tween(st, { Transparency = 0 }, 0.14)
			end)
		end)
	)

	table.insert(conns, target.MouseLeave:Connect(hide))

	table.insert(
		conns,
		UserInputService.InputChanged:Connect(function(input)
			if not box.Visible then
				return
			end
			if input.UserInputType == Enum.UserInputType.MouseMovement then
				box.Position = UDim2.fromOffset(input.Position.X + 14, input.Position.Y + 16)
			end
		end)
	)

	local handle = {}
	function handle:Set(newText: string)
		lbl.Text = newText
	end
	function handle:Destroy()
		for _, c in ipairs(conns) do
			c:Disconnect()
		end
		gui:Destroy()
	end

	table.insert(
		conns,
		Theme.OnChanged:Connect(function(nt)
			t = nt
			box.BackgroundColor3 = nt.Topbar
			lbl.TextColor3 = nt.TextDim
		end)
	)

	return handle
end

return Tooltip
end

-- =====================================================
-- Components.Controls
-- =====================================================
__nova_modules["Components.Controls"] = function()
--[[
	NovaUI.Components.Controls — Button, Toggle, Slider, Keybind.

	Contrato común de cada componente:
	  build(tab, opts) -> handle
	  handle: Set(v) / Get() / SetEnabled(b) / IsEnabled() / Destroy()

	Cada uno se registra en tab.elements y en window:OnRepaint para que el
	cambio de tema lo repinte sin reconstruirlo.
]]

local Util = __nova_require("Core.Util")
local Theme = __nova_require("Core.Theme")
local Anim = __nova_require("Core.Animation")
local State = __nova_require("Core.State")
local Palette = __nova_require("Core.CommandPalette")

local Controls = {}

------------------------------------------------------------------------
-- helpers compartidos
------------------------------------------------------------------------

-- tarjeta base: fondo Surface, borde 1px, radio del tema
function Controls.card(tab, height: number?)
	local t = Theme.All()
	local card = Util.new("Frame", {
		Name = "Card",
		Size = UDim2.new(1, 0, 0, height or 46),
		AutomaticSize = height and Enum.AutomaticSize.None or Enum.AutomaticSize.Y,
		BackgroundColor3 = t.Surface,
		BorderSizePixel = 0,
	}, tab.list)
	Util.corner(card, t.Radius)
	local st = Util.stroke(card, t.Stroke, 1)
	return card, st
end

function Controls.titleRow(card, text: string, order: number?)
	local t = Theme.All()
	local row = Util.new("Frame", {
		Name = "TitleRow",
		Size = UDim2.new(1, -28, 0, 46),
		Position = UDim2.fromOffset(14, 0),
		BackgroundTransparency = 1,
		LayoutOrder = order or 1,
	}, card)

	local lbl = Util.new("TextLabel", {
		BackgroundTransparency = 1,
		Font = t.FontBody,
		Size = UDim2.new(1, -90, 1, 0),
		Text = text,
		TextColor3 = t.Text,
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	}, row)

	return row, lbl
end

-- registra el repintado; devuelve el limpiador
local function registerPaint(tab, fn)
	if tab.window.OnRepaint then
		tab.window:OnRepaint(fn)
	end
end

-- registra la entrada del command palette; se limpia al destruir
local function registerPalette(tab, label: string, run)
	local entry = Palette.Register({ label = label, hint = tab.name, run = run })
	return entry
end

-- Tooltip opt-in por componente: opts.Tooltip = "texto". Si no viene, no se
-- crea nada (ni ScreenGui ni conexiones). Se cuelga de la fila del título
-- para no tapar el control.
local Tooltip = __nova_require("Components.Tooltip")

local function attachTooltip(tab, target, opts)
	if not opts or not opts.Tooltip or opts.Tooltip == "" then
		return nil
	end
	local tip = Tooltip.attach(target, opts.Tooltip)
	-- el tooltip muere con el componente
	table.insert(tab.elements, {
		Destroy = function()
			tip:Destroy()
		end,
		Set = function() end,
		Get = function()
			return opts.Tooltip
		end,
		SetEnabled = function() end,
		IsEnabled = function()
			return true
		end,
		_tooltip = true,
	})
	return tip
end

-- Envuelve un cambio de estado para que aparezca en History con su undo.
-- Se usa SOLO en interacción del usuario: cargar config no ensucia el historial.
local function recordHistory(state, label: string, before, after)
	local History = __nova_require("Core.History")
	History.Push({
		label = label,
		undo = function()
			state:Set(before, true)
		end,
		redo = function()
			state:Set(after, true)
		end,
	})
end

------------------------------------------------------------------------
-- BUTTON
------------------------------------------------------------------------

function Controls.button(tab, opts)
	opts = opts or {}
	local t = Theme.All()

	local card, st = Controls.card(tab, 44)
	Util.new("UIPadding", { PaddingBottom = UDim.new(0, 0) }, card)

	local row = Util.new("Frame", {
		Size = UDim2.new(1, 0, 0, 44),
		BackgroundTransparency = 1,
	}, card)

	local lbl = Util.new("TextLabel", {
		BackgroundTransparency = 1,
		Font = t.FontHeading,
		Size = UDim2.fromScale(1, 1),
		Text = opts.Name or "Button",
		TextColor3 = t.Text,
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Center,
	}, row)

	local enabled = opts.Enabled ~= false
	local handle = { _name = opts.Name }

	card.MouseEnter:Connect(function()
		if not enabled then
			return
		end
		Util.tween(card, { BackgroundColor3 = Util.lighten(t.Surface, 0.05) }, 0.12)
		Util.tween(st, { Color = t.AccentGlow }, 0.12)
	end)
	card.MouseLeave:Connect(function()
		Util.tween(card, { BackgroundColor3 = t.Surface }, 0.12)
		Util.tween(st, { Color = t.Stroke }, 0.12)
	end)

	-- el MouseButton1Click de un Frame no existe; se usa InputBegan.
	card.InputBegan:Connect(function(input)
		if not enabled then
			return
		end
		if
			input.UserInputType ~= Enum.UserInputType.MouseButton1
			and input.UserInputType ~= Enum.UserInputType.Touch
		then
			return
		end

		-- feedback de presión: 96% y vuelve
		Util.tween(row, { Size = UDim2.new(0.96, 0, 0, 44) }, 0.08)
		Util.tween(row, { Size = UDim2.new(1, 0, 0, 44) }, 0.16)
		Util.tween(lbl, { TextColor3 = t.Accent }, 0.1)

		task.delay(0.16, function()
			Util.tween(lbl, { TextColor3 = t.Text }, 0.2)
			if opts.Callback then
				local ok, err = pcall(opts.Callback)
				if not ok then
					warn("[NOVA] Callback de botón falló:", err)
					tab.window:Notify({
						title = "Error",
						content = "El botón " .. tostring(opts.Name) .. " lanzó un error",
						kind = "error",
					})
				end
			end
		end)
	end)

	function handle:Get()
		-- un botón no guarda valor; Get devuelve si está habilitado, que es
		-- el único estado que tiene. Contrato uniforme sin mentir.
		return enabled
	end
	function handle:SetEnabled(v: boolean)
		enabled = v
		Util.tween(lbl, { TextTransparency = v and 0 or 0.5 }, 0.16)
	end
	function handle:IsEnabled()
		return enabled
	end
	function handle:Destroy()
		card:Destroy()
	end

	table.insert(tab.elements, handle)
	local entry = registerPalette(tab, "Botón: " .. tostring(opts.Name), opts.Callback or function() end)
	handle._palette = entry
	return handle
end

------------------------------------------------------------------------
-- TOGGLE
------------------------------------------------------------------------

function Controls.toggle(tab, opts)
	opts = opts or {}
	local t = Theme.All()

	local card, st = Controls.card(tab, 46)
	local row, lbl = Controls.titleRow(card, opts.Name or "Toggle", 1)
	local _tip = attachTooltip(tab, row, opts)

	local state = tab.window.store:Create(tab.name, opts.Name or ("toggle" .. #tab.elements), opts.Default == true)

	local trackW, trackH = 38, 21
	local track = Util.new("Frame", {
		Name = "Track",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, 0, 0.5, 0),
		Size = UDim2.fromOffset(trackW, trackH),
		BackgroundColor3 = t.SurfaceActive,
		BorderSizePixel = 0,
	}, row)
	Util.corner(track, trackH / 2)
	local trackStroke = Util.stroke(track, t.Stroke, 1)

	-- un solo UDim2 para posición: sumar dos desplaza en Y fuera del track
	local knob = Util.new("Frame", {
		Name = "Knob",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 3, 0.5, 0),
		Size = UDim2.fromOffset(trackH - 6, trackH - 6),
		BackgroundColor3 = t.TextMuted,
		BorderSizePixel = 0,
		ZIndex = 2,
	}, track)
	Util.new("UICorner", { CornerRadius = UDim.new(1, 0) }, knob)

	local enabled = true
	local handle = { _name = opts.Name }

	local function paint(v, animate: boolean?)
		local targetPos = v and UDim2.new(1, -(trackH - 6) - 3, 0.5, 0) or UDim2.new(0, 3, 0.5, 0)
		local knobColor = v and t.Accent or t.TextMuted
		local trackColor = v and Util.darken(t.Accent, 0.55) or t.SurfaceActive

		if animate ~= false then
			Util.tween(knob, { Position = targetPos, BackgroundColor3 = knobColor }, 0.18)
			Util.tween(track, { BackgroundColor3 = trackColor }, 0.18)
			Util.tween(trackStroke, { Color = v and t.Accent or t.Stroke }, 0.18)
		else
			knob.Position = targetPos
			knob.BackgroundColor3 = knobColor
			track.BackgroundColor3 = trackColor
			trackStroke.Color = v and t.Accent or t.Stroke
		end
		Util.tween(lbl, { TextColor3 = enabled and t.Text or t.TextMuted }, 0.16)
	end

	paint(state:Get(), false)

	local hit = Util.new("TextButton", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Text = "",
		ZIndex = 3,
	}, row)

	card.MouseEnter:Connect(function()
		Util.tween(card, { BackgroundColor3 = Util.lighten(t.Surface, 0.04) }, 0.12)
	end)
	card.MouseLeave:Connect(function()
		Util.tween(card, { BackgroundColor3 = t.Surface }, 0.12)
	end)

	hit.Activated:Connect(function()
		if not enabled then
			return
		end
		local before = state:Get()
		local v = not before
		state:Set(v)
		paint(v)
		recordHistory(state, "Alternar: " .. tostring(opts.Name or "toggle"), before, v)
		if opts.Callback then
			local ok, err = pcall(opts.Callback, v)
			if not ok then
				warn("[NOVA] Callback de toggle falló:", err)
			end
		end
	end)

	-- si alguien mueve el estado desde fuera (config importado), la UI sigue
	local conn = state.OnChanged:Connect(function(v)
		paint(v)
	end)

	function handle:Set(v: boolean)
		state:Set(v)
	end
	function handle:Get()
		return state:Get()
	end
	function handle:SetEnabled(v: boolean)
		enabled = v
		paint(state:Get(), false)
	end
	function handle:IsEnabled()
		return enabled
	end
	function handle:OnChanged(fn)
		return state.OnChanged:Connect(fn)
	end
	function handle:Destroy()
		conn:Disconnect()
		if handle._palette then
			handle._palette.Unregister()
		end
		card:Destroy()
	end

	local entry = registerPalette(tab, "Alternar: " .. tostring(opts.Name), function()
		hit:Activate()
	end)
	handle._palette = entry

	registerPaint(tab, function(nt)
		t = nt
		paint(state:Get(), false)
		lbl.Font = nt.FontBody
	end)

	table.insert(tab.elements, handle)
	return handle
end

------------------------------------------------------------------------
-- SLIDER
------------------------------------------------------------------------

function Controls.slider(tab, opts)
	opts = opts or {}
	local t = Theme.All()

	-- acepta Min/Max sueltos (estilo NOVA) y Range = {min, max} (estilo Rayfield)
	local range = opts.Range
	local minV = opts.Min or (range and range[1]) or 0
	local maxV = opts.Max or (range and range[2]) or 100
	local step = opts.Step or opts.Increment or 1
	local decimals = opts.Decimals or (step < 1 and 2 or 0)

	local card, st = Controls.card(tab)
	card.Size = UDim2.new(1, 0, 0, 74)

	local row, lbl = Controls.titleRow(card, opts.Name or "Slider", 1)
	local _tip = attachTooltip(tab, row, opts)

	local valueLbl = Util.new("TextLabel", {
		BackgroundTransparency = 1,
		Font = t.FontHeading,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, 0, 0.5, 0),
		Size = UDim2.fromOffset(80, 16),
		Text = "",
		TextColor3 = t.Accent,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Right,
	}, row)

	local track = Util.new("Frame", {
		Name = "Track",
		Position = UDim2.fromOffset(14, 54),
		Size = UDim2.new(1, -28, 0, 4),
		BackgroundColor3 = t.SurfaceActive,
		BorderSizePixel = 0,
	}, card)
	Util.corner(track, 2)

	local fill = Util.new("Frame", {
		Name = "Fill",
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = t.Accent,
		BorderSizePixel = 0,
	}, track)
	Util.corner(fill, 2)

	local knob = Util.new("Frame", {
		Name = "Knob",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0, 0, 0.5, 0),
		Size = UDim2.fromOffset(13, 13),
		BackgroundColor3 = t.Text,
		BorderSizePixel = 0,
		ZIndex = 3,
	}, track)
	Util.new("UICorner", { CornerRadius = UDim.new(1, 0) }, knob)

	local state = tab.window.store:Create(tab.name, opts.Name or ("slider" .. #tab.elements), opts.Default or minV)

	local hit = Util.new("TextButton", {
		Size = UDim2.new(1, 0, 0, 26),
		Position = UDim2.new(0, 0, 0.5, 0),
		AnchorPoint = Vector2.new(0, 0.5),
		BackgroundTransparency = 1,
		Text = "",
		ZIndex = 4,
	}, track)

	local enabled = true
	local dragging = false
	local handle = { _name = opts.Name }

	local function paint(v, fire: boolean?)
		-- un valor importado puede caer fuera de [Min, Max]; sin clamp el knob
		-- se dibuja fuera de la barra
		v = Util.clamp(v, minV, maxV)
		local alpha = Util.invLerp(minV, maxV, v)
		fill.Size = UDim2.fromScale(alpha, 1)
		knob.Position = UDim2.new(alpha, 0, 0.5, 0)
		valueLbl.Text = Util.formatNumber(v, decimals) .. (opts.Suffix and (" " .. opts.Suffix) or "")
		if fire and opts.Callback then
			local ok, err = pcall(opts.Callback, v, dragging)
			if not ok then
				warn("[NOVA] Callback de slider falló:", err)
			end
		end
	end

	local function fromX(x: number)
		local absX = track.AbsolutePosition.X
		local width = track.AbsoluteSize.X
		if width <= 0 then
			return
		end
		local alpha = Util.clamp((x - absX) / width, 0, 1)
		local raw = minV + (maxV - minV) * alpha
		state:Set(Util.roundTo(raw, step))
	end

	paint(state:Get())

	hit.InputBegan:Connect(function(input)
		if not enabled then
			return
		end
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			dragging = true
			dragStart = state:Get()
			fromX(input.Position.X)
		end
	end)

	-- el arrastre continúa fuera del hitbox; se escucha global y se filtra
	local moveConn = game:GetService("UserInputService").InputChanged:Connect(function(input)
		if not dragging or not enabled then
			return
		end
		if
			input.UserInputType == Enum.UserInputType.MouseMovement
			or input.UserInputType == Enum.UserInputType.Touch
		then
			fromX(input.Position.X)
		end
	end)

	local dragStart = nil

	local endConn = game:GetService("UserInputService").InputEnded:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			-- una entrada de historial por arrastre, no una por frame
			if dragging and dragStart ~= nil and dragStart ~= state:Get() then
				recordHistory(state, "Ajustar: " .. tostring(opts.Name or "slider"), dragStart, state:Get())
			end
			dragging = false
			dragStart = nil
		end
	end)

	local conn = state.OnChanged:Connect(function(v)
		paint(v, true)
	end)

	function handle:Set(v: number)
		state:Set(Util.clamp(v, minV, maxV))
	end
	function handle:Get()
		return state:Get()
	end
	function handle:SetEnabled(v: boolean)
		enabled = v
		Util.tween(lbl, { TextTransparency = v and 0 or 0.5 }, 0.16)
	end
	function handle:IsEnabled()
		return enabled
	end
	function handle:OnChanged(fn)
		return state.OnChanged:Connect(fn)
	end
	function handle:Destroy()
		conn:Disconnect()
		moveConn:Disconnect()
		endConn:Disconnect()
		if handle._palette then
			handle._palette.Unregister()
		end
		card:Destroy()
	end

	registerPaint(tab, function(nt)
		t = nt
		valueLbl.TextColor3 = nt.Accent
		fill.BackgroundColor3 = nt.Accent
		knob.BackgroundColor3 = nt.Text
		track.BackgroundColor3 = nt.SurfaceActive
		paint(state:Get())
	end)

	local entry = registerPalette(tab, "Slider: " .. tostring(opts.Name), function()
		tab.window:Notify({
			title = opts.Name or "Slider",
			content = "valor actual: " .. tostring(state:Get()),
		})
	end)
	handle._palette = entry

	table.insert(tab.elements, handle)
	return handle
end

------------------------------------------------------------------------
-- KEYBIND
------------------------------------------------------------------------

function Controls.keybind(tab, opts)
	opts = opts or {}
	local t = Theme.All()
	local UserInputService = game:GetService("UserInputService")

	local card, st = Controls.card(tab, 46)
	local row, lbl = Controls.titleRow(card, opts.Name or "Keybind", 1)
	local _tip = attachTooltip(tab, row, opts)

	-- el atajo es estado: se persiste como Enum.KeyCode y se restaura del store
	-- (un EnumItem serializa como e:Enum.KeyCode.X y vuelve como EnumItem)
	local state = tab.window.store:Create(tab.name, opts.Name or ("keybind" .. #tab.elements), nil)
	local savedKey = state:Get()
	local current = (typeof(savedKey) == "EnumItem" and savedKey) or opts.Default or Enum.KeyCode.RightShift
	local listening = false
	local enabled = true
	local handle = { _name = opts.Name }

	local btn = Util.new("TextButton", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, 0, 0.5, 0),
		Size = UDim2.fromOffset(90, 26),
		BackgroundColor3 = t.SurfaceActive,
		BorderSizePixel = 0,
		Text = "",
		AutoButtonColor = false,
	}, row)
	Util.corner(btn, 7)
	local btnStroke = Util.stroke(btn, t.Stroke, 1)

	local keyLbl = Util.new("TextLabel", {
		BackgroundTransparency = 1,
		Font = t.FontHeading,
		Size = UDim2.fromScale(1, 1),
		Text = current.Name,
		TextColor3 = t.Text,
		TextSize = 11,
	}, btn)

	local function paint()
		keyLbl.Text = listening and "..." or current.Name
	end

	btn.Activated:Connect(function()
		if not enabled then
			return
		end
		listening = not listening
		Util.tween(btnStroke, { Color = listening and t.Accent or t.Stroke }, 0.14)
		paint()
	end)

	-- captura de la tecla: solo cuenta si se está escuchando
	local capture = UserInputService.InputBegan:Connect(function(input, processed)
		if not listening then
			return
		end
		if input.UserInputType == Enum.UserInputType.Keyboard then
			current = input.KeyCode
			state:Set(current)
			listening = false
			Util.tween(btnStroke, { Color = t.Stroke }, 0.14)
			paint()
			if opts.Callback then
				pcall(opts.Callback, current)
			end
		end
	end)

	-- disparo del atajo, fuera del modo escucha
	local trigger = UserInputService.InputBegan:Connect(function(input, processed)
		if processed or listening or not enabled then
			return
		end
		if input.KeyCode == current and opts.Pressed then
			pcall(opts.Pressed)
		end
	end)

	local release = UserInputService.InputEnded:Connect(function(input)
		if not listening and enabled and input.KeyCode == current and opts.Released then
			pcall(opts.Released)
		end
	end)

	function handle:Set(key: Enum.KeyCode)
		current = key
		state:Set(key)
		paint()
	end
	function handle:Get()
		return current
	end
	function handle:SetEnabled(v: boolean)
		enabled = v
	end
	function handle:IsEnabled()
		return enabled
	end
	function handle:Destroy()
		capture:Disconnect()
		trigger:Disconnect()
		release:Disconnect()
		if handle._palette then
			handle._palette.Unregister()
		end
		card:Destroy()
	end

	registerPaint(tab, function(nt)
		t = nt
		btn.BackgroundColor3 = nt.SurfaceActive
		keyLbl.TextColor3 = nt.Text
		btnStroke.Color = nt.Stroke
	end)

	local entry = registerPalette(tab, "Keybind: " .. tostring(opts.Name), function()
		btn:Activate()
	end)
	handle._palette = entry

	table.insert(tab.elements, handle)
	return handle
end

return Controls
end

-- =====================================================
-- Components.Inputs
-- =====================================================
__nova_modules["Components.Inputs"] = function()
--[[
	NovaUI.Components.Inputs — Dropdown, MultiDropdown, Textbox, ColorPicker.

	Dropdown y MultiDropdown comparten la mecánica de lista: se factoriza la
	fila de opción para que AddOption/RemoveOption no dupliquen código.
]]

local Util = __nova_require("Core.Util")
local Theme = __nova_require("Core.Theme")
local Palette = __nova_require("Core.CommandPalette")
local Controls = __nova_require("Components.Controls")
local Tooltip = __nova_require("Components.Tooltip")

local Inputs = {}

-- tooltip opt-in: solo si opts.Tooltip viene con texto
local function attachTooltip(tab, target, opts)
	if not opts or not opts.Tooltip or opts.Tooltip == "" then
		return nil
	end
	local tip = Tooltip.attach(target, opts.Tooltip)
	table.insert(tab.elements, {
		_tooltip = true,
		Destroy = function()
			tip:Destroy()
		end,
		Set = function() end,
		Get = function()
			return opts.Tooltip
		end,
		SetEnabled = function() end,
		IsEnabled = function()
			return true
		end,
	})
	return tip
end

local function registerPalette(tab, label, run)
	return Palette.Register({ label = label, hint = tab.name, run = run })
end

------------------------------------------------------------------------
-- fila de opción reutilizable
--
-- Devuelve un botón ya enganchado a hover y click, con etiqueta centrada a
-- la izquierda y un check opcional a la derecha (para multi).
------------------------------------------------------------------------

local function makeOptionRow(parent, text, order, onActivate, withCheck)
	local t = Theme.All()

	local row = Util.new("TextButton", {
		Name = "Opt_" .. tostring(text),
		Size = UDim2.new(1, 0, 0, 28),
		BackgroundColor3 = t.SurfaceActive,
		BackgroundTransparency = 0.35,
		BorderSizePixel = 0,
		Text = "",
		AutoButtonColor = false,
		LayoutOrder = order,
	}, parent)
	Util.corner(row, 6)

	local lbl = Util.new("TextLabel", {
		BackgroundTransparency = 1,
		Font = t.FontBody,
		Size = UDim2.new(1, withCheck and -34 or -20, 1, 0),
		Position = UDim2.fromOffset(10, 0),
		Text = tostring(text),
		TextColor3 = t.Text,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	}, row)

	local check
	if withCheck then
		check = Util.new("TextLabel", {
			BackgroundTransparency = 1,
			Font = t.FontHeading,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -10, 0.5, 0),
			Size = UDim2.fromOffset(16, 16),
			Text = "",
			TextColor3 = t.Accent,
			TextSize = 12,
		}, row)
	end

	row.MouseEnter:Connect(function()
		Util.tween(row, { BackgroundTransparency = 0 }, 0.1)
	end)
	row.MouseLeave:Connect(function()
		Util.tween(row, { BackgroundTransparency = 0.35 }, 0.1)
	end)
	row.Activated:Connect(onActivate)

	return row, lbl, check
end

-- abre/cierra una lista midiendo sus hijos reales en vez de adivinar
local function setExpanded(list, expanded, itemCount)
	local target = expanded and (itemCount * 32) or 0
	Util.tween(list, { Size = UDim2.new(1, 0, 0, target) }, 0.2)
end

------------------------------------------------------------------------
-- DROPDOWN
------------------------------------------------------------------------

function Inputs.dropdown(tab, opts)
	opts = opts or {}
	local t = Theme.All()

	local options = opts.Options or {}
	local selected = opts.Default or options[1]
	local enabled = true

	local card, st = Controls.card(tab)
	card.Size = UDim2.new(1, 0, 0, 46)

	local row, lbl = Controls.titleRow(card, opts.Name or "Dropdown", 1)
	local _tip = attachTooltip(tab, row, opts)

	local chevron = Util.new("TextLabel", {
		BackgroundTransparency = 1,
		Font = t.FontHeading,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, 0, 0.5, 0),
		Size = UDim2.fromOffset(16, 16),
		Text = "v",
		TextColor3 = t.TextMuted,
		TextSize = 11,
	}, row)

	local valueLbl = Util.new("TextLabel", {
		BackgroundTransparency = 1,
		Font = t.FontBody,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -20, 0.5, 0),
		Size = UDim2.fromOffset(140, 16),
		Text = selected and tostring(selected) or "—",
		TextColor3 = t.Accent,
		TextSize = 11,
		TextXAlignment = Enum.TextXAlignment.Right,
		TextTruncate = Enum.TextTruncate.AtEnd,
	}, row)

	local list = Util.new("Frame", {
		Name = "List",
		Position = UDim2.fromOffset(14, 46),
		Size = UDim2.new(1, -28, 0, 0),
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		LayoutOrder = 2,
	}, card)
	Util.new("UIListLayout", {
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 4),
	}, list)
	Util.new("UIPadding", { PaddingBottom = UDim.new(0, 6) }, list)

	local expanded = false
	local rows = {}

	-- el valor de un dropdown es parte del estado de la UI: se persiste como
	-- cualquier toggle/slider. Sin esto, SaveConfig lo ignora en silencio.
	local state = tab.window.store:Create(tab.name, opts.Name or ("dropdown" .. #tab.elements), selected)

	local handle = { _name = opts.Name }

	local function close()
		expanded = false
		setExpanded(list, false, #rows)
		Util.tween(chevron, { Rotation = 0 }, 0.16)
	end

	local function open()
		expanded = true
		setExpanded(list, true, #rows)
		Util.tween(chevron, { Rotation = 180 }, 0.16)
	end

	local function rebuild(optsList)
		for _, r in ipairs(rows) do
			r:Destroy()
		end
		table.clear(rows)
		options = optsList

		for i, opt in ipairs(options) do
			local r = makeOptionRow(list, opt, i, function()
				if not enabled then
					return
				end
				selected = opt
				state:Set(opt)
				valueLbl.Text = tostring(opt)
				close()
				if opts.Callback then
					pcall(opts.Callback, opt)
				end
			end, false)
			table.insert(rows, r)
		end

		if expanded then
			setExpanded(list, true, #rows)
		end
	end

	rebuild(options)

	local hit = Util.new("TextButton", {
		Size = UDim2.new(1, 0, 0, 46),
		BackgroundTransparency = 1,
		Text = "",
		ZIndex = 3,
	}, row)

	hit.Activated:Connect(function()
		if not enabled then
			return
		end
		if expanded then
			close()
		else
			open()
		end
	end)

	card.MouseEnter:Connect(function()
		Util.tween(card, { BackgroundColor3 = Util.lighten(t.Surface, 0.04) }, 0.12)
	end)
	card.MouseLeave:Connect(function()
		Util.tween(card, { BackgroundColor3 = t.Surface }, 0.12)
	end)

	function handle:Set(v)
		selected = v
		state:Set(v)
		valueLbl.Text = tostring(v)
	end
	function handle:Get()
		return selected
	end
	function handle:SetOptions(list2)
		rebuild(list2)
		-- si el valor guardado ya no existe en la lista nueva, cae al primero
		if selected ~= nil and not table.find(list2, selected) then
			selected = list2[1]
			state:Set(selected)
			valueLbl.Text = selected and tostring(selected) or "—"
		end
	end
	function handle:GetOptions()
		return Util.deepCopy(options)
	end
	function handle:SetEnabled(v: boolean)
		enabled = v
		if not v then
			close()
		end
		Util.tween(lbl, { TextTransparency = v and 0 or 0.5 }, 0.16)
	end
	function handle:IsEnabled()
		return enabled
	end
	function handle:Destroy()
		for _, r in ipairs(rows) do
			r:Destroy()
		end
		if handle._palette then
			handle._palette.Unregister()
		end
		card:Destroy()
	end

	handle._palette = registerPalette(tab, "Dropdown: " .. tostring(opts.Name), function()
		if expanded then
			close()
		else
			open()
		end
	end)

	tab.window:OnRepaint(function(nt)
		t = nt
		valueLbl.TextColor3 = nt.Accent
		chevron.TextColor3 = nt.TextMuted
		card.BackgroundColor3 = nt.Surface
		st.Color = nt.Stroke
	end)

	table.insert(tab.elements, handle)
	return handle
end

------------------------------------------------------------------------
-- MULTI DROPDOWN
------------------------------------------------------------------------

function Inputs.multiDropdown(tab, opts)
	opts = opts or {}
	local t = Theme.All()

	local options = opts.Options or {}
	local selected = {} -- set: [value] = true
	for _, v in ipairs(opts.Default or {}) do
		selected[v] = true
	end
	local enabled = true

	local card, st = Controls.card(tab)
	card.Size = UDim2.new(1, 0, 0, 46)

	local row, lbl = Controls.titleRow(card, opts.Name or "Multi", 1)
	local _tip = attachTooltip(tab, row, opts)

	local countLbl = Util.new("TextLabel", {
		BackgroundTransparency = 1,
		Font = t.FontBody,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -20, 0.5, 0),
		Size = UDim2.fromOffset(60, 16),
		Text = "0",
		TextColor3 = t.Accent,
		TextSize = 11,
		TextXAlignment = Enum.TextXAlignment.Right,
	}, row)

	local chevron = Util.new("TextLabel", {
		BackgroundTransparency = 1,
		Font = t.FontHeading,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, 0, 0.5, 0),
		Size = UDim2.fromOffset(16, 16),
		Text = "v",
		TextColor3 = t.TextMuted,
		TextSize = 11,
	}, row)

	local list = Util.new("Frame", {
		Name = "List",
		Position = UDim2.fromOffset(14, 46),
		Size = UDim2.new(1, -28, 0, 0),
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		LayoutOrder = 2,
	}, card)
	Util.new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 4) }, list)
	Util.new("UIPadding", { PaddingBottom = UDim.new(0, 6) }, list)

	local expanded = false
	local rows = {}
	local handle = { _name = opts.Name }

	local function selectedList(): { any }
		local out = {}
		for _, opt in ipairs(options) do
			if selected[opt] then
				table.insert(out, opt)
			end
		end
		return out
	end

	local function refreshCount()
		local n = 0
		for _ in pairs(selected) do
			n += 1
		end
		countLbl.Text = n .. " sel."
	end

	-- la selección múltiple vive en el store como tabla; se restaura abajo,
	-- después de que existan los checks para repintarlos.
	local state = tab.window.store:Create(tab.name, opts.Name or ("multi" .. #tab.elements), nil)
	local restored = state:Get()
	if type(restored) == "table" and #restored > 0 then
		table.clear(selected)
		for _, v in ipairs(restored) do
			selected[v] = true
		end
	end

	local function close()
		expanded = false
		setExpanded(list, false, #rows)
		Util.tween(chevron, { Rotation = 0 }, 0.16)
	end

	local function open()
		expanded = true
		setExpanded(list, true, #rows)
		Util.tween(chevron, { Rotation = 180 }, 0.16)
	end

	-- checks[valor] = TextLabel: Set() repinta por referencia, no buscando
	-- hijos por texto. Buscar "✓" en los hijos era frágil y lento.
	local checks = {}

	for i, opt in ipairs(options) do
		local r, textLbl, check = makeOptionRow(list, opt, i, function()
			if not enabled then
				return
			end
			if selected[opt] then
				selected[opt] = nil
				check.Text = ""
			else
				selected[opt] = true
				check.Text = "✓"
			end
			refreshCount()
			state:Set(selectedList())
			if opts.Callback then
				pcall(opts.Callback, selectedList())
			end
		end, true)

		check.Text = selected[opt] and "✓" or ""
		checks[opt] = check
		table.insert(rows, r)
	end
	refreshCount()

	local hit = Util.new("TextButton", {
		Size = UDim2.new(1, 0, 0, 46),
		BackgroundTransparency = 1,
		Text = "",
		ZIndex = 3,
	}, row)

	hit.Activated:Connect(function()
		if expanded then
			close()
		else
			open()
		end
	end)

	function handle:Get()
		return selectedList()
	end
	function handle:Set(list2)
		table.clear(selected)
		for _, v in ipairs(list2) do
			selected[v] = true
		end
		for opt, check in pairs(checks) do
			check.Text = selected[opt] and "✓" or ""
		end
		refreshCount()
		state:Set(selectedList())
	end
	function handle:SetEnabled(v: boolean)
		enabled = v
		if not v then
			close()
		end
	end
	function handle:IsEnabled()
		return enabled
	end
	function handle:Destroy()
		for _, r in ipairs(rows) do
			r:Destroy()
		end
		if handle._palette then
			handle._palette.Unregister()
		end
		card:Destroy()
	end

	handle._palette = registerPalette(tab, "Multi: " .. tostring(opts.Name), function()
		if expanded then
			close()
		else
			open()
		end
	end)

	tab.window:OnRepaint(function(nt)
		t = nt
		countLbl.TextColor3 = nt.Accent
		chevron.TextColor3 = nt.TextMuted
		card.BackgroundColor3 = nt.Surface
		st.Color = nt.Stroke
	end)

	table.insert(tab.elements, handle)
	return handle
end

------------------------------------------------------------------------
-- TEXTBOX
------------------------------------------------------------------------

function Inputs.textbox(tab, opts)
	opts = opts or {}
	local t = Theme.All()

	local state = tab.window.store:Create(tab.name, opts.Name or ("input" .. #tab.elements), opts.Default or "")
	local enabled = true

	local card, st = Controls.card(tab)
	card.Size = UDim2.new(1, 0, 0, 76)

	local row, lbl = Controls.titleRow(card, opts.Name or "Textbox", 1)
	local _tip = attachTooltip(tab, row, opts)

	local box = Util.new("TextBox", {
		Name = "Box",
		Size = UDim2.new(1, -28, 0, 30),
		Position = UDim2.fromOffset(14, 40),
		BackgroundColor3 = t.SurfaceActive,
		BorderSizePixel = 0,
		Font = t.FontBody,
		PlaceholderText = opts.Placeholder or "escribe...",
		PlaceholderColor3 = t.TextMuted,
		Text = tostring(state:Get()),
		TextColor3 = t.Text,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
		ClearTextOnFocus = false,
		ClipsDescendants = true,
	}, card)
	Util.corner(box, 7)
	local boxStroke = Util.stroke(box, t.Stroke, 1)
	Util.new("UIPadding", {
		PaddingLeft = UDim.new(0, 10),
		PaddingRight = UDim.new(0, 10),
	}, box)

	box.Focused:Connect(function()
		Util.tween(boxStroke, { Color = t.Accent }, 0.14)
	end)

	box.FocusLost:Connect(function(enterPressed)
		Util.tween(boxStroke, { Color = t.Stroke }, 0.14)
		if not enabled then
			return
		end

		-- validación: si opts.Validate devuelve false, se revierte al último válido
		local candidate = box.Text
		local valid = true
		if opts.Validate then
			valid = opts.Validate(candidate) and true or false
		end

		if not valid then
			box.Text = tostring(state:Get())
			tab.window:Notify({
				title = "Valor inválido",
				content = tostring(opts.Name) .. " rechazó la entrada",
				kind = "warning",
			})
			return
		end

		state:Set(candidate)
		if opts.Callback then
			pcall(opts.Callback, candidate, enterPressed)
		end
		if opts.ClearOnFocusLost then
			box.Text = ""
		end
	end)

	local handle = { _name = opts.Name }

	function handle:Get()
		return state:Get()
	end
	function handle:Set(v)
		box.Text = tostring(v)
		state:Set(tostring(v))
	end
	function handle:SetEnabled(v: boolean)
		enabled = v
		box.TextEditable = v
		box.BackgroundTransparency = v and 0 or 0.5
	end
	function handle:IsEnabled()
		return enabled
	end
	function handle:Destroy()
		if handle._palette then
			handle._palette.Unregister()
		end
		card:Destroy()
	end

	handle._palette = registerPalette(tab, "Input: " .. tostring(opts.Name), function()
		box:CaptureFocus()
	end)

	tab.window:OnRepaint(function(nt)
		t = nt
		box.BackgroundColor3 = nt.SurfaceActive
		box.TextColor3 = nt.Text
		box.PlaceholderColor3 = nt.TextMuted
		boxStroke.Color = nt.Stroke
		card.BackgroundColor3 = nt.Surface
	end)

	table.insert(tab.elements, handle)
	return handle
end

------------------------------------------------------------------------
-- COLOR PICKER
--
-- Sin imagen de rueda HSL: una rueda de color real por píxeles sería un
-- ImageLabel con asset externo. En su lugar, tres sliders RGB + preview y
-- una fila de swatches del tema. Es más rápido, más accesible y sin assets.
------------------------------------------------------------------------

function Inputs.colorPicker(tab, opts)
	opts = opts or {}
	local t = Theme.All()

	local state = tab.window.store:Create(
		tab.name,
		opts.Name or ("color" .. #tab.elements),
		opts.Default or Color3.fromRGB(124, 156, 255)
	)
	local enabled = true
	local expanded = false

	local card, st = Controls.card(tab)
	card.Size = UDim2.new(1, 0, 0, 46)

	local row, lbl = Controls.titleRow(card, opts.Name or "Color", 1)
	local _tip = attachTooltip(tab, row, opts)

	local swatch = Util.new("Frame", {
		Name = "Swatch",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, 0, 0.5, 0),
		Size = UDim2.fromOffset(28, 20),
		BackgroundColor3 = state:Get(),
		BorderSizePixel = 0,
	}, row)
	Util.corner(swatch, 5)
	Util.stroke(swatch, t.Stroke, 1)

	local panel = Util.new("Frame", {
		Name = "Panel",
		Position = UDim2.fromOffset(14, 46),
		Size = UDim2.new(1, -28, 0, 0),
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		LayoutOrder = 2,
	}, card)

	local handle = { _name = opts.Name }
	local rgbs = { R = 0, G = 0, B = 0 }

	local function applyColor(c: Color3, fire: boolean?)
		swatch.BackgroundColor3 = c
		state:Set(c)
		if fire and opts.Callback then
			pcall(opts.Callback, c)
		end
	end

	-- tres sliders RGB dentro del panel
	local sliders = {}
	local labels = { "R", "G", "B" }
	local channels = { "R", "G", "B" }

	local function buildPanel()
		local y = 0
		for i, ch in ipairs(channels) do
			local rowSlider = Util.new("Frame", {
				Name = "Slider_" .. ch,
				Size = UDim2.new(1, 0, 0, 30),
				Position = UDim2.fromOffset(0, y),
				BackgroundTransparency = 1,
			}, panel)
			y += 34

			local chLbl = Util.new("TextLabel", {
				BackgroundTransparency = 1,
				Font = t.FontHeading,
				Size = UDim2.fromOffset(14, 14),
				Position = UDim2.fromOffset(0, 8),
				Text = labels[i],
				TextColor3 = t.TextDim,
				TextSize = 11,
			}, rowSlider)

			local track = Util.new("Frame", {
				Position = UDim2.fromOffset(18, 14),
				Size = UDim2.new(1, -50, 0, 4),
				BackgroundColor3 = t.SurfaceActive,
				BorderSizePixel = 0,
			}, rowSlider)
			Util.corner(track, 2)

			local initial = (ch == "R" and state:Get().R or ch == "G" and state:Get().G or state:Get().B)
			local fill = Util.new("Frame", {
				Size = UDim2.fromScale(initial, 1),
				BackgroundColor3 = ch == "R" and Color3.fromRGB(232, 100, 108)
					or ch == "G" and Color3.fromRGB(94, 214, 146)
					or Color3.fromRGB(124, 156, 255),
				BorderSizePixel = 0,
			}, track)
			Util.corner(fill, 2)

			local valLbl = Util.new("TextLabel", {
				BackgroundTransparency = 1,
				Font = t.FontBody,
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, 0, 0.5, 0),
				Size = UDim2.fromOffset(28, 14),
				Text = tostring(math.floor(initial * 255)),
				TextColor3 = t.TextMuted,
				TextSize = 10,
				TextXAlignment = Enum.TextXAlignment.Right,
			}, rowSlider)

			local hit = Util.new("TextButton", {
				Size = UDim2.new(1, 0, 0, 20),
				Position = UDim2.new(0, 0, 0.5, 0),
				AnchorPoint = Vector2.new(0, 0.5),
				BackgroundTransparency = 1,
				Text = "",
			}, track)

			local dragging = false

			local function setFrom(x)
				local absX = track.AbsolutePosition.X
				local w = track.AbsoluteSize.X
				if w <= 0 then
					return
				end
				local alpha = Util.clamp((x - absX) / w, 0, 1)
				fill.Size = UDim2.fromScale(alpha, 1)
				valLbl.Text = tostring(math.floor(alpha * 255))
				rgbs[ch] = alpha
				applyColor(
					Color3.fromRGB(math.floor(rgbs.R * 255), math.floor(rgbs.G * 255), math.floor(rgbs.B * 255)),
					true
				)
			end

			hit.InputBegan:Connect(function(input)
				if
					input.UserInputType == Enum.UserInputType.MouseButton1
					or input.UserInputType == Enum.UserInputType.Touch
				then
					dragging = true
					setFrom(input.Position.X)
				end
			end)

			local moveC = game:GetService("UserInputService").InputChanged:Connect(function(input)
				if
					dragging
					and (
						input.UserInputType == Enum.UserInputType.MouseMovement
						or input.UserInputType == Enum.UserInputType.Touch
					)
				then
					setFrom(input.Position.X)
				end
			end)
			local endC = game:GetService("UserInputService").InputEnded:Connect(function(input)
				if
					input.UserInputType == Enum.UserInputType.MouseButton1
					or input.UserInputType == Enum.UserInputType.Touch
				then
					dragging = false
				end
			end)

			sliders[ch] = {
				destroy = function()
					moveC:Disconnect()
					endC:Disconnect()
				end,
			}
		end
	end

	rgbs.R = state:Get().R
	rgbs.G = state:Get().G
	rgbs.B = state:Get().B
	buildPanel()

	local function togglePanel()
		expanded = not expanded
		Util.tween(panel, { Size = UDim2.new(1, -28, 0, expanded and 108 or 0) }, 0.2)
	end

	local hit = Util.new("TextButton", {
		Size = UDim2.new(1, 0, 0, 46),
		BackgroundTransparency = 1,
		Text = "",
		ZIndex = 3,
	}, row)
	hit.Activated:Connect(function()
		if enabled then
			togglePanel()
		end
	end)

	function handle:Get()
		return state:Get()
	end
	function handle:Set(c: Color3)
		applyColor(c, true)
		rgbs.R, rgbs.G, rgbs.B = c.R, c.G, c.B
	end
	function handle:SetEnabled(v: boolean)
		enabled = v
	end
	function handle:IsEnabled()
		return enabled
	end
	function handle:Destroy()
		for _, s in pairs(sliders) do
			if s.destroy then
				s.destroy()
			end
		end
		if handle._palette then
			handle._palette.Unregister()
		end
		card:Destroy()
	end

	handle._palette = registerPalette(tab, "Color: " .. tostring(opts.Name), togglePanel)

	tab.window:OnRepaint(function(nt)
		t = nt
		card.BackgroundColor3 = nt.Surface
		st.Color = nt.Stroke
	end)

	table.insert(tab.elements, handle)
	return handle
end

return Inputs
end

-- =====================================================
-- Components.Display
-- =====================================================
__nova_modules["Components.Display"] = function()
--[[
	NovaUI.Components.Display — Section, Label, Paragraph, Divider,
	ProgressBar, Image, SearchBar, Tooltip.

	Son los componentes "pasivos": muestran, no capturan estado propio, salvo
	ProgressBar y SearchBar que sí lo tienen.
]]

local Util = __nova_require("Core.Util")
local Theme = __nova_require("Core.Theme")
local Palette = __nova_require("Core.CommandPalette")
local Controls = __nova_require("Components.Controls")
local Tooltip = __nova_require("Components.Tooltip")

local Display = {}

------------------------------------------------------------------------
-- SECTION
------------------------------------------------------------------------

function Display.section(tab, opts)
	if type(opts) == "string" then
		opts = { Name = opts }
	end
	opts = opts or {}

	local t = Theme.All()

	local frame = Util.new("Frame", {
		Name = "Section",
		Size = UDim2.new(1, 0, 0, 34),
		BackgroundTransparency = 1,
	}, tab.list)

	local lbl = Util.new("TextLabel", {
		BackgroundTransparency = 1,
		Font = t.FontHeading,
		Size = UDim2.new(1, 0, 1, 0),
		Position = UDim2.fromOffset(2, 0),
		Text = string.upper(opts.Name or "Section"),
		TextColor3 = t.TextMuted,
		TextSize = 10,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Bottom,
	}, frame)

	local pad = Util.new("UIPadding", { PaddingBottom = UDim.new(0, 6) }, frame)

	local handle = {}
	function handle:Set(name: string)
		lbl.Text = string.upper(name)
	end
	function handle:Get()
		return lbl.Text
	end
	function handle:SetEnabled()
		-- section es pasivo: no hay nada que deshabilitar
	end
	function handle:IsEnabled()
		return true
	end
	function handle:Destroy()
		frame:Destroy()
	end

	tab.window:OnRepaint(function(nt)
		t = nt
		lbl.Font = nt.FontHeading
		lbl.TextColor3 = nt.TextMuted
	end)

	table.insert(tab.elements, handle)
	return handle
end

------------------------------------------------------------------------
-- LABEL
------------------------------------------------------------------------

function Display.label(tab, opts)
	if type(opts) == "string" then
		opts = { Text = opts }
	end
	opts = opts or {}
	local t = Theme.All()

	local lbl = Util.new("TextLabel", {
		Name = "Label",
		BackgroundTransparency = 1,
		Font = t.FontBody,
		Size = UDim2.new(1, 0, 0, 22),
		Text = opts.Text or opts.Name or "",
		TextColor3 = opts.Color or t.Text,
		TextSize = opts.Size or 12,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, tab.list)

	local handle = {}
	function handle:Set(text: string)
		lbl.Text = text
	end
	function handle:SetEnabled()
		-- paragraph es pasivo: no hay nada que deshabilitar
	end
	function handle:IsEnabled()
		return true
	end
	function handle:SetEnabled()
		-- label es pasivo: no hay nada que deshabilitar
	end
	function handle:IsEnabled()
		return true
	end
	function handle:Get()
		return lbl.Text
	end
	function handle:Destroy()
		lbl:Destroy()
	end

	tab.window:OnRepaint(function(nt)
		t = nt
		if not opts.Color then
			lbl.TextColor3 = nt.Text
		end
		lbl.Font = nt.FontBody
	end)

	table.insert(tab.elements, handle)
	return handle
end

------------------------------------------------------------------------
-- PARAGRAPH
------------------------------------------------------------------------

function Display.paragraph(tab, opts)
	if type(opts) == "string" then
		opts = { Text = opts }
	end
	opts = opts or {}
	local t = Theme.All()

	local card, st = Controls.card(tab)
	card.Size = UDim2.new(1, 0, 0, 0)
	card.AutomaticSize = Enum.AutomaticSize.Y

	Util.new("UIPadding", {
		PaddingTop = UDim.new(0, 12),
		PaddingBottom = UDim.new(0, 12),
		PaddingLeft = UDim.new(0, 14),
		PaddingRight = UDim.new(0, 14),
	}, card)

	local lbl = Util.new("TextLabel", {
		BackgroundTransparency = 1,
		Font = t.FontBody,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Text = opts.Text or opts.Name or "",
		TextColor3 = t.TextDim,
		TextSize = 12,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
	}, card)

	local handle = {}
	function handle:Set(text: string)
		lbl.Text = text
	end
	function handle:Get()
		return lbl.Text
	end
	function handle:SetEnabled() end
	function handle:IsEnabled()
		return true
	end
	function handle:Destroy()
		card:Destroy()
	end

	tab.window:OnRepaint(function(nt)
		t = nt
		lbl.TextColor3 = nt.TextDim
		lbl.Font = nt.FontBody
		card.BackgroundColor3 = nt.Surface
		st.Color = nt.Stroke
	end)

	table.insert(tab.elements, handle)
	return handle
end

------------------------------------------------------------------------
-- DIVIDER
------------------------------------------------------------------------

function Display.divider(tab, opts)
	opts = opts or {}
	local t = Theme.All()
	local hasText = opts.Text ~= nil and opts.Text ~= ""

	local holder = Util.new("Frame", {
		Name = "Divider",
		Size = UDim2.new(1, 0, 0, hasText and 24 or 10),
		BackgroundTransparency = 1,
	}, tab.list)

	local line = Util.new("Frame", {
		Size = UDim2.new(1, 0, 0, 1),
		Position = UDim2.new(0, 0, 0.5, 0),
		BackgroundColor3 = t.Stroke,
		BorderSizePixel = 0,
	}, holder)

	local textLbl
	if hasText then
		-- el texto tapa la línea: un frame con el color de fondo detrás
		local chip = Util.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(0, 16),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundColor3 = t.Background,
			BorderSizePixel = 0,
		}, holder)
		Util.new("UIPadding", {
			PaddingLeft = UDim.new(0, 8),
			PaddingRight = UDim.new(0, 8),
		}, chip)

		textLbl = Util.new("TextLabel", {
			BackgroundTransparency = 1,
			Font = t.FontBody,
			Size = UDim2.fromOffset(0, 16),
			AutomaticSize = Enum.AutomaticSize.X,
			Text = opts.Text,
			TextColor3 = t.TextMuted,
			TextSize = 10,
		}, chip)
	end

	local handle = {}
	function handle:Set(text: string)
		if textLbl then
			textLbl.Text = text
		end
	end
	function handle:Get()
		return textLbl and textLbl.Text or ""
	end
	function handle:SetEnabled()
		-- divider es pasivo: no hay nada que deshabilitar
	end
	function handle:IsEnabled()
		return true
	end
	function handle:Destroy()
		holder:Destroy()
	end

	tab.window:OnRepaint(function(nt)
		t = nt
		line.BackgroundColor3 = nt.Stroke
		if textLbl then
			textLbl.TextColor3 = nt.TextMuted
		end
	end)

	table.insert(tab.elements, handle)
	return handle
end

------------------------------------------------------------------------
-- PROGRESS BAR
------------------------------------------------------------------------

function Display.progressBar(tab, opts)
	opts = opts or {}
	local t = Theme.All()

	local card, st = Controls.card(tab)
	card.Size = UDim2.new(1, 0, 0, 66)

	local row = Util.new("Frame", {
		Size = UDim2.new(1, -28, 0, 40),
		Position = UDim2.fromOffset(14, 0),
		BackgroundTransparency = 1,
	}, card)

	local lbl = Util.new("TextLabel", {
		BackgroundTransparency = 1,
		Font = t.FontBody,
		Size = UDim2.new(1, -60, 1, 0),
		Text = opts.Name or "Progress",
		TextColor3 = t.Text,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, row)

	local pct = Util.new("TextLabel", {
		BackgroundTransparency = 1,
		Font = t.FontHeading,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, 0, 0.5, 0),
		Size = UDim2.fromOffset(50, 16),
		Text = "0%",
		TextColor3 = t.Accent,
		TextSize = 11,
		TextXAlignment = Enum.TextXAlignment.Right,
	}, row)

	local track = Util.new("Frame", {
		Position = UDim2.fromOffset(14, 46),
		Size = UDim2.new(1, -28, 0, 5),
		BackgroundColor3 = t.SurfaceActive,
		BorderSizePixel = 0,
	}, card)
	Util.corner(track, 3)

	local fill = Util.new("Frame", {
		Name = "Fill",
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = t.Accent,
		BorderSizePixel = 0,
	}, track)
	Util.corner(fill, 3)

	local value = 0
	local handle = {}

	local function paint(v: number, animate: boolean?)
		value = Util.clamp(v, 0, 1)
		if animate ~= false then
			Util.tween(fill, { Size = UDim2.fromScale(value, 1) }, 0.28)
		else
			fill.Size = UDim2.fromScale(value, 1)
		end
		pct.Text = string.format("%d%%", math.floor(value * 100))
	end

	paint(0, false)

	function handle:Set(v: number)
		paint(v)
	end
	function handle:Get()
		return value
	end
	function handle:SetEnabled() end
	function handle:IsEnabled()
		return true
	end
	function handle:Destroy()
		card:Destroy()
	end

	tab.window:OnRepaint(function(nt)
		t = nt
		pct.TextColor3 = nt.Accent
		fill.BackgroundColor3 = nt.Accent
		track.BackgroundColor3 = nt.SurfaceActive
		card.BackgroundColor3 = nt.Surface
	end)

	table.insert(tab.elements, handle)
	return handle
end

------------------------------------------------------------------------
-- IMAGE
--

-- Con carga desde URL: se usa rbxthumb si viene un asset id numérico, y el
-- cliente decide. NOVA no depende de ningún asset propio.
------------------------------------------------------------------------

function Display.image(tab, opts)
	opts = opts or {}
	local t = Theme.All()

	local holder = Util.new("Frame", {
		Name = "ImageHolder",
		Size = UDim2.new(1, 0, 0, opts.Height or 120),
		BackgroundColor3 = t.Surface,
		BorderSizePixel = 0,
		ClipsDescendants = true,
	}, tab.list)
	Util.corner(holder, t.Radius)
	Util.stroke(holder, t.Stroke, 1)

	local img = Util.new("ImageLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Image = opts.Image or "",
		ScaleType = Enum.ScaleType.Crop,
	}, holder)

	local handle = {}
	function handle:Set(asset: string)
		img.Image = asset
	end
	function handle:Get()
		return img.Image
	end
	function handle:SetEnabled()
		-- image es pasivo: no hay nada que deshabilitar
	end
	function handle:IsEnabled()
		return true
	end
	function handle:Destroy()
		holder:Destroy()
	end

	tab.window:OnRepaint(function(nt)
		t = nt
		holder.BackgroundColor3 = nt.Surface
	end)

	table.insert(tab.elements, handle)
	return handle
end

------------------------------------------------------------------------
-- SEARCH BAR
--

-- Filtra un listado de nombres. No se conecta sola a la UI: expone
-- OnChanged y el llamador decide qué hacer con el filtro.
------------------------------------------------------------------------

function Display.searchBar(tab, opts)
	opts = opts or {}
	local t = Theme.All()

	local holder = Util.new("Frame", {
		Name = "SearchBar",
		Size = UDim2.new(1, 0, 0, 36),
		BackgroundColor3 = t.Surface,
		BorderSizePixel = 0,
	}, tab.list)
	Util.corner(holder, t.Radius)
	local st = Util.stroke(holder, t.Stroke, 1)

	local icon = Util.new("TextLabel", {
		BackgroundTransparency = 1,
		Font = t.FontHeading,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 12, 0.5, 0),
		Size = UDim2.fromOffset(16, 16),
		Text = "/",
		TextColor3 = t.TextMuted,
		TextSize = 13,
	}, holder)

	local box = Util.new("TextBox", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -40, 1, 0),
		Position = UDim2.fromOffset(32, 0),
		Font = t.FontBody,
		PlaceholderText = opts.Placeholder or "buscar...",
		PlaceholderColor3 = t.TextMuted,
		Text = "",
		TextColor3 = t.Text,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
		ClearTextOnFocus = false,
	}, holder)

	local debounce = opts.Debounce or 0.18
	local lastFire = 0

	local handle = {
		OnChanged = __nova_require("Core.Signal").new(),
		_connections = {},
	}

	box:GetPropertyChangedSignal("Text"):Connect(function()
		local now = os.clock()
		if now - lastFire < debounce then
			return
		end
		lastFire = now
		handle.OnChanged:Fire(box.Text)
	end)

	local enabled = true

	box.Focused:Connect(function()
		if enabled then
			Util.tween(st, { Color = t.Accent }, 0.14)
		end
	end)
	box.FocusLost:Connect(function()
		Util.tween(st, { Color = t.Stroke }, 0.14)
	end)

	function handle:SetEnabled(v: boolean)
		enabled = v
		box.TextEditable = v
		box.TextColor3 = v and t.Text or t.TextMuted
		box.PlaceholderText = v and (opts.Placeholder or "buscar...") or "deshabilitado"
		Util.tween(st, { Color = v and t.Stroke or t.StrokeFocus }, 0.14)
	end
	function handle:IsEnabled()
		return enabled
	end
	function handle:Get()
		return box.Text
	end
	function handle:Set(v: string)
		box.Text = v
	end
	function handle:Clear()
		box.Text = ""
		handle.OnChanged:Fire("")
	end
	function handle:Destroy()
		handle.OnChanged:DisconnectAll()
		holder:Destroy()
	end

	tab.window:OnRepaint(function(nt)
		t = nt
		holder.BackgroundColor3 = nt.Surface
		box.TextColor3 = nt.Text
		box.PlaceholderColor3 = nt.TextMuted
		icon.TextColor3 = nt.TextMuted
	end)

	table.insert(tab.elements, handle)
	return handle
end

------------------------------------------------------------------------
-- TOOLTIP
--

-- Se cuelga de cualquier GuiObject. Aparece a 0.4s de hover y sigue al mouse.
------------------------------------------------------------------------

------------------------------------------------------------------------
-- TABS anidados (pestañas dentro de una pestaña)
--

-- No es un Tab completo de la ventana: es un segmentado que cambia de panel.
-- Sin arrastre, sin sidebar; es para agrupar secciones dentro de un tab.
------------------------------------------------------------------------

function Display.nestedTabs(tab, opts)
	opts = opts or {}
	local t = Theme.All()

	local items = opts.Items or {}
	if #items == 0 then
		return nil
	end

	local holder = Util.new("Frame", {
		Name = "SegmentedTabs",
		Size = UDim2.new(1, 0, 0, 34),
		BackgroundColor3 = t.Surface,
		BorderSizePixel = 0,
	}, tab.list)
	Util.corner(holder, t.Radius)
	local st = Util.stroke(holder, t.Stroke, 1)

	local row = Util.new("Frame", {
		Size = UDim2.new(1, -8, 1, -8),
		Position = UDim2.fromOffset(4, 4),
		BackgroundTransparency = 1,
	}, holder)
	Util.new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 4),
	}, row)

	local buttons = {}
	local currentIndex = 1
	local enabled = true
	local handle = { OnChanged = __nova_require("Core.Signal").new() }

	local function select(i)
		currentIndex = i
		for idx, b in ipairs(buttons) do
			local on = idx == i
			Util.tween(b.frame, { BackgroundTransparency = on and 0 or 1 }, 0.16)
			Util.tween(b.label, { TextColor3 = on and t.Text or t.TextDim }, 0.16)
		end
		handle.OnChanged:Fire(items[i])
	end

	for i, item in ipairs(items) do
		local name = type(item) == "table" and (item.Name or item[1]) or tostring(item)

		local b = Util.new("TextButton", {
			Size = UDim2.fromOffset(0, 26),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundColor3 = t.SurfaceActive,
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Text = "",
			AutoButtonColor = false,
			LayoutOrder = i,
		}, row)
		Util.corner(b, 6)
		Util.new("UIPadding", {
			PaddingLeft = UDim.new(0, 12),
			PaddingRight = UDim.new(0, 12),
		}, b)

		local lbl = Util.new("TextLabel", {
			BackgroundTransparency = 1,
			Font = t.FontBody,
			Size = UDim2.fromOffset(0, 26),
			AutomaticSize = Enum.AutomaticSize.X,
			Text = name,
			TextColor3 = t.TextDim,
			TextSize = 11,
		}, b)

		b.Activated:Connect(function()
			if enabled then
				select(i)
			end
		end)

		buttons[i] = { frame = b, label = lbl }
	end

	select(opts.Default or 1)

	function handle:SetEnabled(v: boolean)
		enabled = v
		for _, b in ipairs(buttons) do
			b.frame.Active = v
		end
		holder.BackgroundTransparency = v and 0 or 0.5
	end
	function handle:IsEnabled()
		return enabled
	end
	function handle:Get()
		return items[currentIndex]
	end
	function handle:Set(i: number)
		select(i)
	end
	function handle:Destroy()
		handle.OnChanged:DisconnectAll()
		holder:Destroy()
	end

	tab.window:OnRepaint(function(nt)
		t = nt
		holder.BackgroundColor3 = nt.Surface
		st.Color = nt.Stroke
	end)

	table.insert(tab.elements, handle)
	return handle
end

-- compatibilidad: Display.tooltip sigue existiendo, pero implementado en su
-- propio archivo para no cerrar un ciclo Controls <-> Display.
Display.tooltip = Tooltip.attach

return Display
end

-- =====================================================
-- Components
-- =====================================================
__nova_modules["Components"] = function()
--[[
	NovaUI.Components — fachada única de la librería de componentes.

	La ventana no conoce a Controls ni a Inputs; pide por nombre a esta tabla.
	Agregar un componente es agregar una entrada acá y su implementación en
	el archivo de la familia correcta.
]]

local Controls = __nova_require("Components.Controls")
local Inputs = __nova_require("Components.Inputs")
local Display = __nova_require("Components.Display")
local Tooltip = __nova_require("Components.Tooltip")

local Components = {}

-- controles interactivos
Components.button = Controls.button
Components.toggle = Controls.toggle
Components.slider = Controls.slider
Components.keybind = Controls.keybind

-- inputs
Components.dropdown = Inputs.dropdown
Components.multiDropdown = Inputs.multiDropdown
Components.textbox = Inputs.textbox
Components.colorPicker = Inputs.colorPicker

-- display
Components.section = Display.section
Components.label = Display.label
Components.paragraph = Display.paragraph
Components.divider = Display.divider
Components.progressBar = Display.progressBar
Components.image = Display.image
Components.searchBar = Display.searchBar
Components.tooltip = Tooltip.attach
Components.tabs = Display.nestedTabs

return Components
end

-- =====================================================
-- Window
-- =====================================================
__nova_modules["Window"] = function()
--[[
	NovaUI.Window — gestor de ventanas.

	Responsabilidades:
	  - construir el chrome (topbar, sidebar, contenido)
	  - arrastrar, minimizar, maximizar, cerrar
	  - pestañas con transición
	  - responsive: escala según viewport, colapsa sidebar en pantallas chicas
	  - repintar todo cuando cambia el tema
	  - destruir sin fugas

	No sabe qué es un toggle. Los tabs le piden crear elementos y se los pasa
	al Component Manager.
]]

local UserInputService = game:GetService("UserInputService")

local Util = __nova_require("Core.Util")
local Theme = __nova_require("Core.Theme")
local Anim = __nova_require("Core.Animation")
local Input = __nova_require("Core.Input")
local Notify = __nova_require("Core.Notify")
local State = __nova_require("Core.State")
local Config = __nova_require("Core.Config")
local Palette = __nova_require("Core.CommandPalette")
local Plugins = __nova_require("Core.Plugins")
local History = __nova_require("Core.History")
local Components = __nova_require("Components")

local Window = {}
Window.__index = Window

local Tab = {}
Tab.__index = Tab

------------------------------------------------------------------------
-- registro de ventanas abiertas: el core las enumera para temas y config
------------------------------------------------------------------------

Window.open = {}

------------------------------------------------------------------------
-- utilidades de pintado
------------------------------------------------------------------------

-- Cada elemento pinta desde tokens. El registro se guarda para el repintado
-- de tema: no se vuelve a construir nada.
local function paintRegistry(win)
	return {
		chrome = {},
		components = {},
	}
end

------------------------------------------------------------------------

function Window.new(nova, config)
	config = config or {}
	local t = Theme.All()

	local self = setmetatable({}, Window)

	self._nova = nova
	self._config = config
	self.title = config.Title or config.name or "NOVA"
	self.subtitle = config.Subtitle or config.subtitle
	self.resizable = config.Resizable ~= false
	self.draggable = config.Draggable ~= false
	self.store = State.Store.new()
	self.tabs = {}
	self.current = nil
	self._painters = {}
	self._connections = {}
	self._destroyed = false
	self._minimized = false
	self._maximized = false

	if config.Theme and Theme.Themes[config.Theme] then
		Theme.Use(config.Theme)
		t = Theme.All()
	end

	local playerGui = game:GetService("Players").LocalPlayer:WaitForChild("PlayerGui")

	local gui = Util.new("ScreenGui", {
		Name = "Nova_" .. self.title,
		IgnoreGuiInset = true,
		ResetOnSpawn = false,
		DisplayOrder = 150,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, playerGui)
	self.gui = gui

	Notify.Init(gui)
	Palette.Init(gui)

	-- sin esto, cambiar de tema repinta el tema pero no la UI: Repaint existía
	-- y nadie lo llamaba. Una ventana = un listener, cortado en Destroy.
	table.insert(
		self._connections,
		Theme.OnChanged:Connect(function()
			self:Repaint()
		end)
	)

	local requested = config.Size or UDim2.fromOffset(850, 560)
	local vp = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720)
	local width = math.min(requested.X.Offset > 0 and requested.X.Offset or 850, vp.X - 48)
	local height = math.min(requested.Y.Offset > 0 and requested.Y.Offset or 560, vp.Y - 48)

	self.baseSize = Vector2.new(width, height)

	local root = Util.new("Frame", {
		Name = "Root",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(width, height),
		BackgroundColor3 = t.Background,
		BorderSizePixel = 0,
		ClipsDescendants = true,
	}, gui)
	Util.corner(root, t.Radius + 2)
	self.root = root
	self.rootStroke = Util.stroke(root, t.Stroke, 1)

	-- profundidad: marco negro desplazado detrás, no una imagen
	local shadow = Util.new("Frame", {
		Name = "Shadow",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, 12, 1, 12),
		BackgroundColor3 = t.Shadow,
		BackgroundTransparency = 0.6,
		BorderSizePixel = 0,
		ZIndex = -1,
	}, gui)
	Util.corner(shadow, t.Radius + 4)
	self.shadow = shadow

	-- toque de vidrio: capa de tinte translúcido en la parte superior
	local glass = Util.new("Frame", {
		Name = "Glass",
		Size = UDim2.new(1, 0, 0, 92),
		BackgroundColor3 = t.Glass,
		BackgroundTransparency = 1 - t.GlassAlpha,
		BorderSizePixel = 0,
		ZIndex = 1,
	}, root)
	Util.corner(glass, t.Radius + 2)
	Util.gradient(glass, {
		Rotation = 90,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(1, 1),
		}),
	})
	self.glass = glass

	-- topbar
	local topbar = Util.new("Frame", {
		Name = "Topbar",
		Size = UDim2.new(1, 0, 0, 54),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ZIndex = 2,
	}, root)
	self.topbar = topbar

	local titleLbl = Util.new("TextLabel", {
		Name = "Title",
		BackgroundTransparency = 1,
		Font = t.FontHeading,
		Position = UDim2.fromOffset(20, self.subtitle and 12 or 18),
		Size = UDim2.fromOffset(0, 18),
		AutomaticSize = Enum.AutomaticSize.X,
		Text = self.title,
		TextColor3 = t.Text,
		TextSize = 15,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 3,
	}, topbar)
	self.titleLbl = titleLbl

	local subLbl
	if self.subtitle then
		subLbl = Util.new("TextLabel", {
			Name = "Subtitle",
			BackgroundTransparency = 1,
			Font = t.FontBody,
			Position = UDim2.fromOffset(20, 30),
			Size = UDim2.fromOffset(0, 12),
			AutomaticSize = Enum.AutomaticSize.X,
			Text = self.subtitle,
			TextColor3 = t.TextMuted,
			TextSize = 10,
			TextXAlignment = Enum.TextXAlignment.Left,
			ZIndex = 3,
		}, topbar)
	end
	self.subLbl = subLbl

	-- botones dibujados con geometría: sin sprites, sin rbxassetid
	local function windowButton(name, xOffset, glyph, onClick)
		local btn = Util.new("TextButton", {
			Name = name,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, xOffset, 0.5, 0),
			Size = UDim2.fromOffset(26, 26),
			BackgroundColor3 = t.Surface,
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Text = "",
			AutoButtonColor = false,
			ZIndex = 3,
		}, topbar)
		Util.corner(btn, 7)

		local lbl = Util.new("TextLabel", {
			BackgroundTransparency = 1,
			Font = t.FontHeading,
			Size = UDim2.fromScale(1, 1),
			Text = glyph,
			TextColor3 = t.TextDim,
			TextSize = 13,
		}, btn)

		btn.MouseEnter:Connect(function()
			Util.tween(btn, { BackgroundTransparency = 0 }, 0.12)
			Util.tween(lbl, { TextColor3 = t.Text }, 0.12)
		end)
		btn.MouseLeave:Connect(function()
			Util.tween(btn, { BackgroundTransparency = 1 }, 0.12)
			Util.tween(lbl, { TextColor3 = t.TextDim }, 0.12)
		end)
		btn.Activated:Connect(onClick)

		return btn
	end

	self.btnClose = windowButton("Close", -14, "×", function()
		self:Destroy()
	end)
	self.btnMin = windowButton("Minimize", -46, "–", function()
		self:Minimize()
	end)
	self.btnMax = windowButton("Maximize", -78, "□", function()
		self:Maximize()
	end)

	-- contenido: sidebar + área de páginas
	local body = Util.new("Frame", {
		Name = "Body",
		Position = UDim2.fromOffset(0, 54),
		Size = UDim2.new(1, 0, 1, -54),
		BackgroundTransparency = 1,
		ZIndex = 2,
	}, root)
	self.body = body

	local sidebar = Util.new("Frame", {
		Name = "Sidebar",
		Size = UDim2.fromOffset(168, 1),
		BackgroundColor3 = t.Sidebar,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
	}, body)
	self.sidebar = sidebar

	local sidebarLine = Util.new("Frame", {
		Name = "Divider",
		Size = UDim2.new(0, 1, 1, 0),
		Position = UDim2.new(1, -1, 0, 0),
		BackgroundColor3 = t.Stroke,
		BorderSizePixel = 0,
	}, sidebar)
	self.sidebarLine = sidebarLine

	local sidebarList = Util.new("UIListLayout", {
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 4),
	}, sidebar)
	self.sidebarList = sidebarList

	Util.new("UIPadding", {
		PaddingTop = UDim.new(0, 10),
		PaddingLeft = UDim.new(0, 10),
		PaddingRight = UDim.new(0, 10),
	}, sidebar)

	-- pie de sidebar con el contador de acciones del palette
	local footer = Util.new("Frame", {
		Name = "Footer",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 10, 1, -10),
		Size = UDim2.new(1, -20, 0, 26),
		BackgroundColor3 = t.Surface,
		BackgroundTransparency = 0.4,
		BorderSizePixel = 0,
	}, sidebar)
	Util.corner(footer, 7)
	self.footer = footer

	local footerLbl = Util.new("TextLabel", {
		BackgroundTransparency = 1,
		Font = t.FontBody,
		Size = UDim2.fromScale(1, 1),
		Text = "ctrl + k",
		TextColor3 = t.TextMuted,
		TextSize = 10,
	}, footer)
	self.footerLbl = footerLbl

	local content = Util.new("Frame", {
		Name = "Content",
		Position = UDim2.fromOffset(169, 0),
		Size = UDim2.new(1, -169, 1, 0),
		BackgroundTransparency = 1,
	}, body)
	self.content = content

	-- esquinas de resize, invisibles, 14px
	self._resizeHandles = {}
	if self.resizable then
		local corners = { "BottomRight", "BottomLeft", "TopRight", "TopLeft" }
		for _, c in ipairs(corners) do
			local hx = (c:find("Right")) and UDim2.new(1, -7, 0, 0) or UDim2.fromOffset(-7, 0)
			local hy = (c:find("Bottom")) and UDim2.new(0, 0, 1, -7) or UDim2.fromOffset(0, -7)
			local h = Util.new("TextButton", {
				Name = "Resize_" .. c,
				Size = UDim2.fromOffset(14, 14),
				Position = UDim2.new(
					(c:find("Right")) and 1 or 0,
					(c:find("Right")) and -14 or 0,
					(c:find("Bottom")) and 1 or 0,
					(c:find("Bottom")) and -14 or 0
				),
				BackgroundTransparency = 1,
				Text = "",
				ZIndex = 5,
			}, root)

			local handle = Input.Resize(h, root, c, function(size: Vector2)
				self:SetSize(Vector2.new(math.floor(size.X), math.floor(size.Y)))
			end)
			table.insert(self._resizeHandles, handle)
		end
	end

	-- drag por la topbar
	if self.draggable then
		self._drag = Input.Drag(topbar, root)
	end

	-- responsive
	self._viewportConn = workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
		self:ApplyResponsive()
	end)
	self:ApplyResponsive()

	-- atajos
	self._binds = {
		Input.Bind(Enum.KeyCode.RightShift, function()
			self:Toggle()
		end),
	}

	-- entrada
	Anim.Play(root, Anim.Preset.WindowOpen)
	table.insert(Window.open, self)

	Config.Attach(self.store)

	return self
end

------------------------------------------------------------------------
-- geometría
------------------------------------------------------------------------

function Window:SetSize(size: Vector2)
	self.baseSize = size
	self.root.Size = UDim2.fromOffset(size.X, size.Y)
	self.shadow.Size = UDim2.new(1, 12, 1, 12)
end

function Window:ApplyResponsive()
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	local vp = cam.ViewportSize
	local maxW = math.max(320, vp.X - 40)
	local maxH = math.max(240, vp.Y - 40)

	local w = math.min(self.baseSize.X, maxW)
	local h = math.min(self.baseSize.Y, maxH)

	self.root.Size = UDim2.fromOffset(w, h)
	self.shadow.Size = UDim2.new(1, 12, 1, 12)

	-- el rail colapsa por ancho de viewport, o si el usuario forzó modo
	-- compacto desde Preferencias. El forzado manda.
	local compact = self._compactForced == true or (self._compactForced ~= false and w < 640)
	self._compact = compact
	local sidebarW = compact and 62 or 168
	self.sidebar.Size = UDim2.fromOffset(sidebarW, 1)
	self.content.Position = UDim2.fromOffset(sidebarW + 1, 0)
	self.content.Size = UDim2.new(1, -(sidebarW + 1), 1, 0)

	for _, tab in ipairs(self.tabs) do
		if tab.button then
			local lbl = tab.button:FindFirstChildOfClass("TextLabel")
			if lbl then
				lbl.Text = compact and tab.name:sub(1, 1):upper() or tab.name
			end
		end
	end
end

function Window:Minimize()
	self._minimized = not self._minimized
	local targetH = self._minimized and 54 or math.min(self.baseSize.Y, (workspace.CurrentCamera.ViewportSize.Y - 40))
	Util.tween(self.root, { Size = UDim2.fromOffset(self.root.AbsoluteSize.X, targetH) }, 0.26)
	Util.tween(self.body, { BackgroundTransparency = 1 }, 0.2)
	self.body.Visible = not self._minimized
end

function Window:Maximize()
	self._maximized = not self._maximized
	if self._maximized then
		self._preMax = self.baseSize
		local vp = workspace.CurrentCamera.ViewportSize
		Util.tween(self.root, { Size = UDim2.fromOffset(vp.X - 24, vp.Y - 24) }, 0.26)
		self.root.Position = UDim2.fromScale(0.5, 0.5)
	elseif self._preMax then
		self:SetSize(self._preMax)
	end
end

function Window:Toggle()
	if self._destroyed then
		return
	end
	self.root.Visible = not self.root.Visible
	if self.root.Visible then
		Anim.Play(self.root, Anim.Preset.WindowOpen)
	end
end

function Window:Show()
	self.root.Visible = true
end

------------------------------------------------------------------------
-- tema en runtime
------------------------------------------------------------------------

function Window:Repaint()
	local t = Theme.All()
	local d = self._destroyed
	if d then
		return
	end

	self.root.BackgroundColor3 = t.Background
	self.rootStroke.Color = t.Stroke
	self.shadow.BackgroundColor3 = t.Shadow
	self.glass.BackgroundColor3 = t.Glass
	self.glass.BackgroundTransparency = 1 - t.GlassAlpha
	self.topbar.BackgroundTransparency = 1
	self.sidebar.BackgroundColor3 = t.Sidebar
	self.sidebarLine.BackgroundColor3 = t.Stroke
	self.titleLbl.Font = t.FontHeading
	self.titleLbl.TextColor3 = t.Text
	if self.subLbl then
		self.subLbl.Font = t.FontBody
		self.subLbl.TextColor3 = t.TextMuted
	end
	self.footer.BackgroundColor3 = t.Surface
	self.footerLbl.Font = t.FontBody
	self.footerLbl.TextColor3 = t.TextMuted

	for _, tab in ipairs(self.tabs) do
		if tab.button then
			tab.button.BackgroundColor3 = (tab == self.current) and t.SurfaceActive or t.Surface
		end
	end

	-- componentes registrados se repintan por su propio painter
	for _, paint in ipairs(self._painters) do
		local ok, err = pcall(paint, t)
		if not ok then
			warn("[NOVA] error repintando:", err)
		end
	end
end

function Window:OnRepaint(fn: (table) -> ())
	table.insert(self._painters, fn)
end

------------------------------------------------------------------------
-- tabs
------------------------------------------------------------------------

function Window:CreateTab(opts)
	if type(opts) == "string" then
		opts = { Name = opts }
	end
	opts = opts or {}

	local tab = setmetatable({}, Tab)
	tab.window = self
	tab.name = opts.Name or opts.name or "Tab"
	tab.icon = opts.Icon
	tab.elements = {}
	tab._painters = {}

	local t = Theme.All()

	local page = Util.new("Frame", {
		Name = "Page_" .. tab.name,
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Visible = false,
	}, self.content)
	tab.page = page

	local scroll = Util.new("ScrollingFrame", {
		Name = "Scroll",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		CanvasSize = UDim2.fromOffset(0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 3,
		ScrollBarImageColor3 = t.Stroke,
		ScrollingDirection = Enum.ScrollingDirection.Y,
	}, page)
	tab.scroll = scroll

	Util.new("UIPadding", {
		PaddingTop = UDim.new(0, 16),
		PaddingBottom = UDim.new(0, 16),
		PaddingLeft = UDim.new(0, 18),
		PaddingRight = UDim.new(0, 18),
	}, scroll)

	Util.new("UIListLayout", {
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, t.Spacing),
	}, scroll)
	tab.list = scroll

	local btn = Util.new("TextButton", {
		Name = "Tab_" .. tab.name,
		Size = UDim2.new(1, 0, 0, 34),
		BackgroundColor3 = t.Surface,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Text = "",
		AutoButtonColor = false,
		LayoutOrder = #self.tabs + 1,
	}, self.sidebar)
	Util.corner(btn, 8)
	tab.button = btn

	local lbl = Util.new("TextLabel", {
		BackgroundTransparency = 1,
		Font = t.FontBody,
		Size = UDim2.new(1, -20, 1, 0),
		Position = UDim2.fromOffset(12, 0),
		Text = tab.name,
		TextColor3 = t.TextDim,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, btn)
	tab.label = lbl

	btn.MouseEnter:Connect(function()
		if self.current ~= tab then
			Util.tween(btn, { BackgroundTransparency = 0.5 }, 0.14)
		end
	end)
	btn.MouseLeave:Connect(function()
		if self.current ~= tab then
			Util.tween(btn, { BackgroundTransparency = 1 }, 0.14)
		end
	end)
	btn.Activated:Connect(function()
		self:SelectTab(tab)
	end)

	table.insert(self.tabs, tab)
	if #self.tabs == 1 then
		self:SelectTab(tab)
	end

	-- índice para el palette
	tab._paletteEntry = Palette.Register({
		label = tab.name,
		hint = "pestaña",
		run = function()
			self:SelectTab(tab)
		end,
	})

	return tab
end

function Window:SelectTab(tab)
	if self.current == tab or self._destroyed then
		return
	end
	local t = Theme.All()
	local old = self.current

	self.current = tab

	if old then
		Util.tween(old.button, { BackgroundTransparency = 1 }, 0.16)
		Util.tween(old.label, { TextColor3 = t.TextDim }, 0.16)
	end

	Util.tween(tab.button, { BackgroundTransparency = 0 }, 0.18)
	Util.tween(tab.label, { TextColor3 = t.Text }, 0.18)

	Anim.TabTransition(old and old.page, tab.page, 1)
	self._nova.Events.TabChanged:Fire(tab.name, old and old.name)
end

------------------------------------------------------------------------
-- notificaciones
------------------------------------------------------------------------

function Window:Notify(opts)
	Notify.Push(opts)
end

------------------------------------------------------------------------
-- config
------------------------------------------------------------------------

function Window:SaveConfig(): string?
	return Config.Save()
end

function Window:LoadConfig(str: string)
	return Config.Load(str)
end

------------------------------------------------------------------------
-- destrucción
------------------------------------------------------------------------

function Window:Destroy()
	if self._destroyed then
		return
	end
	self._destroyed = true

	-- primero los hijos: cada elemento desconecta lo suyo
	for _, tab in ipairs(self.tabs) do
		for _, el in ipairs(tab.elements) do
			if el.Destroy then
				pcall(el.Destroy, el)
			end
		end
		if tab._paletteEntry then
			tab._paletteEntry.Unregister()
		end
	end
	self.tabs = {}
	table.clear(self._painters)

	-- suscripciones de vida de la ventana (tema, viewport, etc.)
	for _, c in ipairs(self._connections) do
		c:Disconnect()
	end
	table.clear(self._connections)

	for _, bind in ipairs(self._binds) do
		bind.Disconnect()
	end
	if self._drag then
		self._drag.Disconnect()
	end
	for _, h in ipairs(self._resizeHandles) do
		h.Disconnect()
	end
	if self._viewportConn then
		self._viewportConn:Disconnect()
	end

	self.store:Destroy()

	Anim.Play(self.root, Anim.Preset.WindowClose, { BackgroundTransparency = 1 })
	task.delay(0.22, function()
		if self.gui then
			self.gui:Destroy()
		end
	end)

	local idx = table.find(Window.open, self)
	if idx then
		table.remove(Window.open, idx)
	end

	-- el palette y las notificaciones viven en la gui de alguna ventana.
	-- si la que los hospedaba era ésta, se mudan a la que quede.
	local survivor = #Window.open > 0 and Window.open[#Window.open].gui or nil
	Palette.Rebind(survivor)
	Notify.Rebind(survivor)
end

------------------------------------------------------------------------
-- Tab: superficie pública de los componentes
------------------------------------------------------------------------

function Tab:CreateSection(opts)
	return Components.section(self, opts)
end
function Tab:CreateLabel(opts)
	return Components.label(self, opts)
end
function Tab:CreateParagraph(opts)
	return Components.paragraph(self, opts)
end
function Tab:CreateDivider(opts)
	return Components.divider(self, opts)
end
function Tab:CreateButton(opts)
	return Components.button(self, opts)
end
function Tab:CreateToggle(opts)
	return Components.toggle(self, opts)
end
function Tab:CreateSlider(opts)
	return Components.slider(self, opts)
end
function Tab:CreateDropdown(opts)
	return Components.dropdown(self, opts)
end
function Tab:CreateMultiDropdown(opts)
	return Components.multiDropdown(self, opts)
end
function Tab:CreateTextbox(opts)
	return Components.textbox(self, opts)
end
function Tab:CreateKeybind(opts)
	return Components.keybind(self, opts)
end
function Tab:CreateColorPicker(opts)
	return Components.colorPicker(self, opts)
end
function Tab:CreateSearchBar(opts)
	return Components.searchBar(self, opts)
end
function Tab:CreateProgressBar(opts)
	return Components.progressBar(self, opts)
end
function Tab:CreateImage(opts)
	return Components.image(self, opts)
end
function Tab:CreateTabs(opts)
	return Components.tabs(self, opts)
end

------------------------------------------------------------------------
-- preferencias (criterio: "preferences panel", "theme system", "compact mode",
-- "accessibility mode"). Se generan con los componentes existentes: si el
-- panel de preferencias necesitara código especial, los componentes serían
-- insuficientes y ese sería el bug.
------------------------------------------------------------------------

function Window:CreatePreferencesTab()
	local tab = self:CreateTab({ Name = "Preferencias", Icon = "settings" })

	tab:CreateSection("Apariencia")

	local themeNames = Theme.Names()
	local currentTheme = Theme.CurrentName()

	local themeBox = tab:CreateDropdown({
		Name = "Tema",
		Options = themeNames,
		Default = currentTheme,
		Callback = function(name)
			-- Theme.Use dispara OnChanged; cada ventana abierta lo escucha y se
			-- repinta sola. No hace falta llamar Repaint a mano acá.
			Theme.Use(name)
		end,
	})

	tab:CreateToggle({
		Name = "Modo compacto",
		Default = false,
		Callback = function(on)
			self:SetCompact(on)
		end,
	})

	tab:CreateSection("Accesibilidad")

	tab:CreateToggle({
		Name = "Reducir movimiento",
		Default = Anim.GetReducedMotion(),
		Callback = function(on)
			Anim.SetReducedMotion(on)
		end,
	})

	tab:CreateSlider({
		Name = "Velocidad de animación",
		Min = 0.25,
		Max = 3,
		Step = 0.25,
		Default = Anim.GetSpeed(),
		Callback = function(v)
			Anim.SetSpeed(v)
		end,
	})

	tab:CreateSection("Historial")

	local historyList = tab:CreateParagraph({
		Text = "Sin acciones todavía.",
	})

	local function refreshHistory()
		local list = History.List()
		if #list == 0 then
			historyList:Set("Sin acciones todavía.")
			return
		end
		local parts = {}
		for i, item in ipairs(list) do
			table.insert(parts, (i == History.Cursor() and "> " or "  ") .. item.label)
		end
		historyList:Set(table.concat(parts, "\n"))
	end

	tab:CreateButton({
		Name = "Deshacer",
		Callback = function()
			History.Undo()
			refreshHistory()
			themeBox:Set(Theme.CurrentName())
		end,
	})

	tab:CreateButton({
		Name = "Rehacer",
		Callback = function()
			History.Redo()
			refreshHistory()
			themeBox:Set(Theme.CurrentName())
		end,
	})

	refreshHistory()
	return tab
end

-- modo compacto explícito (además del automático por ancho de viewport):
-- encoge el rail de pestañas a letras y acorta paddings.
function Window:SetCompact(on: boolean)
	self._compactForced = on
	self:ApplyResponsive()
end

-- plugin: cualquier tipo registrado en Core.Plugins
function Tab:Create(kind: string, opts)
	local built = Plugins.Build(kind, self, opts)
	if built then
		table.insert(self.elements, built)
	end
	return built
end

return Window
end

-- =====================================================
-- NovaUI
-- =====================================================
__nova_modules["NovaUI"] = function()
--[[
	NOVA UI — framework de interfaces para Roblox.

	Entrada única. Carga perezosa de los subsistemas y expone las fachadas.

		local NOVA = loadstring(game:HttpGet(".../nova.lua"))()

		local UI = NOVA:CreateWindow({
			Title = "NOVA UI",
			Subtitle = "Ultimate Framework",
			Theme = "Midnight",
			Size = UDim2.fromOffset(850, 560),
		})

		local Main = UI:CreateTab({ Name = "Dashboard", Icon = "home" })
		Main:CreateSection("General")
		Main:CreateToggle({ Name = "Ejemplo", Default = false, Callback = print })

	Sin dependencias externas. Sin exploits. Solo APIs documentadas de Roblox.
]]

local Theme = __nova_require("Core.Theme")
local Animation = __nova_require("Core.Animation")
local State = __nova_require("Core.State")
local Input = __nova_require("Core.Input")
local Config = __nova_require("Core.Config")
local Notify = __nova_require("Core.Notify")
local Palette = __nova_require("Core.CommandPalette")
local History = __nova_require("Core.History")
local Plugins = __nova_require("Core.Plugins")
local Signal = __nova_require("Core.Signal")
local Util = __nova_require("Core.Util")

local Window = __nova_require("Window")

local NOVA = {}
NOVA.__index = NOVA
NOVA.VERSION = "1.0.0"

-- fachadas: un solo camino para llegar a cada subsistema
NOVA.Theme = Theme
NOVA.Animation = Animation
NOVA.State = State
NOVA.Input = Input
NOVA.Config = Config
NOVA.Notify = Notify
NOVA.Palette = Palette
NOVA.History = History
NOVA.Plugins = Plugins
NOVA.Signal = Signal
NOVA.Util = Util

-- eventos del core: la UI avisa acá y un script externo puede escuchar
NOVA.Events = {
	WindowCreated = Signal.new(),
	WindowDestroyed = Signal.new(),
	TabChanged = Signal.new(),
	ThemeChanged = Theme.OnChanged,
	ConfigSaved = Config.OnSave,
	ConfigLoaded = Config.OnLoad,
}

------------------------------------------------------------------------
-- ventanas
------------------------------------------------------------------------

function NOVA:CreateWindow(opts)
	opts = opts or {}

	local win = Window.new(self, opts)

	NOVA.Events.WindowCreated:Fire(win)

	-- parchear Destroy para emitir el evento sin duplicar la lógica
	local originalDestroy = win.Destroy
	win.Destroy = function(...)
		NOVA.Events.WindowDestroyed:Fire(win)
		return originalDestroy(...)
	end
	win.destroy = win.Destroy

	return win
end

-- la ventana activa más reciente; atajo para scripts de una sola ventana
function NOVA:GetWindow()
	local wins = Window.open
	return wins[#wins]
end

function NOVA:GetWindows()
	return Window.open
end

------------------------------------------------------------------------
-- temas
------------------------------------------------------------------------

function NOVA:SetTheme(name: string): boolean
	local ok = Theme.Use(name)
	if ok then
		for _, win in ipairs(Window.open) do
			win:Repaint()
		end
	end
	return ok
end

function NOVA:GetThemes(): { string }
	return Theme.Names()
end

function NOVA:RegisterTheme(name, def)
	local ok = Theme.Register(name, def)
	if ok then
		NOVA.Events.ThemeChanged:Fire(Theme.All(), name)
	end
	return ok
end

------------------------------------------------------------------------
-- notificaciones (atajo sin ventana)
------------------------------------------------------------------------

function NOVA:Notify(opts)
	Notify.Push(opts)
end

------------------------------------------------------------------------
-- estado global del framework
------------------------------------------------------------------------

-- preferencias globales del framework (no por ventana). Cada clave es un
-- nodo State independiente con su propio OnChanged.
local prefs: { [string]: any } = {}

function NOVA:SetPreference(key: string, value: any)
	local node = prefs[key]
	if not node then
		node = State.new(key, value)
		prefs[key] = node
	else
		node:Set(value)
	end

	if key == "ReducedMotion" then
		Animation.SetReducedMotion(value == true)
	elseif key == "AnimSpeed" then
		Animation.SetSpeed(value)
	end
end

function NOVA:GetPreference(key: string, default: any): any
	local node = prefs[key]
	if not node then
		return default
	end
	return node:Get()
end

function NOVA:OnPreferenceChanged(key: string, fn: (any) -> ())
	local node = prefs[key]
	if not node then
		return nil
	end
	return node.OnChanged:Connect(fn)
end

------------------------------------------------------------------------
-- paleta de comandos
------------------------------------------------------------------------

function NOVA:OpenPalette()
	Palette.Open()
end

function NOVA:RegisterCommand(label: string, run: () -> (), hint: string?)
	return Palette.Register({ label = label, hint = hint, run = run })
end

------------------------------------------------------------------------
-- plugins
------------------------------------------------------------------------

function NOVA:RegisterPlugin(name: string, def)
	return Plugins.Register(name, def)
end

------------------------------------------------------------------------
-- destruir todo
------------------------------------------------------------------------

function NOVA:Destroy()
	for _, win in ipairs(NOVA:GetWindows()) do
		win:Destroy()
	end
	Notify.Destroy()
	Palette.Destroy()
	Plugins.Clear()
	for _, node in pairs(prefs) do
		node:Destroy()
	end
	table.clear(prefs)

	for _, sig in pairs(NOVA.Events) do
		if sig.DisconnectAll then
			sig:DisconnectAll()
		end
	end
end

------------------------------------------------------------------------
-- instalación
------------------------------------------------------------------------

getgenv = getgenv or function()
	return _G
end
getgenv().NOVA = NOVA

return NOVA
end

-- =====================================================
-- entrada
-- =====================================================

return __nova_require("NovaUI")
