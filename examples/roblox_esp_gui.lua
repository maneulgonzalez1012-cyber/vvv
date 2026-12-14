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
