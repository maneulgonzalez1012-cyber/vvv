--[[
  vvv mock de Roblox — API minima para correr scripts sin el cliente.
  Solo para desarrollo/test del core. En el juego real, estos globals los
  pone el propio Roblox.
--]]

local function makeClass(name)
    local cls = {}
    cls.__index = cls
    cls.Name = name
    cls.ClassName = name
    function cls.new(...)
        local self = setmetatable({}, cls)
        if self.init then
            self:init(...)
        end
        return self
    end
    return cls
end

Vector3 = makeClass("Vector3")
function Vector3:init(x, y, z)
    self.X = x or 0
    self.Y = y or 0
    self.Z = z or 0
end
function Vector3.new(x, y, z)
    return setmetatable({ X = x or 0, Y = y or 0, Z = z or 0 }, Vector3)
end
function Vector3:__add(o)
    return Vector3.new(self.X + o.X, self.Y + o.Y, self.Z + o.Z)
end
function Vector3:__sub(o)
    return Vector3.new(self.X - o.X, self.Y - o.Y, self.Z - o.Z)
end
function Vector3:Magnitude()
    return math.sqrt(self.X ^ 2 + self.Y ^ 2 + self.Z ^ 2)
end
function Vector3:ToString()
    return string.format("%g, %g, %g", self.X, self.Y, self.Z)
end

CFrame = makeClass("CFrame")
function CFrame.new(x, y, z)
    return setmetatable({ X = x or 0, Y = y or 0, Z = z or 0, Position = Vector3.new(x, y, z) }, CFrame)
end

Color3 = makeClass("Color3")
function Color3.new(r, g, b)
    return setmetatable({ R = r or 0, G = g or 0, B = b or 0 }, Color3)
end

Instance = makeClass("Instance")
function Instance.new(className, parent)
    local self = setmetatable({}, Instance)
    self.ClassName = className
    self.Name = className
    self.Parent = parent
    self._children = {}
    return self
end
function Instance:GetChildren()
    return self._children
end
function Instance:FindFirstChild(name)
    for _, c in ipairs(self._children) do
        if c.Name == name then return c end
    end
    return nil
end
function Instance:GetService(name)
    return services[name] or Instance.new(name, game)
end

-- servicios
local services = {}

local Players = Instance.new("Players")
local LocalPlayer = Instance.new("Player")
LocalPlayer.Name = "vvv-local"
LocalPlayer.UserId = 1
LocalPlayer.DisplayName = "vvv"
Players._children = { LocalPlayer }

local Workspace = Instance.new("Workspace")
local Baseplate = Instance.new("Part")
Baseplate.Name = "Baseplate"
Baseplate.Position = Vector3.new(0, 0, 0)
Workspace._children = { Baseplate }

game = Instance.new("DataModel")
game.PlaceId = 0
game.GameId = 0
game.JobId = "00000000-0000-0000-0000-000000000000"
game.Name = "vvv-mock"
game.Parent = nil

function game:GetService(name)
    if name == "Players" then return Players end
    if name == "Workspace" then return Workspace end
    if not services[name] then
        services[name] = Instance.new(name, game)
    end
    return services[name]
end
function game:GetChildren()
    return { Players, Workspace }
end

workspace = Workspace
Players.LocalPlayer = LocalPlayer
services.Players = Players
services.Workspace = Workspace

-- task / corrutinas
task = task or {}
if type(task.spawn) ~= "function" then
    task.spawn = function(fn, ...)
        local co = coroutine.create(fn)
        coroutine.resume(co, ...)
        return co
    end
end
if type(task.delay) ~= "function" then
    task.delay = function(t, fn, ...)
        return nil
    end
end
if type(task.wait) ~= "function" then
    task.wait = function(t)
        return t or 0
    end
end

if type(wait) ~= "function" then
    wait = task.wait
end
if type(spawn) ~= "function" then
    spawn = task.spawn
end
if type(tick) ~= "function" then
    tick = function()
        return os.clock()
    end
end

Enum = { }

return true
