--[[
	de_selftest.lua — pruebas del motor del turbo.

	Uso:
		python3 tools/run_de_tests.py
	o, desde Lua con el bundle y el mock a mano:
		lua tools/de_selftest.lua roblox/de_turbo.lua

	Lo que se prueba acá es lo que se puede afirmar sin Roblox:
	reglas, detección del auto, pedal, restauración, atajos, persistencia
	y que el canal de empuje cree y destruya su constraint. La física
	real (que el auto acelere de verdad) no se puede probar acá y no se
	pretende: eso es la prueba manual en el juego.
]]

local ROOT = (os.getenv and os.getenv("VVV_ROOT")) or "."

-- el mock y el bundle se resuelven igual desde el runner o a mano
local function readFile(path)
	local handle = assert(io.open(path, "rb"))
	local contents = handle:read("*a")
	handle:close()
	return contents
end

local Mock = dofile(ROOT .. "/tools/de_mock.lua")

local failures = 0
local total = 0

local function check(label, condition, detail)
	total = total + 1
	if condition then
		print("ok   - " .. label)
	else
		failures = failures + 1
		print("FAIL - " .. label .. (detail ~= nil and ("  [" .. tostring(detail) .. "]") or ""))
	end
end

local function near(a, b, tolerance)
	if type(a) ~= "number" or type(b) ~= "number" then
		return false
	end
	return math.abs(a - b) <= (tolerance or 0.001)
end

local bundle = readFile(ROOT .. "/roblox/de_turbo.lua")

--------------------------------------------------------------------------
-- 1) reglas puras
--------------------------------------------------------------------------

print("-- reglas")

local ctx = Mock.install({ disk = false })
local T = Mock.run(ctx, bundle, "turbo")

local Rules = T.rules
check("el bundle expone sus reglas", type(Rules) == "table")

local speed = Rules.clampSpeed(900)
check("la velocidad se recorta al techo duro", speed == Rules.HARD_CAP, speed)
check("el techo duro queda debajo del umbral de teletransporte",
	Rules.HARD_CAP < 525, Rules.HARD_CAP)

local soft = Rules.clampSpeed(900, Rules.SOFT_CAP)
check("el modo suave tiene su propio techo", soft == Rules.SOFT_CAP, soft)

local fixed, note = Rules.clampSpeed("rapido")
check("una velocidad que no es numero cae al minimo", fixed == Rules.MIN_SPEED, fixed)
check("y avisa por que", note == "no es un numero", note)

local low = Rules.clampSpeed(0)
check("una velocidad demasiado baja sube al minimo", low == Rules.MIN_SPEED, low)

local scale, scaleNote = Rules.clampScale(99)
check("el multiplicador se recorta", scale == Rules.MAX_SCALE, scale)
check("y avisa", scaleNote == "recortado", scaleNote)

check("el tono sin auto es offline", Rules.tone(0, nil, false) == "offline")
check("el tono con pedal suelto es idle", Rules.tone(0, 512, false) == "idle")
check("el tono empujando es on", Rules.tone(300, 512, true) == "on")
check("el tono cerca del techo es fast", Rules.tone(490, 512, true) == "fast", Rules.tone(490, 512, true))
check("el riesgo gana sobre cerca del techo", Rules.tone(500, 512, true) == "risky")
check("el tono en zona de riesgo es risky", Rules.tone(505, 512, true) == "risky", Rules.tone(505, 512, true))

local plan = Rules.plan({ speed = 999, scale = 99, mode = "Turbo", pressing = true })
check("el plan recorta velocidad", plan.speed == Rules.HARD_CAP, plan.speed)
check("el plan recorta escala", plan.scale == Rules.MAX_SCALE, plan.scale)
check("el plan calcula presion", near(plan.pressure, 1), plan.pressure)
check("el plan marca riesgo", plan.risky == true)

