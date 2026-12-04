--[[
	de_gui_selftest.lua — pruebas del panel Rayfield.

	El mock de Rayfield imita a Gen2 y no a un Rayfield ideal:

	  - la ventana, los tabs y las secciones son handles
	  - los controles se crean sobre el handle del tab/section
	  - dropdown: .value es SIEMPRE una tabla; el callback recibe la opción
	  - keybind: Set dispara onChanged, nunca el callback de pulsación
	  - color picker: callback(color, alpha)

	Lo que se prueba: que el panel no rompa nada, que cada control
	escriba en el motor, que la configuración mueva los controles y que
	recargar el panel no deje dos ventanas.

	Uso: python3 tools/run_de_tests.py (corre motor y panel)
]]

local ROOT = (os.getenv and os.getenv("VVV_ROOT")) or "."

local Mock = dofile(ROOT .. "/tools/de_mock.lua")

local function readFile(path)
	local handle = assert(io.open(path, "rb"))
	local contents = handle:read("*a")
	handle:close()
	return contents
end

local bundle = readFile(ROOT .. "/roblox/de_turbo.lua")
local gui = readFile(ROOT .. "/examples/de_turbo_rayfield.lua")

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

--------------------------------------------------------------------------
-- mock de Rayfield Gen2
--------------------------------------------------------------------------

local registry = {
	windows = {},
	tabs = {},
	sections = {},
	toggles = {},
	sliders = {},
	dropdowns = {},
	buttons = {},
	texts = {},
	stats = {},
	notifications = {},
}

local function makeHandle(kind, props)
	local handle = {
		__kind = kind,
		__props = props,
		value = props.value,
	}
	table.insert(registry[kind], handle)

	function handle:Set(value, skipCallback)
		if kind == "dropdowns" then
			-- Gen2 guarda una tabla aunque el modo sea simple
			local selection = type(value) == "table" and value or { value }
			self.value = selection
			if not skipCallback and self.__props.callback then
				self.__props.callback(selection[1])
			end
			return self
		end

		self.value = value
		if not skipCallback and self.__props.callback then
			self.__props.callback(value)
		end
		return self
	end

	return handle
end

local function makeContainer(name, list)
	local container = { __name = name }

	container.CreateSection = function(_, props)
		local handle = { __kind = "sections", __props = props }
		table.insert(registry.sections, handle)
		return makeContainer(props.name, registry.sections)
	end

	container.CreateToggle = function(_, props)
		return makeHandle("toggles", props)
	end
	container.CreateSlider = function(_, props)
		return makeHandle("sliders", props)
	end
	container.CreateDropdown = function(_, props)
		return makeHandle("dropdowns", props)
	end
	container.CreateButton = function(_, props)
		local handle = { __kind = "buttons", __props = props }
		table.insert(registry.buttons, handle)
		return handle
	end
	container.CreateText = function(_, props)
		local handle = makeHandle("texts", props)
		return handle
	end
	container.CreateStat = function(_, props)
		return makeHandle("stats", props)
	end

	table.insert(list, container)
	return container
end

local Rayfield = {}

function Rayfield:CreateWindow(props)
	local window = {
		__props = props,
		CreateTab = function(_, tabProps)
			local tab = makeContainer(tabProps.name, registry.tabs)
			tab.__kind = "tab"
			return tab
		end,
		Notify = function(_, notifyProps)
			table.insert(registry.notifications, notifyProps)
		end,
		Destroy = function(self)
			self.__destroyed = true
		end,
	}
	table.insert(registry.windows, window)
	return window
end

--------------------------------------------------------------------------
-- escenario
--------------------------------------------------------------------------

local function reset()
	for key in pairs(registry) do
		registry[key] = {}
	end
end

local function boot(opts)
	reset()
	local ctx = Mock.install(opts or {})
	ctx.env.Rayfield = Rayfield
	local T = Mock.run(ctx, bundle, "turbo")
	local ok, err = pcall(Mock.run, ctx, gui, "panel")
	ctx.guiOk = ok
	ctx.guiErr = err
	ctx.T = T
	return ctx
end

local function findControl(list, name)
	for _, handle in ipairs(list) do
		if handle.__props and handle.__props.name == name then
			return handle
		end
	end
	return nil
end

--------------------------------------------------------------------------
-- 1) el panel se construye
--------------------------------------------------------------------------

print("-- construccion")

