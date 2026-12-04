--[[
	esp_mock.lua — mock de Roblox para los self-tests.

	No hay runtime de Luau en CI, así que el motor y la GUI se ejercitan
	contra este mock: Players, Workspace, RunService, UserInputService,
	Instance, Drawing, Vector3, Vector2, CFrame, Color3, Enum, UDim2.

	Uso:

		local Mock = require("tools.esp_mock")   -- o dofile
		local ctx = Mock.install()

	ctx trae:
		ctx.Players, ctx.Workspace, ctx.camera, ctx.RenderStepped
		ctx.InputBegan, ctx.countVisible(kind)
		ctx.localPlayer, ctx.enemy, ctx.mate
		ctx.localChar, ctx.enemyChar, ctx.mateChar
		ctx.enemyRoot, ctx.enemyHead, ctx.enemyTorso
		ctx.localRoot

	Opciones de install():
		autoTask  (default true)  -- task.spawn/delay corren al instante.
		                            -- false los deja pendientes para que
		                            -- el test los ejecute a mano.
]]

local Mock = {}

--------------------------------------------------------------------------
-- tipos
--------------------------------------------------------------------------

local Vector3 = {}
Vector3.__index = function(self, key)
	if key == "Magnitude" then
		return math.sqrt(self.X * self.X + self.Y * self.Y + self.Z * self.Z)
	end
	return rawget(Vector3, key)
end
function Vector3.new(x, y, z)
	return setmetatable({ X = x or 0, Y = y or 0, Z = z or 0 }, Vector3)
end
function Vector3.__add(a, b)
	return Vector3.new(a.X + b.X, a.Y + b.Y, a.Z + b.Z)
end
function Vector3.__sub(a, b)
	return Vector3.new(a.X - b.X, a.Y - b.Y, a.Z - b.Z)
end
function Vector3.__mul(a, b)
	if type(a) == "number" then
		return Vector3.new(a.X * b, a.Y * b, a.Z * b)
	elseif type(b) == "number" then
		return Vector3.new(a.X * b, a.Y * b, a.Z * b)
	end
	return Vector3.new(a.X * b.X, a.Y * b.Y, a.Z * b.Z)
end
function Vector3.__div(a, b)
	return Vector3.new(a.X / b, a.Y / b, a.Z / b)
end
function Vector3.__eq(a, b)
	return a.X == b.X and a.Y == b.Y and a.Z == b.Z
end
function Vector3.__tostring(v)
	return string.format("Vector3(%s, %s, %s)", tostring(v.X), tostring(v.Y), tostring(v.Z))
end

local CFrame = {}
function CFrame.new(x, y, z)
	return setmetatable({
		p = Vector3.new(x or 0, y or 0, z or 0),
		r = Vector3.new(1, 0, 0),
		u = Vector3.new(0, 1, 0),
		l = Vector3.new(0, 0, 1), -- vector "atrás": LookVector = -l
	}, CFrame)
end
CFrame.__index = function(self, key)
	local raw = rawget(CFrame, key)
	if raw ~= nil then
		return raw
	end
	if key == "Position" then
		return rawget(self, "p")
	elseif key == "RightVector" then
		return rawget(self, "r")
	elseif key == "UpVector" then
		return rawget(self, "u")
	elseif key == "LookVector" then
		local back = rawget(self, "l")
		return Vector3.new(-back.X, -back.Y, -back.Z)
	end
	return nil
end
function CFrame.__mul(a, b)
	if getmetatable(b) == CFrame then
		return CFrame.new(a.p.X + b.p.X, a.p.Y + b.p.Y, a.p.Z + b.p.Z)
	end
	return Vector3.new(
		a.p.X + a.r.X * b.X + a.u.X * b.Y + a.l.X * b.Z,
		a.p.Y + a.r.Y * b.X + a.u.Y * b.Y + a.l.Y * b.Z,
		a.p.Z + a.r.Z * b.X + a.u.Z * b.Y + a.l.Z * b.Z
	)
end
function CFrame.__eq(a, b)
	return a.p.X == b.p.X and a.p.Y == b.p.Y and a.p.Z == b.p.Z
