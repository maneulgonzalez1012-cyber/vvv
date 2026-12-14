-- language: Luau, file: scripts/volt-esp.lua, target: any executor with Drawing + HttpGet
-- *WorldToViewportPoint depende de la Cámara activa — se relee por frame, si el juego
--  cambia cámara tipo script el escalado sigue cuadrando.*
-- *Drawing API solo existe en clientes de executor — en Studio peta con nil.*

getgenv().RAYFIELD_SECURE = true
local Rayfield = loadstring(game:HttpGet("https://sirius.menu/gen2"))()

local Players      = game:GetService("Players")
local RunService   = game:GetService("RunService")
local Camera       = workspace.CurrentCamera
local LocalPlayer  = Players.LocalPlayer

-- *WorldToViewportPoint devuelve (Vector3, boolean) — primero las coordenadas, después
--  si está delante de la cámara. Invertir el orden indexa un boolean y mata el tick.*
if not Drawing then
    warn("[VOLT ESP] este executor no expone la API Drawing — ESP abortado.")
    return
end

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
    Box   = Color3.fromRGB(0, 255, 170),
    Enemy = Color3.fromRGB(255, 60, 60),
    Ally  = Color3.fromRGB(80, 160, 255),
    Text  = Color3.fromRGB(255, 255, 255),
    Bg    = Color3.fromRGB(15, 15, 15),
}

-- ---------- dibujo ----------
local cache = {} -- [Player] = { box, name, hpBg, hpFg, dist, tracer }

local function make(class, props)
    local d = Drawing.new(class)
    for k, v in pairs(props) do d[k] = v end
    d.Visible = false
    return d
end

local function build(plr)
    if cache[plr] then return cache[plr] end
    local e = {
        box    = make("Square", { Thickness = Config.Thickness, Color = Color.Box, Filled = false }),
        name   = make("Text",   { Center = true, Outline = true, Font = 2, Size = 14, Color = Color.Text }),
        hpBg   = make("Square", { Thickness = 0, Filled = true, Color = Color.Bg }),
        hpFg   = make("Square", { Thickness = 0, Filled = true, Color = Color3.fromRGB(0, 255, 100) }),
        dist   = make("Text",   { Center = true, Outline = true, Font = 2, Size = 12, Color = Color.Text }),
        tracer = make("Line",   { Thickness = Config.Thickness, Color = Color.Box }),
    }
    cache[plr] = e
    return e
end

local function destroy(plr)
    local e = cache[plr]
    if not e then return end
    for _, d in pairs(e) do d:Remove() end
    cache[plr] = nil
end

-- ---------- cálculo por frame ----------
-- *Sin teams, TeamColor es nil para todos → nil == nil habría marcado a todos aliados
--  y el team check escondía a todo el servidor en FFA.*
local function teamOf(plr)
    local mine, theirs = LocalPlayer.Team, plr.Team
    if mine and theirs then return mine == theirs end
    if mine or theirs then return false end -- uno tiene team y el otro no: enemigo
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
    local mid = Vector2.new(screen.X / 2, screen.Y)

    for _, plr in ipairs(Players:GetPlayers()) do
        local e = build(plr)
        local char = plr.Character
        local root = char and char:FindFirstChild("HumanoidRootPart")
        local hum  = char and char:FindFirstChildOfClass("Humanoid")

        local alive = Config.Enabled and plr ~= LocalPlayer and root and hum and hum.Health > 0
            and not (Config.TeamCheck and teamOf(plr))

        if alive then
            local pos, onScreen = Camera:WorldToViewportPoint(root.Position)
            local dist = (root.Position - camPos).Magnitude

            if onScreen and dist <= Config.MaxDist then
                local h = math.clamp((1400 / dist) * (screen.Y / 900) * 60, 24, screen.Y * 0.8)
                local w = h * 0.55
                local top = Vector2.new(pos.X - w / 2, pos.Y - h / 2)
                local col = teamOf(plr) and Color.Ally or Color.Enemy

                e.box.Visible = Config.Boxes
                if Config.Boxes then
                    e.box.Size = Vector2.new(w, h)
                    e.box.Position = top
                    e.box.Color = col
                    e.box.Thickness = Config.Thickness
                end

                e.name.Visible = Config.Names
                if Config.Names then
                    e.name.Text = plr.DisplayName
                    e.name.Position = Vector2.new(pos.X, top.Y - 18)
                    e.name.Color = Config.Boxes and col or Color.Text
                end

                local hp = math.clamp(hum.Health / (hum.MaxHealth > 0 and hum.MaxHealth or 100), 0, 1)
                e.hpBg.Visible = Config.Health
                e.hpFg.Visible = Config.Health
                if Config.Health then
                    e.hpBg.Size = Vector2.new(4, h)
                    e.hpBg.Position = Vector2.new(top.X - 10, top.Y)
                    e.hpFg.Size = Vector2.new(4, h * hp)
                    e.hpFg.Position = Vector2.new(top.X - 10, top.Y + h * (1 - hp))
                    e.hpFg.Color = Color3.fromRGB(255 * (1 - hp), 255 * hp, 60)
                end

                e.dist.Visible = Config.Distance
                if Config.Distance then
                    e.dist.Text = string.format("%dm", math.floor(dist / 3.57))
                    e.dist.Position = Vector2.new(pos.X, top.Y + h + 4)
                end

                e.tracer.Visible = Config.Tracers
                if Config.Tracers then
                    e.tracer.From = mid
                    e.tracer.To = Vector2.new(pos.X, top.Y + h)
                    e.tracer.Color = col
                    e.tracer.Thickness = Config.Thickness
                end
            else
                for _, d in pairs(e) do d.Visible = false end
            end
        else
            for _, d in pairs(e) do d.Visible = false end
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
    subtitle = "Gen2 · live",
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
print("[VOLT ESP] módulo listo — ESP Master apagado hasta que lo actives.")
