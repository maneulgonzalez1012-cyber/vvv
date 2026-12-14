-- language: Luau, file: scripts/volt-esp.lua, target: cualquier executor con loadstring
-- Render 100% por instancias nativas de Roblox — sin Drawing, sin APIs inventadas.
-- Cada API verificada contra create.roblox.com/docs (Engine API, 2026-12-11):
--  · Camera:WorldToViewportPoint(worldPoint) → (Vector3 X/Y px desde la esquina del
--    viewport, Z = profundidad en studs; boolean en pantalla). Los docs la emparejan
--    explícitamente con ScreenGui.IgnoreGuiInset para posicionar GUI:
--    create.roblox.com/docs/reference/engine/classes/Camera#WorldToViewportPoint
--  · ScreenGui: solo se muestra parented a PlayerGui; DisplayOrder = orden Z;
--    ResetOnSpawn sobrevive a respawn. docs.../classes/ScreenGui
--  · UIStroke: Color, Thickness en píxeles por defecto. docs.../classes/UIStroke
--  · Distancia en studs — la unidad nativa de Roblox, sin conversiones inventadas.

getgenv().RAYFIELD_SECURE = true
local Rayfield = loadstring(game:HttpGet("https://sirius.menu/gen2"))()

local Players      = game:GetService("Players")
local RunService   = game:GetService("RunService")
local Camera       = workspace.CurrentCamera
local LocalPlayer  = Players.LocalPlayer
local PlayerGui    = LocalPlayer:WaitForChild("PlayerGui")

local atan2 = math.atan2 or function(y, x) return math.atan(y, x) end

-- ---------- estado ----------
local Config = {
    Enabled   = false,
    Boxes     = true,
    Names     = true,
    Health    = true,
    Distance  = true,
    Tracers   = false,
    TeamCheck = true,
    MaxDist   = 1500,
    Thickness = 1,
}

local Color = {
    Enemy = Color3.fromRGB(255, 60, 60),
    Ally  = Color3.fromRGB(80, 160, 255),
    Text  = Color3.fromRGB(255, 255, 255),
    Bg    = Color3.fromRGB(15, 15, 15),
    Dark  = Color3.fromRGB(0, 0, 0),
}

-- ---------- ScreenGui raíz ----------
local gui = Instance.new("ScreenGui")
gui.Name = "VOLT_ESP"
gui.ResetOnSpawn = false          -- sobrevive a respawn sin recrear nada
gui.IgnoreGuiInset = true         -- coordenadas de viewport directas
gui.DisplayOrder = 9999
gui.Parent = PlayerGui

-- ---------- fábricas de elementos ----------
local function newFrame(parent)
    local f = Instance.new("Frame")
    f.BackgroundTransparency = 1
    f.BorderSizePixel = 0
    f.Visible = false
    f.Parent = parent
    return f
end

local function newText(parent, size)
    local t = Instance.new("TextLabel")
    t.BackgroundTransparency = 1
    t.BorderSizePixel = 0
    t.Font = Enum.Font.GothamBold
    t.TextSize = size
    t.TextColor3 = Color.Text
    t.TextStrokeColor3 = Color.Dark
    t.TextStrokeTransparency = 0
    t.Text = ""
    t.Visible = false
    t.Parent = parent
    return t
end

-- [Player] = { box, stroke, name, hpBg, hpFg, dist, tracer }
local cache = {}

local function build(plr)
    if cache[plr] then return cache[plr] end

    local box = newFrame(gui)
    local stroke = Instance.new("UIStroke")
    stroke.Thickness = Config.Thickness
    stroke.Color = Color.Enemy
    stroke.Parent = box

    local e = {
        box    = box,
        stroke = stroke,
        name   = newText(gui, 14),
        hpBg   = newFrame(gui),
        hpFg   = newFrame(gui),
        dist   = newText(gui, 12),
        tracer = newFrame(gui),
    }
    e.hpBg.BackgroundColor3 = Color.Bg
    e.hpFg.BackgroundColor3 = Color3.fromRGB(0, 255, 100)
    e.tracer.AnchorPoint = Vector2.new(0.5, 0.5)
    cache[plr] = e
    return e
end

local function destroy(plr)
    local e = cache[plr]
    if not e then return end
    for _, inst in pairs(e) do
        if typeof(inst) == "Instance" then inst:Destroy() end
    end
    cache[plr] = nil
end

local function hide(e)
    e.box.Visible = false
    e.name.Visible = false
    e.hpBg.Visible = false
    e.hpFg.Visible = false
    e.dist.Visible = false
    e.tracer.Visible = false
end

-- ---------- lógica ----------
-- *Sin teams, TeamColor es nil para todos → nil == nil marcaría a todos aliados
--  y el team check escondería a todo el servidor en FFA.*
local function teamOf(plr)
    local mine, theirs = LocalPlayer.Team, plr.Team
    if mine and theirs then return mine == theirs end
    if mine or theirs then return false end
    local c1, c2 = LocalPlayer.TeamColor, plr.TeamColor
    if c1 and c2 and c1.Name ~= "Medium stone grey" and c2.Name ~= "Medium stone grey" then
        return c1 == c2
    end
    return false
end

