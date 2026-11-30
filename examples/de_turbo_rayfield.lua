--[[
	de_turbo_rayfield.lua — panel Rayfield Gen2 del turbo.

	Requiere, en este orden:

		1) Rayfield Gen2
		   local Rayfield = loadstring(game:HttpGet("https://sirius.menu/gen2"))()
		2) el motor
		   loadstring(game:HttpGet("<URL>/roblox/de_turbo.lua"))()
		3) este panel

	O, más simple: examples/de_turbo_loader.lua, que carga las tres cosas
	y avisa qué falló si algo falla.

	El panel no guarda nada por su cuenta: todo va al motor, que es el
	que persiste, clampea y restaura. Rayfield guardaría cada control por
	flag y el motor guarda la configuración completa; con los dos a la
	vez se pisan.

	Dos pestañas, porque el turbo tiene dos cosas que contar: qué hace
	(Conducir) y por qué no anda cuando no anda (Diagnóstico).
]]

local env = (type(getgenv) == "function" and getgenv()) or _G

local RAYFIELD_URL = "https://sirius.menu/gen2"
if type(env.DE_RAYFIELD_URL) == "string" and env.DE_RAYFIELD_URL ~= "" then
	RAYFIELD_URL = env.DE_RAYFIELD_URL
end

local Rayfield = env.Rayfield
if not Rayfield then
	local ok, result = pcall(function()
		return loadstring(game:HttpGet(RAYFIELD_URL))()
	end)
	if ok and type(result) == "table" then
		Rayfield = result
		env.Rayfield = result
	end
end

if not Rayfield or type(Rayfield.CreateWindow) ~= "function" then
	error("[turbo] falta Rayfield Gen2 - " .. RAYFIELD_URL, 0)
end

local T = env.DE_TURBO
if not T then
	error("[turbo] falta el motor - cargá roblox/de_turbo.lua primero", 0)
end

--------------------------------------------------------------------------
-- helpers de sincronización
--
-- handles[clave] = setter del control. Al cambiar algo desde afuera (un
-- atajo, el disco, el propio motor) el control se mueve sin volver a
-- disparar su callback.
--------------------------------------------------------------------------

local handles = {}
local order = {}

local function register(key, setter)
	handles[key] = setter
	table.insert(order, key)
end

local function syncOne(key, value)
	local setter = handles[key]
	if setter and value ~= nil then
		pcall(setter, value)
	end
end

local function syncAll()
	local snapshot = T:snapshot()
	syncOne("enabled", snapshot.enabled)
	syncOne("speed", snapshot.speed)
	syncOne("scale", snapshot.scale)
	syncOne("mode", snapshot.mode)
	syncOne("channel", snapshot.channel)
end

-- el motor avisa de cada cambio: el panel se mantiene al día solo
T:onChange(function(snapshot)
	syncOne("enabled", snapshot.enabled)
	syncOne("speed", snapshot.speed)
	syncOne("scale", snapshot.scale)
	syncOne("mode", snapshot.mode)
	syncOne("channel", snapshot.channel)
end)

--------------------------------------------------------------------------
-- ventana
--------------------------------------------------------------------------

-- una sola ventana aunque se recargue el panel
if env.DE_TURBO_WINDOW ~= nil then
	pcall(function()
		env.DE_TURBO_WINDOW:Destroy()
	end)
end

local Window = Rayfield:CreateWindow({
	name = "Turbo",
	subtitle = "Drive Empire - velocidad",
	icon = "gauge",
	sidebarLayout = true,
	showName = true,
})

env.DE_TURBO_WINDOW = Window

local DriveTab = Window:CreateTab({ name = "Conducir", icon = "car" })
local DiagTab = Window:CreateTab({ name = "Diagnóstico", icon = "stethoscope" })

--------------------------------------------------------------------------
-- pestaña Conducir
--------------------------------------------------------------------------

local main = DriveTab:CreateSection({ name = "Turbo" })

local enabledToggle = main:CreateToggle({
	name = "Turbo activo",
	description = "RightCtrl. Sin pedal no empuja: el turbo no maneja solo.",
	value = T:snapshot().enabled,
	callback = function(state)
		T:setEnabled(state)
	end,
})
register("enabled", function(value)
	enabledToggle:Set(value, true)
end)

local speedSlider = main:CreateSlider({
	name = "Velocidad objetivo",
	description = "Studs por segundo. Se recorta a 512 a propósito.",
	range = { 20, 512 },
	increment = 5,
	value = T:snapshot().speed,
	suffix = " studs/s",
	callback = function(value)
		T:setSpeed(value)
	end,
})
register("speed", function(value)
	speedSlider:Set(value, true)
end)

local scaleSlider = main:CreateSlider({
	name = "Multiplicador de empuje",
	description = "Cuánta fuerza además de la velocidad. Más no es más rápido: es más brusco.",
	range = { 1, 8 },
	increment = 0.5,
	value = T:snapshot().scale,
	suffix = "x",
	callback = function(value)
		T:setScale(value)
	end,
})
register("scale", function(value)
	scaleSlider:Set(value, true)
end)

local modeDropdown = main:CreateDropdown({
	name = "Modo",
	description = "Suave queda bien lejos de la detección. Turbo va justo debajo.",
	options = { "Suave", "Turbo" },
	value = T:snapshot().mode,
	callback = function(value)
		T:setMode(value)
	end,
})
register("mode", function(value)
	modeDropdown:Set(value, true)
end)

