--[[
	NovaUI.Core.Theme — motor de temas por tokens.

	Ningún componente conoce un color. Piden tokens por nombre y se repintan
	cuando el tema cambia. Eso es lo que hace que cambiar tema en runtime no
	sea un truco sino el caso normal.

	local Theme = Nova.Theme
	Theme.Use("Midnight")
	Theme.Get("Accent")              -- Color3
	Theme.Register("Mine", {...})    -- tema propio
	Theme.Export()                   -- string JSON-ish para compartir
	Theme.Import(str)                -- valida y registra
	Theme.OnChanged:Connect(fn)      -- repintar
]]

local Util = require(script.Parent.Util)
local Signal = require(script.Parent.Signal)

local Theme = {}

Theme.OnChanged = Signal.new()

------------------------------------------------------------------------
-- tokens
--
-- Contrato: un tema DEBE definir todos estos. Cualquier faltante se rellena
-- desde Midnight para que un tema importado a medias no deje huecos negros.
-- ------------------------------------------------------------------------

Theme.Tokens = {
	"Background", -- superficie de la ventana
	"Surface", -- tarjeta de elemento
	"SurfaceHover",
	"SurfaceActive",
	"Sidebar", -- rail de pestañas
	"Topbar",
	"Stroke", -- borde de 1px
	"StrokeFocus",
	"Text",
	"TextDim",
	"TextMuted",
	"Accent",
	"AccentHover",
	"AccentGlow", -- para sombras y degradados
	"Success",
	"Warning",
	"Danger",
	"Glass", -- tinte translúcido encima de todo
	"GlassAlpha", -- 0..1, transparencia de las capas de vidrio
	"Shadow",
	"Radius", -- number
	"Spacing", -- number
	"FontBody", -- Enum.Font
	"FontHeading",
}

Theme.Themes = {}

local function mk(t)
	return t
end

Theme.Themes.Midnight = mk({
	Background = Color3.fromRGB(12, 13, 20),
	Surface = Color3.fromRGB(21, 23, 33),
	SurfaceHover = Color3.fromRGB(28, 31, 44),
	SurfaceActive = Color3.fromRGB(35, 39, 55),
	Sidebar = Color3.fromRGB(16, 17, 25),
	Topbar = Color3.fromRGB(16, 17, 25),
	Stroke = Color3.fromRGB(40, 43, 58),
	StrokeFocus = Color3.fromRGB(96, 106, 140),
	Text = Color3.fromRGB(236, 238, 245),
	TextDim = Color3.fromRGB(155, 161, 178),
	TextMuted = Color3.fromRGB(104, 111, 130),
	Accent = Color3.fromRGB(124, 156, 255),
	AccentHover = Color3.fromRGB(150, 176, 255),
	AccentGlow = Color3.fromRGB(88, 118, 220),
	Success = Color3.fromRGB(94, 214, 146),
	Warning = Color3.fromRGB(240, 190, 96),
	Danger = Color3.fromRGB(232, 100, 108),
	Glass = Color3.fromRGB(255, 255, 255),
	GlassAlpha = 0.04,
	Shadow = Color3.fromRGB(0, 0, 0),
	Radius = 10,
	Spacing = 8,
	FontBody = Enum.Font.Gotham,
	FontHeading = Enum.Font.GothamBold,
})

Theme.Themes.Obsidian = mk({
	Background = Color3.fromRGB(8, 8, 9),
	Surface = Color3.fromRGB(16, 16, 18),
	SurfaceHover = Color3.fromRGB(23, 23, 26),
	SurfaceActive = Color3.fromRGB(30, 30, 34),
	Sidebar = Color3.fromRGB(11, 11, 13),
	Topbar = Color3.fromRGB(11, 11, 13),
	Stroke = Color3.fromRGB(33, 33, 38),
	StrokeFocus = Color3.fromRGB(90, 90, 100),
	Text = Color3.fromRGB(240, 240, 242),
	TextDim = Color3.fromRGB(150, 150, 156),
	TextMuted = Color3.fromRGB(98, 98, 104),
	Accent = Color3.fromRGB(216, 216, 224),
	AccentHover = Color3.fromRGB(240, 240, 248),
	AccentGlow = Color3.fromRGB(120, 120, 130),
	Success = Color3.fromRGB(120, 210, 150),
	Warning = Color3.fromRGB(230, 190, 110),
	Danger = Color3.fromRGB(220, 105, 110),
	Glass = Color3.fromRGB(255, 255, 255),
	GlassAlpha = 0.03,
	Shadow = Color3.fromRGB(0, 0, 0),
	Radius = 8,
	Spacing = 8,
	FontBody = Enum.Font.Gotham,
	FontHeading = Enum.Font.GothamBold,
})