local function tickESP()
    Camera = workspace.CurrentCamera
    local camPos = Camera.CFrame.Position
    local screen = Camera.ViewportSize
    local origin = Vector2.new(screen.X / 2, screen.Y) -- base de los tracers

    for _, plr in ipairs(Players:GetPlayers()) do
        local e = build(plr)
        local char = plr.Character
        local root = char and char:FindFirstChild("HumanoidRootPart")
        local hum  = char and char:FindFirstChildOfClass("Humanoid")

        local alive = Config.Enabled and plr ~= LocalPlayer and root and hum and hum.Health > 0
            and not (Config.TeamCheck and teamOf(plr))

        if not alive then
            hide(e)
        else
            local pos, onScreen = Camera:WorldToViewportPoint(root.Position)
            local dist = (root.Position - camPos).Magnitude

            if not onScreen or dist > Config.MaxDist then
                hide(e)
            else
                local h = math.clamp((1400 / dist) * (screen.Y / 900) * 60, 24, screen.Y * 0.8)
                local w = h * 0.55
                local top = Vector2.new(pos.X - w / 2, pos.Y - h / 2)
                local ally = teamOf(plr)
                local col = ally and Color.Ally or Color.Enemy

                -- box + borde
                e.box.Visible = Config.Boxes
                if Config.Boxes then
                    e.box.Position = UDim2.fromOffset(top.X, top.Y)
                    e.box.Size = UDim2.fromOffset(w, h)
                    e.stroke.Color = col
                    e.stroke.Thickness = Config.Thickness
                end

                -- nombre
                e.name.Visible = Config.Names
                if Config.Names then
                    e.name.Text = plr.DisplayName
                    e.name.Position = UDim2.fromOffset(pos.X, top.Y - 20)
                    e.name.Size = UDim2.fromOffset(200, 18)
                    e.name.AnchorPoint = Vector2.new(0.5, 0)
                    e.name.TextColor3 = Config.Boxes and col or Color.Text
                end

                -- barra de vida
                local hp = math.clamp(hum.Health / (hum.MaxHealth > 0 and hum.MaxHealth or 100), 0, 1)
                e.hpBg.Visible = Config.Health
                e.hpFg.Visible = Config.Health
                if Config.Health then
                    local bx, by = top.X - 10, top.Y
                    e.hpBg.Position = UDim2.fromOffset(bx, by)
                    e.hpBg.Size = UDim2.fromOffset(4, h)
                    e.hpBg.BackgroundColor3 = Color.Bg
                    e.hpFg.Position = UDim2.fromOffset(bx, by + h * (1 - hp))
                    e.hpFg.Size = UDim2.fromOffset(4, math.max(h * hp, 1))
                    e.hpFg.BackgroundColor3 = Color3.fromRGB(255 * (1 - hp), 255 * hp, 60)
                end

                -- distancia
                e.dist.Visible = Config.Distance
                if Config.Distance then
                    e.dist.Text = string.format("%d studs", math.floor(dist)) -- unidad nativa
                    e.dist.Position = UDim2.fromOffset(pos.X, top.Y + h + 4)
                    e.dist.Size = UDim2.fromOffset(120, 16)
                    e.dist.AnchorPoint = Vector2.new(0.5, 0)
                end

                -- trazador: frame rotado de la base inferior-centro al box
                e.tracer.Visible = Config.Tracers
                if Config.Tracers then
                    local dx, dy = pos.X - origin.X, (top.Y + h) - origin.Y
                    local len = math.sqrt(dx * dx + dy * dy)
                    if len > 1 then
                        e.tracer.Position = UDim2.fromOffset(
                            origin.X + dx / 2, origin.Y + dy / 2)
                        e.tracer.Size = UDim2.fromOffset(Config.Thickness, len)
                        e.tracer.Rotation = math.deg(atan2(dx, -dy))
                        e.tracer.BackgroundColor3 = col
                    end
                end
            end
        end
    end
end

-- ---------- limpieza ----------
local function wipeAll()
    for plr in pairs(cache) do destroy(plr) end
end

Players.PlayerRemoving:Connect(function(plr) destroy(plr) end)
LocalPlayer.CharacterRemoving:Connect(wipeAll)

-- ---------- Rayfield Gen2 ----------
local window = Rayfield:CreateWindow({
    name = "VOLT ESP",
    subtitle = "Gen2 · universal",
    sidebarLayout = true,
})

getgenv().VOLT_ESP_WINDOW = window -- el loader destruye esta referencia en re-run

local tab = window:CreateTab({ name = "ESP", icon = 93364949241311 })

tab:CreateToggle({ name = "ESP Master", callback = function(v) Config.Enabled = v end })
tab:CreateToggle({ name = "Boxes", callback = function(v) Config.Boxes = v end })
tab:CreateToggle({ name = "Names", callback = function(v) Config.Names = v end })
tab:CreateToggle({ name = "Health Bars", callback = function(v) Config.Health = v end })
tab:CreateToggle({ name = "Distance", callback = function(v) Config.Distance = v end })
tab:CreateToggle({ name = "Tracers", callback = function(v) Config.Tracers = v end })
tab:CreateToggle({ name = "Team Check", callback = function(v) Config.TeamCheck = v end })
tab:CreateSlider({
    name = "Max Distance",
    range = { 200, 5000 },
    value = 1500,
    callback = function(v) Config.MaxDist = v end,
})

RunService.RenderStepped:Connect(tickESP)
print("[VOLT ESP] universal listo (instancias, sin Drawing) — activa ESP Master.")
