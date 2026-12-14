-- language: Luau, file: scripts/loader.lua, target: any executor with HttpGet
-- Loader remoto: descarga payload, compila, reporta errores de red/sintaxis/runtime
-- en vez de fallar silenciosamente (el fallo #1 de loaders de una línea).
-- *raw.githubusercontent sirve text/plain sin token, pero SOLO si el repo es público
--  y da 404 si el path/rama murió — por eso este loader pinta el status real.*
-- *Después de un push, el CDN de raw puede servir el contenido anterior unos minutos;
--  con SHA fijado en Config.Commit la URL es inmutable e inmediata.*

local Config = {
    Owner  = "maneulgonzalez1012-cyber",
    Repo   = "vvv",
    Branch = "arena/794834c1-vvv",   -- rama viva; al mergear a main, cámbialo a "main"
    Path   = "scripts/volt-esp.lua",
    Commit = "",                     -- SHA de 40 chars para fijar versión (opcional)
    Tag    = "VOLT_ESP",
}

-- ---------- fetch con fallback de API por executor ----------
local function httpGet(url)
    if type(game) == "userdata" and (game.HttpGet or game.HttpGetAsync) then
        local get = game.HttpGet or game.HttpGetAsync
        return get(game, url)
    end
    local req = (syn and syn.request) or (fluxus and fluxus.request)
        or (http and http.request) or request
    if req then
        local res = req({ Url = url, Method = "GET" })
        if res and (res.StatusCode == 200 or res.StatusCode == 0) and res.Body then
            return res.Body
        end
        error(string.format("HTTP %s en %s", tostring(res and res.StatusCode), url))
    end
    -- fallback nativo de Roblox (HttpService:GetAsync) — requiere que el juego
    -- tenga "Allow HTTP Requests" activo, si no lanza y el warn lo reporta
    return game:GetService("HttpService"):GetAsync(url)
end

local function shaUrl(owner, repo, sha, path)
    return string.format("https://raw.githubusercontent.com/%s/%s/%s/%s", owner, repo, sha, path)
end

-- ---------- instancia previa (re-ejecución segura) ----------
local function killPrevious()
    local env = getgenv and getgenv() or _G
    if env[Config.Tag .. "_WINDOW"] then
        -- Gen2 destruye la UI con Unload(); Destroy() no existe y el pcall fallaría en silencio
        pcall(function()
            local w = env[Config.Tag .. "_WINDOW"]
            if w.Unload then w:Unload() elseif w.Destroy then w:Destroy() end
        end)
        env[Config.Tag .. "_WINDOW"] = nil
        print("[" .. Config.Tag .. "] instancia anterior destruida")
    end
end

-- ---------- boot (auto-ejecuta: loadstring(...)( ) debe arrancar solo) ----------
(function()
    local url = Config.Commit ~= ""
        and shaUrl(Config.Owner, Config.Repo, Config.Commit, Config.Path)
        or string.format("https://raw.githubusercontent.com/%s/%s/%s/%s",
            Config.Owner, Config.Repo, Config.Branch, Config.Path)

    local t0 = os.clock()
    local ok, src = pcall(httpGet, url)
    if not ok then
        return warn(string.format("[%s] DESCARGA FALLIDA: %s", Config.Tag, tostring(src)))
    end
    if type(src) ~= "string" or #src < 64 then
        return warn(string.format("[%s] respuesta vacía o no-Lua desde %s", Config.Tag, url))
    end
    local dlMs = math.floor((os.clock() - t0) * 1000)

    local fn, compileErr = loadstring(src, "@" .. Config.Path)
    if not fn then
        return warn(string.format("[%s] ERROR DE SINTAXIS: %s", Config.Tag, tostring(compileErr)))
    end

    killPrevious()

    local t1 = os.clock()
    local ran, runtimeErr = pcall(fn)
    local runMs = math.floor((os.clock() - t1) * 1000)
    if not ran then
        return warn(string.format("[%s] ERROR RUNTIME: %s", Config.Tag, tostring(runtimeErr)))
    end

    print(string.format("[%s] live — %d bytes · download %dms · run %dms · %s",
        Config.Tag, #src, dlMs, runMs, url))
end)()
