--[[
	esp_gui_selftest.lua — prueba del adaptador de Rayfield Gen2.

	El adaptador real (examples/esp_rayfield.lua) se ejecuta contra un
	mock de Rayfield Gen2 que respeta la API documentada:

		Rayfield:CreateWindow(props) -> window
		window:CreateTab(props) -> tab
		tab:CreateSection / CreateToggle / CreateSlider / CreateDropdown
		tab:CreateColorPicker / CreateKeybind / CreateStat / CreateText
		tab:CreateButton
		window:Notify / Toast / ToggleHide

	Cada handle tiene .value y Set(valor, skipCallback?).

	Qué se verifica:
		- la GUI crea la ventana y los cuatro tabs
		- cada control apunta a una ruta de configuración existente
		- mover un control escribe en la configuración del motor
		- cambiar la configuración desde el motor mueve el control
		  (sincronización en los dos sentidos)
		- el atajo de panel llama a window:ToggleHide()

	Corre en cualquier Lua 5.4+ (o Luau):

		lua tools/esp_gui_selftest.lua roblox/esp_hitbox.lua examples/esp_rayfield.lua
]]

local ARTIFACT = (ARTIFACT_PATH or "roblox/esp_hitbox.lua")
local GUI = (GUI_PATH or "examples/esp_rayfield.lua")

--[[
	El mock de Roblox y el mock de Rayfield.
]]
local candidates = {
	"tools/esp_mock.lua",
	"esp_mock.lua",
	"./tools/esp_mock.lua",
	"./esp_mock.lua",
}

local Mock = nil
for _, candidate in ipairs(candidates) do
	local ok, result = pcall(dofile, candidate)
	if ok then
		Mock = result
		break
	end
end
if not Mock then
	error("no se encontró esp_mock.lua", 0)
end

-- autoTask = false: la GUI tiene un task.spawn con while true + task.wait,
-- que en el mock would correr en un bucle infinito. Con autoTask false
-- las corrutinas quedan pendientes y el test las maneja.
local ctx = Mock.install({ autoTask = false })
local Color3 = ctx.Color3
local Enum = ctx.Enum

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
	colorPickers = {},
	keybinds = {},
	stats = {},
	texts = {},
	buttons = {},
	notifications = {},
	toasts = {},
	toggleHideCalls = 0,
}

--[[
	Handle de un elemento.

	La semántica viene de la documentación de Gen2 y no es la misma para
	todos:

	- toggle, slider, input: Set(valor, skipCallback?) dispara el callback
	- dropdown: .value es SIEMPRE una tabla, aunque el callback recibe la
	  opción suelta en modo simple
	- keybind: Set(valor, skipChanged?) dispara onChanged, nunca el
	  callback de pulsación
	- color picker: el callback recibe (color, alpha)
]]
local function makeHandle(kind, props)
	local handle = {
		__kind = kind,
		__props = props,
		value = props.value,
	}
	table.insert(registry[kind], handle)

	function handle:Set(value, skipCallback)
		if kind == "dropdowns" then
			-- el valor guardado siempre es una tabla
			local selection = type(value) == "table" and value or { value }
			self.value = selection
			if not skipCallback and self.__props.callback then
				-- en modo simple el callback recibe la opción suelta
				self.__props.callback(selection[1])
			end
			return self
		end

		if kind == "keybinds" then
			self.value = value
			if not skipCallback and self.__props.onChanged then
				self.__props.onChanged(value)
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

local function makeTab(name)
	local tab = {
		__name = name,
		CreateSection = function(_, sectionProps)
			local handle = { __kind = "sections", __props = sectionProps }
			table.insert(registry.sections, handle)
			return handle
		end,
		CreateToggle = function(_, props)
			return makeHandle("toggles", props)
		end,
		CreateSlider = function(_, props)
			return makeHandle("sliders", props)
		end,
		CreateDropdown = function(_, props)
			return makeHandle("dropdowns", props)
		end,
		CreateColorPicker = function(_, props)
			return makeHandle("colorPickers", props)
		end,
		CreateKeybind = function(_, props)
			return makeHandle("keybinds", props)
		end,
		CreateStat = function(_, props)
			return makeHandle("stats", props)
		end,
		CreateText = function(_, props)
			return makeHandle("texts", props)
		end,
		CreateButton = function(_, props)
			local handle = { __kind = "buttons", __props = props }
			table.insert(registry.buttons, handle)
			return handle
		end,
	}
	table.insert(registry.tabs, tab)
	return tab
