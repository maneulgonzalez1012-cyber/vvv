--[[
	ESP.Hitbox — expansor de hitbox.

	Qué hace y qué NO hace, en detalle:

		scope = "Local"
			Modifica las partes de TU personaje. Como el cliente es dueño
			del character, los cambios REPLICAN al servidor: el servidor ve
			una hitbox más grande. Sirve para ser un blanco más fácil de
			acertar (y para que los disparos que apuntan a tu torso impacten
			antes de llegar a la cabeza).

		scope = "Enemies"
			Modifica las partes de los OTROS jugadores SOLO en tu cliente.
			NO replica al servidor. Sirve en juegos donde el hit detection
			se hace en el cliente (raycast local contra los personajes).

		scope = "All"
			Las dos cosas.

	Cámara:
		hitbox.cameraHitbox crea una parte invisible anclada a la cámara.
		hitbox.lookHitbox crea una parte invisible en el punto de mira
		(cámara + forward * distancia). Ambas son instancias creadas desde
		el cliente, así que NO replican al servidor: solo sirven con hit
	 detection del lado del cliente.

	Las partes se guardan antes de tocarse, así que Stop() deja el
	personaje exactamente como estaba.
]]

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local Hitbox = {}
Hitbox.__index = Hitbox

--[[
	Partes del cuerpo por grupo. El grupo define el multiplicador extra y
	si la parte se usa en modo "Custom".
]]
local PARTS = {
	{ name = "HumanoidRootPart", category = "root" },

	{ name = "Head", category = "head" },

	{ name = "Torso", category = "torso" },
	{ name = "UpperTorso", category = "torso" },
	{ name = "LowerTorso", category = "torso" },

	{ name = "Left Arm", category = "limb" },
	{ name = "Right Arm", category = "limb" },
	{ name = "Left Leg", category = "limb" },
	{ name = "Right Leg", category = "limb" },

	{ name = "LeftUpperArm", category = "limb" },
	{ name = "LeftLowerArm", category = "limb" },
	{ name = "LeftHand", category = "limb" },
	{ name = "RightUpperArm", category = "limb" },
	{ name = "RightLowerArm", category = "limb" },
	{ name = "RightHand", category = "limb" },

	{ name = "LeftUpperLeg", category = "limb" },
	{ name = "LeftLowerLeg", category = "limb" },
	{ name = "LeftFoot", category = "limb" },
	{ name = "RightUpperLeg", category = "limb" },
	{ name = "RightLowerLeg", category = "limb" },
	{ name = "RightFoot", category = "limb" },
}

local function boostFor(cfg, category)
	if category == "head" then
		return cfg.headBoost
	end
	if category == "torso" then
		return cfg.torsoBoost
	end
	if category == "limb" then
		return cfg.limbBoost
	end
	return 1
end

local function categoryEnabled(cfg, category)
	if cfg.partMode == "Root" then
		return category == "root"
	end
	if cfg.partMode == "Body" then
		return true
	end
	-- Custom
	if category == "root" then
		return cfg.useRoot == true
	end
	if category == "head" then
		return cfg.useHead == true
	end
	if category == "torso" then
		return cfg.useTorso == true
	end
	return cfg.useLimb == true
end

function Hitbox.new(ctx)
	local self = setmetatable({}, Hitbox)

	self.ctx = ctx
	self.config = ctx.config

	-- part -> { saved = {...}, target = escala, current = escala aplicada }
	self.state = setmetatable({}, { __mode = "k" })
	-- character -> { parts = { { part, category }, ... } }
	self.records = setmetatable({}, { __mode = "k" })

	self.cameraPart = nil
	self.lookPart = nil
	self.enabled = false
	self.playerLeaving = nil

	return self
end

--------------------------------------------------------------------------
-- estado original
--------------------------------------------------------------------------

function Hitbox:stateFor(part)
	local state = self.state[part]
	if not state then
		state = {
			saved = {
				size = part.Size,
				transparency = part.Transparency,
				canCollide = part.CanCollide,
				canTouch = part.CanTouch,
				canQuery = part.CanQuery,
				massless = part.Massless,
			},
			target = 1,
			current = nil,
			props = nil,
		}
		self.state[part] = state
	end
	return state
end