local reverse = Rules.plan({ speed = 400, scale = 1, mode = "Turbo", pressing = true, reversing = true })
check("en reversa el objetivo baja", reverse.speed == 160, reverse.speed)

local softPlan = Rules.plan({ speed = 400, scale = 1, mode = "Suave", pressing = true })
check("el plan suave usa el techo suave", softPlan.cap == Rules.SOFT_CAP, softPlan.cap)

local nonsense = Rules.plan({ speed = 400, scale = 1, mode = "modo inventado", pressing = true })
check("un modo invalido cae en Turbo", nonsense.mode == "Turbo", nonsense.mode)

--------------------------------------------------------------------------
-- 2) detección del auto
--------------------------------------------------------------------------

print("-- deteccion")

ctx = Mock.install({ disk = false })
T = Mock.run(ctx, bundle, "turbo")

check("el turbo arranca", T:isRunning() == true)
check("detecta el auto sentado", T:snapshot().source == "asiento", T:snapshot().source)
check("el auto detectado es el del jugador", T:snapshot().car == "MiAuto", T:snapshot().car)
check("no arranca prendido", T:snapshot().enabled == false)

-- sin sentarse: cae al esquema de workspace.Vehicles por nombre
ctx.humanoid.SeatPart = nil
Mock.frame(ctx)
check("sin asiento no inventa un auto", T:snapshot().car == nil, T:snapshot().car)

-- el auto queda a nombre del jugador: es la rama vieja del juego
local owner = Mock.Instance.new("StringValue")
owner.Name = "Owner"
owner.Value = "Jugador"
owner.Parent = ctx.car.model
Mock.frame(ctx)
check("encuentra el auto por Owner", T:snapshot().car == "MiAuto", T:snapshot().car)
check("y dice de donde salio", T:snapshot().source == "workspace.Vehicles", T:snapshot().source)

--------------------------------------------------------------------------
-- 3) pedal
--------------------------------------------------------------------------

print("-- pedal")

ctx = Mock.install({ disk = false })
T = Mock.run(ctx, bundle, "turbo")

ctx.car.seat.ThrottleFloat = 1
Mock.frame(ctx)
check("lee el pedal del asiento", near(T:snapshot().stats.throttle, 1), T:snapshot().stats.throttle)

ctx.car.seat.ThrottleFloat = 0
Mock.press(ctx, "W")
Mock.frame(ctx)
check("si el asiento no publica, lee el teclado", near(T:snapshot().stats.throttle, 1), T:snapshot().stats.throttle)

Mock.release(ctx, "W")
ctx.car.seat.ThrottleFloat = 0
Mock.frame(ctx)
check("sin nada pisado el pedal es cero", near(T:snapshot().stats.throttle, 0), T:snapshot().stats.throttle)

--------------------------------------------------------------------------
-- 4) encendido: no empuja sin pedal
--------------------------------------------------------------------------

print("-- encendido")

ctx = Mock.install({ disk = false })
T = Mock.run(ctx, bundle, "turbo")

T:setEnabled(true)
check("el toggle prende", T:snapshot().enabled == true)

Mock.frame(ctx)
check("prendido y sin pedal no empuja", T:snapshot().stats.pushing == false, tostring(T:snapshot().stats.pushing))

-- el asiento conserva su numero original
check("sin pedal no toca el auto", ctx.car.seat.MaxSpeed == 120, ctx.car.seat.MaxSpeed)

--------------------------------------------------------------------------
-- 5) canal assist: crea y destruye el constraint
--------------------------------------------------------------------------

print("-- canal assist")

ctx = Mock.install({ disk = false })
T = Mock.run(ctx, bundle, "turbo")
T:setChannel("assist")
T:setEnabled(true)

ctx.car.seat.ThrottleFloat = 1
Mock.frame(ctx)

