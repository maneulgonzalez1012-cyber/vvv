--[[
	ESP.Esp — overlay de jugadores.

	Recorre Players:GetPlayers() una vez por frame, filtra y dibuja:

		- caja (completa o de esquinas) alrededor del personaje
		- barra de vida pegada a la izquierda de la caja
		- esqueleto (huesos) entre las partes del rig
		- punto sobre la cabeza
		- tracer / snap line
		- nombre, distancia, equipo en la mano y ping
		- indicador en el borde cuando el objetivo está fuera de pantalla
		- chams (Highlight de Roblox, se ve a través de las paredes)
		- círculo de FOV y ESP de objetos tirados en el mundo

	La caja se calcula con el AABB del personaje en espacio mundo y se
	proyecta a mano (ver Util.project). Los accessories no entran en el
	cálculo.
]]

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local Bones = require(script.Parent.Bones)
local Chams = require(script.Parent.Chams)
local Render = require(script.Parent.Render)
local Util = require(script.Parent.Util)

local Esp = {}
Esp.__index = Esp

local NOTHING = {}

-- cada cuánto se refresca la lista de objetos sueltos (segundos)
local ITEM_SCAN_INTERVAL = 1

-- tope de objetos dibujados por frame
local ITEM_DRAW_LIMIT = 40

function Esp.new(ctx)
	local self = setmetatable({}, Esp)

	self.ctx = ctx
	self.config = ctx.config
	self.backend = Render.new(ctx.config.esp.renderMode)
	self.chams = Chams.new(ctx)

	self.targets = {}
	self.itemTargets = {}
	self.overlayTarget = nil

	self.items = {}
	-- nil = todavía no se escaneó: el primer frame escanea siempre
	self.lastScan = nil
	self.nearestDistance = nil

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
	for tool, target in pairs(self.itemTargets) do
		target:destroy()
		self.itemTargets[tool] = nil
	end
	if self.overlayTarget then
		self.overlayTarget:destroy()
		self.overlayTarget = nil
	end
	if self.backend and self.backend.destroy then
		self.backend:destroy()
	end
	self.backend = Render.new(self.config.esp.renderMode)
end

function Esp:getTarget(player)
	local target = self.targets[player]
	if not target then
		target = self.backend:newTarget()
		self.targets[player] = target
	end
	return target
end

function Esp:getOverlayTarget()
	if not self.overlayTarget then
		self.overlayTarget = self.backend:newTarget()
	end
	return self.overlayTarget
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
	-- dejarlo explícito no depende de esa implementación
	local result = Workspace:Raycast(origin, direction.Unit, self.rayParams)
	if result == nil then
		return true
	end
	return result.Instance:IsDescendantOf(character)
end

--------------------------------------------------------------------------
-- dibujo
--------------------------------------------------------------------------

--[[
	Huesos del personaje. Devuelve el índice de la última línea usada.
]]
function Esp:drawBones(target, character, camera, startIndex)
	local cfg = self.config.esp
	local links = Bones.links(character)
	local index = startIndex

	for _, link in ipairs(links) do
		local ax, ay, _, aFront = Util.project(camera, link[1].Position)
		local bx, by, _, bFront = Util.project(camera, link[2].Position)
		if aFront and bFront then
			index = index + 1
			target:setLine(index, ax, ay, bx, by, cfg.boneColor, cfg.thickness)
		end
	end

	return index
end

--[[
	Flecha en el borde de la pantalla cuando el objetivo no se ve.
]]
function Esp:drawOffscreen(player, character, camera, viewport, distance)
	local cfg = self.config.esp
	local target = self:getTarget(player)

	local anchor = character:FindFirstChild("HumanoidRootPart") or Bones.head(character)
	if not anchor then
		return
	end

	local x, y, depth = Util.project(camera, anchor.Position)
	local centerX = viewport.X * 0.5
	local centerY = viewport.Y * 0.5

	local dirX = x - centerX
	local dirY = y - centerY
	if depth <= 0 then
		-- detrás de la cámara: la flecha apunta al revés
		dirX = -dirX
		dirY = -dirY
	end

	local length = math.sqrt(dirX * dirX + dirY * dirY)
	if length < 0.001 then
		return
	end
	dirX = dirX / length
	dirY = dirY / length

	-- intersección del rayo con el rectángulo útil (viewport menos margen)
	local margin = 46
	local limitX = math.abs(dirX) > 1e-6 and ((centerX - margin) / math.abs(dirX)) or math.huge
	local limitY = math.abs(dirY) > 1e-6 and ((centerY - margin) / math.abs(dirY)) or math.huge
	local reach = math.min(limitX, limitY)
	local pointX = centerX + dirX * reach
	local pointY = centerY + dirY * reach

	-- triángulo: dos lados que salen del vértice y la base
	local size = 9
	local backX = pointX - dirX * size
	local backY = pointY - dirY * size
	local perpX = -dirY * size * 0.6
	local perpY = dirX * size * 0.6

	target:setLine(1, pointX, pointY, backX + perpX, backY + perpY, cfg.offscreenColor, cfg.thickness)
	target:setLine(2, pointX, pointY, backX - perpX, backY - perpY, cfg.offscreenColor, cfg.thickness)
	target:setLine(3, backX + perpX, backY + perpY, backX - perpX, backY - perpY, cfg.offscreenColor, cfg.thickness)

	target:setText(
		"offscreen",
		Util.distanceText(distance),
		Vector2.new(pointX, pointY + 14),
		cfg.offscreenColor,
		11,
		true,
		cfg.outlineText
	)