end

local Rayfield = {}

function Rayfield:CreateWindow(props)
	local window = {
		__props = props,
		CreateTab = function(_, tabProps)
			return makeTab(tabProps and tabProps.name or "?")
		end,
		Notify = function(_, notifyProps)
			table.insert(registry.notifications, notifyProps)
		end,
		Toast = function(_, toastProps)
			table.insert(registry.toasts, toastProps)
		end,
		ToggleHide = function()
			registry.toggleHideCalls = registry.toggleHideCalls + 1
		end,
		Show = function() end,
		Hide = function() end,
	}
	table.insert(registry.windows, window)
	return window
end

--------------------------------------------------------------------------
-- checks
--------------------------------------------------------------------------

local failures = 0
local function check(label, condition, detail)
	if condition then
		print("ok   - " .. label)
	else
		failures = failures + 1
		print("FAIL - " .. label .. (detail and ("  [" .. tostring(detail) .. "]") or ""))
	end
end

-- 1) el motor
local chunk = assert(loadfile(ARTIFACT))
local ESP = chunk()

-- 2) la GUI, con Rayfield y el motor en el entorno
local env = getgenv and getgenv() or _G
env.Rayfield = Rayfield
env.ESP = ESP

local guiChunk = assert(loadfile(GUI))
local ok, err = pcall(guiChunk)
check("la GUI se ejecuta sin errores", ok, err)

