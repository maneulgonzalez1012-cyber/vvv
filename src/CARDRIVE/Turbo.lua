--[[
	Turbo.lua — el bucle y el ciclo de vida.

	Un solo bucle, atado a RenderStepped, que cada frame:

		1) busca el auto del jugador (y se da cuenta si cambió)
		2) lee el pedal
		3) pide un plan a Rules (velocidad, techo, tono, presión)
		4) si el pedal está pisado y el turbo está prendido:
		     - canal "assist": empuja con LinearVelocity (nada escrito)
		     - canal "legacy": abre MaxSpeed/Torque y las ruedas
		5) si no: suelta el empujón y restaura lo que tocó

	Reglas de convivencia que el bucle respeta a rajatabla:

	  - sin pedal no hay empujón: el turbo no es un auto que se maneja solo
	  - al salir del asiento se restaura TODO, aunque el turbo siga prendido
	  - al cambiar de auto se restaura el anterior antes de tocar el nuevo
	  - Destroy deja el juego exactamente como estaba

	`Diagnostics` es solo lectura para la GUI: la GUI no puede romper el
	bucle ni dejarlo a medias.
]]

local Rules = require(script.Parent.Rules)
local Store = require(script.Parent.Store)
local Drive = require(script.Parent.Drive)
local Legacy = require(script.Parent.Legacy)
local Assist = require(script.Parent.Assist)
local Input = require(script.Parent.Input)

local Turbo = {}
Turbo.__index = Turbo

local function safe(fn, ...)
	local ok, value = pcall(fn, ...)
	if ok then
		return value
	end
	return nil
end

local function now()
	local ok, clock = pcall(function()
		return os.clock()
	end)
	if ok then
		return clock
	end
	return 0
end

--------------------------------------------------------------------------
-- construcción
--------------------------------------------------------------------------

--[[
	Turbo.new(opts)

	opts = {
		rules, store, drive, legacy, assist, input   -- inyección para tests
		warn = function(texto) end                   -- log
	}
]]
function Turbo.new(deps)
	deps = deps or {}

	local self = setmetatable({}, Turbo)

	self.rules = deps.rules or Rules
	self.store = deps.store or Store
	self.drive = deps.drive or Drive
	self.legacy = deps.legacy or Legacy
	self.assist = deps.assist or Assist
	self.input = deps.input or Input
	self.log = deps.warn or function() end

	self.players = safe(function()
		return game:GetService("Players")
	end)
	self.workspace = safe(function()
		return game:GetService("Workspace")
	end)
	self.runService = safe(function()
		return game:GetService("RunService")
	end)

	self.settings = self.store.defaults()
	self.enabled = false
	self.originals = {}
	self.handles = nil
	self.car = nil
	self.source = nil
	self.connection = nil
	self.inputHandle = nil
	self.listeners = {}
	self.running = false

	self.stats = {
		speed = 0,
		throttle = 0,
		tone = "offline",
		pressure = 0,
		pushing = false,
		channel = "auto",
		detections = 0,
		released = 0,
		lastError = nil,
	}

	-- arranca con lo que quedó guardado, ya saneado
	local loaded, repaired, source = self.store.load(self.rules)
	self.settings = loaded
	self.repaired = repaired
	self.loadedFrom = source

	-- si la sesión pasada quedó armado, arranca armado. Sin pedal no hace
	-- nada, así que no hay sorpresa al entrar; y el log lo dice.
	self.enabled = loaded.enabled == true

	return self
end

--------------------------------------------------------------------------
-- avisos
--------------------------------------------------------------------------

function Turbo:onChange(listener)
	if type(listener) ~= "function" then
		return function() end
	end
	table.insert(self.listeners, listener)
	return function()
		for index = #self.listeners, 1, -1 do
			if self.listeners[index] == listener then
				self.listeners[index] = nil
			end
		end
	end
end

function Turbo:notify()
	for _, listener in ipairs(self.listeners) do
		local ok, err = pcall(listener, self:snapshot())
		if not ok then
			self.log("[turbo] listener: " .. tostring(err))
		end
	end
end

function Turbo:snapshot()
	return {
		enabled = self.enabled,
		speed = self.settings.speed,
		scale = self.settings.scale,
		mode = self.settings.mode,
		channel = self.settings.channel,
		car = self.car and safe(function()
			return self.car.Name
		end) or nil,
		source = self.source,
		stats = {
			speed = self.stats.speed,
			throttle = self.stats.throttle,
			tone = self.stats.tone,
			pressure = self.stats.pressure,
			pushing = self.stats.pushing,
			detections = self.stats.detections,
			released = self.stats.released,
		},
		keys = self.inputHandle and self.inputHandle.keys or nil,
	}
end

--------------------------------------------------------------------------
-- configuración
--------------------------------------------------------------------------

function Turbo:setSpeed(value)
	local speed, note = self.rules.clampSpeed(value, self.rules.HARD_CAP)
	self.settings.speed = speed
	if note then
		self.log("[turbo] velocidad " .. note)
	end
	self:save()
	self:notify()
	return speed
