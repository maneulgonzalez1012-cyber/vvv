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
