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
			Las dos cosas a la vez.

	Cámara:
		hitbox.cameraHitbox crea una parte invisible anclada a la cámara.
		Es una instancia creada desde el cliente, así que tampoco replica
		al servidor: solo sirve con hit detection del lado del cliente.

	Las partes se guardan antes de tocarse, así que Stop() deja el
	personaje exactamente como estaba.
]]

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local Hitbox = {}
Hitbox.__index = Hitbox

local ROOT_PART = "HumanoidRootPart"

--[[
	Partes del cuerpo: funcionan en R6 y R15 (las que no existen en el
	rig actual se ignoran).
]]
local BODY_PARTS = {
	ROOT_PART,
	"Head",
	"Torso",
	"UpperTorso",
	"LowerTorso",
	"Left Arm",
	"Right Arm",
	"Left Leg",
	"Right Leg",
	"LeftUpperArm",
	"LeftLowerArm",
	"LeftHand",
	"LeftUpperLeg",
	"LeftLowerLeg",
	"LeftFoot",
	"RightUpperArm",
	"RightLowerArm",
	"RightHand",
	"RightUpperLeg",
	"RightLowerLeg",
	"RightFoot",
}

function Hitbox.new(ctx)
	local self = setmetatable({}, Hitbox)

	self.ctx = ctx
	self.config = ctx.config

	-- part -> estado original
	self.saved = setmetatable({}, { __mode = "k" })
	-- character -> { parts = {...}, scale = ... }
	self.records = setmetatable({}, { __mode = "k" })

	self.cameraPart = nil
	self.enabled = false
	self.playerLeaving = nil

	return self
end

--------------------------------------------------------------------------
-- estado original
--------------------------------------------------------------------------

function Hitbox:savePart(part)
	local saved = self.saved[part]
	if not saved then
		saved = {
			size = part.Size,
			transparency = part.Transparency,
			canCollide = part.CanCollide,
			canTouch = part.CanTouch,
			canQuery = part.CanQuery,
			massless = part.Massless,
		}
		self.saved[part] = saved
	end
	return saved
end

function Hitbox:restorePart(part)
	local saved = self.saved[part]
	if not saved then
		return
	end
	if part.Parent then
		part.Size = saved.size
		part.Transparency = saved.transparency
		part.CanCollide = saved.canCollide
		part.CanTouch = saved.canTouch
		part.CanQuery = saved.canQuery
		part.Massless = saved.massless
	end
	self.saved[part] = nil
end

--------------------------------------------------------------------------
-- aplicación
--------------------------------------------------------------------------

--[[
	Escala una parte y deja el personaje en un estado coherente:

		- CanQuery queda true para que el raycast siga impactando
		- Massless evita que el peso de una hitbox gigante empuje al
		  personaje (o lo hunda en el piso)
		- CanCollide se respeta si keepCollision está activo: en el
		  personaje LOCAL poner CanCollide=false en torso y piernas te
		  hace caer al vacío
]]
function Hitbox:expandPart(part, isLocal)
	local cfg = self.config.hitbox
	local saved = self:savePart(part)

	if math.abs(cfg.scale - 1) < 0.0001 then
		return
	end

	part.Size = saved.size * cfg.scale
	part.Massless = true
	part.CanQuery = true

	local isRoot = part.Name == ROOT_PART
	local hide = isRoot and cfg.invisible or (cfg.hideBody and cfg.invisible)
	if hide then
		part.Transparency = 1
	end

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

function Hitbox:restoreCharacter(character)
	local record = self.records[character]
	if not record then
		return
	end
	for _, part in ipairs(record.parts) do
		self:restorePart(part)
	end
	self.records[character] = nil
end

function Hitbox:restoreAll()
	for character in pairs(self.records) do
		self:restoreCharacter(character)
	end
	-- las partes que no estaban en ningún record (por ejemplo, si el
	-- personaje murió en medio) se restauran igual
	for part in pairs(self.saved) do
		self:restorePart(part)
	end
end

--[[
	Aplica (o re-aplica) la expansión sobre un personaje.
	Se re-aplica solo si cambió la configuración o el personaje es nuevo.
]]
function Hitbox:applyCharacter(character, isLocal)
	local cfg = self.config.hitbox
	local record = self.records[character]

	if record then
		local same = record.scale == cfg.scale
			and record.invisible == cfg.invisible
			and record.hideBody == cfg.hideBody
			and record.keepCollision == cfg.keepCollision
			and record.partMode == cfg.partMode
			and record.scope == cfg.scope
		if same then
			return
		end
		self:restoreCharacter(character)
	end

	local names = cfg.partMode == "Body" and BODY_PARTS or { ROOT_PART }
	local parts = {}

	for _, name in ipairs(names) do
		local part = character:FindFirstChild(name)
		if part and part:IsA("BasePart") then
			self:expandPart(part, isLocal)
			table.insert(parts, part)
		end
	end

	self.records[character] = {
		parts = parts,
		scale = cfg.scale,
		invisible = cfg.invisible,
		hideBody = cfg.hideBody,
		keepCollision = cfg.keepCollision,
		partMode = cfg.partMode,
		scope = cfg.scope,
	}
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
	local cfg = self.config.hitbox
	local localPlayer = Players.LocalPlayer

	for _, player in ipairs(Players:GetPlayers()) do
		if self:inScope(player, localPlayer) then
			local character = player.Character
			if character then
				self:applyCharacter(character, player == localPlayer)
			end
		end
	end
end

--------------------------------------------------------------------------
-- hitbox de cámara
--------------------------------------------------------------------------

function Hitbox:destroyCameraHitbox()
	if self.cameraPart then
		self.cameraPart:Destroy()
		self.cameraPart = nil
	end
end

function Hitbox:updateCameraHitbox()
	local cfg = self.config.hitbox

	if not cfg.enabled or not cfg.cameraHitbox then
		self:destroyCameraHitbox()
		return
	end

	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end

	if not self.cameraPart then
		local part = Instance.new("Part")
		part.Name = "VVV_CameraHitbox"
		part.Anchored = true
		part.CanCollide = false
		part.CanTouch = false
		part.CanQuery = true
		part.CastShadow = false
		part.Transparency = 1
		part.Massless = true
		part.Size = Vector3.new(cfg.cameraHitboxSize, cfg.cameraHitboxSize, cfg.cameraHitboxSize)
		part.Parent = Workspace
		self.cameraPart = part
	end

	local size = cfg.cameraHitboxSize
	self.cameraPart.Size = Vector3.new(size, size, size)
	self.cameraPart.CFrame = camera.CFrame * CFrame.new(0, 0, -cfg.cameraHitboxOffset)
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
		for _, part in ipairs(record.parts) do
			self:restorePart(part)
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
end

function Hitbox:Update()
	local cfg = self.config.hitbox

	if not cfg.enabled then
		if self.enabled then
			self:restoreAll()
		end
		self:destroyCameraHitbox()
		return
	end

	self:applyAll()
	self:updateCameraHitbox()
end

return Hitbox