function Hitbox:restorePart(part)
	local state = self.state[part]
	if not state then
		return
	end
	if part.Parent then
		local saved = state.saved
		part.Size = saved.size
		part.Transparency = saved.transparency
		part.CanCollide = saved.canCollide
		part.CanTouch = saved.canTouch
		part.CanQuery = saved.canQuery
		part.Massless = saved.massless
	end
	self.state[part] = nil
end

--------------------------------------------------------------------------
-- aplicación
--------------------------------------------------------------------------

--[[
	Propiedades de la parte, además del tamaño:

		- CanQuery queda true para que el raycast siga impactando
		- Massless evita que el peso de una hitbox gigante empuje al
		  personaje (o lo hunda en el piso)
		- CanCollide se respeta si keepCollision está activo: en el
		  personaje LOCAL poner CanCollide=false en torso y piernas te
		  hace caer al vacío
]]
function Hitbox:applyProps(part, state, isLocal)
	local cfg = self.config.hitbox
	local saved = state.saved

	local isRoot = part.Name == "HumanoidRootPart"

	-- invisible y hideBody son independientes:
	--	invisible -> oculta la raíz (ya es invisible de fábrica)
	--	hideBody -> oculta torso, cabeza y extremidades
	local hide = isRoot and cfg.invisible or (not isRoot and cfg.hideBody)

	local signature = table.concat({
		tostring(hide),
		tostring(cfg.keepCollision),
		tostring(isLocal),
	}, "|")

	if state.props == signature then
		return
	end
	state.props = signature

	part.Massless = true
	part.CanQuery = true
	part.Transparency = hide and 1 or saved.transparency

	if cfg.keepCollision then
		part.CanCollide = saved.canCollide
	else
		part.CanCollide = false
	end

	if not isLocal then
		-- en enemigos la colisión se apaga siempre: no querés empujar
		-- a nadie desde tu cliente
		part.CanCollide = false
	end

	part.CanTouch = false
end

--[[
	Escala una parte. Con smooth = 0 el cambio es instantáneo; con smooth
	alto la hitbox crece (o se achica) de a poco.
]]
function Hitbox:applyScale(part, state)
	local cfg = self.config.hitbox

	local current = state.current
	if current == nil then
		current = state.target
	end

	local nextScale
	if cfg.smooth <= 0 then
		nextScale = state.target
	else
		nextScale = current + (state.target - current) * (1 - cfg.smooth)
	end

	if state.current == nil or math.abs(nextScale - current) > 0.0005 then
		state.current = nextScale
		part.Size = state.saved.size * nextScale
	end
end

function Hitbox:restoreCharacter(character)
	local record = self.records[character]
	if not record then
		return
	end
	for _, entry in ipairs(record.parts) do
		self:restorePart(entry.part)
	end
	self.records[character] = nil
end

function Hitbox:restoreAll()
	for character in pairs(self.records) do
		self:restoreCharacter(character)
	end
	-- las partes que no estaban en ningún record (por ejemplo, si el
	-- personaje murió en medio) se restauran igual
	for part in pairs(self.state) do
		self:restorePart(part)
	end
end

--[[
	Aplica (o re-aplica) la expansión sobre un personaje.
]]
function Hitbox:applyCharacter(character, isLocal)
	local cfg = self.config.hitbox
	local record = self.records[character]

	local parts = {}
	for _, definition in ipairs(PARTS) do
		if categoryEnabled(cfg, definition.category) then
			local part = character:FindFirstChild(definition.name)
			if part and part:IsA("BasePart") then
				table.insert(parts, { part = part, category = definition.category })
			end
		end
	end

	-- si la lista de partes cambió (modo o grupos), se restaura lo anterior
	if record then
		local changed = #record.parts ~= #parts
		if not changed then
			for index, entry in ipairs(parts) do
				if record.parts[index].part ~= entry.part then
					changed = true
					break
				end
			end
		end
		if changed then
			self:restoreCharacter(character)
			record = nil
		end
	end

	for _, entry in ipairs(parts) do
		local state = self:stateFor(entry.part)
		state.target = cfg.scale * boostFor(cfg, entry.category)
		self:applyProps(entry.part, state, isLocal)
		self:applyScale(entry.part, state)
	end

	self.records[character] = { parts = parts }
end