end
function CFrame:Inverse()
	return CFrame.new(-self.p.X, -self.p.Y, -self.p.Z)
end

local Color3 = {}
Color3.__index = Color3
function Color3.fromRGB(r, g, b)
	return setmetatable({ R = r / 255, G = g / 255, B = b / 255 }, Color3)
end
function Color3.__eq(a, b)
	return a.R == b.R and a.G == b.G and a.B == b.B
end

--------------------------------------------------------------------------
-- señales
--------------------------------------------------------------------------

local function signal()
	local self = { handlers = {} }
	function self:Connect(fn)
		table.insert(self.handlers, fn)
		return {
			Disconnect = function() end,
		}
	end
	function self:Fire(...)
		for _, fn in ipairs(self.handlers) do
			fn(...)
		end
	end
	return self
end

--------------------------------------------------------------------------
-- instancias
--------------------------------------------------------------------------

local InstanceMeta = {}
InstanceMeta.__index = function(self, key)
	local raw = rawget(InstanceMeta, key)
	if raw ~= nil then
		return raw
	end
	if key == "Position" then
		local cframe = rawget(self, "CFrame")
		if cframe then
			return cframe.Position
		end
	end
	return nil
end
InstanceMeta.__newindex = function(self, key, value)
	if key == "Parent" then
		local old = rawget(self, "Parent")
		if old and old.Children then
			for index, child in ipairs(old.Children) do
				if child == self then
					table.remove(old.Children, index)
					break
				end
			end
		end
		rawset(self, "Parent", value)
		if value and value.Children then
			table.insert(value.Children, self)
		end
		return
	end
	rawset(self, key, value)
end
function InstanceMeta:FindFirstChild(name)
	for _, child in ipairs(self.Children) do
		if child.Name == name then
			return child
		end
	end
	return nil
end
function InstanceMeta:FindFirstChildOfClass(className)
	for _, child in ipairs(self.Children) do
		if child.__class == className then
			return child
		end
	end
	return nil
end
function InstanceMeta:GetChildren()
	return self.Children
end
function InstanceMeta:GetDescendants()
	local out = {}
	local function walk(node)
		for _, child in ipairs(node.Children) do
			table.insert(out, child)
			walk(child)
		end
	end
	walk(self)
	return out
end
function InstanceMeta:WaitForChild(name)
	return self:FindFirstChild(name)
end
function InstanceMeta:IsA(className)
	if self.__class == className then
		return true
	end
	if className == "BasePart" then
		return self.__class == "Part" or self.__class == "BasePart"
	end
	return false
end
function InstanceMeta:IsDescendantOf(other)
	local node = self
	while node do
		if node == other then
			return true
		end
		node = rawget(node, "Parent")
	end
	return false
end
function InstanceMeta:Destroy()
	self.Parent = nil
end

local Instance = {}
function Instance.new(className)
	return setmetatable({
		__class = className,
		Name = className,
		Parent = nil,
		Children = {},
		Visible = true,
		Transparency = 0,
		Size = Vector3.new(1, 1, 1),
		CFrame = CFrame.new(),
		CanCollide = false,
		CanTouch = true,
		CanQuery = true,
		Massless = false,
		Health = 100,
		MaxHealth = 100,
		Team = nil,
		Neutral = false,
		DisplayName = "Player",
		Activated = signal(),
		InputBegan = signal(),
		InputChanged = signal(),
		InputEnded = signal(),
		MouseEnter = signal(),
		MouseLeave = signal(),
	}, InstanceMeta)
end

--------------------------------------------------------------------------
-- enum
--------------------------------------------------------------------------

local keyCounter = 0
local function makeKey(name)
	keyCounter = keyCounter + 1
	return { Name = name, Value = keyCounter, __id = keyCounter }
end