local seat = ctx.car.seat
local velocity = seat:FindFirstChild("DriveEmpireTurboVelocity")
check("empuja con un LinearVelocity", velocity ~= nil)
check("el empujon no escribe numeros en el auto", ctx.car.seat.MaxSpeed == 120, ctx.car.seat.MaxSpeed)
check("el empujon apunta hacia adelante",
	velocity ~= nil and velocity.VectorVelocity.Z < 0,
	velocity and tostring(velocity.VectorVelocity))

-- soltar el pedal lo destruye
ctx.car.seat.ThrottleFloat = 0
Mock.frame(ctx)
check("al soltar el pedal se destruye el empujon",
	seat:FindFirstChild("DriveEmpireTurboVelocity") == nil)

-- volver a pisar lo crea de nuevo, sin duplicar
ctx.car.seat.ThrottleFloat = 1
Mock.frame(ctx)
local count = 0
for _, child in ipairs(seat.__props.Children) do
	if child.Name == "DriveEmpireTurboVelocity" then
		count = count + 1
	end
end
check("pisar de nuevo crea uno solo", count == 1, count)

-- apagar en movimiento lo limpia
T:setEnabled(false)
check("apagar limpia el empujon", seat:FindFirstChild("DriveEmpireTurboVelocity") == nil)
check("apagar no toca el auto", ctx.car.seat.MaxSpeed == 120, ctx.car.seat.MaxSpeed)

-- y no queda ningún Attachment huérfano
local attachments = 0
for _, child in ipairs(seat.__props.Children) do
	if child.Name == "DriveEmpireTurboAttachment" then
		attachments = attachments + 1
	end
end
check("ni attachments colgados", attachments == 0, attachments)

--------------------------------------------------------------------------
-- 6) canal legacy: escribe y restaura todo
--------------------------------------------------------------------------

print("-- canal legacy")

ctx = Mock.install({ disk = false })
T = Mock.run(ctx, bundle, "turbo")
T:setChannel("legacy")
T:setMode("Turbo")
T:setSpeed(480)
T:setScale(2)
T:setEnabled(true)

ctx.car.seat.ThrottleFloat = 1
Mock.frame(ctx)

local car = ctx.car
check("el techo del asiento se abre", car.seat.MaxSpeed == 480, car.seat.MaxSpeed)
check("el par del asiento se abre", car.seat.Torque > 10, car.seat.Torque)
check("el NumberValue de manejo se abre", car.maxSpeed.Value == 480, car.maxSpeed.Value)
check("el Torque de manejo se abre", car.torque.Value == 960, car.torque.Value)
check("el motor recibe par", car.hinge.MotorMaxTorque > 0, car.hinge.MotorMaxTorque)
check("la rueda recibe velocidad", car.wheels[1].Velocity.Magnitude > 0, tostring(car.wheels[1].Velocity))
check("infla reportar que empuja", T:snapshot().stats.pushing == true)

-- soltar el pedal tiene que devolver TODO
ctx.car.seat.ThrottleFloat = 0
Mock.frame(ctx)

check("el techo vuelve al original", car.seat.MaxSpeed == 120, car.seat.MaxSpeed)
check("el par vuelve al original", car.seat.Torque == 10, car.seat.Torque)
check("el NumberValue vuelve al original", car.maxSpeed.Value == 120, car.maxSpeed.Value)
check("el Torque de manejo vuelve al original", car.torque.Value == 10, car.torque.Value)
check("el motor vuelve a cero", car.hinge.MotorMaxTorque == 0, car.hinge.MotorMaxTorque)
check("la rueda vuelve a quieta", car.wheels[1].Velocity.Magnitude == 0, tostring(car.wheels[1].Velocity))
check("no queda nada memorizado", T:snapshot().stats.released > 0, T:snapshot().stats.released)

-- destroy en movimiento deja el auto de fábrica
ctx.car.seat.ThrottleFloat = 1
Mock.frame(ctx)
check("vuelve a empujar", car.seat.MaxSpeed == 480, car.seat.MaxSpeed)