Theme.Themes.Aurora = mk({
	Background = Color3.fromRGB(10, 18, 20),
	Surface = Color3.fromRGB(17, 30, 34),
	SurfaceHover = Color3.fromRGB(23, 40, 45),
	SurfaceActive = Color3.fromRGB(29, 50, 56),
	Sidebar = Color3.fromRGB(12, 23, 26),
	Topbar = Color3.fromRGB(12, 23, 26),
	Stroke = Color3.fromRGB(34, 56, 62),
	StrokeFocus = Color3.fromRGB(80, 140, 148),
	Text = Color3.fromRGB(230, 245, 244),
	TextDim = Color3.fromRGB(150, 180, 178),
	TextMuted = Color3.fromRGB(100, 128, 128),
	Accent = Color3.fromRGB(98, 226, 190),
	AccentHover = Color3.fromRGB(130, 244, 210),
	AccentGlow = Color3.fromRGB(60, 170, 145),
	Success = Color3.fromRGB(120, 235, 170),
	Warning = Color3.fromRGB(240, 205, 120),
	Danger = Color3.fromRGB(235, 120, 130),
	Glass = Color3.fromRGB(210, 255, 250),
	GlassAlpha = 0.05,
	Shadow = Color3.fromRGB(0, 0, 0),
	Radius = 12,
	Spacing = 9,
	FontBody = Enum.Font.Gotham,
	FontHeading = Enum.Font.GothamBold,
})

Theme.Themes.Cyberpunk = mk({
	Background = Color3.fromRGB(14, 8, 20),
	Surface = Color3.fromRGB(26, 14, 36),
	SurfaceHover = Color3.fromRGB(36, 20, 50),
	SurfaceActive = Color3.fromRGB(46, 26, 64),
	Sidebar = Color3.fromRGB(18, 10, 26),
	Topbar = Color3.fromRGB(18, 10, 26),
	Stroke = Color3.fromRGB(60, 30, 84),
	StrokeFocus = Color3.fromRGB(255, 70, 190),
	Text = Color3.fromRGB(245, 235, 255),
	TextDim = Color3.fromRGB(180, 150, 205),
	TextMuted = Color3.fromRGB(130, 100, 160),
	Accent = Color3.fromRGB(255, 66, 190),
	AccentHover = Color3.fromRGB(255, 110, 210),
	AccentGlow = Color3.fromRGB(120, 240, 255),
	Success = Color3.fromRGB(80, 240, 180),
	Warning = Color3.fromRGB(255, 210, 80),
	Danger = Color3.fromRGB(255, 80, 100),
	Glass = Color3.fromRGB(255, 120, 240),
	GlassAlpha = 0.06,
	Shadow = Color3.fromRGB(40, 0, 60),
	Radius = 6,
	Spacing = 8,
	FontBody = Enum.Font.Gotham,
	FontHeading = Enum.Font.GothamBold,
})

Theme.Themes.Minimal = mk({
	Background = Color3.fromRGB(250, 250, 251),
	Surface = Color3.fromRGB(255, 255, 255),
	SurfaceHover = Color3.fromRGB(244, 244, 246),
	SurfaceActive = Color3.fromRGB(236, 236, 240),
	Sidebar = Color3.fromRGB(244, 244, 247),
	Topbar = Color3.fromRGB(244, 244, 247),
	Stroke = Color3.fromRGB(226, 226, 232),
	StrokeFocus = Color3.fromRGB(150, 150, 160),
	Text = Color3.fromRGB(24, 24, 28),
	TextDim = Color3.fromRGB(90, 90, 100),
	TextMuted = Color3.fromRGB(140, 140, 150),
	Accent = Color3.fromRGB(32, 32, 36),
	AccentHover = Color3.fromRGB(54, 54, 60),
	AccentGlow = Color3.fromRGB(200, 200, 208),
	Success = Color3.fromRGB(40, 160, 90),
	Warning = Color3.fromRGB(200, 150, 40),
	Danger = Color3.fromRGB(210, 70, 80),
	Glass = Color3.fromRGB(0, 0, 0),
	GlassAlpha = 0.02,
	Shadow = Color3.fromRGB(0, 0, 0),
	Radius = 8,
	Spacing = 8,
	FontBody = Enum.Font.Gotham,
	FontHeading = Enum.Font.GothamBold,
})

