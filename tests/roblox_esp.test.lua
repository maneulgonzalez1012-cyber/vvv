local function signal()
    local result = { callbacks = {} }
    function result:Connect(callback)
        local connection = { Connected = true }
        function connection:Disconnect() self.Connected = false end
        self.callbacks[connection] = callback
        return connection
    end
    function result:Fire(...)
        for connection, callback in pairs(self.callbacks) do
            if connection.Connected then callback(...) end
        end
    end
    return result
end

local function instance(className)
    local object = {}
    local data = { ClassName = className, Children = {} }
    local methods = {}
    function methods:IsA(name)
        return name == data.ClassName or (name == "BasePart" and (data.ClassName == "Part" or data.ClassName == "MeshPart"))
    end
    function methods:FindFirstChild(name)
        for child in pairs(data.Children) do
            if child.Name == name then return child end
        end
    end
    function methods:FindFirstChildOfClass(name)
        for child in pairs(data.Children) do
            if child.ClassName == name then return child end
        end
    end
    function methods:Destroy()
        if data.Parent then data.Parent.Children[object] = nil end
        data.Parent = nil
        data.Destroyed = true
    end
    return setmetatable(object, {
        __index = function(_, key) return methods[key] or data[key] or methods.FindFirstChild(object, key) end,
        __newindex = function(_, key, value)
            if key == "Parent" then
                if data.Parent then data.Parent.Children[object] = nil end
                data.Parent = value
                if value then value.Children[object] = true end
            else
                data[key] = value
            end
        end,
    })
end