T:destroy()
check("destroy apaga el turbo", T:isRunning() == false)
check("destroy devuelve el techo", car.seat.MaxSpeed == 120, car.seat.MaxSpeed)
check("destroy devuelve el par", car.seat.Torque == 10, car.seat.Torque)
check("destroy deja el motor en cero", car.hinge.MotorMaxTorque == 0, car.hinge.MotorMaxTorque)
check("destroy desconecta el bucle", ctx.RenderStepped:count() == 0, ctx.RenderStepped:count())
check("destroy desconecta los atajos", ctx.InputBegan:count() == 0, ctx.InputBegan:count())

--------------------------------------------------------------------------
-- 7) cambiar de auto restaura el anterior
--------------------------------------------------------------------------

print("-- cambio de auto")

ctx = Mock.install({ disk = false })
T = Mock.run(ctx, bundle, "turbo")
T:setChannel("legacy")
T:setEnabled(true)

local first = ctx.car
first.seat.ThrottleFloat = 1
Mock.frame(ctx)
check("el primer auto queda abierto", first.seat.MaxSpeed ~= 120, first.seat.MaxSpeed)

-- aparece un segundo auto y el jugador se sienta ahí
local second = Mock.buildCar("AutoPrestado")
second.model.Parent = ctx.vehicles
ctx.humanoid.SeatPart = second.seat
second.seat.ThrottleFloat = 1

Mock.frame(ctx)
check("el auto anterior vuelve a fabrica", first.seat.MaxSpeed == 120, first.seat.MaxSpeed)
check("el auto nuevo se abre", second.seat.MaxSpeed ~= 120, second.seat.MaxSpeed)
check("la deteccion suma", T:snapshot().stats.detections >= 2, T:snapshot().stats.detections)

-- bajarse del auto restaura también
second.seat.ThrottleFloat = 0
ctx.humanoid.SeatPart = nil
Mock.frame(ctx)
check("al bajarse el auto vuelve a fabrica", second.seat.MaxSpeed == 120, second.seat.MaxSpeed)

--------------------------------------------------------------------------
-- 8) atajos
--------------------------------------------------------------------------

print("-- atajos")

ctx = Mock.install({ disk = false })
T = Mock.run(ctx, bundle, "turbo")

Mock.press(ctx, "RightControl")
check("RightCtrl prende", T:snapshot().enabled == true)
Mock.press(ctx, "RightControl")
check("RightCtrl apaga", T:snapshot().enabled == false)

Mock.press(ctx, "RightAlt")
check("RightAlt cambia a Suave", T:snapshot().mode == "Suave", T:snapshot().mode)
Mock.press(ctx, "RightAlt")
check("RightAlt vuelve a Turbo", T:snapshot().mode == "Turbo", T:snapshot().mode)

-- con un TextBox enfocado los atajos no disparan
ctx.focused = {}
Mock.press(ctx, "RightControl")
check("escribiendo no se prende", T:snapshot().enabled == false)
ctx.focused = nil

-- W no es un atajo: es el acelerador
Mock.press(ctx, "W")
check("W no prende el turbo", T:snapshot().enabled == false)
Mock.release(ctx, "W")

-- K es el atajo de Rayfield, el turbo no lo toca
Mock.press(ctx, "K")
check("K no prende el turbo", T:snapshot().enabled == false)

--------------------------------------------------------------------------
-- 9) configuracion y persistencia
--------------------------------------------------------------------------

print("-- configuracion")

ctx = Mock.install({ disk = false })
T = Mock.run(ctx, bundle, "turbo")

check("la velocidad se puede cambiar", T:setSpeed(450) == 450)
check("una velocidad absurda se recorta", T:setSpeed(9999) == Rules.HARD_CAP)
check("el multiplicador se recorta", T:setScale(50) == Rules.MAX_SCALE)
check("un modo inventado no entra", T:setMode("hiper") == "Turbo", T:setMode("hiper"))
check("un canal inventado no entra", T:setChannel("magia") == "auto", T:setChannel("magia"))

