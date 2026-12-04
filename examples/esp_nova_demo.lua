--[[
	esp_nova_demo.lua — ESP + hitbox expander controlado desde NOVA UI.

	Orden de carga:

		1) roblox/nova.lua          -> getgenv().NOVA
		2) roblox/esp_hitbox.lua    -> getgenv().ESP  (se autostartea)
		3) examples/esp_nova_demo.lua

	El motor no trae GUI propia: la interfaz principal es Rayfield Gen2
	(examples/esp_rayfield.lua). Esta demo es la alternativa para quien ya
	usa NOVA UI: arma el control con los componentes del framework (toggle,
	slider, dropdown, color picker, keybind).

		loadstring(game:HttpGet("<URL>/roblox/nova.lua"))()
		loadstring(game:HttpGet("<URL>/roblox/esp_hitbox.lua"))()
		loadstring(game:HttpGet("<URL>/examples/esp_nova_demo.lua"))()
]]

local NOVA = getgenv().NOVA
if not NOVA then
	error("[ESP] carga nova.lua antes que el demo", 0)
end

local ESP = getgenv().ESP
if not ESP then
	error("[ESP] carga esp_hitbox.lua antes que el demo", 0)
end

------------------------------------------------------------------------
-- helpers
--
-- El estado vive en el motor (ESP:Get / ESP:Set). Los componentes de
-- NOVA arrancan con el valor actual y escriben de vuelta con Set.
------------------------------------------------------------------------

local function toggle(tab, name, path, tooltip)
	return tab:CreateToggle({
		Name = name,
		Default = ESP:Get(path) == true,
		Tooltip = tooltip,
		Callback = function(on)
			ESP:Set(path, on == true)
		end,
	})
end

local function slider(tab, name, path, minValue, maxValue, step, suffix, tooltip)
	return tab:CreateSlider({
		Name = name,
		Min = minValue,
		Max = maxValue,
		Step = step,
		Decimals = step < 1 and 2 or 0,
		Default = ESP:Get(path),
		Suffix = suffix or "",
		Tooltip = tooltip,
		Callback = function(value)
			ESP:Set(path, value)
		end,
	})
end

local function dropdown(tab, name, path, options, tooltip)
	return tab:CreateDropdown({
		Name = name,
		Options = options,
		Default = ESP:Get(path),
		Tooltip = tooltip,
		Callback = function(option)
			ESP:Set(path, option)
		end,
	})
end

local function colorPicker(tab, name, path)
	return tab:CreateColorPicker({
		Name = name,
		Default = ESP:Get(path),
		Callback = function(color)
			ESP:Set(path, color)
		end,
	})
end

local function keybind(tab, name, path)
	return tab:CreateKeybind({
		Name = name,
		Default = ESP:Get(path),
		Callback = function(keyCode)
			ESP:Set(path, keyCode)
		end,
	})
end

------------------------------------------------------------------------
-- ventana
------------------------------------------------------------------------

local UI = NOVA:CreateWindow({
	Title = "ESP",
	Subtitle = "ESP + hitbox expander",
	Theme = "Midnight",
	Size = UDim2.fromOffset(760, 520),
})

------------------------------------------------------------------------
-- tab: ESP
------------------------------------------------------------------------

local espTab = UI:CreateTab({ Name = "ESP", Icon = "target" })

espTab:CreateParagraph({
	Text = "ESP de jugadores: caja, vida, nombre, distancia y tracer. Los filtros se aplican en studs; 0 = sin límite.",
})

espTab:CreateSection("General")