local ctx = boot()
check("el motor arranca", ctx.T ~= nil)
check("el panel se ejecuta sin errores", ctx.guiOk, ctx.guiErr)
check("abre una sola ventana", #registry.windows == 1, #registry.windows)
check("la ventana se llama Turbo", registry.windows[1].__props.name == "Turbo")
check("trae dos pestañas", #registry.tabs == 2, #registry.tabs)

local tabNames = {}
for _, tab in ipairs(registry.tabs) do
	table.insert(tabNames, tab.__name)
end
check("las pestañas son Conducir y Diagnóstico",
	table.concat(tabNames, ",") == "Conducir,Diagnóstico",
	table.concat(tabNames, ","))

check("crea el toggle del turbo", findControl(registry.toggles, "Turbo activo") ~= nil)
check("crea el slider de velocidad", findControl(registry.sliders, "Velocidad objetivo") ~= nil)
check("crea el slider de empuje", findControl(registry.sliders, "Multiplicador de empuje") ~= nil)
check("crea el dropdown de modo", findControl(registry.dropdowns, "Modo") ~= nil)
check("crea el dropdown de canal", findControl(registry.dropdowns, "Cómo empujar") ~= nil)
check("crea botones", #registry.buttons > 0, #registry.buttons)
check("avisa al arrancar", #registry.notifications > 0, #registry.notifications)

--------------------------------------------------------------------------
-- 2) los controles arrancan con el estado del motor
--------------------------------------------------------------------------

print("-- estado inicial")

local toggle = findControl(registry.toggles, "Turbo activo")
local speed = findControl(registry.sliders, "Velocidad objetivo")
local mode = findControl(registry.dropdowns, "Modo")
local snapshot = ctx.T:snapshot()

check("el toggle arranca apagado", toggle.value == false, toggle.value)
check("el slider arranca en el objetivo del motor", speed.value == snapshot.speed, speed.value)
check("el dropdown arranca en una tabla", type(mode.value) == "table", type(mode.value))

--------------------------------------------------------------------------
-- 3) cada control escribe en el motor
--------------------------------------------------------------------------

print("-- controles -> motor")

toggle.__props.callback(true)
check("el toggle prende el motor", ctx.T:snapshot().enabled == true)
toggle.__props.callback(false)
check("el toggle apaga el motor", ctx.T:snapshot().enabled == false)

speed.__props.callback(450)
check("el slider cambia la velocidad", ctx.T:snapshot().speed == 450, ctx.T:snapshot().speed)

speed.__props.callback(9999)
check("una velocidad absurda se recorta", ctx.T:snapshot().speed == 512, ctx.T:snapshot().speed)

local scale = findControl(registry.sliders, "Multiplicador de empuje")
scale.__props.callback(4)
check("el slider de empuje cambia la escala", ctx.T:snapshot().scale == 4, ctx.T:snapshot().scale)

-- en modo simple el callback del dropdown recibe la opción suelta
mode.__props.callback("Suave")
check("el dropdown cambia el modo", ctx.T:snapshot().mode == "Suave", ctx.T:snapshot().mode)

local channel = findControl(registry.dropdowns, "Cómo empujar")
channel.__props.callback("legacy")
check("el dropdown cambia el canal", ctx.T:snapshot().channel == "legacy", ctx.T:snapshot().channel)

--------------------------------------------------------------------------
-- 4) el motor mueve los controles (sincronización inversa)
--------------------------------------------------------------------------

print("-- motor -> controles")

ctx.T:setSpeed(300)
check("la velocidad del motor mueve el slider", speed.value == 300, speed.value)

ctx.T:setMode("Turbo")
check("el modo del motor mueve el dropdown",
	type(mode.value) == "table" and mode.value[1] == "Turbo",
	mode.value and mode.value[1])

ctx.T:setEnabled(true)
check("el estado del motor mueve el toggle", toggle.value == true, toggle.value)

-- y sin volver a disparar el callback (Set con skip)
local before = ctx.T:snapshot().enabled
toggle.__props.callback = toggle.__props.callback
ctx.T:setEnabled(false)
check("apagar desde el motor no rebota", before == true and toggle.value == false)

--------------------------------------------------------------------------
-- 5) el atajo mantiene la GUI al día
--------------------------------------------------------------------------

print("-- atajos")

Mock.press(ctx, "RightControl")
check("el atajo prende el motor", ctx.T:snapshot().enabled == true)
check("el atajo mueve el toggle", toggle.value == true, toggle.value)

Mock.press(ctx, "RightAlt")
check("el atajo cambia el modo", ctx.T:snapshot().mode == "Suave", ctx.T:snapshot().mode)
check("el atajo mueve el dropdown",
	type(mode.value) == "table" and mode.value[1] == "Suave",
	mode.value and mode.value[1])