T:setMode("Suave")
check("cambiar a suave recorta la velocidad", T:snapshot().speed <= Rules.SOFT_CAP, T:snapshot().speed)

print("-- persistencia")

ctx = Mock.install({ disk = false })
T = Mock.run(ctx, bundle, "turbo")
T:setSpeed(430)
T:setScale(3)
T:setMode("Suave")
T:setEnabled(true)
check("sin executor con disco avisa que no guarda", T.loadedFrom == "defaults")

ctx = Mock.install()
T = Mock.run(ctx, bundle, "turbo")
T:setSpeed(430)
T:setScale(3)
T:setMode("Suave")
T:setEnabled(true)

check("guarda en el disco", ctx.disk["DriveEmpireTurbo.json"] ~= nil)

-- segunda sesión sobre el mismo disco
local ctx2 = Mock.install({ diskData = ctx.disk })
local T2 = Mock.run(ctx2, bundle, "turbo")
check("recupera la configuracion", T2.loadedFrom == "disco", T2.loadedFrom)
check("recupera la velocidad", T2:snapshot().speed == 430, T2:snapshot().speed)
check("recupera la escala", T2:snapshot().scale == 3, T2:snapshot().scale)
check("recupera el modo", T2:snapshot().mode == "Suave", T2:snapshot().mode)
check("recupera el encendido", T2:snapshot().enabled == true)

-- archivo con basura: se arregla campo por campo
local broken = Mock.install({
	diskData = {
		["DriveEmpireTurbo.json"] = '{"enabled":"si","speed":99999,"scale":"mucho","mode":"nitro","channel":"magia"}',
	},
})
local T3 = Mock.run(broken, bundle, "turbo")
check("una velocidad absurda del disco se recorta", T3:snapshot().speed == Rules.HARD_CAP, T3:snapshot().speed)
check("un modo invalido del disco no entra", T3:snapshot().mode == "Turbo", T3:snapshot().mode)
check("un canal invalido del disco no entra", T3:snapshot().channel == "auto", T3:snapshot().channel)
check("un enabled que no es booleano no prende", T3:snapshot().enabled == false, T3:snapshot().enabled)
check("informa los campos que arreglo", T3.repaired and #T3.repaired >= 4, T3.repaired and #T3.repaired)

--------------------------------------------------------------------------
-- 10) recargar el script no duplica el bucle
--------------------------------------------------------------------------

print("-- recarga")

ctx = Mock.install({ disk = false })
T = Mock.run(ctx, bundle, "turbo")

-- dos conexiones a propósito: los atajos y el respaldo de teclado del pedal
local before = ctx.InputBegan:count()
check("los atajos y el pedal se enganchan una vez", before == 2, before)

local again = Mock.run(ctx, bundle, "turbo")

check("recargar devuelve la misma instancia", again == T)
check("recargar no abre otro bucle", ctx.RenderStepped:count() == 1, ctx.RenderStepped:count())
check("recargar no duplica las conexiones", ctx.InputBegan:count() == before, ctx.InputBegan:count())

--------------------------------------------------------------------------
-- 11) el reporte de diagnóstico
--------------------------------------------------------------------------

print("-- diagnostico")

ctx = Mock.install({ disk = false })
T = Mock.run(ctx, bundle, "turbo")
ctx.car.seat.ThrottleFloat = 1
T:setEnabled(true)
Mock.frame(ctx)

local report = T:report()
check("el reporte nombra el auto", report:find("MiAuto") ~= nil)
check("el reporte dice como lo detecto", report:find("asiento") ~= nil)
check("el reporte trae la velocidad", report:find("studs/s") ~= nil)
check("el reporte dice si empuja", report:find("empujando") ~= nil)

--------------------------------------------------------------------------
-- resultado
--------------------------------------------------------------------------

print("---")
print(string.format("%d checks, fallos: %d", total, failures))

if failures > 0 then
	os.exit(1)
end