end

function Turbo:setScale(value)
	local scale, note = self.rules.clampScale(value)
	self.settings.scale = scale
	if note then
		self.log("[turbo] multiplicador " .. note)
	end
	self:save()
	self:notify()
	return scale
end

function Turbo:setMode(mode)
	if not self.rules.isMode(mode) then
		return self.settings.mode
	end
	self.settings.mode = mode
	-- si el techo nuevo es más bajo, la velocidad guardada se recorta sola
	if mode == "Suave" and self.settings.speed > self.rules.SOFT_CAP then
		self.settings.speed = self.rules.SOFT_CAP
	end
	self:save()
	self:notify()
	return self.settings.mode
end

function Turbo:setChannel(channel)
	local valid = { auto = true, assist = true, legacy = true }
	if not valid[channel] then
		return self.settings.channel
	end
	self.settings.channel = channel
	-- cambiar de canal con el turbo prendido: se suelta lo del canal viejo
	self:release()
	self:save()
	self:notify()
	return channel
end

function Turbo:save()
	if self.store.save then
		self.store.save(self.settings)
	end
end

--------------------------------------------------------------------------
-- prendido / apagado
--------------------------------------------------------------------------

function Turbo:setEnabled(value)
	local wanted = value == true
	if wanted == self.enabled then
		return self.enabled
	end

	self.enabled = wanted
	self.settings.enabled = wanted

	if not wanted then
		self:release()
	end

	self:save()
	self:notify()
	return self.enabled
end

function Turbo:toggle()
	return self:setEnabled(not self.enabled)
end

function Turbo:cycleMode()
	if self.settings.mode == "Turbo" then
		return self:setMode("Suave")
	end
	return self:setMode("Turbo")
end

--------------------------------------------------------------------------
-- empujón
--------------------------------------------------------------------------

-- ¿este canal se puede usar? si el elegido no sirve, se prueba el otro
function Turbo:channelFor(handle)
	local wanted = self.settings.channel

	if wanted == "assist" then
		if self.assist.supported() then
			return "assist"
		end
		return "legacy"
	end

	if wanted == "legacy" then
		return "legacy"
	end

	-- auto: el moderno primero, el de propiedades como respaldo
	if self.assist.supported() then
		return "assist"
	end
	return "legacy"
end

function Turbo:release()
	if self.assist and self.assist.release then
		self.assist.release(self.handles)
	end
	if self.legacy and self.legacy.restore then
		local restored = self.legacy.restore(self.originals)
		self.stats.released = restored or 0
	end
	self.originals = {}
	self.stats.pushing = false
end

--------------------------------------------------------------------------
-- un frame
--------------------------------------------------------------------------

--[[
	step() hace un frame completo. Es público a propósito: el test llama a
	step a mano, sin física ni reloj.
]]
function Turbo:step(inputState)
	if not self.running then
		return
	end

	local ok, err = pcall(self.tick, self, inputState)
	if not ok then
		self.stats.lastError = tostring(err)
		-- un error en un frame no puede dejar el auto a medio tocar
		self:release()
	end
end

function Turbo:tick(inputState)
	local player = self.players and safe(function()
		return self.players.LocalPlayer
	end)

	local handle = self.drive.find(player, self.workspace)

	-- cambió el auto (o se bajó): se restaura el anterior antes que nada
	local changed = false
	if handle and self.car and handle.car ~= self.car then
		changed = true
	elseif not handle and self.car then
		changed = true
	end

	if changed then
		self:release()
		self.handles = nil
	end

	if handle and (not self.handles or changed) then
		self.car = handle.car
		self.source = handle.source
		self.handles = self.legacy.inspect(handle.car)
		self.handles.seat = handle.seat or self.handles.seat
		self.stats.detections = self.stats.detections + 1
		self:notify()
	elseif not handle then
		self.car = nil
		self.source = nil
		self.handles = nil
	end

	local throttle = self.drive.throttle(handle and handle.seat, inputState)

	-- el pedal manda: sin pedal no hay empujón (ni siquiera "prendido")
	local pressing = throttle > 0.05 or throttle < -0.05
	local speed = self.drive.speed(handle)

	local plan = self.rules.plan({
		speed = self.settings.speed,
		scale = self.settings.scale,
		mode = self.settings.mode,
		pressing = pressing,
		reversing = throttle < 0,
	})

	local channel = self:channelFor(self.handles)

	if self.enabled and handle and pressing then
		if channel == "assist" then
			local forward = safe(function()
				return handle.seat and handle.seat.CFrame.LookVector
			end)
			local pushed = self.assist.push(self.handles, forward, plan.speed, plan.scale)
			self.stats.pushing = pushed == true
			self.stats.tone = plan.tone
			self.stats.pressure = plan.pressure
		else
			local applied = self.legacy.apply(self.handles, plan, self.originals)
			self.stats.pushing = applied and applied.__touched and applied.__touched > 0 or false
			self.stats.tone = plan.tone
			self.stats.pressure = plan.pressure
		end
	else
		if self.stats.pushing then
			self:release()
		end
		self.stats.tone = plan.tone
		self.stats.pressure = plan.pressure
	end

	self.stats.speed = speed
	self.stats.throttle = throttle
	self.stats.channel = channel