local workspace = instance("Workspace")
local gui = instance("PlayerGui")
local players = {}
local heartbeat = signal()
local input = signal()
local focused = nil
local _G = {}
local httpMode = "primary"
local httpCalls = {}
local warnings = {}
local loadstringCalls = 0
local rayfieldWindows = {}
local function warn(message) warnings[#warnings + 1] = tostring(message) end
local localPlayer = { Name = "Local", DisplayName = "Local", Team = nil, Neutral = true }
function localPlayer:WaitForChild(name)
    assert(name == "PlayerGui")
    return gui
end
local function player(name, display, team)
    return { Name = name, DisplayName = display or name, Team = team, Neutral = team == nil }
end
local function character(health, anchorName)
    local model = instance("Model")
    model.Parent = workspace
    local anchor = instance("Part")
    anchor.Name = anchorName or "Head"
    anchor.Parent = model
    local humanoid = instance("Humanoid")
    humanoid.Name = "Humanoid"
    humanoid.Health = health or 100
    humanoid.Parent = model
    return model, humanoid, anchor
end
local function color(r, g, b) return { r = r, g = g, b = b } end
local function sameColor(left, right) return left.r == right.r and left.g == right.g and left.b == right.b end
local function findLabel()
    return gui:FindFirstChild("SimpleESP_Label")
end

local services = {
    Players = { LocalPlayer = localPlayer, GetPlayers = function() return players end },
    RunService = { Heartbeat = heartbeat },
    UserInputService = { InputBegan = input, GetFocusedTextBox = function() return focused end },
}
local game = {
    GetService = function(_, name) return assert(services[name], name) end,
    HttpGet = function(_, url)
        httpCalls[#httpCalls + 1] = url
        if httpMode == "fail" or (httpMode == "fallback" and url:find("Dan1yxTeam/Rayfield-Gen2", 1, true)) then
            error("offline")
        end
        return string.rep("x", 100) .. "RAYFIELD_GEN2"
    end,
}
local Enum = { KeyCode = { RightShift = "RightShift" }, HighlightDepthMode = { AlwaysOnTop = "AlwaysOnTop" }, Font = { GothamBold = "GothamBold" } }
local Instance = { new = instance }
local Color3 = { new = color, fromRGB = color }
local UDim2 = { fromOffset = function(x, y) return { x = x, y = y } end, fromScale = function(x, y) return { x = x, y = y } end }
local Vector3 = { new = function(x, y, z) return { x = x, y = y, z = z } end }

local function control(props)
    local result = { props = props, value = props.value, callback = props.callback, callbackCalls = 0 }
    function result:Set(value, skipCallback)
        self.value = value
        if not skipCallback and self.callback then
            self.callbackCalls = self.callbackCalls + 1
            self.callback(value)
        end
    end
    return result
end
local rayfield = {}
function rayfield:CreateWindow(props)
    local window = { props = props, tabs = {}, unloaded = false, hidden = true, unloadCalls = 0 }
    function window:CreateTab(tabProps)
        local tab = { props = tabProps, controls = {}, sections = {} }
        function tab:CreateSection(sectionProps) self.sections[#self.sections + 1] = sectionProps end
        local function add(self, kind, itemProps)
            local item = control(itemProps)
            item.kind = kind
            self.controls[itemProps.name] = item
            return item
        end
        function tab:CreateToggle(itemProps) return add(self, "toggle", itemProps) end
        function tab:CreateSlider(itemProps) return add(self, "slider", itemProps) end
        function tab:CreateButton(itemProps) return add(self, "button", itemProps) end
        self.tabs[#self.tabs + 1] = tab
        return tab
    end
    function window:Show() self.hidden = false end
    function window:ToggleHide() self.hidden = not self.hidden end
    function window:Unload() self.unloaded = true; self.unloadCalls = self.unloadCalls + 1 end
    rayfieldWindows[#rayfieldWindows + 1] = window
    return window
end
local function loadstring(source)
    loadstringCalls = loadstringCalls + 1
    if not source:find("RAYFIELD_GEN2", 1, true) then return nil, "invalid source" end
    return function() return rayfield end
end

-- RUN_ESP_HERE
-- RUN_LOADER_HERE

local enemy = player("Enemy", "Enemigo")
local model, humanoid, head = character(100)
enemy.Character = model
local ownModel = character(100)
localPlayer.Character = ownModel
players = { localPlayer, enemy }

local api = runESP()
local highlight = model:FindFirstChild("SimpleESP_Highlight")
local label = findLabel()
assert(highlight and highlight.Enabled and highlight.DepthMode == "AlwaysOnTop", "highlight through walls")
assert(label and label.Enabled and label.Adornee == head and label.Text.Text == "Enemigo | 100 HP", "name and health")
assert(not ownModel:FindFirstChild("SimpleESP_Highlight"), "local player excluded")
assert(sameColor(highlight.FillColor, color(70, 190, 255)), "neutral color")

api:SetEnabled(false)
assert(not highlight.Enabled and not label.Enabled, "API disables ESP")
input:Fire({ KeyCode = "RightShift" })
assert(highlight.Enabled and label.Enabled, "key toggles ESP on")
focused = "textbox"
input:Fire({ KeyCode = "RightShift" })
assert(highlight.Enabled, "typing does not toggle ESP")
focused = nil

local team = {}
localPlayer.Team = team
localPlayer.Neutral = false
enemy.Team = team
enemy.Neutral = false
api:SetTeamCheck(true)
assert(not highlight.Enabled and not label.Enabled, "team check hides teammate")
api:SetTeamCheck(false)
assert(highlight.Enabled and sameColor(highlight.FillColor, color(80, 255, 120)), "teammate color")
enemy.Team = {}
heartbeat:Fire(0.25)
assert(sameColor(highlight.FillColor, color(255, 75, 75)), "enemy color")

humanoid.Health = 0
heartbeat:Fire(0.25)
assert(not highlight.Enabled and not label.Enabled, "dead players hidden")
humanoid.Health = 42
heartbeat:Fire(0.25)
assert(highlight.Enabled and label.Text.Text == "Enemigo | 42 HP", "health updates")

local replacement, _, torso = character(80, "Torso")
enemy.Character = replacement
heartbeat:Fire(0.25)
local replacementHighlight = replacement:FindFirstChild("SimpleESP_Highlight")
local replacementLabel = findLabel()
assert(highlight.Destroyed and label.Destroyed, "respawn cleans old objects")
assert(replacementHighlight and replacementLabel and replacementLabel.Adornee == torso, "R6 respawn")

players = { localPlayer }
heartbeat:Fire(0.25)
assert(replacementHighlight.Destroyed and replacementLabel.Destroyed, "leaving cleans objects")

local newcomer = player("New", "")
local newModel = character(100)
newcomer.Character = newModel
players = { localPlayer, newcomer }
heartbeat:Fire(0.25)
assert(newModel:FindFirstChild("SimpleESP_Highlight") and findLabel().Text.Text == "New | 100 HP", "joining and empty display name")

local second = runESP()
assert(second ~= api and _G.SimpleRobloxESP == second, "rerun replaces global handle")
assert(newModel:FindFirstChild("SimpleESP_Highlight").Enabled, "rerun recreates ESP")
local currentHighlight = newModel:FindFirstChild("SimpleESP_Highlight")
local currentLabel = findLabel()
second:SetNames(false)
assert(currentLabel.Text.Text == "100 HP", "names toggle")
second:SetHealth(false)
assert(not currentLabel.Enabled, "empty label hides")
second:SetNames(true)
assert(currentLabel.Enabled and currentLabel.Text.Text == "New", "health toggle")
second:SetHealth(true)
second:SetFillTransparency(2)
assert(currentHighlight.FillTransparency == 1, "fill transparency clamps high")
second:SetFillTransparency(-1)
assert(currentHighlight.FillTransparency == 0, "fill transparency clamps low")
second:SetFillTransparency(0.75)
local observedEnabled
second:OnEnabledChanged(function(value) observedEnabled = value end)
second:SetEnabled(false)
assert(observedEnabled == false, "enabled listener")
second:SetEnabled(true)
local destroyedCallback = false
second:OnDestroy(function() destroyedCallback = true end)
second:Destroy()
assert(not newModel:FindFirstChild("SimpleESP_Highlight") and not findLabel(), "destroy cleans objects")
assert(_G.SimpleRobloxESP == nil and destroyedCallback, "destroy clears global handle and notifies")

httpMode = "fallback"
local loaderAPI = runLoader()
local window = rayfieldWindows[1]
assert(window, "Rayfield window missing: " .. table.concat(warnings, " | "))
local tab = window.tabs[1]
assert(httpCalls[1]:find("Dan1yxTeam/Rayfield-Gen2", 1, true) and httpCalls[2] == "https://sirius.menu/gen2", "Rayfield fallback")
assert(loadstringCalls == 1 and window.props.name == "ESP Roblox" and tab.props.name == "ESP" and not window.hidden, "Rayfield window and tab shown")
assert(tab.controls["ESP activo"].value and tab.controls["Nombres"].value and tab.controls["Vida"].value, "GUI defaults")
assert(tab.controls["Transparencia del relleno"].value == 75, "GUI slider default")
local loaderHighlight = newModel:FindFirstChild("SimpleESP_Highlight")
local loaderLabel = findLabel()
input:Fire({ KeyCode = "RightShift" })
assert(not loaderAPI:GetState().enabled and not tab.controls["ESP activo"].value, "key syncs GUI toggle")
tab.controls["ESP activo"]:Set(true)
assert(loaderAPI:GetState().enabled and loaderHighlight.Enabled, "GUI toggles ESP")
tab.controls["Nombres"]:Set(false)
assert(loaderLabel.Text.Text == "100 HP", "GUI names toggle")
tab.controls["Vida"]:Set(false)
assert(not loaderLabel.Enabled, "GUI health toggle")
tab.controls["Vida"]:Set(true)
tab.controls["Transparencia del relleno"]:Set(25)
assert(loaderHighlight.FillTransparency == 0.25, "GUI slider updates ESP")
tab.controls["Ocultar menú (K)"].callback()
assert(window.hidden, "GUI hide button")

httpMode = "primary"
httpCalls = {}
local nextLoader = runLoader()
assert(window.unloaded and #rayfieldWindows == 2 and #httpCalls == 1 and httpCalls[1]:find("Dan1yxTeam/Rayfield-Gen2", 1, true), "rerun unloads old GUI and uses GitHub primary")
local nextWindow = rayfieldWindows[2]
nextWindow.tabs[1].controls["Cerrar ESP y GUI"].callback()
assert(nextWindow.unloaded and _G.SimpleRobloxESP == nil, "GUI close button cleans ESP")

httpMode = "fail"
httpCalls = {}
local fallbackAPI = runLoader()
assert(fallbackAPI and _G.SimpleRobloxESP == fallbackAPI and #rayfieldWindows == 2, "ESP survives Rayfield failure")
assert(#warnings > 0 and newModel:FindFirstChild("SimpleESP_Highlight").Enabled, "Rayfield failure reports and ESP stays active")
fallbackAPI:Destroy()