local Enum = {
	KeyCode = {
		F = makeKey("F"),
		G = makeKey("G"),
		RightShift = makeKey("RightShift"),
	},
	RaycastFilterType = { Exclude = 1, Include = 2 },
	Font = { Gotham = 1, GothamBold = 2, GothamMedium = 3 },
	UserInputType = { MouseButton1 = 1, MouseMovement = 2, Touch = 3 },
	ZIndexBehavior = { Sibling = 1, Global = 2 },
	ApplyStrokeMode = { Border = 1, Contextual = 2 },
	AutomaticSize = { Y = 1, X = 2 },
	SortOrder = { LayoutOrder = 1 },
	FillDirection = { Horizontal = 1, Vertical = 2 },
	TextTruncate = { AtEnd = 1 },
	TextXAlignment = { Left = 1, Center = 2, Right = 3 },
	HighlightDepthMode = { Occluded = 1, AlwaysOnTop = 2 },
}

--------------------------------------------------------------------------
-- UDim
--------------------------------------------------------------------------

local function UDim2_new(xScale, xOffset, yScale, yOffset)
	return {
		X = { Scale = xScale, Offset = xOffset },
		Y = { Scale = yScale, Offset = yOffset },
	}
end

local UDim2 = {
	new = UDim2_new,
	fromOffset = function(x, y)
		return UDim2_new(0, x, 0, y)
	end,
	fromScale = function(x, y)
		return UDim2_new(x, y, 0, 0)
	end,
}
local UDim = { new = function() return {} end }

--------------------------------------------------------------------------
-- install
--------------------------------------------------------------------------

--[[
	math.atan2 no existe en Lua 5.4 (solo en Luau y LuaJIT): se agrega
	como alias para que el código que lo usa funcione en los dos.
]]
if type(math.atan2) ~= "function" then
	math.atan2 = math.atan
end

