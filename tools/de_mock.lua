--[[
	de_mock.lua — mock de Roblox para los self-tests del turbo.

	No hay Roblox en CI, así que el motor del turbo se ejercita contra
	esto: Instances con jerarquía y propiedades, un auto con asiento y
	ruedas, Players/Workspace/RunService/UserInputService, un disco
	en memoria para writefile/readfile y un reloj que no avanza solo.

	Lo importante es lo que NO hace: no simula física. El turbo escribe
	propiedades y crea constraints; el test verifica exactamente eso,
	que es lo único que se puede afirmar sin un motor de física real.
]]

local Mock = {}

--------------------------------------------------------------------------
-- Vector3
--------------------------------------------------------------------------

local Vector3 = {}
Vector3.__index = function(self, key)
	if key == "Magnitude" then
		return math.sqrt(self.X * self.X + self.Y * self.Y + self.Z * self.Z)
	elseif key == "Unit" then
		local m = self.Magnitude
		if m == 0 then
			return Vector3.new(0, 0, 0)
		end
		return Vector3.new(self.X / m, self.Y / m, self.Z / m)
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
		return Vector3.new(b.X * a, b.Y * a, b.Z * a)
	elseif type(b) == "number" then
		return Vector3.new(a.X * b, a.Y * b, a.Z * b)
	end
	return Vector3.new(a.X * b.X, a.Y * b.Y, a.Z * b.Z)
end
function Vector3.__div(a, b)
	if type(b) == "number" then
		return Vector3.new(a.X / b, a.Y / b, a.Z / b)
	end
	return Vector3.new(a.X / b.X, a.Y / b.Y, a.Z / b.Z)
end
function Vector3.__tostring(v)
	return string.format("Vector3(%.1f, %.1f, %.1f)", v.X, v.Y, v.Z)
end

Mock.Vector3 = Vector3

--------------------------------------------------------------------------
-- CFrame
--------------------------------------------------------------------------

local CFrame = {}
function CFrame.new(x, y, z)
	return setmetatable({
		p = Vector3.new(x or 0, y or 0, z or 0),
		look = Vector3.new(0, 0, -1),
	}, {
		__index = function(self, key)
			if key == "LookVector" then
				return self.look
			elseif key == "Position" then
				return self.p
			end
			return nil
		end,
		__tostring = function()
			return "CFrame"
		end,
	})
end
-- CFrame apuntando a un vector: el test lo usa para orientar el auto
function CFrame.lookAt(from, to)
	local frame = CFrame.new(from.X, from.Y, from.Z)
	frame.look = (to - from).Unit
	return frame
end

Mock.CFrame = CFrame

--------------------------------------------------------------------------
-- Enum
--------------------------------------------------------------------------

local function enumItem(name)
	return {
		Name = name,
		__enum = true,
	}
end

local KeyCode = {}
for _, name in ipairs({
	"W", "A", "S", "D", "Up", "Down", "Left", "Right",
	"RightControl", "RightAlt", "LeftControl", "Space", "K",
}) do
	KeyCode[name] = enumItem(name)
end

Mock.Enum = {
	KeyCode = KeyCode,
	UserInputType = {
		MouseButton1 = enumItem("MouseButton1"),
	},
}

--------------------------------------------------------------------------
-- Instance
--------------------------------------------------------------------------

local Instance_ = {}
Instance_.__index = function(self, key)
	local method = Instance_["__" .. tostring(key)]
	if method then
		return method
	end
	return rawget(self, "__props")[key]
end
Instance_.__newindex = function(self, key, value)
	rawget(self, "__props")[key] = value
end

local function newInstance(className, name)
	local props = {
		Name = name or className,
		ClassName = className,
		Parent = nil,
		Children = {},
	}

	local instance = setmetatable({
		__props = props,
		__class = className,
	}, Instance_)

	return instance
end

function Instance_.__IsA(self, className)
	if self.__class == className then
		return true
	end
	-- aproximación suficiente: Seat/Parts cuentan como BasePart
	if className == "BasePart" then
		return self.__class == "Part"
			or self.__class == "MeshPart"
			or self.__class == "VehicleSeat"
			or self.__class == "WedgePart"
	end
	return false
end