--[[
	¿Este personaje entra en el scope configurado?
]]
function Hitbox:inScope(player, localPlayer)
	local scope = self.config.hitbox.scope
	if scope == "All" then
		return true
	end
	if scope == "Local" then
		return player == localPlayer
	end
	return player ~= localPlayer
end

function Hitbox:applyAll()
	local localPlayer = Players.LocalPlayer
	local active = {}

	for _, player in ipairs(Players:GetPlayers()) do
		if self:inScope(player, localPlayer) then
			local character = player.Character
			if character then
				active[character] = true
				self:applyCharacter(character, player == localPlayer)
			end
		end
	end

	-- los personajes que quedaron fuera del scope (o que ya no tienen
	-- personaje) recuperan su tamaño original: si no, cambian de scope
	-- y se quedan con la hitbox expandida para siempre
	for character in pairs(self.records) do
		if not active[character] then
			self:restoreCharacter(character)
		end
	end
end

--------------------------------------------------------------------------
-- hitboxes auxiliares
--------------------------------------------------------------------------

function Hitbox:destroyCameraHitbox()
	if self.cameraPart then
		self.cameraPart:Destroy()
		self.cameraPart = nil
	end
end

function Hitbox:destroyLookHitbox()
	if self.lookPart then
		self.lookPart:Destroy()
		self.lookPart = nil
	end
end

local function newInvisiblePart(name, size)
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = true
	part.CastShadow = false
	part.Transparency = 1
	part.Massless = true
	part.Size = size
	part.Parent = Workspace
	return part
end

function Hitbox:updateAuxParts()
	local cfg = self.config.hitbox
	local camera = Workspace.CurrentCamera

	-- hitbox anclada a la cámara
	if cfg.enabled and cfg.cameraHitbox then
		if not self.cameraPart then
			self.cameraPart = newInvisiblePart(
				"VVV_CameraHitbox",
				Vector3.new(cfg.cameraHitboxSize, cfg.cameraHitboxSize, cfg.cameraHitboxSize)
			)
		end
		local size = cfg.cameraHitboxSize
		self.cameraPart.Size = Vector3.new(size, size, size)
		if camera then
			self.cameraPart.CFrame = camera.CFrame * CFrame.new(0, 0, -cfg.cameraHitboxOffset)
		end
	else
		self:destroyCameraHitbox()
	end

	-- hitbox en el punto de mira
	if cfg.enabled and cfg.lookHitbox then
		if not self.lookPart then
			self.lookPart = newInvisiblePart(
				"VVV_LookHitbox",
				Vector3.new(cfg.lookHitboxSize, cfg.lookHitboxSize, cfg.lookHitboxSize)
			)
		end
		local size = cfg.lookHitboxSize
		self.lookPart.Size = Vector3.new(size, size, size)
		if camera then
			self.lookPart.CFrame = camera.CFrame * CFrame.new(0, 0, -cfg.lookHitboxDistance)
		end
	else
		self:destroyLookHitbox()
	end
end

--------------------------------------------------------------------------
-- ciclo de vida
--------------------------------------------------------------------------

--[[
	Cuando un jugador se va, sus partes se restauran y se sueltan: el
	record y el estado original se limpian de una.
]]
function Hitbox:onPlayerLeaving(player)
	local character = player and player.Character
	if not character then
		return
	end
	local record = self.records[character]
	if record then
		for _, entry in ipairs(record.parts) do
			self:restorePart(entry.part)
		end
		self.records[character] = nil
	end
end

function Hitbox:Start()
	self.enabled = true
	if not self.playerLeaving then
		self.playerLeaving = Players.PlayerRemoving:Connect(function(player)
			self:onPlayerLeaving(player)
		end)
	end
end

function Hitbox:Stop()
	self.enabled = false
	if self.playerLeaving then
		self.playerLeaving:Disconnect()
		self.playerLeaving = nil
	end
	self:restoreAll()
	self:destroyCameraHitbox()
	self:destroyLookHitbox()
end

function Hitbox:Update()
	local cfg = self.config.hitbox

	if not cfg.enabled then
		if self.enabled then
			self:restoreAll()
		end
		self:destroyCameraHitbox()
		self:destroyLookHitbox()
		return
	end

	-- applyCharacter aplica el tamaño una vez por parte y por frame:
	-- el suavizado avanza un paso por frame, no dos
	self:applyAll()

	self:updateAuxParts()
end

return Hitbox
