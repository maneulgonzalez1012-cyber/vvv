--[[
	ESP.Util — matemática de proyección y helpers de escena.

	La proyección NO usa WorldToViewportPoint: se hace a mano con la matriz
	de la cámara para poder manejar esquinas que quedan detrás del near
	plane (un box que atraviesa la cámara se dibuja recortado, no saltando
	al lado contrario de la pantalla).

	Todo lo que devuelve son números o Vector3: nada de instancias, para
	poder testearlo sin Roblox.
]]

local Util = {}

function Util.clamp(value, minValue, maxValue)
	if value < minValue then
		return minValue
	end
	if value > maxValue then
		return maxValue
	end
	return value
end

function Util.round(value)
	if value >= 0 then
		return math.floor(value + 0.5)
	end
	return -math.floor(-value + 0.5)
end

--[[
	Proyecta un punto del mundo a píxeles de viewport.

	Devuelve x, y, depth, inFront.
	depth es la distancia a lo largo del eje forward de la cámara.
	inFront es false si el punto quedó detrás del near plane.
]]
function Util.project(camera, world)
	local relative = camera.CFrame:Inverse() * world
	local depth = -relative.Z

	local viewport = camera.ViewportSize
	local focal = (viewport.Y * 0.5) / math.tan(math.rad(camera.FieldOfView) * 0.5)

	-- las esquinas detrás de la cámara se proyectan con una profundidad
	-- mínima: el box queda gigante y después se recorta al viewport.
	local safeDepth = depth
	if safeDepth < 0.05 then
		safeDepth = 0.05
	end

	local x = viewport.X * 0.5 + (relative.X * focal) / safeDepth
	local y = viewport.Y * 0.5 - (relative.Y * focal) / safeDepth

	return x, y, depth, depth > 0.001
end

--[[
	AABB en espacio mundo de una BasePart (caja orientada, no AABB local).
]]
function Util.partBounds(part)
	local cframe = part.CFrame
	local half = part.Size * 0.5
	local axisX = cframe.RightVector * half.X
	local axisY = cframe.UpVector * half.Y
	local axisZ = cframe.LookVector * half.Z

	local extent = Vector3.new(
		math.abs(axisX.X) + math.abs(axisY.X) + math.abs(axisZ.X),
		math.abs(axisX.Y) + math.abs(axisY.Y) + math.abs(axisZ.Y),
		math.abs(axisX.Z) + math.abs(axisY.Z) + math.abs(axisZ.Z)
	)

	local position = cframe.Position
	return position - extent, position + extent
end

--[[
	AABB del personaje: unión de las BaseParts que son hijas directas del
	Model. Los accessories no se cuelan (una gorra gigante deformaría el
	box).
]]
function Util.characterBounds(character)
	local minPosition = nil
	local maxPosition = nil

	for _, child in ipairs(character:GetChildren()) do
		if child:IsA("BasePart") then
			local partMin, partMax = Util.partBounds(child)
			if minPosition == nil then
				minPosition = partMin
				maxPosition = partMax
			else
				minPosition = Vector3.new(
					math.min(minPosition.X, partMin.X),
					math.min(minPosition.Y, partMin.Y),
					math.min(minPosition.Z, partMin.Z)
				)
				maxPosition = Vector3.new(
					math.max(maxPosition.X, partMax.X),
					math.max(maxPosition.Y, partMax.Y),
					math.max(maxPosition.Z, partMax.Z)
				)
			end
		end
	end

	return minPosition, maxPosition
end

