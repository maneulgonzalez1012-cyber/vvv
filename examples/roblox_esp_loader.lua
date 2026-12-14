-- Loader autónomo: pega este archivo completo en tu executor; carga Rayfield Gen 2 automáticamente.
-- Generado por tools/build_roblox_esp_loader.py; no editar a mano.
local function runESP()
-- ESP sencillo para Roblox: pega este archivo en un executor o ejecútalo como LocalScript.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local localPlayer = Players.LocalPlayer
assert(localPlayer, "Ejecuta el ESP en el cliente (LocalScript o executor).")
local playerGui = localPlayer:WaitForChild("PlayerGui")

local settings = { enabled = true, teamCheck = false, names = true, health = true, fillTransparency = 0.75 }
local toggleKey = Enum.KeyCode.RightShift
local tracked = {}
local connections = {}
local elapsed = 0
local destroyed = false
local enabledChanged
local onDestroy
local api = {}

local shared = _G
if type(getgenv) == "function" then
    shared = getgenv() or shared
end
if shared.SimpleRobloxESP and type(shared.SimpleRobloxESP.Destroy) == "function" then
    pcall(function() shared.SimpleRobloxESP:Destroy() end)
end

local function clear(entry)
    if entry then
        entry.highlight:Destroy()
        entry.label:Destroy()
    end
end

local function sameTeam(player)
    return not localPlayer.Neutral and not player.Neutral
        and localPlayer.Team ~= nil and player.Team ~= nil
        and localPlayer.Team == player.Team
end

local function colorFor(player)
    if sameTeam(player) then
        return Color3.fromRGB(80, 255, 120)
    end
    if not localPlayer.Neutral and not player.Neutral
        and localPlayer.Team ~= nil and player.Team ~= nil then
        return Color3.fromRGB(255, 75, 75)
    end
    return Color3.fromRGB(70, 190, 255)
end

local function create(character, anchor)
    local highlight = Instance.new("Highlight")
    highlight.Name = "SimpleESP_Highlight"
    highlight.Adornee = character
    highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
    highlight.FillTransparency = settings.fillTransparency
    highlight.OutlineTransparency = 0
    highlight.Enabled = false
    highlight.Parent = character

    local label = Instance.new("BillboardGui")
    label.Name = "SimpleESP_Label"
    label.Adornee = anchor
    label.AlwaysOnTop = true
    label.Size = UDim2.fromOffset(170, 40)
    label.StudsOffset = Vector3.new(0, 2.5, 0)
    label.Enabled = false

    local text = Instance.new("TextLabel")
    text.Name = "Text"
    text.BackgroundTransparency = 1
    text.Size = UDim2.fromScale(1, 1)
    text.Font = Enum.Font.GothamBold
    text.TextSize = 14
    text.TextStrokeTransparency = 0
    text.TextStrokeColor3 = Color3.new(0, 0, 0)
    text.RichText = false
    text.Parent = label
    label.Parent = playerGui

    return { character = character, highlight = highlight, label = label, text = text }
end