function Instance_.__IsDescendantOf(self, ancestor)
	local current = self.__props.Parent
	while current do
		if current == ancestor then
			return true
		end
		current = current.__props.Parent
	end
	return false
end

function Instance_.__FindFirstChild(self, name)
	for _, child in ipairs(self.__props.Children) do
		if child.__props.Name == name then
			return child
		end
	end
	return nil
end

function Instance_.__FindFirstChildWhichIsA(self, className, recursive)
	for _, child in ipairs(self.__props.Children) do
		if child:IsA(className) then
			return child
		end
	end
	if recursive then
		for _, child in ipairs(self.__props.Children) do
			local found = child:FindFirstChildWhichIsA(className, true)
			if found then
				return found
			end
		end
	end
	return nil
end

function Instance_.__GetChildren(self)
	local copy = {}
	for index, child in ipairs(self.__props.Children) do
		copy[index] = child
	end
	return copy
end

function Instance_.__GetDescendants(self)
	local out = {}
	local function walk(node)
		for _, child in ipairs(node.__props.Children) do
			table.insert(out, child)
			walk(child)
		end
	end
	walk(self)
	return out
end

function Instance_.__Destroy(self)
	local parent = self.__props.Parent
	if parent then
		for index, child in ipairs(parent.__props.Children) do
			if child == self then
				table.remove(parent.__props.Children, index)
				break
			end
		end
	end
	self.__props.Parent = nil
	self.__destroyed = true
end

-- el campo Parent se comporta como propiedad normal, pero además mueve
-- la instancia en la jerarquía de los GetChildren
local rawNewIndex = Instance_.__newindex
Instance_.__newindex = function(self, key, value)
	if key == "Parent" then
		local props = rawget(self, "__props")
		local previous = props.Parent
		if previous then
			for index, child in ipairs(previous.__props.Children) do
				if child == self then
					table.remove(previous.__props.Children, index)
					break
				end
			end
		end
		props.Parent = value
		if value then
			table.insert(value.__props.Children, self)
		end
		return
	end
	rawNewIndex(self, key, value)
end

Mock.Instance = {
	new = function(className)
		return newInstance(className)
	end,
}

--------------------------------------------------------------------------
-- señales
--------------------------------------------------------------------------

local function newSignal()
	local handlers = {}
	local signal = {}

	function signal:Connect(fn)
		table.insert(handlers, fn)
		return {
			Disconnect = function()
				for index, handler in ipairs(handlers) do
					if handler == fn then
						table.remove(handlers, index)
						break
					end
				end
			end,
		}
	end

	function signal:Fire(...)
		for _, handler in ipairs(handlers) do
			handler(...)
		end
	end

	function signal:count()
		return #handlers
	end

	return signal
end

Mock.newSignal = newSignal

--------------------------------------------------------------------------
-- mundo
--------------------------------------------------------------------------

local function valueObject(className, name, value)
	local instance = newInstance(className, name)
	instance.__props.Value = value
	return instance
end

--[[
	buildCar(opts) arma un auto como los de Driving Empire:

		Car (Model)
		  Chassis
		    VehicleSeat (VehicleSeat, MaxSpeed, Torque, ThrottleFloat)
		  Handling
		    MaxSpeed (NumberValue)
		    Torque (NumberValue)
		  Wheels
		    Wheel1..4 (Part, Velocity, RotVelocity)
		  HingeConstraint x2
]]
local function buildCar(name)
	local car = newInstance("Model", name)

	local chassis = newInstance("Folder", "Chassis")
	chassis.Parent = car

	local seat = newInstance("VehicleSeat", "VehicleSeat")
	seat.__props.MaxSpeed = 120
	seat.__props.Torque = 10
	seat.__props.ThrottleFloat = 0
	seat.__props.CFrame = CFrame.new(0, 0, 0)
	seat.__props.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
	seat.__props.Velocity = Vector3.new(0, 0, 0)
	seat.Parent = chassis

	local handling = newInstance("Folder", "Handling")
	handling.Parent = car
	local maxSpeed = valueObject("NumberValue", "MaxSpeed", 120)
	maxSpeed.Parent = handling
	local torque = valueObject("NumberValue", "Torque", 10)
	torque.Parent = handling

	local wheels = newInstance("Folder", "Wheels")
	wheels.Parent = car
	local wheelParts = {}
	for index = 1, 4 do
		local wheel = newInstance("Part", "Wheel" .. index)
		wheel.__props.Velocity = Vector3.new(0, 0, 0)
		wheel.__props.RotVelocity = Vector3.new(0, 0, 0)
		wheel.Parent = wheels
		table.insert(wheelParts, wheel)
	end

	local hinge = newInstance("HingeConstraint", "Motor1")
	hinge.__props.MotorMaxTorque = 0
	hinge.Parent = chassis

	return {
		model = car,
		seat = seat,
		maxSpeed = maxSpeed,
		torque = torque,
		wheels = wheelParts,
		hinge = hinge,
	}