end

--------------------------------------------------------------------------
-- ciclo de vida
--------------------------------------------------------------------------

function Turbo:start()
	if self.running then
		return self
	end
	self.running = true

	-- atajos
	self.inputHandle = self.input.bind({
		toggle = function()
			self:toggle()
		end,
		mode = function()
			self:cycleMode()
		end,
	})

	-- respaldo del pedal: el teclado. Sin esto, un auto que no publica
	-- ThrottleFloat se queda sin lectura de acelerador y el turbo no
	-- empuja nunca (fue un bug real: el handle existía pero nadie lo
	-- consultaba).
	self.pedalInput = self.drive.bindInput()

	-- bucle
	if self.runService then
		local connection = safe(function()
			return self.runService.RenderStepped:Connect(function()
				self:step(self.pedalInput and self.pedalInput.state or nil)
			end)
		end)
		self.connection = connection
	end

	-- primer tick: la GUI y el reporte tienen estado válido desde el frame 0
	self:step(self.pedalInput and self.pedalInput.state or nil)

	-- aviso de bienvenida con estado real, no con deseos
	local loaded = self.loadedFrom == "disco"
	local text = "Turbo listo - RightCtrl prende, RightAlt cambia de modo"
	if loaded then
		text = text .. " (configuracion recuperada del disco)"
	end
	if self.repaired and #self.repaired > 0 then
		text = text .. " | arregle: " .. table.concat(self.repaired, ", ")
	end
	self.log("[turbo] " .. text)
	self:notify()

	return self
end

function Turbo:destroy()
	self.running = false

	if self.connection then
		safe(function()
			self.connection:Disconnect()
		end)
		self.connection = nil
	end

	if self.inputHandle then
		safe(function()
			self.inputHandle.destroy()
		end)
		self.inputHandle = nil
	end

	if self.pedalInput then
		safe(function()
			self.pedalInput.destroy()
		end)
		self.pedalInput = nil
	end

	self:release()

	self.handles = nil
	self.car = nil
	self.source = nil
	self.listeners = {}
	self.stats.pushing = false
	self.stats.tone = "offline"
end

function Turbo:isRunning()
	return self.running
end

--[[
	?diagnostico — imprime todo lo que hace falta para reportar un fallo.

	Esto es lo primero que hay que pedirle a alguien que dice "no me
	anda": dice si detectó el auto, de dónde, qué canal eligió, qué
	pedal leyó y si el empujón está activo.
]]
function Turbo:report()
	local lines = {}
	local function add(text)
		table.insert(lines, text)
	end

	add("== Drive Empire Turbo ==")
	add("encendido: " .. tostring(self.enabled))
	add("modo: " .. tostring(self.settings.mode) .. "  velocidad: " .. tostring(self.settings.speed) .. "  escala: " .. tostring(self.settings.scale))
	add("canal pedido: " .. tostring(self.settings.channel) .. "  canal usado: " .. tostring(self.stats.channel))
	add("auto: " .. tostring(self.car and safe(function()
		return self.car.Name
	end) or "ninguno"))
	add("detectado por: " .. tostring(self.source or "-"))
	add("pedal: " .. string.format("%.2f", self.stats.throttle or 0))
	add("velocidad: " .. string.format("%.0f", self.stats.speed or 0) .. " studs/s")
	add("empujando: " .. tostring(self.stats.pushing) .. "  tono: " .. tostring(self.stats.tone))
	add("autos detectados: " .. tostring(self.stats.detections) .. "  valores restaurados: " .. tostring(self.stats.released))
	if self.stats.lastError then
		add("ultimo error: " .. self.stats.lastError)
	end

	local text = table.concat(lines, "\n")
	self.log(text)
	return text
end

--------------------------------------------------------------------------
-- módulo
--------------------------------------------------------------------------

--[[
	El bundle llama Turbo.install() una vez y devuelve la instancia.
	La segunda llamada devuelve la MISMA instancia: recargar el script
	con loadstring no debe dejar dos bucles empujando el mismo auto.
]]
function Turbo.install(deps)
	-- acceso dinámico por nombre: el compilador de Luau rechaza _G.getgenv
	-- (lint IncorrectGlobalReference) y en Lua 5.4 el global no existe.
	-- Buscarlo en runtime hace que el mismo código sirva en los dos.
	local env = _G
	local getter = env["getgenv"]
	if type(getter) == "function" then
		env = getter() or env
	end
	local slot = "_DE_TURBO"

	local existing = env[slot]
	if existing and type(existing) == "table" and existing.running then
		return existing
	end

	local instance = Turbo.new(deps)
	env[slot] = instance
	return instance
end

return Turbo