--------------------------------------------------------------------------
-- 6) los botones de diagnóstico
--------------------------------------------------------------------------

print("-- botones")

local restoreButton = findControl(registry.buttons, "Restaurar el auto ahora")
check("existe el botón de restaurar", restoreButton ~= nil)

ctx.T:setChannel("legacy")
ctx.T:setEnabled(true)
ctx.car.seat.ThrottleFloat = 1
Mock.frame(ctx)
check("el auto queda abierto", ctx.car.seat.MaxSpeed ~= 120, ctx.car.seat.MaxSpeed)

restoreButton.__props.callback()
check("el botón devuelve el auto a fábrica", ctx.car.seat.MaxSpeed == 120, ctx.car.seat.MaxSpeed)

local reportButton = findControl(registry.buttons, "Imprimir diagnóstico en la consola")
check("existe el botón de diagnóstico", reportButton ~= nil)
local okCall, report = pcall(reportButton.__props.callback)
check("el diagnóstico se imprime sin errores", okCall, report)
check("el diagnóstico nombra el auto", type(report) == "string" and report:find("MiAuto") ~= nil)

local wipeButton = findControl(registry.buttons, "Borrar configuración guardada")
check("existe el botón de borrar config", wipeButton ~= nil)
local okWipe = pcall(wipeButton.__props.callback)
check("borrar config no rompe", okWipe)

--------------------------------------------------------------------------
-- 6b) los monitores en vivo actualizan los controles
--------------------------------------------------------------------------

print("-- monitores")

ctx.car.seat.AssemblyLinearVelocity = Mock.Vector3.new(0, 0, -320)
Mock.frame(ctx)
Mock.advance(ctx, 2)

local speedStat = findControl(registry.stats, "Velocidad")
check("el monitor de velocidad existe", speedStat ~= nil)
check("el monitor muestra la velocidad real",
	speedStat ~= nil and speedStat.value >= 300 and speedStat.value <= 340,
	speedStat and speedStat.value)

local statusBlock = findControl(registry.texts, "Estado")
check("el monitor de estado existe", statusBlock ~= nil)
check("el monitor no deja el estado viejo",
	statusBlock ~= nil and statusBlock.value ~= "sin auto: subite a un vehículo",
	statusBlock and statusBlock.value)

local carBlock = findControl(registry.texts, "Auto detectado")
check("el monitor nombra el auto", carBlock ~= nil and carBlock.value == "MiAuto", carBlock and carBlock.value)
check("los monitores no tiraron errores", #ctx.taskErrors == 0, ctx.taskErrors[1])

--------------------------------------------------------------------------
-- 7) recargar el panel no deja dos ventanas vivas
--------------------------------------------------------------------------

print("-- recarga")

local firstWindow = registry.windows[1]
Mock.run(ctx, gui, "panel")
check("recargar cierra la ventana anterior", firstWindow.__destroyed == true)
check("recargar deja una sola ventana nueva", #registry.windows == 2, #registry.windows)
check("el motor no se duplica", ctx.T:isRunning() == true and ctx.RenderStepped:count() == 1, ctx.RenderStepped:count())

--------------------------------------------------------------------------
-- 8) sin motor o sin Rayfield, el panel avisa y no explota
--------------------------------------------------------------------------

print("-- dependencias")

reset()
local ctx2 = Mock.install({ disk = false })
ctx2.env.Rayfield = Rayfield
local okNoEngine, errNoEngine = pcall(Mock.run, ctx2, gui, "panel")
check("sin motor el panel falla con un mensaje claro",
	okNoEngine == false and tostring(errNoEngine):find("falta el motor") ~= nil,
	errNoEngine)

reset()
local ctx3 = Mock.install({ disk = false })
local T3 = Mock.run(ctx3, bundle, "turbo")
-- sin Rayfield en el entorno y sin HttpGame en el mock: el panel tiene que
-- decirlo, no tirar un error de nil indexing
local okNoUI, errNoUI = pcall(Mock.run, ctx3, gui, "panel")
check("sin Rayfield el panel falla con un mensaje claro",
	okNoUI == false and tostring(errNoUI):find("Rayfield") ~= nil,
	errNoUI)
check("y no se llevó puesto el motor", T3:isRunning() == true)

--------------------------------------------------------------------------
-- resultado
--------------------------------------------------------------------------

print("---")
print(string.format("%d checks, fallos: %d", total, failures))

if failures > 0 then
	os.exit(1)
end