toggle(espTab, "ESP", "esp.enabled", "Enciende o apaga todo el overlay.")
toggle(espTab, "Nombre", "esp.showName")
toggle(espTab, "Distancia", "esp.showDistance")
toggle(espTab, "Vida", "esp.showHealth")
toggle(espTab, "Tracer", "esp.showTracer", "Línea desde el centro inferior de la pantalla.")
toggle(espTab, "Esqueleto", "esp.bones", "Dibuja las líneas entre las partes del rig.")
toggle(espTab, "Punto en la cabeza", "esp.headDot")
toggle(espTab, "Chams", "esp.chams", "Resalta el personaje: se ve a través de las paredes.")
toggle(espTab, "Fuera de pantalla", "esp.offscreen", "Flecha cuando el objetivo no entra en cuadro.")
toggle(espTab, "Objetos", "esp.items", "Marca las herramientas tiradas en el mundo.")
toggle(espTab, "Solo enemigos", "esp.teamCheck", "Oculta a los compañeros de equipo.")
toggle(espTab, "Check visible", "esp.visibleCheck", "Cambia el color si el objetivo está tapado por geometría.")

espTab:CreateSection("Filtros")

slider(espTab, "Distancia máxima", "esp.maxDistance", 0, 5000, 25, " studs")
slider(espTab, "FOV máximo", "esp.maxFOV", 0, 2000, 5, " studs")
slider(espTab, "Grosor de línea", "esp.thickness", 1, 6, 1)
slider(espTab, "Tamaño de esquinas", "esp.cornerSize", 2, 80, 2, " px")
slider(espTab, "Distancia de objetos", "esp.itemsMaxDistance", 0, 2000, 25, " studs")

espTab:CreateSection("Estilo")

dropdown(espTab, "Caja", "esp.boxStyle", { "Full", "Corners" })
dropdown(espTab, "Render", "esp.renderMode", { "Auto", "Drawing", "Gui" },
	"Auto usa la librería Drawing del executor; Gui dibuja con instancias de Roblox.")
colorPicker(espTab, "Color de caja", "esp.boxColor")
colorPicker(espTab, "Color de tracer", "esp.tracerColor")
colorPicker(espTab, "Color de huesos", "esp.boneColor")
colorPicker(espTab, "Color de nombre", "esp.nameColor")
colorPicker(espTab, "Color de chams", "esp.chamsColor")

------------------------------------------------------------------------
-- tab: hitbox
------------------------------------------------------------------------

local hitboxTab = UI:CreateTab({ Name = "Hitbox", Icon = "box" })

hitboxTab:CreateParagraph({
	Text = "Expande las hitboxes. Local modifica tu personaje (replica al server); Enemies modifica a los demás solo en tu cliente (no replica).",
})

hitboxTab:CreateSection("General")

toggle(hitboxTab, "Hitbox expander", "hitbox.enabled")
dropdown(hitboxTab, "Objetivo", "hitbox.scope", { "Local", "Enemies", "All" },
	"Local: tu personaje (replica). Enemies: los demás en tu cliente (no replica).")
dropdown(hitboxTab, "Partes", "hitbox.partMode", { "Root", "Body", "Custom" },
	"Root: solo HumanoidRootPart. Body: torso, cabeza y extremidades. Custom: cada grupo por separado.")
slider(hitboxTab, "Escala", "hitbox.scale", 0.25, 20, 0.25, "x",
	"Por debajo de 1 achica la hitbox: sos un blanco más chico.")
slider(hitboxTab, "Boost de cabeza", "hitbox.headBoost", 0.25, 10, 0.25, "x")
slider(hitboxTab, "Boost de torso", "hitbox.torsoBoost", 0.25, 10, 0.25, "x")
slider(hitboxTab, "Boost de extremidades", "hitbox.limbBoost", 0.25, 10, 0.25, "x")
slider(hitboxTab, "Suavizado", "hitbox.smooth", 0, 0.95, 0.05, "",
	"0 = cambio instantáneo, 0.9 = crecimiento lento.")

hitboxTab:CreateSection("Grupos (Custom)")

toggle(hitboxTab, "Raíz", "hitbox.useRoot")
toggle(hitboxTab, "Cabeza", "hitbox.useHead")
toggle(hitboxTab, "Torso", "hitbox.useTorso")
toggle(hitboxTab, "Extremidades", "hitbox.useLimb")

hitboxTab:CreateSection("Visibilidad y colisión")

toggle(hitboxTab, "Ocultar hitbox", "hitbox.invisible",
	"Oculta la raíz (de fábrica es invisible).")