end

Mock.buildCar = buildCar

--[[
	install(opts) deja el globals listos.

	opts.seated   (default true)  el jugador arranca sentado en el auto
	opts.disk     (default true)  hay writefile/readfile
	opts.diskData (tabla)         contenido inicial del "disco"

	Devuelve ctx con todo lo que el test necesita tocar a mano.
]]
function Mock.install(opts)
	opts = opts or {}

	local disk = {}
	if opts.diskData then
		for path, contents in pairs(opts.diskData) do
			disk[path] = contents
		end
	end

	local ctx = {
		instances = {},
		disk = disk,
		pressed = {},
		tasks = {},
		taskErrors = {},
	}

	-- Workspace
	local workspace = newInstance("Workspace", "Workspace")
	ctx.workspace = workspace

	local vehicles = newInstance("Folder", "Vehicles")
	vehicles.Parent = workspace
	ctx.vehicles = vehicles

	-- el auto del jugador
	local car = buildCar("MiAuto")
	car.model.Parent = vehicles
	ctx.car = car

	-- Players
	local character = newInstance("Model", "Character")
	local humanoid = newInstance("Humanoid", "Humanoid")
	humanoid.Parent = character
	local rootPart = newInstance("Part", "HumanoidRootPart")
	rootPart.Parent = character
	ctx.character = character
	ctx.humanoid = humanoid

	local player = newInstance("Player", "Jugador")
	player.__props.Character = character
	player.__props.Name = "Jugador"
	ctx.player = player
	ctx.playerName = "Jugador"

	if opts.seated ~= false then
		humanoid.__props.SeatPart = car.seat
	end

	local playerList = { player }
	local players = newInstance("Players", "Players")
	players.__props.LocalPlayer = player
	players.__props.GetPlayers = function()
		return { player }
	end
	ctx.players = players

	-- RunService: el test dispara los frames a mano
	local RenderStepped = newSignal()
	ctx.RenderStepped = RenderStepped
	local runService = newInstance("RunService", "RunService")
	runService.__props.RenderStepped = RenderStepped
	ctx.runService = runService

	-- UserInputService: teclado controlado por el test
	local InputBegan = newSignal()
	local InputEnded = newSignal()
	ctx.InputBegan = InputBegan
	ctx.InputEnded = InputEnded
	local inputService = newInstance("UserInputService", "UserInputService")
	inputService.__props.InputBegan = InputBegan
	inputService.__props.InputEnded = InputEnded
	inputService.__props.GetKeysPressed = function()
		return ctx.pressed
	end
	inputService.__props.GetFocusedTextBox = function()
		return ctx.focused
	end
	ctx.inputService = inputService

	local services = {
		Players = players,
		Workspace = workspace,
		RunService = runService,
		UserInputService = inputService,
	}

	local game = {
		GetService = function(_, name)
			return services[name]
		end,
		PlaceId = 3351674303,
	}
	ctx.game = game

	-- HttpService con JSON mínimo (el Store solo serializa 5 campos)
	local http = {
		JSONEncode = function(_, value)
			local parts = {}
			local order = { "enabled", "speed", "scale", "mode", "channel" }
			for _, key in ipairs(order) do
				local field = value[key]
				if field ~= nil then
					if type(field) == "string" then
						table.insert(parts, string.format("%q:%q", key, field))
					else
						table.insert(parts, string.format("%q:%s", key, tostring(field)))
					end
				end
			end
			return "{" .. table.concat(parts, ",") .. "}"
		end,
		JSONDecode = function(_, text)
			local out = {}
			for key, value in string.gmatch(text, "\"([%w_]+)\":\"([^\"]*)\"") do
				if value == "true" or value == "false" then
					out[key] = value == "true"
				elseif tonumber(value) then
					out[key] = tonumber(value)
				else
					out[key] = value
				end
			end
			for key, value in string.gmatch(text, "\"([%w_]+)\":([%w%.%-]+)") do
				if value == "true" then
					out[key] = true
				elseif value == "false" then
					out[key] = false
				elseif tonumber(value) then
					out[key] = tonumber(value)
				end
			end
			return out
		end,
	}
	ctx.http = http
	services.HttpService = http

	-- entorno: globals que usa el bundle
	local env = {
		game = game,
		Instance = Mock.Instance,
		Vector3 = Vector3,
		Vector2 = {
			new = function(x, y)
				return { X = x or 0, Y = y or 0 }
			end,
		},
		CFrame = CFrame,
		Enum = Mock.Enum,
		warn = function(text)
			table.insert(ctx.warnings or {}, text)
		end,
		-- task.spawn corre la función en una corrutina y task.wait cede:
		-- los bucles de monitoreo de la GUI son infinitos y si se ejecutan
		-- en línea cuelgan el test. ctx.advance(n) los avanza a mano.
		task = {
			wait = function()
				if coroutine.isyieldable and coroutine.isyieldable() then
					coroutine.yield()
				end
			end,
			spawn = function(fn, ...)
				local co = coroutine.create(fn)
				table.insert(ctx.tasks, co)
				local ok, err = coroutine.resume(co, ...)
				if not ok then
					table.insert(ctx.taskErrors, tostring(err))
				end
				return co
			end,
			delay = function(_, fn, ...)
				return ctx.env.task.spawn(fn, ...)
			end,
		},
		os = os,
	}

	local log = {}
	env.warn = function(text)
		table.insert(log, tostring(text))
	end
	ctx.log = log

	if opts.disk ~= false then
		env.writefile = function(path, contents)
			disk[path] = contents
		end
		env.readfile = function(path)
			local value = disk[path]
			if value == nil then
				error("no existe " .. tostring(path), 2)
			end
			return value
		end
		env.isfile = function(path)
			return disk[path] ~= nil
		end
		env.delfile = function(path)
			disk[path] = nil
		end
	end

	-- el chunk corre con este env: lo que no esté acá cae a la librería
	-- estándar de Lua (math, string, pcall, type...) y _G es el env mismo,
	-- que es lo que espera install() para guardar la instancia
	env._G = env
	setmetatable(env, { __index = _G })

	ctx.env = env
	ctx.log = log

	return ctx
