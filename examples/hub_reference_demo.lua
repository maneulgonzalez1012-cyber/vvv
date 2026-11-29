--[[
	hub_reference_demo.lua — layout inspirado en el hub de referencia
	(panel flotante, sidebar, Items con toggles Headless / Korblox).

	Cargar:
		local REPO = "https://raw.githubusercontent.com/maneulgonzalez1012-cyber/vvv/<SHA>"
		loadstring(game:HttpGet(REPO .. "/roblox/nova.lua"))()
		loadstring(game:HttpGet(REPO .. "/examples/hub_reference_demo.lua"))()
]]

local env = (type(getgenv) == "function" and getgenv()) or _G
local NOVA = env.NOVA
if not NOVA then
	error("[NOVA] carga nova.lua antes que hub_reference_demo")
end

-- Tema de la referencia: oscuro + toggles blancos
NOVA:SetTheme("Hub")

local UI = NOVA:CreateWindow({
	Title = "HUB",
	Subtitle = "NOVA · referencia",
	Theme = "Hub",
	Size = UDim2.fromOffset(520, 360),
})

------------------------------------------------------------------------
-- sidebar tabs (mismas categorías visuales de la captura)
------------------------------------------------------------------------

local function makeItemsTab()
	local tab = UI:CreateTab({ Name = "Items", Icon = "box" })

	tab:CreateSection("Items")

	tab:CreateToggle({
		Name = "Aplicar Headless",
		Description = "Headless visual",
		Default = false,
		Callback = function(on)
			UI:Notify({
				title = "Headless",
				content = on and "activado" or "desactivado",
				kind = on and "success" or nil,
				duration = 2,
			})
		end,
	end)

	tab:CreateToggle({
		Name = "Aplicar Korblox",
		Description = "Korblox visual",
		Default = false,
		Callback = function(on)
			UI:Notify({
				title = "Korblox",
				content = on and "activado" or "desactivado",
				kind = on and "success" or nil,
				duration = 2,
		end,
	end)

	return tab
end

-- tabs en el orden de la referencia
UI:CreateTab({ Name = "Search", Icon = "search" }):CreateParagraph({
	Text = "Buscador global (placeholder). Usa Ctrl+K para el Command Palette.",
})

UI:CreateTab({ Name = "Guardado", Icon = "bookmark" }):CreateParagraph({
	Text = "Configs guardadas aparecerán aquí.",
})

UI:CreateTab({ Name = "Musica", Icon = "music" }):CreateParagraph({
	Text = "Controles de audio / playlist.",
})

UI:CreateTab({ Name = "Fondos", Icon = "image" }):CreateParagraph({
	Text = "Fondos de menú y wallpapers.",
})

UI:CreateTab({ Name = "Fondos+", Icon = "image" }):CreateParagraph({
	Text = "Fondos premium.",
})

UI:CreateTab({ Name = "Emotes", Icon = "smile" }):CreateParagraph({
	Text = "Emotes y animaciones.",
})

local items = makeItemsTab()

UI:CreateTab({ Name = "Comunidad", Icon = "users" }):CreateParagraph({
	Text = "Links y discord de la comunidad.",
})

UI:CreateTab({ Name = "Owner", Icon = "crown" }):CreateParagraph({
	Text = "Opciones de owner / staff.",
})

UI:Notify({
	title = "HUB",
	content = "Referencia aplicada · tema Hub · RightShift oculta",
	duration = 4,
})

return UI