end

--[[
	Dibuja un jugador completo.
]]
function Esp:drawPlayer(player, character, humanoid, camera, viewport, distance)
	local cfg = self.config.esp
	local target = self:getTarget(player)

	target:hideAll()

	local minPosition, maxPosition = Util.characterBounds(character)
	if not minPosition then
		return
	end

	local rect, inFront = Util.projectBounds(camera, minPosition, maxPosition)
	if not inFront or not Util.rectVisible(rect, viewport) then
		if cfg.offscreen then
			self:drawOffscreen(player, character, camera, viewport, distance)
		end
		return
	end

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

	local lineIndex = 0
	if cfg.bones then
		lineIndex = self:drawBones(target, character, camera, lineIndex)
	end

	if cfg.headDot then
		local head = Bones.head(character)
		if head then
			local headX, headY, _, headFront = Util.project(camera, head.Position)
			if headFront then
				target:setCircle("head", headX, headY, cfg.headDotSize, cfg.headDotColor, 1, true)
			end
		end
	end

	if cfg.showTracer then
		local root = character:FindFirstChild("HumanoidRootPart")
		local chest = root and root.Position + Vector3.new(0, 1.5, 0) or character:GetPivot().Position
		local chestX, chestY, _, chestFront = Util.project(camera, chest)
		if chestFront then
			target:setTracer(
				Vector2.new(viewport.X * 0.5, viewport.Y),
				Vector2.new(chestX, chestY),
				cfg.tracerColor,
				cfg.thickness
			)
		end
	end

	if cfg.snapLine then
		local root = character:FindFirstChild("HumanoidRootPart")
		if root then
			local footX, footY, _, footFront = Util.project(camera, root.Position)
			if footFront then
				lineIndex = lineIndex + 1
				target:setLine(
					lineIndex,
					viewport.X * 0.5,
					viewport.Y,
					footX,
					footY,
					cfg.tracerColor,
					cfg.thickness
				)
			end
		end
	end

	if cfg.showName then
		local label = Util.playerLabel(player)
		if cfg.showTool then
			local tool = Util.toolName(character)
			if tool then
				label = label .. "  [" .. tool .. "]"
			end
		end
		target:setText(
			"name",
			label,
			Vector2.new(rect.x + rect.w * 0.5, rect.y - 16),
			cfg.nameColor,
			13,
			true,
			cfg.outlineText
		)
	end

	if cfg.showDistance then
		local text = Util.distanceText(distance)
		if cfg.showPing then
			local ping = Util.ping(player)
			if ping then
				text = string.format("%s · %d ms", text, ping)
			end
		end
		target:setText(
			"distance",
			text,
			Vector2.new(rect.x + rect.w * 0.5, rect.y + rect.h + 8),
			cfg.distanceColor,
			12,
			true,
			cfg.outlineText
		)
	end
end

--------------------------------------------------------------------------
-- objetos sueltos en el mundo
--------------------------------------------------------------------------

--[[
	Escanea el workspace buscando tools tirados. Se refresca cada
	ITEM_SCAN_INTERVAL segundos: recorrer todos los descendientes cada
	frame es caro.
]]
function Esp:scanItems()
	local items = {}

	for _, descendant in ipairs(Workspace:GetDescendants()) do
		if descendant:IsA("Tool") and descendant.Parent == Workspace then
			local handle = descendant:FindFirstChild("Handle") or descendant:FindFirstChild("handle")
			if handle and handle:IsA("BasePart") then
				table.insert(items, { tool = descendant, part = handle })
			end
		end
	end

	self.items = items
	self.lastScan = os.clock()