local channelDropdown = main:CreateDropdown({
	name = "Cómo empujar",
	description = "Automático prueba el moderno y cae al de propiedades. Cambiar esto solo si algo falla.",
	options = { "auto", "assist", "legacy" },
	value = T:snapshot().channel,
	callback = function(value)
		T:setChannel(value)
	end,
})
register("channel", function(value)
	channelDropdown:Set(value, true)
end)

--------------------------------------------------------------------------
-- medidor en vivo
--------------------------------------------------------------------------

local live = DriveTab:CreateSection({ name = "En vivo" })

local speedStat = live:CreateStat({
	name = "Velocidad",
	value = 0,
	suffix = " studs/s",
})
local targetStat = live:CreateStat({
	name = "Objetivo",
	value = T:snapshot().speed,
	suffix = " studs/s",
})
local carText = live:CreateText({
	name = "Auto detectado",
	text = "todavía ninguno",
})

local statusText = live:CreateText({
	name = "Estado",
	text = "sin auto: subite a un vehículo",
})

local riskText = live:CreateText({
	name = "Riesgo",
	text = "zona segura por debajo de 500",
})

--[[
	El medidor corre en su propio hilo y no toca el motor: solo lee
	snapshot(). Si el motor se cae, este hilo sigue mostrando lo último
	que leyó en vez de tirar errores cada frame.
]]
local alive = true

task.spawn(function()
	while alive do
		task.wait(0.25)

		local ok, snapshot = pcall(function()
			return T:snapshot()
		end)
		if ok and snapshot then
			local stats = snapshot.stats or {}
			local speed = math.floor((stats.speed or 0) + 0.5)

			pcall(function()
				speedStat:Set(speed)
				targetStat:Set(snapshot.speed)
				carText:Set(snapshot.car or "todavía ninguno")
			end)

			local tone = stats.tone or "offline"
			local label = "sin auto: subite a un vehículo"
			if tone == "idle" then
				label = "auto detectado - pedal suelto"
			elseif tone == "on" then
				label = "empujando"
			elseif tone == "fast" then
				label = "en el techo del modo"
			elseif tone == "risky" then
				label = "zona de riesgo"
			end

			pcall(function()
				statusText:Set(label)
			end)

			local risk = "zona segura por debajo de 500"
			if snapshot.speed > 512 then
				risk = "objetivo imposible: el motor lo recorta"
			elseif snapshot.speed > 500 then
				risk = "cerca del límite que reportan como baneable"
			end
			pcall(function()
				riskText:Set(risk)
			end)
		end
	end
end)

--------------------------------------------------------------------------
-- pestaña Diagnóstico
--------------------------------------------------------------------------

local diag = DiagTab:CreateSection({ name = "Qué está pasando" })

local sourceText = diag:CreateText({ name = "Origen", text = "sin detectar" })
local detectedStat = diag:CreateStat({ name = "Autos vistos", value = 0 })
local restoredStat = diag:CreateStat({ name = "Valores restaurados", value = 0 })

local errorText = diag:CreateText({
	name = "Último error",
	text = "ninguno",
})

task.spawn(function()
	while alive do
		task.wait(1)
		local ok, snapshot = pcall(function()
			return T:snapshot()
		end)
		if ok and snapshot then
			pcall(function()
				sourceText:Set(snapshot.source or "sin detectar")
				detectedStat:Set(snapshot.stats and snapshot.stats.detections or 0)
				restoredStat:Set(snapshot.stats and snapshot.stats.released or 0)
			end)
		end
	end
end)

DiagTab:CreateButton({
	name = "Imprimir diagnóstico en la consola",
	callback = function()
		local report = T:report()
		Window:Notify({
			title = "Turbo",
			content = "diagnóstico impreso: mirá la consola del executor",
			duration = 4,
		})
		return report
	end,
})

DiagTab:CreateButton({
	name = "Restaurar el auto ahora",
	callback = function()
		T:release()
		Window:Notify({
			title = "Turbo",
			content = "auto restaurado a fábrica",
			duration = 3,
		})
	end,
})

DiagTab:CreateButton({
	name = "Borrar configuración guardada",
	callback = function()
		if env.DE_TURBO_STORE and env.DE_TURBO_STORE.wipe then
			env.DE_TURBO_STORE.wipe()
		end
		Window:Notify({
			title = "Turbo",
			content = "configuración borrada: el próximo arranque vuelve a los valores por defecto",
			duration = 4,
		})
	end,
})

local help = DiagTab:CreateSection({ name = "Atajos y límites" })

DiagTab:CreateText({
	name = "Atajos",
	text = "RightCtrl prende y apaga. RightAlt cambia Suave/Turbo. Ninguna tecla de manejo se toca.",
})

DiagTab:CreateText({
	name = "Por qué 512",
	text = "El juego mide el movimiento del cliente: cerca de 525 lo lee como teletransporte, y arriba de 1000 hay reportes de ban. 512 queda debajo de los dos.",
})

DiagTab:CreateText({
	name = "Al soltar el pedal",
	text = "El empujón se destruye. Al bajarte del auto, al cambiar de vehículo y al apagar el turbo, todo vuelve a los valores de fábrica.",
})

--------------------------------------------------------------------------
-- estado inicial
--------------------------------------------------------------------------

syncAll()

-- aviso de arranque con la verdad del disco, no con un "listo" genérico
local snapshot = T:snapshot()
local message = "RightCtrl prende, RightAlt cambia de modo"
if snapshot.enabled then
	message = "quedó prendido de la sesión pasada - " .. message
end
Window:Notify({
	title = "Turbo",
	content = message,
	duration = 5,
})

return Window
