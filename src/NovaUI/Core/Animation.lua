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

local Util = require(script.Parent.Util)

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
