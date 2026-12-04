--[[
	esp_rayfield.lua — GUI Rayfield Gen2 del motor ESP.

	Requiere, en este orden:

		1) Rayfield Gen2 (la librería real)
		   local Rayfield = loadstring(game:HttpGet("https://sirius.menu/gen2"))()
		2) el motor
		   loadstring(game:HttpGet("<URL>/roblox/esp_hitbox.lua"))()
		3) este script

	O, más simple: examples/esp_loader.lua, que carga las tres cosas con
	control de errores.

	El motor no trae GUI: esta ventana Rayfield es la interfaz. Cada
	elemento lee y escribe la configuración del motor, así que los atajos
	del motor y los controles de la ventana siempre muestran lo mismo.

	API de Rayfield Gen2 usada acá (v1.2.6, canal stable):

		Rayfield:CreateWindow({ name, subtitle, sidebarLayout, theme, showName })
		window:CreateTab({ name, icon })
		tab:CreateSection({ name })
		tab:CreateToggle({ name, description, value, callback(bool) })
		tab:CreateSlider({ name, range = {min, max}, value, increment, suffix, callback(v) })
		tab:CreateDropdown({ name, options, value, callback(opcion) })
		tab:CreateColorPicker({ name, color, callback(color, alpha) })
		tab:CreateKeybind({ name, value, onChanged(tecla) })
		tab:CreateStat({ name, value })         -- número
		tab:CreateText({ name, text })          -- texto libre
		tab:CreateButton({ name, callback() })
		window:Notify({ title, content, duration })
		window:ToggleHide()

	Todos los handles tienen .value y Set(valor, skipCallback?).

	Persistencia: la maneja el motor (ESP:SaveConfig / ESP:LoadConfig),
	no Rayfield. Rayfield guardaría cada elemento por flag y el motor
	guarda la configuración completa; usar los dos a la vez hace que se
	pisen entre sí.
]]

local env = (type(getgenv) == "function" and getgenv()) or _G

--[[
	Rayfield Gen2: si el loader no lo dejó en el entorno, se carga acá.
	El canal preview está en https://sirius.menu/gen2-preview.
]]
local RAYFIELD_URL = "https://sirius.menu/gen2"
if type(env.ESP_RAYFIELD_URL) == "string" and env.ESP_RAYFIELD_URL ~= "" then
	RAYFIELD_URL = env.ESP_RAYFIELD_URL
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
	error("[ESP] falta Rayfield Gen2 — " .. RAYFIELD_URL, 0)
end

local ESP = env.ESP
if not ESP then
	error("[ESP] falta el motor — cargá roblox/esp_hitbox.lua primero", 0)
end

--------------------------------------------------------------------------
-- helpers
--
-- handles[path] guarda el setter de cada elemento: al cambiar la config
-- desde afuera (por ejemplo, con los atajos) el control se mueve sin
-- disparar el callback otra vez.
--------------------------------------------------------------------------

local handles = {}
local paths = {}

local function register(path, setter)
	handles[path] = setter
	table.insert(paths, path)
end

--[[
	Recarga todos los controles con el valor actual de la configuración.
	Se usa después de un ResetConfig.
]]
local function resyncAll()
	for _, path in ipairs(paths) do
		local setter = handles[path]
		local value = ESP:Get(path)
		if setter and value ~= nil then
			pcall(setter, value)
		end
	end
end

local function toggle(tab, name, path, description)
	local handle = tab:CreateToggle({
		name = name,
		description = description,
		value = ESP:Get(path) == true,
		callback = function(on)
			ESP:Set(path, on == true)
		end,
	})

	register(path, function(value)
		handle:Set(value == true, true)
	end)

	return handle
end

local function slider(tab, name, path, range, step, suffix, description)
	local handle = tab:CreateSlider({
		name = name,
		description = description,
		range = range,
		value = ESP:Get(path),
		increment = step,
		suffix = suffix,
		callback = function(value)
			ESP:Set(path, value)
		end,
	})

	register(path, function(value)
		handle:Set(value, true)
	end)

	return handle
end