--[[
	Proyecta un AABB del mundo a un rectángulo de pantalla.

	Devuelve rect, depth, inFront donde rect = { x, y, w, h }.
	Si el centro del box está detrás de la cámara, inFront = false y el
	rect se descarta del lado del render.
]]
function Util.projectBounds(camera, minPosition, maxPosition)
	local minX = nil
	local minY = nil
	local maxX = nil
	local maxY = nil

	local function include(x, y)
		if minX == nil or x < minX then
			minX = x
		end
		if maxX == nil or x > maxX then
			maxX = x
		end
		if minY == nil or y < minY then
			minY = y
		end
		if maxY == nil or y > maxY then
			maxY = y
		end
	end

	for _, sx in ipairs({ -1, 1 }) do
		for _, sy in ipairs({ -1, 1 }) do
			for _, sz in ipairs({ -1, 1 }) do
				local corner = Vector3.new(
					sx > 0 and maxPosition.X or minPosition.X,
					sy > 0 and maxPosition.Y or minPosition.Y,
					sz > 0 and maxPosition.Z or minPosition.Z
				)
				local x, y = Util.project(camera, corner)
				include(x, y)
			end
		end
	end

	local center = (minPosition + maxPosition) * 0.5
	local _, _, _, inFront = Util.project(camera, center)

	local rect = {
		x = minX,
		y = minY,
		w = maxX - minX,
		h = maxY - minY,
	}

	return rect, inFront
end

--[[
	¿El rectángulo toca el viewport? Sirve para no dibujar cajas que
	están totalmente fuera de pantalla.
]]
function Util.rectVisible(rect, viewport)
	if rect.w <= 0 or rect.h <= 0 then
		return false
	end
	if rect.x > viewport.X or rect.y > viewport.Y then
		return false
	end
	if rect.x + rect.w < 0 or rect.y + rect.h < 0 then
		return false
	end
	return true
end

--[[
	¿Mismo equipo? Los jugadores Neutral no cuentan como compañeros: en
	mostrar todos los neutrales se ven.
]]
function Util.sameTeam(playerA, playerB)
	if not playerA.Team or not playerB.Team then
		return false
	end
	if playerA.Neutral or playerB.Neutral then
		return false
	end
	return playerA.Team == playerB.Team
end

--[[
	Etiqueta del jugador: nombre visible + @usuario.
]]
function Util.playerLabel(player)
	if player.DisplayName and player.DisplayName ~= "" then
		return string.format("%s (@%s)", player.DisplayName, player.Name)
	end
	return "@" .. tostring(player.Name)
end

--[[
	Fracción de vida (0..1). Un humanoide sin vida marcada cuenta como 0.
]]
function Util.healthFraction(humanoid)
	if not humanoid then
		return 0
	end
	local maxHealth = humanoid.MaxHealth
	if maxHealth == nil or maxHealth <= 0 then
		return 0
	end
	return Util.clamp(humanoid.Health / maxHealth, 0, 1)
end

--[[
	Color de vida: verde -> amarillo -> rojo.
]]
function Util.healthColor(fraction)
	if fraction > 0.6 then
		return Color3.fromRGB(90, 220, 120)
	end
	if fraction > 0.3 then
		return Color3.fromRGB(240, 200, 80)
	end
	return Color3.fromRGB(240, 90, 90)
end

--[[
	Nombre legible de una tecla.
]]
function Util.keyName(keyCode)
	if keyCode == nil then
		return "None"
	end
	if type(keyCode) == "string" then
		return keyCode
	end
	if keyCode.Name then
		return keyCode.Name
	end
	return tostring(keyCode)
end

--[[
	Convierte un texto de distancia a un string compacto.
]]
function Util.distanceText(studs)
	return string.format("%d studs", Util.round(studs))
end

--[[
	Distancia focal de la cámara en píxeles: sirve para traducir un radio
	en studs a píxeles a una distancia dada.
]]
function Util.focal(camera)
	local viewport = camera.ViewportSize
	return (viewport.Y * 0.5) / math.tan(math.rad(camera.FieldOfView) * 0.5)
end

--[[
	Ping del jugador en ms. La API no existe en todos los clientes, así
	que va con pcall y devuelve nil si no está.
]]
function Util.ping(player)
	local ok, value = pcall(function()
		return player:GetNetworkPing()
	end)
	if ok and type(value) == "number" then
		return Util.round(value)
	end
	return nil
end

--[[
	Nombre del equipo/equipo en la mano del personaje, o nil.
]]
function Util.toolName(character)
	if not character then
		return nil
	end
	for _, child in ipairs(character:GetChildren()) do
		if child:IsA("Tool") then
			return child.Name
		end
	end
	return nil
end

return Util
