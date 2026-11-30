--[[
	ESP.Chams — resaltado de personajes a través de la geometría.

	Se apoya en la instancia Highlight de Roblox: no dibuja nada, le dice
	al motor que resalte el modelo. Con DepthMode = AlwaysOnTop el
	resaltado se ve a través de las paredes, que es justo lo que hace un
	chams.

	El Highlight se parentiza en el PlayerGui: si se deja en el workspace
	el motor lo trata como pieza del mundo y puede borrarlo.
]]

local Players = game:GetService("Players")

local Chams = {}
Chams.__index = Chams

local HIGHLIGHT_NAME = "VVV_Chams"

function Chams.new(ctx)
	local self = setmetatable({}, Chams)

	self.ctx = ctx
	self.config = ctx.config
	self.highlights = {} -- character -> Highlight

	return self
end

function Chams:parent()
	local player = Players.LocalPlayer
	if not player then
		return nil
	end
	local playerGui = player:FindFirstChildOfClass("PlayerGui")
	if not playerGui then
		playerGui = player:WaitForChild("PlayerGui")
	end
	return playerGui
end

--[[
	Devuelve el Highlight del personaje, creándolo si hace falta.
]]
function Chams:get(character)
	local highlight = self.highlights[character]
	if highlight and highlight.Parent then
		return highlight
	end

	local parent = self:parent()
	if not parent then
		return nil
	end

	highlight = Instance.new("Highlight")
	highlight.Name = HIGHLIGHT_NAME
	highlight.Adornee = character
	highlight.FillTransparency = 0.65
	highlight.OutlineTransparency = 0.15
	highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	highlight.Parent = parent

	self.highlights[character] = highlight
	return highlight
end

--[[
	Aplica la configuración a un personaje. Devuelve true si el chams
	quedó activo.
]]
function Chams:apply(character)
	local cfg = self.config.esp

	if not cfg.chams then
		self:remove(character)
		return false
	end

	local highlight = self:get(character)
	if not highlight then
		return false
	end

	highlight.Adornee = character
	highlight.FillColor = cfg.chamsColor
	highlight.FillTransparency = cfg.chamsTransparency
	highlight.OutlineColor = cfg.chamsOutlineColor
	highlight.OutlineTransparency = cfg.chamsOutline and cfg.chamsOutlineTransparency or 1
	highlight.Enabled = true
	return true
end

function Chams:remove(character)
	local highlight = self.highlights[character]
	if not highlight then
		return
	end
	if highlight.Parent then
		highlight:Destroy()
	end
	self.highlights[character] = nil
end

--[[
	Sincroniza los chams con la lista de personajes visibles.
]]
function Chams:sync(characters)
	local seen = {}

	for _, character in ipairs(characters) do
		seen[character] = true
		self:apply(character)
	end

	for character, _ in pairs(self.highlights) do
		if not seen[character] then
			self:remove(character)
		end
	end
end

function Chams:Stop()
	for character, _ in pairs(self.highlights) do
		self:remove(character)
	end
end

return Chams