end

function Esp:drawItems(camera, viewport)
	local cfg = self.config.esp
	local target = self:getOverlayTarget()
	target:hideAll()

	if not cfg.items then
		for tool, itemTarget in pairs(self.itemTargets) do
			itemTarget:destroy()
			self.itemTargets[tool] = nil
		end
		return
	end

	if self.lastScan == nil or os.clock() - self.lastScan >= ITEM_SCAN_INTERVAL then
		self:scanItems()
	end

	local origin = camera.CFrame.Position
	local drawn = 0
	local seen = {}

	for _, entry in ipairs(self.items) do
		if drawn >= ITEM_DRAW_LIMIT then
			break
		end

		local distance = (entry.part.Position - origin).Magnitude
		if cfg.itemsMaxDistance <= 0 or distance <= cfg.itemsMaxDistance then
			local x, y, _, inFront = Util.project(camera, entry.part.Position)
			if inFront and Util.rectVisible({ x = x - 6, y = y - 6, w = 12, h = 12 }, viewport) then
				local itemTarget = self.itemTargets[entry.tool]
				if not itemTarget then
					itemTarget = self.backend:newTarget()
					self.itemTargets[entry.tool] = itemTarget
				end
				itemTarget:hideAll()
				itemTarget:setHealth({ x = x - 6, y = y - 6, w = 12, h = 12 }, cfg.itemColor)
				itemTarget:setText(
					"item",
					string.format("%s · %d", entry.tool.Name, Util.round(distance)),
					Vector2.new(x, y - 14),
					cfg.itemColor,
					11,
					true,
					cfg.outlineText
				)
				seen[entry.tool] = true
				drawn = drawn + 1
			end
		end
	end

	for tool, itemTarget in pairs(self.itemTargets) do
		if not seen[tool] then
			itemTarget:destroy()
			self.itemTargets[tool] = nil
		end
	end
end

--[[
	Círculo de FOV: el radio en studs se traduce a píxeles con la
	distancia del objetivo más cercano.
]]
function Esp:drawFovCircle(camera, viewport)
	local cfg = self.config.esp
	local target = self:getOverlayTarget()

	if not cfg.fovCircle or cfg.maxFOV <= 0 or not self.nearestDistance then
		-- radio 0: el backend oculta el círculo
		target:setCircle("fov", 0, 0, 0, cfg.fovCircleColor, 1, false)
		return
	end

	local radius = cfg.maxFOV * Util.focal(camera) / self.nearestDistance
	target:setCircle("fov", viewport.X * 0.5, viewport.Y * 0.5, radius, cfg.fovCircleColor, 1, false)
end

--------------------------------------------------------------------------
-- ciclo
--------------------------------------------------------------------------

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

function Esp:Update()
	local cfg = self.config.esp
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end

	if not cfg.enabled then
		self:hideStale(NOTHING)
		self.chams:sync({})
		self.nearestDistance = nil
		return
	end

	local localPlayer = Players.LocalPlayer
	local viewport = camera.ViewportSize
	local seen = {}
	local characters = {}
	local nearest = nil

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
							table.insert(characters, character)
							self:drawPlayer(player, character, humanoid, camera, viewport, distance)
							seen[player] = true

							if not nearest or distance < nearest then
								nearest = distance
							end
						end
					end
				end
			end
		end
	end

	self.nearestDistance = nearest
	self:hideStale(seen)
	self.chams:sync(characters)
	self:drawItems(camera, viewport)
	self:drawFovCircle(camera, viewport)
end

function Esp:Start()
	self.running = true

	-- Stop() destruye el backend (la GUI borra el ScreenGui): si el motor
	-- vuelve a arrancar hay que reconstruirlo, o los overlays se dibujan
	-- dentro de una interfaz que ya no existe
	self:ResetRenderer()
end

function Esp:Stop()
	self.running = false
	for player, target in pairs(self.targets) do
		target:destroy()
		self.targets[player] = nil
	end
	for tool, target in pairs(self.itemTargets) do
		target:destroy()
		self.itemTargets[tool] = nil
	end
	if self.overlayTarget then
		self.overlayTarget:destroy()
		self.overlayTarget = nil
	end
	self.chams:Stop()
	if self.backend and self.backend.destroy then
		self.backend:destroy()
	end
end

return Esp