local function dropdown(tab, name, path, options, description)
	local handle = tab:CreateDropdown({
		name = name,
		description = description,
		options = options,
		value = ESP:Get(path),
		callback = function(option)
			-- en modo simple el callback recibe la opción suelta
			if type(option) == "table" then
				option = option[1]
			end
			ESP:Set(path, option)
		end,
	})

	register(path, function(value)
		-- el .value de un dropdown siempre es una tabla; la opción suelta
		-- es lo que entiende el callback. Se comparan los dos y se
		-- escribe con la forma que el handle acepte.
		local current = handle.value
		if type(current) == "table" then
			current = current[1]
		end
		if current == value then
			return
		end

		local ok = pcall(function()
			handle:Set(value, true)
		end)
		if not ok then
			pcall(function()
				handle:Set({ value }, true)
			end)
		end
	end)

	return handle
end

local function colorPicker(tab, name, path, description)
	local handle = tab:CreateColorPicker({
		name = name,
		description = description,
		color = ESP:Get(path),
		callback = function(color)
			ESP:Set(path, color)
		end,
	})

	register(path, function(value)
		handle:Set(value, true)
	end)

	return handle
end

local function keybind(tab, name, path, description)
	local handle = tab:CreateKeybind({
		name = name,
		description = description,
		value = ESP:Get(path),
		onChanged = function(key)
			ESP:Set(path, key)
		end,
	})

	-- el segundo argumento de Set saltea onChanged
	register(path, function(value)
		handle:Set(value, true)
	end)

	return handle
end

--------------------------------------------------------------------------
-- ventana
--------------------------------------------------------------------------

local window = Rayfield:CreateWindow({
	name = "ESP",
	subtitle = "ESP + hitbox expander",
	sidebarLayout = true,
	theme = "cobalt",
	showName = "ESP",
})

--------------------------------------------------------------------------
-- tab: ESP
--------------------------------------------------------------------------

local espTab = window:CreateTab({ name = "ESP" })

espTab:CreateSection({ name = "General" })

toggle(espTab, "ESP", "esp.enabled", "Enciende o apaga todo el overlay.")
toggle(espTab, "Esqueleto", "esp.bones", "Dibuja las líneas entre las partes del rig.")
toggle(espTab, "Punto en la cabeza", "esp.headDot")
toggle(espTab, "Tracer", "esp.showTracer", "Línea desde el borde inferior de la pantalla.")
toggle(espTab, "Snap line", "esp.snapLine", "Línea que termina en los pies del objetivo.")
toggle(espTab, "Check de visibilidad", "esp.visibleCheck",
	"Cambia el color si el objetivo está tapado por geometría.")

espTab:CreateSection({ name = "Texto" })

toggle(espTab, "Nombre", "esp.showName")
toggle(espTab, "Distancia", "esp.showDistance")
toggle(espTab, "Vida", "esp.showHealth")
toggle(espTab, "Arma en la mano", "esp.showTool")
toggle(espTab, "Ping", "esp.showPing", "Latencia del jugador en ms.")
toggle(espTab, "Contorno de texto", "esp.outlineText")

espTab:CreateSection({ name = "Filtros" })

toggle(espTab, "Solo enemigos", "esp.teamCheck", "Oculta a los compañeros de equipo.")
slider(espTab, "Distancia máxima", "esp.maxDistance", { 0, 5000 }, 25, " studs", "0 = sin límite.")
slider(espTab, "FOV máximo", "esp.maxFOV", { 0, 2000 }, 5, " studs", "0 = sin límite.")

espTab:CreateSection({ name = "Estilo" })

dropdown(espTab, "Caja", "esp.boxStyle", { "Full", "Corners" })
dropdown(espTab, "Render", "esp.renderMode", { "Auto", "Drawing", "Gui" },
	"Auto usa la librería Drawing del executor; Gui dibuja con instancias de Roblox.")
slider(espTab, "Grosor", "esp.thickness", { 1, 6 }, 1, " px")
slider(espTab, "Esquinas", "esp.cornerSize", { 2, 80 }, 2, " px")

espTab:CreateSection({ name = "Colores" })

colorPicker(espTab, "Caja", "esp.boxColor")
colorPicker(espTab, "Tracer", "esp.tracerColor")
colorPicker(espTab, "Huesos", "esp.boneColor")
colorPicker(espTab, "Nombre", "esp.nameColor")
colorPicker(espTab, "Visible", "esp.visibleColor")
colorPicker(espTab, "Tapado", "esp.hiddenColor")

espTab:CreateSection({ name = "Chams" })