local function scan()
    local present = {}
    for _, player in ipairs(Players:GetPlayers()) do
        if player ~= localPlayer then
            present[player] = true
            local character = player.Character
            local anchor = character and (character:FindFirstChild("Head")
                or character:FindFirstChild("HumanoidRootPart")
                or character:FindFirstChild("Torso"))
            local humanoid = character and character:FindFirstChildOfClass("Humanoid")
            local entry = tracked[player]

            if not character or not character.Parent or not anchor or not anchor:IsA("BasePart") then
                clear(entry)
                tracked[player] = nil
            else
                if not entry or entry.character ~= character
                    or entry.highlight.Parent ~= character or entry.label.Parent ~= playerGui then
                    clear(entry)
                    entry = create(character, anchor)
                    tracked[player] = entry
                end
                entry.label.Adornee = anchor

                local visible = settings.enabled and (not humanoid or humanoid.Health > 0)
                    and (not settings.teamCheck or not sameTeam(player))
                local color = colorFor(player)
                entry.highlight.Enabled = visible
                entry.highlight.FillColor = color
                entry.highlight.OutlineColor = color
                entry.highlight.FillTransparency = settings.fillTransparency
                entry.text.TextColor3 = color

                local parts = {}
                if settings.names then
                    local name = player.DisplayName and player.DisplayName ~= "" and player.DisplayName or player.Name
                    parts[#parts + 1] = name
                end
                if settings.health and humanoid then
                    local health = math.max(0, math.floor(humanoid.Health + 0.5))
                    parts[#parts + 1] = tostring(health) .. " HP"
                end
                entry.text.Text = table.concat(parts, " | ")
                entry.label.Enabled = visible and #parts > 0
            end
        end
    end

    for player, entry in pairs(tracked) do
        if not present[player] then
            clear(entry)
            tracked[player] = nil
        end
    end
end

function api:GetState()
    return {
        enabled = settings.enabled, teamCheck = settings.teamCheck, names = settings.names,
        health = settings.health, fillTransparency = settings.fillTransparency,
    }
end

function api:SetEnabled(value)
    if destroyed then return end
    local previous = settings.enabled
    settings.enabled = not not value
    scan()
    if previous ~= settings.enabled and enabledChanged then enabledChanged(settings.enabled) end
end

function api:Toggle()
    self:SetEnabled(not settings.enabled)
end

function api:SetTeamCheck(value)
    if destroyed then return end
    settings.teamCheck = not not value
    scan()
end

function api:SetNames(value)
    if destroyed then return end
    settings.names = not not value
    scan()
end

function api:SetHealth(value)
    if destroyed then return end
    settings.health = not not value
    scan()
end

function api:SetFillTransparency(value)
    if destroyed or type(value) ~= "number" or value ~= value then return end
    settings.fillTransparency = math.max(0, math.min(1, value))
    scan()
end

function api:OnEnabledChanged(callback)
    if not destroyed and type(callback) == "function" then enabledChanged = callback end
end

function api:OnDestroy(callback)
    if not destroyed and type(callback) == "function" then onDestroy = callback end
end

function api:Destroy()
    if destroyed then return end
    destroyed = true
    for _, connection in ipairs(connections) do connection:Disconnect() end
    for player, entry in pairs(tracked) do
        clear(entry)
        tracked[player] = nil
    end
    if onDestroy then pcall(onDestroy) end
    if shared.SimpleRobloxESP == api then shared.SimpleRobloxESP = nil end
end

connections[#connections + 1] = RunService.Heartbeat:Connect(function(dt)
    elapsed = elapsed + dt
    if elapsed >= 0.25 then
        elapsed = 0
        scan()
    end
end)
connections[#connections + 1] = UserInputService.InputBegan:Connect(function(input)
    if input.KeyCode == toggleKey and not UserInputService:GetFocusedTextBox() then
        api:Toggle()
    end
end)

shared.SimpleRobloxESP = api
scan()
return api
end

-- Fragmento de interfaz; usa examples/roblox_esp_loader.lua para ejecutarlo.
-- Rayfield Gen 2 v1.1.0 requiere HttpGet/loadstring; el espejo está fijado a un commit.
local function loadRayfield()
    local urls = {
        "https://raw.githubusercontent.com/Dan1yxTeam/Rayfield-Gen2/bca90db7d921415234271321ffaf83c58a044dd8/source.lua",
        "https://sirius.menu/gen2",
    }
    local lastError = "sin respuesta"
    for _, url in ipairs(urls) do
        local ok, result = pcall(function()
            local source = game:HttpGet(url)
            if type(source) ~= "string" or #source < 100 then error("respuesta vacía", 0) end
            local chunk, compileError = loadstring(source)
            if type(chunk) ~= "function" then error(tostring(compileError or "código inválido"), 0) end
            local library = chunk()
            if type(library) ~= "table" or type(library.CreateWindow) ~= "function" then
                error("no se encontró Rayfield Gen 2", 0)
            end
            return library
        end)
        if ok then return result end
        lastError = tostring(result)
    end
    return nil, lastError
end

local esp = runESP()
local rayfield, loadError = loadRayfield()
if not rayfield then
    warn("Rayfield Gen 2 no se pudo cargar; el ESP sigue activo: " .. tostring(loadError))
    return esp
end

local window
local ok, uiError = pcall(function()
    window = rayfield:CreateWindow({ name = "ESP Roblox", subtitle = "Rayfield Gen 2", theme = "default" })
    local tab = window:CreateTab({ name = "ESP" })
    local state = esp:GetState()

    tab:CreateSection({ name = "Visuales" })
    local enabledToggle = tab:CreateToggle({
        name = "ESP activo", description = "Contorno visible a través de paredes", value = state.enabled,
        callback = function(value) esp:SetEnabled(value) end,
    })
    tab:CreateToggle({
        name = "Ocultar compañeros", value = state.teamCheck,
        callback = function(value) esp:SetTeamCheck(value) end,
    })
    tab:CreateToggle({
        name = "Nombres", value = state.names,
        callback = function(value) esp:SetNames(value) end,
    })
    tab:CreateToggle({
        name = "Vida", value = state.health,
        callback = function(value) esp:SetHealth(value) end,
    })
    tab:CreateSlider({
        name = "Transparencia del relleno", range = { 0, 100 }, increment = 5,
        value = math.floor(state.fillTransparency * 100 + 0.5), suffix = "%",
        callback = function(value) esp:SetFillTransparency(value / 100) end,
    })

    tab:CreateSection({ name = "Controles" })
    tab:CreateButton({ name = "Ocultar menú (K)", callback = function() window:ToggleHide() end })
    tab:CreateButton({ name = "Cerrar ESP y GUI", callback = function() esp:Destroy() end })

    esp:OnEnabledChanged(function(value) enabledToggle:Set(value, true) end)
    esp:OnDestroy(function()
        if window and not window.unloaded and type(window.Unload) == "function" then window:Unload() end
    end)
    if type(window.Show) == "function" then pcall(function() window:Show() end) end
end)

if not ok then
    if window and not window.unloaded and type(window.Unload) == "function" then
        pcall(function() window:Unload() end)
    end
    warn("Rayfield Gen 2 no pudo crear la GUI; el ESP sigue activo: " .. tostring(uiError))
end
return esp
