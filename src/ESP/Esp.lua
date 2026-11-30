--[[
	ESP.Esp — overlay de jugadores.

	Recorre Players:GetPlayers() una vez por frame, filtra y dibuja:

		- caja (completa o de esquinas) alrededor del personaje
		- barra de vida pegada a la izquierda de la caja
		- nombre y distancia
		- tracer desde el centro inferior de la pantalla
		- color distinto cuando el objetivo está tapado por geometría

	La caja se calcula con el AABB del personaje en espacio mundo y se
	proyecta a mano (ver Util.project). Los accessories no entran en el
	cálculo.
]]

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local Util = require(script.Parent.Util)
local Render = require(script.Parent.Render)

local Esp = {}
Esp.__index = Esp

function Esp.new(ctx)
	local self = setmetatable({}, Esp)

	self.ctx = ctx
	self.config = ctx.config
	self.backend = Render.new(ctx.config.esp.renderMode)
	self.targets = {}

	self.rayParams = RaycastParams.new()
	self.rayParams.FilterType = Enum.RaycastFilterType.Exclude

	return self
end

--[[
	Recrea el backend cuando cambia el modo de render.
]]
function Esp:ResetRenderer()
	for player, target in pairs(self.targets) do
		target:destroy()
		self.targets[player] = nil
	end
	if self.backend and self.backend.destroy then
		self.backend:destroy()
	end
	self.backend = Render.new(self.config.esp.renderMode)
end

--[[
	¿El objetivo está a la vista? Un raycast desde la cámara hasta la
	cabeza: si golpea geometría que no es del objetivo, está tapado.
]]
function Esp:isVisible(character, camera)
	local localPlayer = Players.LocalPlayer
	local filter = {}

	if localPlayer and localPlayer.Character then
		table.insert(filter, localPlayer.Character)
	end
	table.insert(filter, camera)
	self.rayParams.FilterDescendantsInstances = filter

	local anchor = character:FindFirstChild("Head") or character:FindFirstChild("HumanoidRootPart")
	if not anchor then
		return true
	end

	local origin = camera.CFrame.Position
	local direction = anchor.Position - origin
	if direction.Magnitude < 0.001 then
		return true
	end

	-- dirección normalizada: el raycast de Roblox la normaliza, pero
	-- dejarlo explícito no depende de esa Implementación
	local result = Workspace:Raycast(origin, direction.Unit, self.rayParams)
	if result == nil then
		return true
	end
	return result.Instance:IsDescendantOf(character)
end

function Esp:getTarget(player)
	local target = self.targets[player]
	if not target then
		target = self.backend:newTarget()
		self.targets[player] = target
	end
	return target
end

--[[
	Dibuja un objetivo. Primero se oculta todo lo del target y después se
	activan solo los elementos que la configuración pide: así apagar un
	elemento no deja restos del frame anterior.
]]
function Esp:drawTarget(player, character, humanoid, rect, distance, camera, viewport)
	local cfg = self.config.esp
	local target = self:getTarget(player)

	target:hideAll()

	local boxColor = cfg.boxColor
	if cfg.visibleCheck then
		local visible = self:isVisible(character, camera)
		boxColor = visible and cfg.visibleColor or cfg.hiddenColor
	end

	target:setBox(rect, boxColor, cfg.thickness, cfg.boxStyle, cfg.cornerSize)

	if cfg.showHealth then
		local fraction = Util.healthFraction(humanoid)
		local barHeight = math.max(1, rect.h * fraction)
		target:setHealth({
			x = rect.x - 5,
			y = rect.y + (rect.h - barHeight),
			w = 3,
			h = barHeight,
		}, Util.healthColor(fraction))
	end

	if cfg.showName then
		target:setText(
			"name",
			Util.playerLabel(player),
			Vector2.new(rect.x + rect.w * 0.5, rect.y - 16),
			cfg.nameColor,
			13,
			true,
			cfg.outlineText
		)
	end

	if cfg.showDistance then
		target:setText(
			"distance",
			Util.distanceText(distance),
			Vector2.new(rect.x + rect.w * 0.5, rect.y + rect.h + 8),
			cfg.distanceColor,
			12,
			true,
			cfg.outlineText
		)
	end

	if cfg.showTracer then
		local origin = Vector2.new(viewport.X * 0.5, viewport.Y)
		target:setTracer(
			origin,
			Vector2.new(rect.x + rect.w * 0.5, rect.y + rect.h * 0.5),
			cfg.tracerColor,
			cfg.thickness
		)
	end
end

--[[
	Limpia los targets de jugadores que ya no están (salieron, murieron o
	quedaron fuera de los filtros).
]]
function Esp:hideStale(seen)
	for player, target in pairs(self.targets) do
		if not seen[player] then
			target:hideAll()
		end
	end
end

local NOTHING = {}

function Esp:Update()
	local cfg = self.config.esp
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end

	if not cfg.enabled then
		self:hideStale(NOTHING)
		return
	end

	local localPlayer = Players.LocalPlayer
	local viewport = camera.ViewportSize
	local seen = {}

	for _, player in ipairs(Players:GetPlayers()) do
		if player ~= localPlayer then
			local character = player.Character
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")

			if character and humanoid and humanoid.Health > 0 then
				local teammate = false
				if cfg.teamCheck and localPlayer then
					teammate = Util.sameTeam(player, localPlayer)
				end

				if not teammate then
					local anchor = character:FindFirstChild("HumanoidRootPart")
						or character:FindFirstChild("Head")

					if anchor then
						local distance = (anchor.Position - camera.CFrame.Position).Magnitude
						local withinDistance = cfg.maxDistance <= 0 or distance <= cfg.maxDistance
						local withinFov = cfg.maxFOV <= 0 or distance <= cfg.maxFOV

						if withinDistance and withinFov then
							local minPosition, maxPosition = Util.characterBounds(character)

							if minPosition then
								local rect, inFront = Util.projectBounds(camera, minPosition, maxPosition)

								if inFront and Util.rectVisible(rect, viewport) then
									self:drawTarget(player, character, humanoid, rect, distance, camera, viewport)
									seen[player] = true
								end
							end
						end
					end
				end
			end
		end
	end

	self:hideStale(seen)
end

function Esp:Start()
	self.running = true
end

function Esp:Stop()
	self.running = false
	for player, target in pairs(self.targets) do
		target:destroy()
		self.targets[player] = nil
	end
	if self.backend and self.backend.destroy then
		self.backend:destroy()
	end
end

return Esp