toggle(espTab, "Chams", "esp.chams",
	"Resalta el personaje con Highlight de Roblox: se ve a través de las paredes.")
colorPicker(espTab, "Color de chams", "esp.chamsColor")
slider(espTab, "Transparencia", "esp.chamsTransparency", { 0, 1 }, 0.05, "")
toggle(espTab, "Contorno", "esp.chamsOutline")
colorPicker(espTab, "Color del contorno", "esp.chamsOutlineColor")
slider(espTab, "Transparencia del contorno", "esp.chamsOutlineTransparency", { 0, 1 }, 0.05, "")

--------------------------------------------------------------------------
-- tab: Hitbox
--------------------------------------------------------------------------

local hitboxTab = window:CreateTab({ name = "Hitbox" })

hitboxTab:CreateSection({ name = "General" })

toggle(hitboxTab, "Hitbox expander", "hitbox.enabled")
dropdown(hitboxTab, "Objetivo", "hitbox.scope", { "Local", "Enemies", "All" },
	"Local: tu personaje (replica al server). Enemies: los demás solo en tu cliente.")
dropdown(hitboxTab, "Partes", "hitbox.partMode", { "Root", "Body", "Custom" },
	"Root: solo la raíz. Body: raíz, torso, cabeza y extremidades.")

hitboxTab:CreateSection({ name = "Grupos (Custom)" })

toggle(hitboxTab, "Raíz", "hitbox.useRoot")
toggle(hitboxTab, "Cabeza", "hitbox.useHead")
toggle(hitboxTab, "Torso", "hitbox.useTorso")
toggle(hitboxTab, "Extremidades", "hitbox.useLimb")

hitboxTab:CreateSection({ name = "Escala" })

slider(hitboxTab, "Escala", "hitbox.scale", { 0.25, 20 }, 0.25, "x",
	"Por debajo de 1 achica la hitbox: sos un blanco más chico.")
slider(hitboxTab, "Boost de cabeza", "hitbox.headBoost", { 0.25, 10 }, 0.25, "x")
slider(hitboxTab, "Boost de torso", "hitbox.torsoBoost", { 0.25, 10 }, 0.25, "x")
slider(hitboxTab, "Boost de extremidades", "hitbox.limbBoost", { 0.25, 10 }, 0.25, "x")
slider(hitboxTab, "Suavizado", "hitbox.smooth", { 0, 0.95 }, 0.05, "",
	"0 = cambio instantáneo, 0.9 = crecimiento lento.")

hitboxTab:CreateSection({ name = "Visibilidad" })

toggle(hitboxTab, "Ocultar hitbox", "hitbox.invisible", "Oculta la raíz (ya es invisible de fábrica).")
toggle(hitboxTab, "Ocultar cuerpo", "hitbox.hideBody",
	"Oculta torso, cabeza y extremidades. Con scope Local tu avatar queda invisible para los demás.")
toggle(hitboxTab, "Mantener colisión", "hitbox.keepCollision",
	"Con la colisión apagada tu personaje puede caer al vacío.")

hitboxTab:CreateSection({ name = "Cámara" })

toggle(hitboxTab, "Hitbox de cámara", "hitbox.cameraHitbox",
	"Parte invisible anclada a la cámara. Solo sirve con hit detection del cliente.")
slider(hitboxTab, "Tamaño de cámara", "hitbox.cameraHitboxSize", { 1, 100 }, 1, " studs")
slider(hitboxTab, "Offset de cámara", "hitbox.cameraHitboxOffset", { -50, 50 }, 1, " studs")
toggle(hitboxTab, "Hitbox de mira", "hitbox.lookHitbox",
	"Parte invisible en el punto de mira, a distancia fija de la cámara.")
slider(hitboxTab, "Tamaño de mira", "hitbox.lookHitboxSize", { 0.5, 50 }, 0.5, " studs")
slider(hitboxTab, "Distancia de mira", "hitbox.lookHitboxDistance", { 1, 500 }, 1, " studs")

hitboxTab:CreateButton({
	name = "Restaurar hitbox ahora",
	callback = function()
		ESP:RestoreHitbox()
		window:Notify({ title = "ESP", content = "Hitboxes restauradas", duration = 2 })
	end,
})

--------------------------------------------------------------------------
-- tab: Objetos
--------------------------------------------------------------------------

