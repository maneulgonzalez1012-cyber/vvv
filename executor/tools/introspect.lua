--[[
  vvv introspect — reconocimiento desde DENTRO del cliente.

  No necesita dump de memoria ni Hyperion: corre dentro del juego y usa la
  propia API de debug de Luau (debug.info / debug.getupvalues / getgenv / etc).
  Ideal para mapear el entorno antes de construir el executor.

  Uso (en cualquier executor, o con nuestro loader):
      loadstring(game:HttpGet(".../introspect.lua"))()

  Salida: texto plano en consola + copia al portapapeles si hay setclipboard.
]]

local out = {}
local function w(fmt, ...)
    local ok, s = pcall(string.format, fmt, ...)
    if not ok then s = fmt end
    out[#out + 1] = s
    print(s)
end

w("=== vvv introspect ===")
w("executor: %s", (type(identifyexecutor) == "function" and identifyexecutor()) or "desconocido")
w("place: %s   game: %s   job: %s",
  tostring(game.PlaceId), tostring(game.GameId), tostring(game.JobId))
w("version: %s", tostring(workspace and game:GetService("Players").LocalPlayer and
  game:GetService("Players").LocalPlayer.UserId))
w("")

-- ---------------------------------------------------------------- entorno
w("--- globals ---")
local names = {}
for k in pairs(getgenv and getgenv() or _G) do
    names[#names + 1] = k
end
table.sort(names)
for i = 1, #names do
    local k = names[i]
    local v = (getgenv and getgenv() or _G)[k]
    w("  %-28s %s", k, type(v))
end
w("")

w("--- debug disponible ---")
w("  debug.info        : %s", type(debug and debug.info))
w("  debug.getupvalues : %s", type(debug and debug.getupvalues))
w("  debug.getconstants: %s", type(debug and debug.getconstants))
w("  debug.getregistry : %s", type(debug and debug.getregistry))
w("  getgc             : %s", type(getgc))
w("  getgenv           : %s", type(getgenv))
w("  hookfunction      : %s", type(hookfunction))
w("  hookmetamethod    : %s", type(hookmetamethod))
w("  getcallingscript  : %s", type(getcallingscript))
w("  setclipboard      : %s", type(setclipboard))
w("  request           : %s", type(request))
w("")

-- ---------------------------------------------------------------- servicios
w("--- servicios ---")
local ok, names2 = pcall(function()
    local t = {}
    for _, s in ipairs(game:GetService("Players"):GetChildren()) do
        t[#t + 1] = s.Name .. " (" .. s.ClassName .. ")"
    end
    return t
end)
if ok then
    for _, s in ipairs(names2) do w("  Players/%s", s) end
else
    w("  (no se pudo enumerar Players)")
end

-- ---------------------------------------------------------------- funciones clave
-- Saca upvalues/constantes de las funciones que nos interesan para el
-- executor: el dispatcher del VM, los hooks y los entrypoints de Roblox.
local targets = {
    "getgenv", "setgenv", "getgc", "getgenv", "hookfunction", "hookmetamethod",
    "getcallingscript", "identifyexecutor", "setclipboard", "request",
    "loadstring", "require", "getfenv", "setfenv", "newproxy", "rawget",
}
if type(debug) == "table" and type(debug.getupvalues) == "function" then
    w("--- upvalues/constantes ---")
    local env = getgenv and getgenv() or _G
    for _, key in ipairs(targets) do
        local fn = env[key] or _G[key]
        if type(fn) == "function" then
            local ups = debug.getupvalues(fn) or {}
            local parts = {}
            for i = 1, #ups do
                parts[#parts + 1] = string.format("%s=%s", tostring(ups[i].name), type(ups[i].value))
            end
            w("  %s: %s", key, #parts > 0 and table.concat(parts, ", ") or "(sin upvalues)")
            if type(debug.getconstants) == "function" then
                local cs = debug.getconstants(fn) or {}
                local cparts = {}
                for i = 1, math.min(#cs, 12) do
                    local c = cs[i]
                    cparts[#cparts + 1] = tostring(c)
                end
                if #cparts > 0 then w("      const: %s", table.concat(cparts, ", ")) end
            end
        end
    end
end

-- ---------------------------------------------------------------- busqueda de simbolos
-- Busca en las tablas globales nombres que parezcan internos del motor
-- (lua_*, luau_*, rbx_*, Roblox*) -> pista de donde sacan las APIs internas.
if type(getgenv) == "function" then
    w("--- simbolos sospechosos en el entorno ---")
    local env = getgenv()
    local hits = {}
    for k, v in pairs(env) do
        local lk = string.lower(k)
        if lk:find("lua", 1, true) or lk:find("rbx", 1, true) or lk:find("roblox", 1, true)
            or lk:find("scheduler", 1, true) or lk:find("script", 1, true) then
            hits[#hits + 1] = string.format("%s (%s)", k, type(v))
        end
    end
    table.sort(hits)
    for i = 1, math.min(#hits, 60) do w("  %s", hits[i]) end
end

-- ---------------------------------------------------------------- final
local text = table.concat(out, "\n")
if type(setclipboard) == "function" then
    pcall(setclipboard, text)
    w("")
    w("copiado al portapapeles (%d chars)", #text)
end

return text