Theme.Themes.AMOLED = mk({
	Background = Color3.fromRGB(0, 0, 0),
	Surface = Color3.fromRGB(9, 9, 10),
	SurfaceHover = Color3.fromRGB(16, 16, 18),
	SurfaceActive = Color3.fromRGB(24, 24, 26),
	Sidebar = Color3.fromRGB(0, 0, 0),
	Topbar = Color3.fromRGB(0, 0, 0),
	Stroke = Color3.fromRGB(26, 26, 28),
	StrokeFocus = Color3.fromRGB(120, 120, 126),
	Text = Color3.fromRGB(248, 248, 250),
	TextDim = Color3.fromRGB(160, 160, 166),
	TextMuted = Color3.fromRGB(105, 105, 110),
	Accent = Color3.fromRGB(116, 200, 255),
	AccentHover = Color3.fromRGB(150, 218, 255),
	AccentGlow = Color3.fromRGB(40, 110, 160),
	Success = Color3.fromRGB(100, 230, 150),
	Warning = Color3.fromRGB(245, 200, 100),
	Danger = Color3.fromRGB(240, 95, 105),
	Glass = Color3.fromRGB(255, 255, 255),
	GlassAlpha = 0.02,
	Shadow = Color3.fromRGB(0, 0, 0),
	Radius = 6,
	Spacing = 7,
	FontBody = Enum.Font.Gotham,
	FontHeading = Enum.Font.GothamBold,
})

Theme.Themes.Glass = mk({
	Background = Color3.fromRGB(18, 22, 32),
	Surface = Color3.fromRGB(38, 44, 60),
	SurfaceHover = Color3.fromRGB(48, 55, 74),
	SurfaceActive = Color3.fromRGB(58, 66, 88),
	Sidebar = Color3.fromRGB(28, 33, 46),
	Topbar = Color3.fromRGB(28, 33, 46),
	Stroke = Color3.fromRGB(120, 135, 165),
	StrokeFocus = Color3.fromRGB(180, 200, 240),
	Text = Color3.fromRGB(240, 245, 255),
	TextDim = Color3.fromRGB(175, 190, 215),
	TextMuted = Color3.fromRGB(130, 145, 170),
	Accent = Color3.fromRGB(140, 190, 255),
	AccentHover = Color3.fromRGB(170, 210, 255),
	AccentGlow = Color3.fromRGB(90, 140, 210),
	Success = Color3.fromRGB(130, 230, 180),
	Warning = Color3.fromRGB(250, 215, 130),
	Danger = Color3.fromRGB(250, 130, 140),
	Glass = Color3.fromRGB(255, 255, 255),
	GlassAlpha = 0.12,
	Shadow = Color3.fromRGB(0, 0, 0),
	Radius = 14,
	Spacing = 9,
	FontBody = Enum.Font.Gotham,
	FontHeading = Enum.Font.GothamBold,
})

------------------------------------------------------------------------
-- estado
------------------------------------------------------------------------

local currentName = "Midnight"
local current = Util.deepCopy(Theme.Themes.Midnight)
local isGlass = false

function Theme.Names(): { string }
	local out = {}
	for name in pairs(Theme.Themes) do
		table.insert(out, name)
	end
	table.sort(out)
	return out
end

function Theme.CurrentName(): string
	return currentName
end

-- Valida que un tema no deje tokens sin definir. Rellena desde los default.
local function normalize(def)
	local out = {}
	for _, token in ipairs(Theme.Tokens) do
		local v = def[token]
		if v == nil then
			v = Theme.Themes.Midnight[token]
		end
		out[token] = v
	end
	return out
end