toggle(hitboxTab, "Ocultar cuerpo", "hitbox.hideBody",
	"Oculta torso, cabeza y extremidades. Con scope Local esto deja tu avatar invisible para los demás.")
toggle(hitboxTab, "Mantener colisión", "hitbox.keepCollision",
	"Con la colisión apagada tu personaje puede caer al vacío.")

hitboxTab:CreateSection("Cámara")

toggle(hitboxTab, "Hitbox de cámara", "hitbox.cameraHitbox",
	"Parte invisible anclada a la cámara. Solo sirve con hit detection del cliente.")
slider(hitboxTab, "Tamaño", "hitbox.cameraHitboxSize", 1, 100, 1, " studs")
slider(hitboxTab, "Offset", "hitbox.cameraHitboxOffset", -50, 50, 1, " studs")
toggle(hitboxTab, "Hitbox de mira", "hitbox.lookHitbox",
	"Parte invisible en el punto de mira, a distancia fija de la cámara.")
slider(hitboxTab, "Tamaño de mira", "hitbox.lookHitboxSize", 0.5, 50, 0.5, " studs")
slider(hitboxTab, "Distancia de mira", "hitbox.lookHitboxDistance", 1, 500, 1, " studs")

hitboxTab:CreateButton({
	Name = "Restaurar hitbox ahora",
	Callback = function()
		ESP:RestoreHitbox()
		UI:Notify({ title = "ESP", content = "Hitboxes restauradas", duration = 2 })
	end,
})

------------------------------------------------------------------------
-- tab: teclas
------------------------------------------------------------------------

local keysTab = UI:CreateTab({ Name = "Teclas", Icon = "key" })

keysTab:CreateParagraph({
	Text = "Click en una tecla para reasignarla. El motor escucha las teclas globalmente: funcionan con la ventana oculta.",
})

keybind(keysTab, "Toggle ESP", "keys.esp")
keybind(keysTab, "Toggle hitbox", "keys.hitbox")
keybind(keysTab, "Mostrar panel", "keys.panel")

keysTab:CreateButton({
	Name = "Guardar configuración",
	Callback = function()
		local ok = ESP:SaveConfig()
		UI:Notify({
			title = "ESP",
			content = ok and "Configuración guardada" or "El executor no tiene writefile",
			duration = 3,
		})
	end,
})

keysTab:CreateButton({
	Name = "Cargar configuración",
	Callback = function()
		local applied = ESP:LoadConfig()
		UI:Notify({
			title = "ESP",
			content = applied > 0 and ("Cargadas " .. applied .. " claves") or "No hay configuración guardada",
			duration = 3,
		})
	end,
})

keysTab:CreateButton({
	Name = "Volver a los defaults",
	Callback = function()
		ESP:ResetConfig()
		UI:Notify({ title = "ESP", content = "Configuración reseteada", duration = 2 })
	end,
})

keysTab:CreateButton({
	Name = "Recargar componentes",
	Callback = function()
		UI:Notify({
			title = "ESP",
			content = "Cerrá y abrí la ventana para ver los valores nuevos",
			duration = 3,
		})
	end,
})

------------------------------------------------------------------------
-- estado en vivo
------------------------------------------------------------------------

local status = keysTab:CreateParagraph({ Text = "" })

local function describe()
	local players = #game:GetService("Players"):GetPlayers() - 1
	local scope = ESP:Get("hitbox.scope")
	local scale = ESP:Get("hitbox.scale")
	status:Set(string.format(
		"Objetivos en el juego: %d · ESP: %s · Hitbox: %s (%.2fx)",
		players,
		ESP:Get("esp.enabled") and "on" or "off",
		ESP:Get("hitbox.enabled") and scope or "off",
		tonumber(scale) or 1
	))
end

ESP:OnChanged(function()
	describe()
end)

-- el atajo de panel del motor pide que la ventana de NOVA se oculte
ESP:OnPanelToggle(function()
	UI:Toggle()
end)

describe()

print("[ESP] listo — F: ESP · G: hitbox · RightShift: panel")