local itemsTab = window:CreateTab({ name = "Objetos" })

itemsTab:CreateSection({ name = "Objetos sueltos" })

toggle(itemsTab, "ESP de objetos", "esp.items", "Marca las herramientas tiradas en el mundo.")
slider(itemsTab, "Distancia máxima", "esp.itemsMaxDistance", { 0, 2000 }, 25, " studs")
colorPicker(itemsTab, "Color de objeto", "esp.itemColor")

itemsTab:CreateSection({ name = "Indicadores" })

toggle(itemsTab, "Indicador fuera de pantalla", "esp.offscreen",
	"Flecha en el borde de la pantalla cuando el objetivo no entra en cuadro.")
colorPicker(itemsTab, "Color del indicador", "esp.offscreenColor")
toggle(itemsTab, "Círculo de FOV", "esp.fovCircle", "Solo se dibuja si hay un FOV máximo configurado.")
colorPicker(itemsTab, "Color del círculo", "esp.fovCircleColor")
toggle(itemsTab, "Punto en la cabeza", "esp.headDot")
slider(itemsTab, "Tamaño del punto", "esp.headDotSize", { 1, 30 }, 1, " px")
colorPicker(itemsTab, "Color del punto", "esp.headDotColor")

--------------------------------------------------------------------------
-- tab: Ajustes
--------------------------------------------------------------------------

local settingsTab = window:CreateTab({ name = "Ajustes" })

settingsTab:CreateSection({ name = "Atajos" })

keybind(settingsTab, "Toggle ESP", "keys.esp", "Prendé y apagá el overlay.")
keybind(settingsTab, "Toggle hitbox", "keys.hitbox")
keybind(settingsTab, "Mostrar panel", "keys.panel", "Muestra u oculta esta ventana.")

settingsTab:CreateSection({ name = "Estado" })

local playerStat = settingsTab:CreateStat({ name = "Jugadores", value = 0 })
local statusText = settingsTab:CreateText({
	name = "Estado",
	text = "ESP: on · Render: Auto · Hitbox: off",
})

settingsTab:CreateSection({ name = "Configuración" })

settingsTab:CreateButton({
	name = "Guardar configuración",
	callback = function()
		local ok = ESP:SaveConfig()
		window:Notify({
			title = "ESP",
			content = ok and "Configuración guardada" or "El executor no tiene writefile",
			duration = 3,
		})
	end,
})

settingsTab:CreateButton({
	name = "Cargar configuración",
	callback = function()
		local applied = ESP:LoadConfig()
		window:Notify({
			title = "ESP",
			content = applied > 0 and ("Cargadas " .. applied .. " claves") or "No hay configuración guardada",
			duration = 3,
		})
	end,
})

settingsTab:CreateButton({
	name = "Volver a los defaults",
	callback = function()
		ESP:ResetConfig()
		window:Notify({ title = "ESP", content = "Configuración reseteada", duration = 2 })
	end,
})

--------------------------------------------------------------------------
-- sincronización
--
-- La config puede cambiar desde los atajos del motor: los elementos de
-- Rayfield se actualizan sin disparar el callback (segundo argumento
-- true).
--------------------------------------------------------------------------

ESP:OnChanged(function(path, value)
	-- "config" es el aviso de ResetConfig(): hay que recargar todo
	if path == "config" then
		resyncAll()
		return
	end

	local setter = handles[path]
	if not setter then
		return
	end
	local ok, err = pcall(setter, value)
	if not ok then
		warn("[ESP] no se pudo sincronizar " .. path .. ": " .. tostring(err))
	end
end)

-- el atajo de panel lo maneja la GUI
ESP:OnPanelToggle(function()
	window:ToggleHide()
end)

-- estado en vivo
task.spawn(function()
	while true do
		local players = #game:GetService("Players"):GetPlayers() - 1
		playerStat:Set(players)
		statusText:Set(string.format(
			"ESP: %s · Render: %s · Hitbox: %s",
			ESP:Get("esp.enabled") and "on" or "off",
			tostring(ESP:Get("esp.renderMode")),
			ESP:Get("hitbox.enabled") and tostring(ESP:Get("hitbox.scope")) or "off"
		))
		task.wait(0.5)
	end
end)

print("[ESP] GUI Rayfield Gen2 lista")