-- ventana y tabs
check("la GUI crea una ventana", #registry.windows == 1, #registry.windows)
check("la ventana se llama ESP", registry.windows[1] and registry.windows[1].__props.name == "ESP")
check("la GUI crea cuatro tabs", #registry.tabs == 4, #registry.tabs)

local tabNames = {}
for _, tab in ipairs(registry.tabs) do
	table.insert(tabNames, tab.__name)
end
check("los tabs son ESP, Hitbox, Objetos y Ajustes",
	table.concat(tabNames, ",") == "ESP,Hitbox,Objetos,Ajustes",
	table.concat(tabNames, ","))

check("la GUI crea toggles", #registry.toggles > 0, #registry.toggles)
check("la GUI crea sliders", #registry.sliders > 0, #registry.sliders)
check("la GUI crea dropdowns", #registry.dropdowns > 0, #registry.dropdowns)
check("la GUI crea color pickers", #registry.colorPickers > 0, #registry.colorPickers)
check("la GUI crea keybinds", #registry.keybinds > 0, #registry.keybinds)
check("la GUI crea botones", #registry.buttons > 0, #registry.buttons)

-- 3) cada control arranca con el valor de la configuración
local function initialMatchesConfig(handles, pathOf)
	for _, handle in ipairs(handles) do
		local path = pathOf(handle)
		if path then
			local expected = ESP:Get(path)
			if expected ~= handle.value then
				return false, path
			end
		end
	end
	return true
end

-- los toggles se crean con el valor de la config: se busca por nombre
local togglePaths = {
	["ESP"] = "esp.enabled",
	["Esqueleto"] = "esp.bones",
	["Punto en la cabeza"] = "esp.headDot",
	["Tracer"] = "esp.showTracer",
	["Snap line"] = "esp.snapLine",
	["Check de visibilidad"] = "esp.visibleCheck",
	["Nombre"] = "esp.showName",
	["Distancia"] = "esp.showDistance",
	["Vida"] = "esp.showHealth",
	["Arma en la mano"] = "esp.showTool",
	["Ping"] = "esp.showPing",
	["Contorno de texto"] = "esp.outlineText",
	["Solo enemigos"] = "esp.teamCheck",
	["Chams"] = "esp.chams",
	["Hitbox expander"] = "hitbox.enabled",
	["Raíz"] = "hitbox.useRoot",
	["Cabeza"] = "hitbox.useHead",
	["Torso"] = "hitbox.useTorso",
	["Extremidades"] = "hitbox.useLimb",
	["Ocultar hitbox"] = "hitbox.invisible",
	["Ocultar cuerpo"] = "hitbox.hideBody",
	["Mantener colisión"] = "hitbox.keepCollision",
	["Hitbox de cámara"] = "hitbox.cameraHitbox",
	["Hitbox de mira"] = "hitbox.lookHitbox",
	["ESP de objetos"] = "esp.items",
	["Indicador fuera de pantalla"] = "esp.offscreen",
	["Círculo de FOV"] = "esp.fovCircle",
}

local mismatched = nil
for _, handle in ipairs(registry.toggles) do
	local path = togglePaths[handle.__props.name]
	if path then
		local expected = ESP:Get(path)
		if expected ~= handle.value then
			mismatched = handle.__props.name .. " (" .. tostring(expected) .. " vs " .. tostring(handle.value) .. ")"
			break
		end
	end
end
check("los toggles arrancan con el valor de la config", mismatched == nil, mismatched)

-- 4) un toggle escribe en la configuración del motor
local function findToggle(name)
	for _, handle in ipairs(registry.toggles) do
		if handle.__props.name == name then
			return handle
		end
	end
	return nil
end

local esqueleto = findToggle("Esqueleto")
check("el toggle de esqueleto existe", esqueleto ~= nil)
esqueleto.__props.callback(true)
check("el toggle escribe en la config", ESP:Get("esp.bones") == true)
esqueleto.__props.callback(false)
check("el toggle apaga en la config", ESP:Get("esp.bones") == false)

-- 5) un slider escribe en la configuración
local function findSlider(name)
	for _, handle in ipairs(registry.sliders) do
		if handle.__props.name == name then
			return handle
		end
	end
	return nil
end

local escala = findSlider("Escala")
check("el slider de escala existe", escala ~= nil)
escala.__props.callback(6)
check("el slider escribe en la config", ESP:Get("hitbox.scale") == 6)

-- 6) un dropdown escribe en la configuración
local function findDropdown(name)
	for _, handle in ipairs(registry.dropdowns) do
		if handle.__props.name == name then
			return handle
		end
	end
	return nil
end

local objetivo = findDropdown("Objetivo")
check("el dropdown de objetivo existe", objetivo ~= nil)
objetivo.__props.callback("Local")
check("el dropdown escribe en la config", ESP:Get("hitbox.scope") == "Local")
objetivo.__props.callback("All")
check("el dropdown acepta las tres opciones", ESP:Get("hitbox.scope") == "All")

-- 7) un color picker escribe en la configuración
local function findColor(name)
	for _, handle in ipairs(registry.colorPickers) do
		if handle.__props.name == name then
			return handle
		end
	end
	return nil
end

local caja = findColor("Caja")
check("el color picker de caja existe", caja ~= nil)
local nuevoColor = Color3.fromRGB(10, 20, 30)
caja.__props.callback(nuevoColor)
check("el color picker escribe en la config", ESP:Get("esp.boxColor") == nuevoColor)

-- 8) un keybind escribe en la configuración
local function findKeybind(name)
	for _, handle in ipairs(registry.keybinds) do
		if handle.__props.name == name then
			return handle
		end
	end
	return nil
end

local toggleEsp = findKeybind("Toggle ESP")
check("el keybind de ESP existe", toggleEsp ~= nil)
toggleEsp.__props.onChanged(Enum.KeyCode.G)
check("el keybind escribe en la config", ESP:Get("keys.esp") == Enum.KeyCode.G)

-- 9) sincronización inversa: la config mueve el control
local bonesToggle = findToggle("Esqueleto")
ESP:Set("esp.bones", true)
check("la config mueve el toggle", bonesToggle.value == true, bonesToggle.value)

-- 10) el atajo de panel llama a ToggleHide
ESP:TogglePanel()
check("el atajo de panel llama a ToggleHide", registry.toggleHideCalls == 1, registry.toggleHideCalls)

-- 11) los botones de configuración responden
local function findButton(name)
	for _, handle in ipairs(registry.buttons) do
		if handle.__props.name == name then
			return handle
		end
	end
	return nil
end

local guardar = findButton("Guardar configuración")
check("el botón de guardar existe", guardar ~= nil)
guardar.__props.callback()
check("el botón de guardar notifica", #registry.notifications > 0, #registry.notifications)

local restaurar = findButton("Restaurar hitbox ahora")
check("el botón de restaurar existe", restaurar ~= nil)
restaurar.__props.callback()
check("el botón de restaurar notifica", #registry.notifications > 1, #registry.notifications)

-- 12) el motor no trae GUI propia: la interfaz es Rayfield
check("el motor no trae GUI propia", ESP.GetPanel == nil)

print("---")
print("fallos: " .. failures)
if failures > 0 then
	os.exit(1)
end
os.exit(0)
