--[[
  vvv executor API — la superficie que los scripts esperan de un executor.
  Corre igual en el mock local y dentro del cliente de Roblox.
  El host (C++) inyecta __vvv_host con las primitivas que necesita.
--]]

local host = rawget(_G, "__vvv_host") or {}

local genv = {}

function getgenv()
    return genv
end

function identifyexecutor()
    if type(host.identify) == "function" then
        return host.identify()
    end
    return "vvv"
end

function setclipboard(text)
    text = tostring(text)
    if type(host.setclipboard) == "function" then
        host.setclipboard(text)
    end
    getgenv().__clipboard = text
    return text
end

function getclipboard()
    return getgenv().__clipboard or ""
end

function getcallingscript()
    return getgenv().__callingscript
end

function queue_on_teleport(fn)
    local q = getgenv().__teleportQueue
    if not q then
        q = {}
        getgenv().__teleportQueue = q
    end
    q[#q + 1] = fn
    return fn
end

-- getgc: en el mock soloknown lo que registramos a mano; en el juego real lo
-- implementa el runtime contra la VM (lua_ref / lua_unref).
function getgc()
    local reg = getgenv().__gcRegistry
    if not reg then
        reg = {}
        getgenv().__gcRegistry = reg
    end
    return reg
end

-- hookfunction: en el mock reemplazamos el binding (global o campo de tabla).
-- El runtime real lo hace a nivel de la VM (parchea el dispatcher de Luau).
function hookfunction(a, b, c)
    if type(a) == "string" then
        local name, repl = a, b
        local old = rawget(_G, name)
        _G[name] = function(...)
            return repl(old, ...)
        end
        return old
    end
    if type(a) == "table" and type(b) == "string" then
        local tbl, key, repl = a, b, c
        local old = rawget(tbl, key)
        rawset(tbl, key, function(...)
            return repl(old, ...)
        end)
        return old
    end
    if type(a) == "function" and type(b) == "function" then
        -- no se puede parchar el objeto en el sitio: devolvemos un wrapper
        local old = a
        return function(...)
            return b(old, ...)
        end
    end
    error("hookfunction: firma no soportada", 2)
end

function hookmetamethod(obj, name, repl)
    if type(obj) ~= "table" then
        error("hookmetamethod: se espera una tabla", 2)
    end
    local mt = getmetatable(obj)
    if not mt then
        mt = {}
        setmetatable(obj, mt)
    end
    local old = rawget(mt, name)
    rawset(mt, name, function(...)
        return repl(old, ...)
    end)
    return old
end

function request(opts)
    if type(host.request) == "function" then
        return host.request(opts)
    end
    error("request no disponible en este entorno")
end

function warn(...)
    local parts = {}
    for i = 1, select("#", ...) do
        parts[i] = tostring((select(i, ...)))
    end
    if type(host.log) == "function" then
        host.log("warn", table.concat(parts, " "))
    end
end

-- registro de objetos vivos, para getgc() en el mock
do
    local reg = getgenv().__gcRegistry or {}
    getgenv().__gcRegistry = reg
    local mt = {
        __mode = "k",
        __index = function(t, k)
            rawset(t, k, {})
            return rawget(t, k)
        end,
        __newindex = function(t, k, v)
            rawset(t, k, v)
            rawset(reg, k, v)
        end,
    }
    setmetatable(genv, mt)
end

return true