--[[
	Instala el mock en el entorno global y arma el mundo de prueba.
]]
function Mock.install(options)
	options = options or {}
	local autoTask = options.autoTask ~= false

	local Players = {
		LocalPlayer = nil,
		list = {},
		PlayerRemoving = signal(),
		PlayerAdded = signal(),
	}
	function Players:GetPlayers()
		return self.list
	end

	local Workspace = Instance.new("Workspace")
	function Workspace:Raycast()
		return nil
	end

	local UserInputService = {
		InputBegan = signal(),
		InputChanged = signal(),
		InputEnded = signal(),
	}
	function UserInputService:GetFocusedTextBox()
		return nil
	end
	function UserInputService:GetMouseLocation()
		return { X = 0, Y = 0 }
	end

	local RunService = { RenderStepped = signal() }

	local drawingRegistry = { count = 0, byKind = {}, all = {} }
	local Drawing = {}
	function Drawing.new(kind)
		drawingRegistry.count = drawingRegistry.count + 1
		drawingRegistry.byKind[kind] = (drawingRegistry.byKind[kind] or 0) + 1
		local obj = {
			__kind = kind,
			Visible = false,
			Color = Color3.fromRGB(255, 255, 255),
			Thickness = 1,
			Size = { X = 0, Y = 0 },
			Position = { X = 0, Y = 0 },
			From = { X = 0, Y = 0 },
			To = { X = 0, Y = 0 },
			Text = "",
			Center = false,
			Outline = false,
			Filled = false,
			ZIndex = 1,
		}
		function obj:Remove()
			obj.Visible = false
			obj.__removed = true
		end
		table.insert(drawingRegistry.all, obj)
		return obj
	end

	--[[
		Cuántas primitivas de un tipo quedaron visibles. Cuenta lo que se
		está dibujando de verdad, no lo que se creó (los objetos se reusan
		entre frames).
	]]
	local function countVisible(kind)
		local total = 0
		for _, drawing in ipairs(drawingRegistry.all) do
			if drawing.__kind == kind and drawing.Visible and not drawing.__removed then
				total = total + 1
			end
		end
		return total
	end

	local game = {
		GetService = function(_, name)
			if name == "Players" then
				return Players
			elseif name == "RunService" then
				return RunService
			elseif name == "UserInputService" then
				return UserInputService
			elseif name == "Workspace" then
				return Workspace
			end
			error("servicio desconocido: " .. tostring(name))
		end,
		HttpGet = function()
			return ""
		end,
	}

	_G.game = game
	_G.Instance = Instance
	_G.Enum = Enum
	_G.UDim2 = UDim2
	_G.UDim = UDim
	_G.Vector3 = Vector3
	_G.Vector2 = {
		new = function(x, y)
			return { X = x or 0, Y = y or 0 }
		end,
	}
	_G.CFrame = CFrame
	_G.Color3 = Color3
	_G.Drawing = Drawing
	_G.RaycastParams = {
		new = function()
			return { FilterType = 1, FilterDescendantsInstances = {} }
		end,
	}
	_G.warn = function(...)
		print("[warn]", ...)
	end

	--[[
		task con comportamiento opcional: con autoTask las funciones
		corren al instante (como el motor espera), y sin él quedan en una
		cola para que el test las ejecute cuando quiera.
	]]
	local pending = {}
	_G.task = {
		spawn = function(fn)
			if autoTask then
				fn()
			else
				table.insert(pending, fn)
			end
		end,
		wait = function() end,
		delay = function(_, fn)
			if autoTask then
				fn()
			else
				table.insert(pending, fn)
			end
		end,
	}

	--------------------------------------------------------------------------
	-- mundo
	--------------------------------------------------------------------------

	local function makePlayer(name)
		local player = Instance.new("Player")
		player.Name = name
		player.DisplayName = name
		player.PlayerGui = Instance.new("PlayerGui")
		player.PlayerGui.Parent = player
		Players.list[#Players.list + 1] = player
		return player
	end

	local function makeCharacter(x, z)
		local model = Instance.new("Model")
		local root = Instance.new("BasePart")
		root.Name = "HumanoidRootPart"
		root.Size = Vector3.new(2, 2, 1)
		root.CFrame = CFrame.new(x, 0, z or 0)
		root.Parent = model

		local torso = Instance.new("BasePart")
		torso.Name = "Torso"
		torso.Size = Vector3.new(2, 2, 1)
		torso.CFrame = CFrame.new(x, 1.5, z or 0)
		torso.Parent = model

		local head = Instance.new("BasePart")
		head.Name = "Head"
		head.Size = Vector3.new(1, 1, 1)
		head.CFrame = CFrame.new(x, 3, z or 0)
		head.Parent = model

		local humanoid = Instance.new("Humanoid")
		humanoid.Health = 75
		humanoid.MaxHealth = 100
		humanoid.Parent = model

		return model, root, head, humanoid, torso
	end

	local localPlayer = makePlayer("Local")
	local enemy = makePlayer("Enemy")
	local mate = makePlayer("Mate")

	local teamA = { Name = "Rojo" }
	local teamB = { Name = "Azul" }
	localPlayer.Team = teamA
	mate.Team = teamA
	enemy.Team = teamB

	local localChar, localRoot = makeCharacter(0, 0)
	local enemyChar, enemyRoot, enemyHead, enemyHumanoid, enemyTorso = makeCharacter(12, -6)
	local mateChar, mateRoot = makeCharacter(-6, 0)

	localPlayer.Character = localChar
	enemy.Character = enemyChar
	mate.Character = mateChar
	Players.LocalPlayer = localPlayer

	local camera = Instance.new("Camera")
	camera.ViewportSize = { X = 1280, Y = 720 }
	camera.FieldOfView = 70
	camera.CFrame = CFrame.new(0, 4, 12)
	Workspace.CurrentCamera = camera

	return {
		Players = Players,
		Workspace = Workspace,
		UserInputService = UserInputService,
		RunService = RunService,
		Drawing = Drawing,
		Vector3 = Vector3,
		Color3 = Color3,
		CFrame = CFrame,
		Enum = Enum,
		Instance = Instance,
		signal = signal,
		countVisible = countVisible,
		pending = pending,
		camera = camera,
		localPlayer = localPlayer,
		enemy = enemy,
		mate = mate,
		localChar = localChar,
		enemyChar = enemyChar,
		mateChar = mateChar,
		localRoot = localRoot,
		enemyRoot = enemyRoot,
		enemyHead = enemyHead,
		enemyTorso = enemyTorso,
		mateRoot = mateRoot,
		makePlayer = makePlayer,
		makeCharacter = makeCharacter,
	}
end

return Mock