function Theme.Use(name: string): boolean
	local def = Theme.Themes[name]
	if not def then
		warn("[NOVA] tema desconocido:", name)
		return false
	end
	currentName = name
	current = normalize(def)
	isGlass = name == "Glass"
	Theme.OnChanged:Fire(current, name)
	return true
end

function Theme.Get(token: string)
	return current[token]
end

function Theme.All()
	return current
end

-- Colores derivados. Los componentes piden "SurfaceHover" y no calculan nada.
function Theme.Derive(token: string, amount: number, lighten: boolean?): Color3
	local base = current[token]
	if typeof(base) ~= "Color3" then
		return base
	end
	if isGlass then
		-- en vidrio, "aclarar" es subir el alfa del tinte, no quemar el color
		local blend = Util.lighten(base, amount)
		return Util.mix(base, blend, 0.5)
	end
	return lighten and Util.lighten(base, amount) or Util.darken(base, amount)
end

function Theme.Register(name: string, def)
	assert(type(name) == "string" and name ~= "", "Theme.Register necesita un nombre")
	assert(type(def) == "table", "Theme.Register necesita una tabla de tokens")
	Theme.Themes[name] = normalize(def)
	return true
end

function Theme.Set(name: string, token: string, value)
	if not Theme.Themes[name] then
		return false
	end
	if not table.find(Theme.Tokens, token) then
		warn("[NOVA] token inválido:", token)
		return false
	end
	Theme.Themes[name][token] = value
	if Theme.CurrentName() == name then
		current[token] = value
		Theme.OnChanged:Fire(current, name)
	end
	return true
end

------------------------------------------------------------------------
-- compartir temas
--
-- Serialización por líneas "Token=valor", no JSON: no depende de HttpService,
-- que está restringido en scripts de cliente fuera de Studio.
-- ------------------------------------------------------------------------

function Theme.Export(name: string?): string
	local n = name or currentName
	local def = Theme.Themes[n]
	if not def then
		return ""
	end

	local lines = { "-- NOVA THEME v2 name=" .. n }
	for _, token in ipairs(Theme.Tokens) do
		local v = def[token]
		local s
		if typeof(v) == "Color3" then
			-- prefijo obligatorio: "032414" es hex valido Y numero valido.
			-- sin el prefijo, Import leia ese color como 32414.
			s = "c:" .. Util.colorToHex(v)
		elseif typeof(v) == "EnumItem" then
			s = "font:" .. v.Name
		elseif type(v) == "number" then
			s = "n:" .. tostring(v)
		else
			s = "s:" .. tostring(v)
		end
		table.insert(lines, token .. "=" .. s)
	end
	return table.concat(lines, "\n")
end

function Theme.Import(str: string): (boolean, string?)
	local def = {}
	local name

	for line in str:gmatch("[^\n]+") do
		local key, value = line:match("^%s*([%w_]+)%s*=%s*(.+)$")
		if line:match("^%-%-") then
			name = line:match("name=(.+)$") or name
		elseif key and value then
			local tag, rest = value:match("^(%a+):(.+)$")
			if tag == "c" then
				def[key] = Util.hexToColor(rest)
			elseif tag == "n" then
				def[key] = tonumber(rest)
			elseif tag == "s" then
				def[key] = rest
			elseif tag == "font" then
				local ok, font = pcall(function()
					return Enum.Font[rest]
				end)
				if ok then
					def[key] = font
				end
			else
				-- formato v1 sin prefijo: un hex de 6 dígitos que además es número
				-- ("032414" = 32414) es ambiguo. Se prefiere el color solo si
				-- tiene letras A-F; si no, se lee como número.
				if value:match("^#[%x]+$") then
					def[key] = Util.hexToColor(value)
				elseif value:match("^%x%x%x%x%x%x$") and value:match("[A-Fa-f]") then
					def[key] = Util.hexToColor(value)
				elseif tonumber(value) then
					def[key] = tonumber(value)
				end
			end
		end
	end

	if Util.count(def) == 0 then
		return false, "no tokens"
	end

	local finalName = (name and name ~= "") and (name .. "_imported") or "Imported"
	Theme.Register(finalName, def)
	return true, finalName
end

Theme.Use("Midnight")

return Theme