end

--[[
	run(ctx, chunk) ejecuta el bundle con el entorno del mock.

	Se usa load(chunk, nombre, "t", env) para que el bundle no vea nada
	del entorno del test.
]]
function Mock.run(ctx, chunk, name)
	local fn = assert(load(chunk, name or "artefacto", "t", ctx.env))
	return fn()
end

-- helpers que usan los tests
function Mock.press(ctx, name)
	local keyCode = Mock.Enum.KeyCode[name]
	table.insert(ctx.pressed, keyCode)
	ctx.InputBegan:Fire({ KeyCode = keyCode }, false)
end

function Mock.release(ctx, name)
	local keyCode = Mock.Enum.KeyCode[name]
	for index, pressed in ipairs(ctx.pressed) do
		if pressed == keyCode then
			table.remove(ctx.pressed, index)
			break
		end
	end
	ctx.InputEnded:Fire({ KeyCode = keyCode }, false)
end

function Mock.frame(ctx)
	ctx.RenderStepped:Fire(1 / 60)
end

--[[
	advance(ctx, times) avanza las corrutinas de task.spawn.

	Un bucle de monitoreo con task.wait(0.25) da una vuelta por avance,
	así que el test puede pedir "que el monitor actualice" sin esperar
	tiempo real ni cologar el proceso.
]]
function Mock.advance(ctx, times)
	for _ = 1, (times or 1) do
		for index = #ctx.tasks, 1, -1 do
			local co = ctx.tasks[index]
			if coroutine.status(co) == "dead" then
				table.remove(ctx.tasks, index)
			else
				local ok, err = coroutine.resume(co)
				if not ok then
					table.insert(ctx.taskErrors, tostring(err))
					table.remove(ctx.tasks, index)
				end
			end
		end
	end
end

return Mock
