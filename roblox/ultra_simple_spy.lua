--[[
    Ultra Simple Spy - Advanced Remote & Execution Inspector
    Single-file Luau executor script. No external assets.

    Architecture (internal modules, bottom-up):
      Config        tunables and defaults
      Env / Cap     executor capability detection, never assumes an API exists
      Util          packing, escaping, identifiers, time, safe helpers
      Serializer    Roblox value -> valid, readable Luau source
      JsonSafe      loss-aware JSON projection + standalone JSON encoder
      Diff          structural argument comparison with exact change paths
      Rules         ignore/block sets by name or exact path
      Store         FIFO call history, consecutive anti-spam collapsing
      Capture       __namecall + direct method hooks + incoming listeners
      EnvInspector  getsenv / getupvalues / getconstants / decompile bridges
      Replay        protected payload execution and controlled loop tester
      Export        filtered session -> .txt / .json, writefile with fallback
      UI            code-built dark theme, virtualized list, five tabs
      Spy           controller, public Start/Restore, auto-start guard

    Safety model:
      * Every hook forwards to the saved original unless a Block rule matches.
      * Recording is wrapped in pcall; a serializer failure never stops traffic.
      * checkcaller() + per-thread guards prevent self-capture and recursion.
      * Restore disconnects listeners, restores metamethods/functions and GUI.
      * Missing executor APIs degrade to explicit warnings, never silent stubs.
]]

local Spy = {}
local VERSION = "1.2.0"
local unpackFn = table.unpack or unpack

-- ---------------------------------------------------------------------------
-- Config
-- ---------------------------------------------------------------------------
local Config = {
    maxLogs = 500,
    maxDepth = 6,
    maxTableEntries = 256,
    maxConsoleLines = 1000,
    maxConsoleChars = 200000,
    refreshInterval = 0.15,
    rowHeight = 48,
    defaultHotkey = "RightShift",
    defaultLoopCount = 10,
    defaultLoopDelay = 0.1,
    maxLoopCount = 100,
    minLoopDelay = 0.05,
    maxLoopDelay = 60,
    captureIncoming = true,
    antiSpam = true,
    groupByOpcode = true,
    captureTraceback = true,
    exportFolder = "UltraSimpleSpy",
}

-- ---------------------------------------------------------------------------
-- Environment / capabilities
-- ---------------------------------------------------------------------------
local function safeGlobal(fn)
    if type(fn) == "function" then
        local ok, value = pcall(fn)
        if ok then
            return value
        end
    end
    return nil
end

local genv = safeGlobal(getgenv) or _G or {}
local synTable = (type(syn) == "table") and syn or nil
local typeofFn = typeof
local debugLib = debug

local Cap = {
    hookmetamethod = type(hookmetamethod) == "function",
    hookfunction = type(hookfunction) == "function",
    restorefunction = type(restorefunction) == "function",
    getrawmetatable = type(getrawmetatable) == "function",
    setreadonly = type(setreadonly) == "function",
    make_writeable = type(make_writeable) == "function",
    getnamecallmethod = type(getnamecallmethod) == "function",
    checkcaller = type(checkcaller) == "function",
    getcallingscript = type(getcallingscript) == "function",
    gethui = type(gethui) == "function",
    decompile = type(decompile) == "function",
    getsenv = type(getsenv) == "function",
    getupvalues = type(getupvalues) == "function",
    getconstants = type(getconstants) == "function",
    getscriptclosure = type(getscriptclosure) == "function",
    writefile = type(writefile) == "function",
    makefolder = type(makefolder) == "function",
    isfolder = type(isfolder) == "function",
    loader = type(loadstring) == "function" and loadstring or (type(load) == "function" and load or nil),
    clipboard = type(setclipboard) == "function" and setclipboard
        or (type(toclipboard) == "function" and toclipboard
        or (synTable and type(synTable.write_clipboard) == "function" and synTable.write_clipboard or nil)),
    identifyexecutor = type(identifyexecutor) == "function" and identifyexecutor or nil,
    debugInfo = debugLib and type(debugLib.info) == "function",
    debugTraceback = debugLib and type(debugLib.traceback) == "function",
}

local executorName = "unknown executor"
if Cap.identifyexecutor then
    local ok, name = pcall(Cap.identifyexecutor)
    if ok and type(name) == "string" and name ~= "" then
        executorName = name
    end
end

local function typeOf(value)
    if typeofFn then
        local ok, result = pcall(typeofFn, value)
        if ok and type(result) == "string" then
            return result
        end
    end
    return type(value)
end

-- ---------------------------------------------------------------------------
-- Util
-- ---------------------------------------------------------------------------
local Util = {}

function Util.pack(...)
    return { n = select("#", ...), ... }
end

function Util.unpack(t, i, n)
    return unpackFn(t, i or 1, n or t.n or #t)
end

function Util.round(x)
    return math.floor(x + 0.5)
end

function Util.clamp(x, lo, hi)
    return math.min(math.max(x, lo), hi)
end

function Util.isIdentifier(s)
    return type(s) == "string" and s:match("^[A-Za-z_][A-Za-z0-9_]*$") ~= nil
end

local stringEscapes = {
    ["\\"] = "\\\\",
    ["\""] = "\\\"",
    ["\n"] = "\\n",
    ["\r"] = "\\r",
    ["\t"] = "\\t",
    ["\a"] = "\\a",
    ["\b"] = "\\b",
    ["\f"] = "\\f",
    ["\v"] = "\\v",
}

function Util.quote(s)
    s = tostring(s)
    local out = s:gsub("[\\\n\r\t\a\b\f\v\"]", function(c)
        return stringEscapes[c]
    end)
    out = out:gsub("[%z\1-\31\127-\255]", function(c)
        return string.format("\\%03d", string.byte(c))
    end)
    return "\"" .. out .. "\""
end

function Util.numberToCode(n)
    if n ~= n then
        return "(0/0)"
    end
    if n == math.huge then
        return "math.huge"
    end
    if n == -math.huge then
        return "-math.huge"
    end
    return string.format("%.17g", n)
end

function Util.now()
    return os.clock()
end

function Util.timestamp()
    return os.time()
end

function Util.timeText(t)
    return os.date("%H:%M:%S", t or os.time())
end

function Util.fileTime()
    return os.date("%Y%m%d_%H%M%S")
end

function Util.lower(s)
    return string.lower(tostring(s or ""))
end

function Util.containsKey(t, k)
    return t[k] ~= nil
end

function Util.sortedKeys(t)
    local keys = {}
    for k in pairs(t) do
        keys[#keys + 1] = k
    end
    table.sort(keys, function(a, b)
        local ta, tb = type(a), type(b)
        if ta == "number" and tb == "number" then
            return a < b
        end
        if ta == "number" then
            return true
        end
        if tb == "number" then
            return false
        end
        if ta == "string" and tb == "string" then
            return a < b
        end
        return tostring(a) < tostring(b)
    end)
    return keys
end

function Util.keySuffix(k)
    local tk = type(k)
    if tk == "string" then
        if Util.isIdentifier(k) then
            return "." .. k
        end
        return "[" .. Util.quote(k) .. "]"
    end
    if tk == "number" then
        return "[" .. Util.numberToCode(k) .. "]"
    end
    if tk == "boolean" then
        return "[" .. tostring(k) .. "]"
    end
    return "[" .. Util.quote(tostring(k)) .. "]"
end

function Util.safeGet(obj, key)
    local ok, value = pcall(function()
        return obj[key]
    end)
    if ok then
        return value
    end
    return nil
end

function Util.safeCall(fn, ...)
    local ok, result = pcall(fn, ...)
    if ok then
        return true, result
    end
    return false, result
end

-- ---------------------------------------------------------------------------
-- Serializer
-- ---------------------------------------------------------------------------
local Serializer = {}
Serializer.__index = Serializer

function Serializer.new(config)
    return setmetatable({
        config = config or Config,
    }, Serializer)
end

function Serializer:functionInfo(fn)
    local parts = {}
    if Cap.debugInfo then
        local ok, source, line, name = pcall(debugLib.info, fn, "sln")
        if ok then
            if type(name) == "string" and name ~= "" then
                parts[#parts + 1] = name
            end
            if type(source) == "string" and source ~= "" then
                parts[#parts + 1] = source .. ":" .. tostring(line or "?")
            end
        end
    end
    local okToString, address = pcall(tostring, fn)
    if okToString then
        parts[#parts + 1] = address
    end
    if #parts == 0 then
        return "function"
    end
    return table.concat(parts, " @ ")
end

function Serializer:instancePath(inst)
    if inst == nil then
        return "nil"
    end
    if inst == game then
        return "game"
    end

    local okParent, parent = pcall(function()
        return inst.Parent
    end)
    local okName, name = pcall(function()
        return inst.Name
    end)
    local displayName = okName and tostring(name) or "?"

    if not okParent or parent == nil then
        return "nil -- [Destroyed Instance: " .. displayName .. "]"
    end

    local chain = {}
    local cur = inst
    local guard = 0
    while cur ~= nil and cur ~= game and guard < 256 do
        chain[#chain + 1] = cur
        local okNext, nextParent = pcall(function()
            return cur.Parent
        end)
        if not okNext then
            break
        end
        cur = nextParent
        guard = guard + 1
    end

    if cur ~= game then
        return "nil -- [Unparented Instance: " .. displayName .. "]"
    end

    -- chain is leaf -> root; reverse it
    local expr = nil
    for i = #chain, 1, -1 do
        local node = chain[i]
        local okNodeName, nodeName = pcall(function()
            return node.Name
        end)
        nodeName = okNodeName and tostring(nodeName) or "?"
        if expr == nil then
            local okService, service = pcall(function()
                return game:FindService(nodeName)
            end)
            if okService and service == node then
                expr = "game:GetService(" .. Util.quote(nodeName) .. ")"
            else
                local okChild, child = pcall(function()
                    return game:FindFirstChild(nodeName)
                end)
                if okChild and child == node then
                    expr = "game:FindFirstChild(" .. Util.quote(nodeName) .. ")"
                else
                    expr = "game[" .. Util.quote(nodeName) .. "]"
                end
            end
        else
            if Util.isIdentifier(nodeName) then
                expr = expr .. "." .. nodeName
            else
                expr = expr .. "[" .. Util.quote(nodeName) .. "]"
            end
        end
    end

    return expr or ("nil -- [Instance: " .. displayName .. "]")
end

function Serializer:datatype(v, typeName)
    local num = Util.numberToCode
    if typeName == "Vector3" then
        return string.format("Vector3.new(%s, %s, %s)", num(v.X), num(v.Y), num(v.Z))
    elseif typeName == "Vector2" then
        return string.format("Vector2.new(%s, %s)", num(v.X), num(v.Y))
    elseif typeName == "CFrame" then
        local components = { v:GetComponents() }
        local out = {}
        for i = 1, 12 do
            out[i] = num(components[i] or 0)
        end
        return "CFrame.new(" .. table.concat(out, ", ") .. ")"
    elseif typeName == "Color3" then
        local r = Util.clamp(Util.round(v.R * 255), 0, 255)
        local g = Util.clamp(Util.round(v.G * 255), 0, 255)
        local b = Util.clamp(Util.round(v.B * 255), 0, 255)
        return string.format("Color3.fromRGB(%d, %d, %d)", r, g, b)
    elseif typeName == "UDim" then
        return string.format("UDim.new(%s, %s)", num(v.Scale), num(v.Offset))
    elseif typeName == "UDim2" then
        return string.format("UDim2.new(%s, %s, %s, %s)", num(v.X.Scale), num(v.X.Offset), num(v.Y.Scale), num(v.Y.Offset))
    elseif typeName == "Rect" then
        return string.format("Rect.new(%s, %s, %s, %s)", num(v.Min.X), num(v.Min.Y), num(v.Max.X), num(v.Max.Y))
    elseif typeName == "Ray" then
        return "Ray.new(" .. self:serialize(v.Origin, 0, {}, "ray.Origin") .. ", " .. self:serialize(v.Direction, 0, {}, "ray.Direction") .. ")"
    elseif typeName == "NumberRange" then
        return string.format("NumberRange.new(%s, %s)", num(v.Min), num(v.Max))
    elseif typeName == "NumberSequence" then
        local points = {}
        for _, kp in ipairs(v.Keypoints) do
            points[#points + 1] = string.format("NumberSequenceKeypoint.new(%s, %s, %s)", num(kp.Time), num(kp.Value), num(kp.Envelope))
        end
        return "NumberSequence.new({" .. table.concat(points, ", ") .. "})"
    elseif typeName == "ColorSequence" then
        local points = {}
        for _, kp in ipairs(v.Keypoints) do
            points[#points + 1] = string.format("ColorSequenceKeypoint.new(%s, %s)", num(kp.Time), self:serialize(kp.Value, 0, {}, "color"))
        end
        return "ColorSequence.new({" .. table.concat(points, ", ") .. "})"
    elseif typeName == "BrickColor" then
        return "BrickColor.new(" .. num(v.Number) .. ")"
    elseif typeName == "TweenInfo" then
        return string.format("TweenInfo.new(%s, %s, %s, %s, %s, %s)",
            num(v.Time),
            self:serialize(v.EasingStyle, 0, {}, "tween.EasingStyle"),
            self:serialize(v.EasingDirection, 0, {}, "tween.EasingDirection"),
            num(v.RepeatCount),
            tostring(v.Reverses),
            num(v.DelayTime))
    elseif typeName == "EnumItem" then
        return "Enum." .. tostring(v.EnumType.Name) .. "." .. tostring(v.Name)
    elseif typeName == "PhysicalProperties" then
        return string.format("PhysicalProperties.new(%s, %s, %s, %s, %s)",
            num(v.Density), num(v.Friction), num(v.Elasticity), num(v.FrictionWeight), num(v.ElasticityWeight))
    elseif typeName == "Region3" then
        local half = v.Size * 0.5
        local min = v.CFrame.Position - half
        local max = v.CFrame.Position + half
        return "Region3.new(" .. self:serialize(min, 0, {}, "region.min") .. ", " .. self:serialize(max, 0, {}, "region.max") .. ")"
    elseif typeName == "PathWaypoint" then
        return string.format("PathWaypoint.new(%s, %s, %s)",
            self:serialize(v.Position, 0, {}, "waypoint.Position"),
            self:serialize(v.Action, 0, {}, "waypoint.Action"),
            Util.quote(v.Label or ""))
    elseif typeName == "DateTime" then
        return "DateTime.fromUnixTimestampMillis(" .. num(v.UnixTimestampMillis) .. ")"
    elseif typeName == "Font" then
        return string.format("Font.new(%s, %s, %s)",
            Util.quote(v.Family),
            self:serialize(v.Weight, 0, {}, "font.Weight"),
            self:serialize(v.Style, 0, {}, "font.Style"))
    elseif typeName == "Axes" then
        local parts = {}
        if v.X then parts[#parts + 1] = "Enum.Axis.X" end
        if v.Y then parts[#parts + 1] = "Enum.Axis.Y" end
        if v.Z then parts[#parts + 1] = "Enum.Axis.Z" end
        if v.Left then parts[#parts + 1] = "Enum.NormalId.Left" end
        if v.Right then parts[#parts + 1] = "Enum.NormalId.Right" end
        if v.Top then parts[#parts + 1] = "Enum.NormalId.Top" end
        if v.Bottom then parts[#parts + 1] = "Enum.NormalId.Bottom" end
        if v.Back then parts[#parts + 1] = "Enum.NormalId.Back" end
        if v.Front then parts[#parts + 1] = "Enum.NormalId.Front" end
        return "Axes.new(" .. table.concat(parts, ", ") .. ")"
    elseif typeName == "Faces" then
        local parts = {}
        if v.Top then parts[#parts + 1] = "Enum.NormalId.Top" end
        if v.Bottom then parts[#parts + 1] = "Enum.NormalId.Bottom" end
        if v.Left then parts[#parts + 1] = "Enum.NormalId.Left" end
        if v.Right then parts[#parts + 1] = "Enum.NormalId.Right" end
        if v.Front then parts[#parts + 1] = "Enum.NormalId.Front" end
        if v.Back then parts[#parts + 1] = "Enum.NormalId.Back" end
        return "Faces.new(" .. table.concat(parts, ", ") .. ")"
    elseif typeName == "Vector3int16" then
        return string.format("Vector3int16.new(%s, %s, %s)", num(v.X), num(v.Y), num(v.Z))
    elseif typeName == "Vector2int16" then
        return string.format("Vector2int16.new(%s, %s)", num(v.X), num(v.Y))
    elseif typeName == "RaycastParams" then
        local lines = { "(function() local p = RaycastParams.new()" }
        local filter = Util.safeGet(v, "FilterDescendantsInstances")
        if filter ~= nil then
            lines[#lines + 1] = "p.FilterDescendantsInstances = " .. self:serialize(filter, 0, {}, "raycast.FilterDescendantsInstances")
        end
        local filterType = Util.safeGet(v, "FilterType")
        if filterType ~= nil then
            lines[#lines + 1] = "p.FilterType = " .. self:serialize(filterType, 0, {}, "raycast.FilterType")
        end
        local ignoreWater = Util.safeGet(v, "IgnoreWater")
        if ignoreWater ~= nil then
            lines[#lines + 1] = "p.IgnoreWater = " .. tostring(ignoreWater)
        end
        local respectCanCollide = Util.safeGet(v, "RespectCanCollide")
        if respectCanCollide ~= nil then
            lines[#lines + 1] = "p.RespectCanCollide = " .. tostring(respectCanCollide)
        end
        local collisionGroup = Util.safeGet(v, "CollisionGroup")
        if collisionGroup ~= nil then
            lines[#lines + 1] = "p.CollisionGroup = " .. Util.quote(collisionGroup)
        end
        lines[#lines + 1] = "return p end)()"
        return table.concat(lines, " ")
    elseif typeName == "OverlapParams" then
        local lines = { "(function() local p = OverlapParams.new()" }
        local filter = Util.safeGet(v, "FilterDescendantsInstances")
        if filter ~= nil then
            lines[#lines + 1] = "p.FilterDescendantsInstances = " .. self:serialize(filter, 0, {}, "overlap.FilterDescendantsInstances")
        end
        local filterType = Util.safeGet(v, "FilterType")
        if filterType ~= nil then
            lines[#lines + 1] = "p.FilterType = " .. self:serialize(filterType, 0, {}, "overlap.FilterType")
        end
        local maxParts = Util.safeGet(v, "MaxParts")
        if maxParts ~= nil then
            lines[#lines + 1] = "p.MaxParts = " .. num(maxParts)
        end
        local respectCanCollide = Util.safeGet(v, "RespectCanCollide")
        if respectCanCollide ~= nil then
            lines[#lines + 1] = "p.RespectCanCollide = " .. tostring(respectCanCollide)
        end
        local collisionGroup = Util.safeGet(v, "CollisionGroup")
        if collisionGroup ~= nil then
            lines[#lines + 1] = "p.CollisionGroup = " .. Util.quote(collisionGroup)
        end
        lines[#lines + 1] = "return p end)()"
        return table.concat(lines, " ")
    elseif typeName == "buffer" then
        if buffer and type(buffer.tostring) == "function" then
            local ok, bytes = pcall(buffer.tostring, v)
            if ok then
                return "buffer.fromstring(" .. Util.quote(bytes) .. ")"
            end
        end
        return nil
    end
    return nil
end

function Serializer:serializeTable(t, depth, visited, path)
    local maxDepth = self.config.maxDepth or Config.maxDepth
    if depth >= maxDepth then
        return "nil -- [Max depth " .. tostring(maxDepth) .. " reached at " .. path .. "]"
    end
    if visited[t] then
        return "nil -- [Circular reference to " .. visited[t] .. "]"
    end
    visited[t] = path

    local keys = {}
    local total = 0
    local maxEntries = self.config.maxTableEntries or Config.maxTableEntries
    for k in pairs(t) do
        total = total + 1
        if #keys < maxEntries then
            keys[#keys + 1] = k
        end
    end
    table.sort(keys, function(a, b)
        local ta, tb = type(a), type(b)
        if ta == "number" and tb == "number" then
            return a < b
        end
        if ta == "number" then
            return true
        end
        if tb == "number" then
            return false
        end
        if ta == "string" and tb == "string" then
            return a < b
        end
        return tostring(a) < tostring(b)
    end)

    local indent = string.rep("    ", depth)
    local inner = string.rep("    ", depth + 1)
    local lines = {}

    local isArray = true
    local arrayN = 0
    for _, k in ipairs(keys) do
        if type(k) == "number" and k == math.floor(k) and k > 0 then
            if k > arrayN then
                arrayN = k
            end
        else
            isArray = false
        end
    end
    if isArray and total == arrayN then
        for i = 1, arrayN do
            if t[i] == nil then
                isArray = false
                break
            end
        end
    else
        isArray = false
    end

    if isArray and arrayN > 0 then
        for i = 1, arrayN do
            lines[#lines + 1] = inner .. self:serialize(t[i], depth + 1, visited, path .. "[" .. tostring(i) .. "]") .. ","
        end
    else
        for _, k in ipairs(keys) do
            local tk = type(k)
            local keyText
            if tk == "string" and Util.isIdentifier(k) then
                keyText = k
            elseif tk == "string" then
                keyText = "[" .. Util.quote(k) .. "]"
            elseif tk == "number" then
                keyText = "[" .. Util.numberToCode(k) .. "]"
            elseif tk == "boolean" then
                keyText = "[" .. tostring(k) .. "]"
            else
                keyText = "[" .. Util.quote("[" .. typeOf(k) .. ": " .. tostring(k) .. "]") .. "]"
            end
            local valuePath = path .. Util.keySuffix(k)
            lines[#lines + 1] = inner .. keyText .. " = " .. self:serialize(t[k], depth + 1, visited, valuePath) .. ","
        end
    end

    if total > #keys then
        lines[#lines + 1] = inner .. "-- [Truncated: " .. tostring(total - #keys) .. " more entries]"
    end

    visited[t] = nil
    if #lines == 0 then
        return "{}"
    end
    return "{\n" .. table.concat(lines, "\n") .. "\n" .. indent .. "}"
end

function Serializer:serialize(value, depth, visited, path)
    depth = depth or 0
    visited = visited or {}
    path = path or "value"

    if value == nil then
        return "nil"
    end

    local t = typeOf(value)
    if t == "boolean" then
        return tostring(value)
    elseif t == "number" then
        return Util.numberToCode(value)
    elseif t == "string" then
        return Util.quote(value)
    elseif t == "table" then
        return self:serializeTable(value, depth, visited, path)
    elseif t == "Instance" then
        return self:instancePath(value)
    elseif t == "function" then
        return "nil -- [Function: " .. self:functionInfo(value) .. "]"
    elseif t == "thread" then
        return "nil -- [Thread: " .. tostring(value) .. "]"
    end

    local ok, code = pcall(function()
        return self:datatype(value, t)
    end)
    if ok and type(code) == "string" then
        return code
    end

    local okToString, text = pcall(tostring, value)
    return "nil -- [" .. t .. ": " .. (okToString and text or "?") .. "]"
end

function Serializer:argsTable(args)
    args = args or { n = 0 }
    local n = args.n or #args
    local visited = {}
    local lines = { "{" }
    for i = 1, n do
        lines[#lines + 1] = "    [" .. tostring(i) .. "] = " .. self:serialize(args[i], 1, visited, "args[" .. tostring(i) .. "]") .. ","
    end
    lines[#lines + 1] = "    n = " .. tostring(n) .. ","
    lines[#lines + 1] = "}"
    return table.concat(lines, "\n")
end

function Serializer:snippet(call)
    local remoteExpr = call.remoteExpr or self:instancePath(call.remote)
    local lines = {
        "-- Ultra Simple Spy payload",
        "-- Remote: " .. tostring(call.remotePath or "?"),
        "-- Direction: " .. tostring(call.direction or "?") .. "  Method: " .. tostring(call.method or "?"),
        "local remote = " .. remoteExpr,
        "local args = " .. self:argsTable(call.args),
    }
    if call.direction == "IN" then
        lines[#lines + 1] = "-- Incoming Server -> Client call. Cannot be replayed from the client."
        lines[#lines + 1] = "-- Arguments are shown for inspection only."
    elseif call.class == "RemoteEvent" then
        lines[#lines + 1] = "remote:FireServer(table.unpack(args, 1, args.n))"
    elseif call.class == "RemoteFunction" then
        lines[#lines + 1] = "local results = { remote:InvokeServer(table.unpack(args, 1, args.n)) }"
        lines[#lines + 1] = "return table.unpack(results)"
    elseif call.class == "BindableEvent" then
        lines[#lines + 1] = "remote:Fire(table.unpack(args, 1, args.n))"
    elseif call.class == "BindableFunction" then
        lines[#lines + 1] = "local results = { remote:Invoke(table.unpack(args, 1, args.n)) }"
        lines[#lines + 1] = "return table.unpack(results)"
    else
        lines[#lines + 1] = "-- Unknown remote class; edit this payload manually."
    end
    return table.concat(lines, "\n")
end

-- ---------------------------------------------------------------------------
-- JsonSafe + JSON encoder
-- ---------------------------------------------------------------------------
local Json = {}
local JSON_NULL = {}
Json.null = JSON_NULL

local function jsonQuote(s)
    s = tostring(s)
    local out = s:gsub("[\\\"\b\f\n\r\t]", function(c)
        if c == "\\" then return "\\\\" end
        if c == "\"" then return "\\\"" end
        if c == "\b" then return "\\b" end
        if c == "\f" then return "\\f" end
        if c == "\n" then return "\\n" end
        if c == "\r" then return "\\r" end
        if c == "\t" then return "\\t" end
        return c
    end)
    out = out:gsub("[%z\1-\31]", function(c)
        return string.format("\\u%04x", string.byte(c))
    end)
    return "\"" .. out .. "\""
end

local function jsonArrayInfo(t)
    local n = 0
    for k in pairs(t) do
        if type(k) ~= "number" or k < 1 or k ~= math.floor(k) then
            return false, 0
        end
        if k > n then
            n = k
        end
    end
    for i = 1, n do
        if t[i] == nil then
            return false, 0
        end
    end
    return true, n
end

function Json.encode(value, indent, level)
    indent = indent or "  "
    level = level or 0
    if level > 100 then
        return jsonQuote("[max depth]")
    end
    if value == JSON_NULL or value == nil then
        return "null"
    end
    local t = type(value)
    if t == "boolean" then
        return tostring(value)
    elseif t == "number" then
        if value ~= value then
            return jsonQuote("nan")
        elseif value == math.huge then
            return jsonQuote("math.huge")
        elseif value == -math.huge then
            return jsonQuote("-math.huge")
        end
        return Util.numberToCode(value)
    elseif t == "string" then
        return jsonQuote(value)
    elseif t == "table" then
        local isArray, n = jsonArrayInfo(value)
        local pad = string.rep(indent, level + 1)
        local closePad = string.rep(indent, level)
        local parts = {}
        if isArray then
            for i = 1, n do
                parts[#parts + 1] = pad .. Json.encode(value[i], indent, level + 1)
            end
            if #parts == 0 then
                return "[]"
            end
            return "[\n" .. table.concat(parts, ",\n") .. "\n" .. closePad .. "]"
        else
            local keys = Util.sortedKeys(value)
            for _, k in ipairs(keys) do
                local keyText = type(k) == "string" and k or tostring(k)
                parts[#parts + 1] = pad .. jsonQuote(keyText) .. ": " .. Json.encode(value[k], indent, level + 1)
            end
            if #parts == 0 then
                return "{}"
            end
            return "{\n" .. table.concat(parts, ",\n") .. "\n" .. closePad .. "}"
        end
    end
    return jsonQuote(tostring(value))
end

local JsonSafe = {}

function JsonSafe.convert(value, serializer, depth, visited, path)
    depth = depth or 0
    visited = visited or {}
    path = path or "value"
    if value == nil then
        return JSON_NULL
    end
    local maxDepth = serializer.config.maxDepth or Config.maxDepth
    if depth >= maxDepth then
        return { ["__maxDepth"] = path }
    end
    local t = typeOf(value)
    if t == "boolean" or t == "string" then
        return value
    elseif t == "number" then
        return value
    elseif t == "table" then
        if visited[value] then
            return { ["__circular"] = visited[value] }
        end
        visited[value] = path
        local isArray, n = jsonArrayInfo(value)
        local out
        if isArray then
            out = {}
            for i = 1, n do
                out[i] = JsonSafe.convert(value[i], serializer, depth + 1, visited, path .. "[" .. tostring(i) .. "]")
            end
        else
            out = {}
            for _, k in ipairs(Util.sortedKeys(value)) do
                local keyText = type(k) == "string" and k or tostring(k)
                out[keyText] = JsonSafe.convert(value[k], serializer, depth + 1, visited, path .. Util.keySuffix(k))
            end
        end
        visited[value] = nil
        return out
    elseif t == "Instance" then
        return {
            ["__type"] = "Instance",
            path = serializer:instancePath(value),
            name = Util.safeGet(value, "Name"),
        }
    elseif t == "function" then
        return {
            ["__type"] = "Function",
            info = serializer:functionInfo(value),
        }
    end
    local ok, text = pcall(tostring, value)
    return {
        ["__type"] = t,
        value = ok and text or "?",
    }
end

-- ---------------------------------------------------------------------------
-- Diff
-- ---------------------------------------------------------------------------
local Diff = {}

function Diff.equal(a, b, seen)
    if a == b then
        return true
    end
    local ta, tb = typeOf(a), typeOf(b)
    if ta ~= tb then
        return false
    end
    if ta == "number" then
        return a == b or (a ~= a and b ~= b)
    end
    if ta ~= "table" then
        local ok, eq = pcall(function()
            return a == b
        end)
        if ok then
            return eq
        end
        return tostring(a) == tostring(b)
    end
    seen = seen or {}
    if seen[a] and seen[a][b] then
        return true
    end
    seen[a] = seen[a] or {}
    seen[a][b] = true

    local countA, countB = 0, 0
    for k, v in pairs(a) do
        countA = countA + 1
        local bv = b[k]
        if bv == nil and v ~= nil then
            return false
        end
        if not Diff.equal(v, bv, seen) then
            return false
        end
    end
    for _ in pairs(b) do
        countB = countB + 1
    end
    return countA == countB
end

function Diff.compareValues(a, b, path, entries, serializer, seen, depth)
    path = path or "args"
    entries = entries or {}
    seen = seen or {}
    depth = depth or 0
    local maxDepth = serializer.config.maxDepth or Config.maxDepth

    if Diff.equal(a, b) then
        return entries
    end

    local ta, tb = typeOf(a), typeOf(b)
    if ta == "table" and tb == "table" and depth < maxDepth then
        if seen[a] and seen[a][b] then
            return entries
        end
        seen[a] = seen[a] or {}
        seen[a][b] = true

        local union = {}
        for k in pairs(a) do
            union[k] = true
        end
        for k in pairs(b) do
            union[k] = true
        end
        for _, k in ipairs(Util.sortedKeys(union)) do
            local childPath = path .. Util.keySuffix(k)
            local av, bv = a[k], b[k]
            if av == nil and bv ~= nil then
                entries[#entries + 1] = {
                    path = childPath,
                    kind = "added",
                    oldText = "nil",
                    newText = serializer:serialize(bv, 0, {}, childPath),
                }
            elseif av ~= nil and bv == nil then
                entries[#entries + 1] = {
                    path = childPath,
                    kind = "removed",
                    oldText = serializer:serialize(av, 0, {}, childPath),
                    newText = "nil",
                }
            else
                Diff.compareValues(av, bv, childPath, entries, serializer, seen, depth + 1)
            end
        end
        return entries
    end

    entries[#entries + 1] = {
        path = path,
        kind = "changed",
        oldText = serializer:serialize(a, 0, {}, path),
        newText = serializer:serialize(b, 0, {}, path),
    }
    return entries
end

function Diff.compareArgs(argsA, argsB, serializer)
    argsA = argsA or { n = 0 }
    argsB = argsB or { n = 0 }
    local nA = argsA.n or #argsA
    local nB = argsB.n or #argsB
    local n = math.max(nA, nB)
    local entries = {}
    local seen = {}
    for i = 1, n do
        local path = "args[" .. tostring(i) .. "]"
        local a, b = argsA[i], argsB[i]
        if a == nil and b ~= nil then
            entries[#entries + 1] = {
                path = path,
                kind = "added",
                oldText = "nil",
                newText = serializer:serialize(b, 0, {}, path),
            }
        elseif a ~= nil and b == nil then
            entries[#entries + 1] = {
                path = path,
                kind = "removed",
                oldText = serializer:serialize(a, 0, {}, path),
                newText = "nil",
            }
        else
            Diff.compareValues(a, b, path, entries, serializer, seen, 0)
        end
    end
    return entries
end

function Diff.toText(entries)
    local lines = {}
    for _, e in ipairs(entries) do
        lines[#lines + 1] = string.format("[%s] %s\n  old: %s\n  new: %s", e.kind, e.path, e.oldText, e.newText)
    end
    if #lines == 0 then
        return "No differences."
    end
    return table.concat(lines, "\n")
end

-- ---------------------------------------------------------------------------
-- Rules
-- ---------------------------------------------------------------------------
local Rules = {}
Rules.__index = Rules

function Rules.new()
    return setmetatable({
        ignore = { name = {}, path = {} },
        block = { name = {}, path = {} },
    }, Rules)
end

function Rules:add(action, mode, value)
    if (action ~= "ignore" and action ~= "block") or (mode ~= "name" and mode ~= "path") then
        return false
    end
    if type(value) ~= "string" or value == "" then
        return false
    end
    self[action][mode][value] = true
    return true
end

function Rules:remove(action, mode, value)
    if self[action] and self[action][mode] then
        self[action][mode][value] = nil
    end
end

function Rules:clear()
    self.ignore = { name = {}, path = {} }
    self.block = { name = {}, path = {} }
end

function Rules:shouldIgnore(call)
    if self.ignore.name[call.remoteName] or self.ignore.path[call.remotePath] then
        return true
    end
    return false
end

function Rules:shouldBlock(call)
    if call.direction == "IN" then
        return false
    end
    if self.block.name[call.remoteName] or self.block.path[call.remotePath] then
        return true
    end
    return false
end

function Rules:list()
    local out = {}
    for _, action in ipairs({ "ignore", "block" }) do
        for _, mode in ipairs({ "name", "path" }) do
            for value in pairs(self[action][mode]) do
                out[#out + 1] = { action = action, mode = mode, value = value }
            end
        end
    end
    table.sort(out, function(a, b)
        if a.action ~= b.action then
            return a.action < b.action
        end
        if a.mode ~= b.mode then
            return a.mode < b.mode
        end
        return a.value < b.value
    end)
    return out
end

-- ---------------------------------------------------------------------------
-- Store
-- ---------------------------------------------------------------------------
local Store = {}
Store.__index = Store

function Store.new(config)
    return setmetatable({
        config = config or Config,
        calls = {},
        byId = {},
        nextId = 1,
        dirty = true,
        antiSpam = (config or Config).antiSpam,
    }, Store)
end

function Store:add(record)
    local calls = self.calls
    if self.antiSpam and #calls > 0 then
        local last = calls[#calls]
        if last.signature == record.signature then
            last.count = last.count + 1
            last.lastTime = record.time
            self.dirty = true
            return last
        end
    end
    record.id = self.nextId
    self.nextId = self.nextId + 1
    record.count = 1
    calls[#calls + 1] = record
    self.byId[record.id] = record

    local maxLogs = self.config.maxLogs or Config.maxLogs
    while #calls > maxLogs do
        local old = table.remove(calls, 1)
        if old then
            self.byId[old.id] = nil
        end
    end
    self.dirty = true
    return record
end

function Store:clear()
    self.calls = {}
    self.byId = {}
    self.dirty = true
end

function Store:getById(id)
    return self.byId[id]
end

function Store:getAll()
    return self.calls
end

function Store:count()
    return #self.calls
end

-- ---------------------------------------------------------------------------
-- Thread guards (shared by Capture and Replay)
-- ---------------------------------------------------------------------------
local Guards = {
    internal = setmetatable({}, { __mode = "k" }),
    direct = setmetatable({}, { __mode = "k" }),
}

local function threadKey()
    return coroutine.running() or "__main__"
end

function Guards.isInternal()
    if Cap.checkcaller then
        local ok, caller = pcall(checkcaller)
        if ok and caller then
            return true
        end
    end
    local th = threadKey()
    return (Guards.internal[th] or 0) > 0 or (Guards.direct[th] or 0) > 0
end

function Guards.pushInternal()
    local th = threadKey()
    Guards.internal[th] = (Guards.internal[th] or 0) + 1
    return th
end

function Guards.popInternal(th)
    local n = (Guards.internal[th] or 0) - 1
    Guards.internal[th] = n > 0 and n or nil
end

function Guards.pushDirect()
    local th = threadKey()
    Guards.direct[th] = (Guards.direct[th] or 0) + 1
    return th
end

function Guards.popDirect(th)
    local n = (Guards.direct[th] or 0) - 1
    Guards.direct[th] = n > 0 and n or nil
end

function Guards.clear()
    Guards.internal = setmetatable({}, { __mode = "k" })
    Guards.direct = setmetatable({}, { __mode = "k" })
end

-- ---------------------------------------------------------------------------
-- Console
-- ---------------------------------------------------------------------------
local Console = {}
Console.__index = Console

function Console.new(config)
    return setmetatable({
        config = config or Config,
        lines = {},
        totalChars = 0,
        seq = 0,
        dirty = false,
    }, Console)
end

function Console:log(level, message)
    local line = "[" .. Util.timeText() .. "] [" .. tostring(level) .. "] " .. tostring(message)
    local maxChars = self.config.maxConsoleChars or Config.maxConsoleChars
    if #line > maxChars then
        line = line:sub(1, maxChars) .. "\n-- [Console line truncated]"
    end
    self.lines[#self.lines + 1] = line
    self.totalChars = self.totalChars + #line + 1
    self.seq = self.seq + 1

    local maxLines = self.config.maxConsoleLines or Config.maxConsoleLines
    while #self.lines > maxLines or (self.totalChars > maxChars and #self.lines > 1) do
        local removed = table.remove(self.lines, 1)
        if removed then
            self.totalChars = self.totalChars - (#removed + 1)
        end
    end
    self.dirty = true
end

function Console:info(message)
    self:log("INFO", message)
end

function Console:warn(message)
    self:log("WARN", message)
end

function Console:error(message)
    self:log("ERROR", message)
end

function Console:getText()
    return table.concat(self.lines, "\n")
end

function Console:clear()
    self.lines = {}
    self.totalChars = 0
    self.seq = 0
    self.dirty = true
end

-- ---------------------------------------------------------------------------
-- Capture engine
-- ---------------------------------------------------------------------------
local METHOD_CLASS = {
    FireServer = "RemoteEvent",
    InvokeServer = "RemoteFunction",
    Fire = "BindableEvent",
    Invoke = "BindableFunction",
}

local Capture = {}
Capture.__index = Capture

function Capture.new(deps)
    return setmetatable({
        deps = deps,
        config = deps.config,
        serializer = deps.serializer,
        store = deps.store,
        rules = deps.rules,
        console = deps.console,
        installed = false,
        paused = false,
        captureIncoming = deps.config.captureIncoming,
        incomingConns = {},
        incomingInvokeOriginals = setmetatable({}, { __mode = "k" }),
        incomingInvokeWrapped = setmetatable({}, { __mode = "k" }),
        incomingInvokeSignals = setmetatable({}, { __mode = "k" }),
        knownRemoteFunctions = setmetatable({}, { __mode = "k" }),
        incomingInvokePollRunning = false,
        directHooks = {},
        directOk = {},
        tempInstances = {},
        mt = nil,
        oldNamecall = nil,
        oldIndex = nil,
        oldNewIndex = nil,
        hookedNamecall = false,
        rawNamecall = false,
        hookedIndex = false,
        rawIndex = false,
        hookedNewIndex = false,
        rawNewIndex = false,
        descConn = nil,
        namecallOk = false,
        indexOk = false,
        newIndexOk = false,
    }, Capture)
end

function Capture:classify(inst, expectedClass)
    if inst == nil then
        return nil
    end
    local ok, isA = pcall(function()
        return inst:IsA(expectedClass)
    end)
    if ok and isA then
        return expectedClass
    end
    return nil
end

function Capture:captureOrigin()
    local origin = {
        script = nil,
        scriptName = nil,
        scriptPath = nil,
        source = nil,
        line = nil,
        functionName = nil,
        traceback = nil,
    }
    if Cap.getcallingscript then
        local ok, scriptInstance = pcall(getcallingscript)
        if ok and scriptInstance ~= nil then
            origin.script = scriptInstance
            origin.scriptName = Util.safeGet(scriptInstance, "Name")
            local okPath, path = pcall(function()
                return scriptInstance:GetFullName()
            end)
            if okPath then
                origin.scriptPath = path
            end
        end
    end
    if Cap.debugInfo then
        local ok, source, line, name = pcall(debugLib.info, 3, "sln")
        if ok then
            origin.source = source
            origin.line = line
            origin.functionName = name
        end
    end
    if self.config.captureTraceback and Cap.debugTraceback then
        local ok, tb = pcall(debugLib.traceback, "", 3)
        if ok and type(tb) == "string" then
            origin.traceback = tb
        end
    end
    return origin
end

local function computeOpcode(args)
    local a1 = args[1]
    if type(a1) == "string" or type(a1) == "number" then
        return tostring(a1)
    end
    local a2 = args[2]
    if type(a2) == "string" or type(a2) == "number" then
        return tostring(a2)
    end
    return ""
end

function Capture:record(remote, class, method, direction, args, origin)
    if self.paused then
        return false
    end
    local remoteName = Util.safeGet(remote, "Name") or "?"
    local okPath, remotePath = pcall(function()
        return remote:GetFullName()
    end)
    if not okPath or type(remotePath) ~= "string" then
        remotePath = tostring(remote)
    end

    local call = {
        remote = remote,
        class = class,
        method = method,
        direction = direction,
        remoteName = remoteName,
        remotePath = remotePath,
        time = Util.timestamp(),
        lastTime = Util.timestamp(),
        args = args,
        origin = origin,
    }

    call.blocked = self.rules:shouldBlock(call)
    if self.rules:shouldIgnore(call) and not call.blocked then
        return false
    end

    call.remoteExpr = self.serializer:instancePath(remote)
    call.argsText = self.serializer:argsTable(args)
    call.opcode = computeOpcode(args)

    local originName = origin and origin.scriptName or ""
    local originPath = origin and origin.scriptPath or ""
    call.searchBlob = Util.lower(table.concat({
        remoteName, remotePath, class, method, direction,
        originName or "", originPath or "", call.argsText, call.opcode,
    }, " "))
    call.signature = remotePath .. "|" .. method .. "|" .. direction .. "|" .. tostring(call.blocked) .. "|" .. call.argsText

    self.store:add(call)
    return call.blocked
end

function Capture:makeDirectWrapper(method, class, originalFn)
    return function(remote, ...)
        if Guards.isInternal() then
            return originalFn(remote, ...)
        end
        if not self:classify(remote, class) then
            return originalFn(remote, ...)
        end

        local th = Guards.pushDirect()
        local args = Util.pack(...)
        local origin = self:captureOrigin()
        local blocked = false
        local okRecord, recordErr = pcall(function()
            blocked = self:record(remote, class, method, "OUT", args, origin)
        end)
        if not okRecord then
            self.console:error("direct record (" .. method .. "): " .. tostring(recordErr))
        end
        if blocked then
            Guards.popDirect(th)
            return nil
        end

        local packed = Util.pack(pcall(originalFn, remote, ...))
        Guards.popDirect(th)
        if packed[1] then
            return Util.unpack(packed, 2, packed.n)
        end
        error(packed[2], 0)
    end
end

function Capture:getSampleInstance(class)
    local ok, inst = pcall(Instance.new, class)
    if ok and inst then
        inst.Name = "USS_Sample_" .. class
        self.tempInstances[#self.tempInstances + 1] = inst
        return inst
    end
    return nil
end

function Capture:installNamecall()
    local mt = Cap.getrawmetatable and getrawmetatable(game) or nil
    self.mt = mt
    local old = mt and mt.__namecall or nil
    self.oldNamecall = old

    local wrapper
    wrapper = function(remote, ...)
        local method = nil
        if Cap.getnamecallmethod then
            local ok, m = pcall(getnamecallmethod)
            if ok then
                method = m
            end
        end
        local expectedClass = method and METHOD_CLASS[method] or nil
        if not expectedClass then
            return old(remote, ...)
        end
        if Guards.isInternal() then
            return old(remote, ...)
        end
        local class = self:classify(remote, expectedClass)
        if not class then
            return old(remote, ...)
        end

        local args = Util.pack(...)
        local origin = self:captureOrigin()
        local blocked = false
        local okRecord, recordErr = pcall(function()
            blocked = self:record(remote, class, method, "OUT", args, origin)
        end)
        if not okRecord then
            self.console:error("namecall record (" .. tostring(method) .. "): " .. tostring(recordErr))
        end
        if blocked then
            return nil
        end
        return old(remote, ...)
    end

    if Cap.hookmetamethod then
        local ok, oldReturned = pcall(hookmetamethod, game, "__namecall", wrapper)
        if ok then
            self.hookedNamecall = true
            if type(oldReturned) == "function" then
                old = oldReturned
                self.oldNamecall = oldReturned
            end
            if type(old) == "function" then
                self.namecallOk = true
                return true
            end
        end
    end

    if mt then
        local ok = pcall(function()
            if Cap.setreadonly then
                setreadonly(mt, false)
            elseif Cap.make_writeable then
                make_writeable(mt)
            end
            mt.__namecall = wrapper
            if Cap.setreadonly then
                setreadonly(mt, true)
            end
        end)
        if ok and type(old) == "function" then
            self.rawNamecall = true
            self.namecallOk = true
            return true
        end
    end

    self.console:error("__namecall hook unavailable; outgoing namecall traffic will not be captured.")
    return false
end

function Capture:installIndexFallback(failedMethods)
    local mt = self.mt or (Cap.getrawmetatable and getrawmetatable(game) or nil)
    if not mt then
        self.console:error("__index fallback unavailable; direct method calls may evade capture.")
        return false
    end
    self.mt = mt
    local oldIndex = mt.__index
    self.oldIndex = oldIndex
    if oldIndex == nil then
        self.console:error("__index fallback unavailable; original __index is nil.")
        return false
    end

    local function rawIndex(obj, key)
        if type(oldIndex) == "function" then
            return oldIndex(obj, key)
        elseif type(oldIndex) == "table" then
            return oldIndex[key]
        end
        return nil
    end

    local wrapper = function(obj, key)
        local original = rawIndex(obj, key)
        if Guards.isInternal() then
            return original
        end
        if type(key) ~= "string" or not failedMethods[key] then
            return original
        end
        local class = METHOD_CLASS[key]
        if not class or not self:classify(obj, class) then
            return original
        end
        if type(original) ~= "function" then
            return original
        end
        return self:makeDirectWrapper(key, class, original)
    end

    if Cap.hookmetamethod then
        local ok, oldReturned = pcall(hookmetamethod, game, "__index", wrapper)
        if ok then
            self.hookedIndex = true
            if type(oldReturned) == "function" or type(oldReturned) == "table" then
                self.oldIndex = oldReturned
            end
            self.indexOk = true
            return true
        end
    end

    local ok = pcall(function()
        if Cap.setreadonly then
            setreadonly(mt, false)
        elseif Cap.make_writeable then
            make_writeable(mt)
        end
        mt.__index = wrapper
        if Cap.setreadonly then
            setreadonly(mt, true)
        end
    end)
    if ok then
        self.rawIndex = true
        self.indexOk = true
        return true
    end

    self.console:error("__index fallback hook failed; direct method calls may evade capture.")
    return false
end

function Capture:installDirect()
    local failed = {}
    for method, class in pairs(METHOD_CLASS) do
        local hooked = false
        if Cap.hookfunction then
            local sample = self:getSampleInstance(class)
            local fn = sample and Util.safeGet(sample, method) or nil
            if type(fn) == "function" then
                local wrapper = self:makeDirectWrapper(method, class, fn)
                local ok, original = pcall(hookfunction, fn, wrapper)
                if ok then
                    self.directHooks[#self.directHooks + 1] = {
                        fn = fn,
                        original = (type(original) == "function" and original or fn),
                        method = method,
                    }
                    self.directOk[method] = true
                    hooked = true
                end
            end
        end
        if not hooked then
            failed[method] = true
        end
    end

    if next(failed) then
        self:installIndexFallback(failed)
    end
end

function Capture:attachIncoming(remote)
    if self.incomingConns[remote] then
        return
    end
    local ok, conn = pcall(function()
        return remote.OnClientEvent:Connect(function(...)
            if not self.installed or not self.captureIncoming then
                return
            end
            local args = Util.pack(...)
            local origin = { source = "server", scriptPath = "Server -> Client" }
            local okRecord, err = pcall(function()
                self:record(remote, "RemoteEvent", "OnClientEvent", "IN", args, origin)
            end)
            if not okRecord then
                self.console:error("incoming record: " .. tostring(err))
            end
        end)
    end)
    if ok and conn then
        self.incomingConns[remote] = conn
    end
end

function Capture:makeIncomingInvokeWrapper(remote, originalFn)
    return function(...)
        if not self.installed or not self.captureIncoming then
            if originalFn then
                return originalFn(...)
            end
            return nil
        end
        local args = Util.pack(...)
        local origin = { source = "server", scriptPath = "Server -> Client (Invoke)" }
        local okRecord, err = pcall(function()
            self:record(remote, "RemoteFunction", "OnClientInvoke", "IN", args, origin)
        end)
        if not okRecord then
            self.console:error("incoming invoke record: " .. tostring(err))
        end
        if originalFn == nil then
            return nil
        end
        local packed = Util.pack(pcall(originalFn, ...))
        if packed[1] then
            return Util.unpack(packed, 2, packed.n)
        end
        error(packed[2], 0)
    end
end

function Capture:attachIncomingInvoke(remote)
    if not self.installed or not self.captureIncoming then
        return
    end
    local okIs, isRemoteFunction = pcall(function()
        return remote:IsA("RemoteFunction")
    end)
    if not okIs or not isRemoteFunction then
        return
    end
    self.knownRemoteFunctions[remote] = true

    local okCurrent, current = pcall(function()
        return remote.OnClientInvoke
    end)
    if not okCurrent then
        return
    end
    if current == self.incomingInvokeWrapped[remote] then
        return
    end
    if current == nil then
        self.incomingInvokeOriginals[remote] = nil
        self.incomingInvokeWrapped[remote] = nil
        return
    end
    if type(current) ~= "function" then
        return
    end

    self.incomingInvokeOriginals[remote] = current
    local wrapped = self:makeIncomingInvokeWrapper(remote, current)
    self.incomingInvokeWrapped[remote] = wrapped
    local okSet, setErr = pcall(function()
        remote.OnClientInvoke = wrapped
    end)
    if not okSet then
        self.incomingInvokeWrapped[remote] = nil
        self.console:warn("OnClientInvoke wrap failed: " .. tostring(setErr))
    end

    if not self.incomingInvokeSignals[remote] then
        local okSignal, conn = pcall(function()
            return remote:GetPropertyChangedSignal("OnClientInvoke"):Connect(function()
                if self.installed and self.captureIncoming then
                    self:attachIncomingInvoke(remote)
                end
            end)
        end)
        if okSignal and conn then
            self.incomingInvokeSignals[remote] = conn
        end
    end
end

function Capture:detachIncomingInvokes()
    for remote in pairs(self.knownRemoteFunctions) do
        local wrapped = self.incomingInvokeWrapped[remote]
        if wrapped then
            pcall(function()
                if remote.OnClientInvoke == wrapped then
                    remote.OnClientInvoke = self.incomingInvokeOriginals[remote]
                end
            end)
        end
    end
    for _, conn in pairs(self.incomingInvokeSignals) do
        pcall(function()
            conn:Disconnect()
        end)
    end
    self.incomingInvokeOriginals = setmetatable({}, { __mode = "k" })
    self.incomingInvokeWrapped = setmetatable({}, { __mode = "k" })
    self.incomingInvokeSignals = setmetatable({}, { __mode = "k" })
    self.knownRemoteFunctions = setmetatable({}, { __mode = "k" })
end

function Capture:installNewIndexHook()
    local mt = self.mt or (Cap.getrawmetatable and getrawmetatable(game) or nil)
    if not mt then
        self.console:warn("__newindex hook unavailable; RemoteFunction incoming uses polling fallback.")
        return false
    end
    self.mt = mt
    local old = mt.__newindex
    if type(old) ~= "function" then
        self.console:warn("__newindex is not a function; RemoteFunction incoming uses polling fallback.")
        return false
    end
    self.oldNewIndex = old

    local wrapper = function(obj, key, value)
        if key == "OnClientInvoke" and self.installed and self.captureIncoming then
            local okIs, isRemoteFunction = pcall(function()
                return obj:IsA("RemoteFunction")
            end)
            if okIs and isRemoteFunction then
                self.knownRemoteFunctions[obj] = true
                if value == nil then
                    self.incomingInvokeOriginals[obj] = nil
                    self.incomingInvokeWrapped[obj] = nil
                elseif type(value) == "function" and value ~= self.incomingInvokeWrapped[obj] then
                    self.incomingInvokeOriginals[obj] = value
                    local wrapped = self:makeIncomingInvokeWrapper(obj, value)
                    self.incomingInvokeWrapped[obj] = wrapped
                    value = wrapped
                end
            end
        end
        return old(obj, key, value)
    end

    if Cap.hookmetamethod then
        local ok, oldReturned = pcall(hookmetamethod, game, "__newindex", wrapper)
        if ok then
            self.hookedNewIndex = true
            if type(oldReturned) == "function" then
                old = oldReturned
                self.oldNewIndex = oldReturned
            end
            self.newIndexOk = true
            return true
        end
    end

    local ok = pcall(function()
        if Cap.setreadonly then
            setreadonly(mt, false)
        elseif Cap.make_writeable then
            make_writeable(mt)
        end
        mt.__newindex = wrapper
        if Cap.setreadonly then
            setreadonly(mt, true)
        end
    end)
    if ok then
        self.rawNewIndex = true
        self.newIndexOk = true
        return true
    end

    self.console:warn("__newindex hook failed; RemoteFunction incoming uses polling fallback.")
    return false
end

function Capture:startIncomingInvokePoll()
    if self.incomingInvokePollRunning then
        return
    end
    self.incomingInvokePollRunning = true
    task.spawn(function()
        while self.installed and self.captureIncoming and not self.newIndexOk do
            for remote in pairs(self.knownRemoteFunctions) do
                if not self.installed or not self.captureIncoming then
                    break
                end
                self:attachIncomingInvoke(remote)
            end
            task.wait(1)
        end
        self.incomingInvokePollRunning = false
    end)
end

function Capture:scanIncoming()
    task.spawn(function()
        local ok, descendants = pcall(function()
            return game:GetDescendants()
        end)
        if not ok or type(descendants) ~= "table" then
            self.console:error("Incoming scan failed: " .. tostring(descendants))
            return
        end
        for i, inst in ipairs(descendants) do
            if not self.installed or not self.captureIncoming then
                return
            end
            local okIsEvent, isRemoteEvent = pcall(function()
                return inst:IsA("RemoteEvent")
            end)
            if okIsEvent and isRemoteEvent then
                self:attachIncoming(inst)
            end
            local okIsFunction, isRemoteFunction = pcall(function()
                return inst:IsA("RemoteFunction")
            end)
            if okIsFunction and isRemoteFunction then
                self:attachIncomingInvoke(inst)
            end
            if i % 200 == 0 then
                task.wait()
            end
        end
        self.console:info("Incoming scan complete (RemoteEvent + RemoteFunction).")
    end)
end

function Capture:installIncomingWatcher()
    local ok, conn = pcall(function()
        return game.DescendantAdded:Connect(function(inst)
            if not self.installed or not self.captureIncoming then
                return
            end
            local okIsEvent, isRemoteEvent = pcall(function()
                return inst:IsA("RemoteEvent")
            end)
            if okIsEvent and isRemoteEvent then
                self:attachIncoming(inst)
            end
            local okIsFunction, isRemoteFunction = pcall(function()
                return inst:IsA("RemoteFunction")
            end)
            if okIsFunction and isRemoteFunction then
                self:attachIncomingInvoke(inst)
            end
        end)
    end)
    if ok and conn then
        self.descConn = conn
    else
        self.console:error("DescendantAdded watcher failed: " .. tostring(conn))
    end
    self:installNewIndexHook()
    if self.newIndexOk then
        self.console:info("RemoteFunction incoming: __newindex OnClientInvoke hook installed.")
    else
        self.console:warn("RemoteFunction incoming: polling fallback active (1s).")
        self:startIncomingInvokePoll()
    end
    if self.captureIncoming then
        self:scanIncoming()
    end
end

function Capture:setIncoming(enabled)
    self.captureIncoming = enabled and true or false
    if not self.captureIncoming then
        for _, conn in pairs(self.incomingConns) do
            pcall(function()
                conn:Disconnect()
            end)
        end
        self.incomingConns = {}
        self:detachIncomingInvokes()
        self.console:info("Incoming capture disabled (RemoteEvent + RemoteFunction).")
    else
        self.console:info("Incoming capture enabled (RemoteEvent + RemoteFunction).")
        if self.installed then
            self:scanIncoming()
            if not self.newIndexOk then
                self:startIncomingInvokePoll()
            end
        end
    end
end

function Capture:install()
    self.installed = true
    self:installNamecall()
    self:installDirect()
    self:installIncomingWatcher()

    if self.namecallOk then
        self.console:info("__namecall hook installed.")
    end
    local directCount = 0
    for _ in pairs(self.directOk) do
        directCount = directCount + 1
    end
    self.console:info("Direct method hooks: " .. tostring(directCount) .. "/4" .. (self.indexOk and " (+__index fallback)" or ""))
    if not Cap.checkcaller then
        self.console:warn("checkcaller unavailable; using per-thread guards only.")
    end
    if not Cap.getcallingscript then
        self.console:warn("getcallingscript unavailable; origin script detection is limited.")
    end
end

function Capture:restore()
    if not self.installed then
        return
    end
    self.installed = false
    self.captureIncoming = false

    for _, conn in pairs(self.incomingConns) do
        pcall(function()
            conn:Disconnect()
        end)
    end
    self.incomingConns = {}
    self:detachIncomingInvokes()

    if self.descConn then
        pcall(function()
            self.descConn:Disconnect()
        end)
        self.descConn = nil
    end

    if self.hookedNamecall and Cap.hookmetamethod and type(self.oldNamecall) == "function" then
        pcall(hookmetamethod, game, "__namecall", self.oldNamecall)
    end
    if self.rawNamecall and self.mt and type(self.oldNamecall) == "function" then
        pcall(function()
            if Cap.setreadonly then
                setreadonly(self.mt, false)
            end
            self.mt.__namecall = self.oldNamecall
            if Cap.setreadonly then
                setreadonly(self.mt, true)
            end
        end)
    end

    for _, hook in ipairs(self.directHooks) do
        if Cap.restorefunction then
            pcall(restorefunction, hook.fn)
        elseif Cap.hookfunction then
            pcall(hookfunction, hook.fn, hook.original)
        end
    end
    self.directHooks = {}
    self.directOk = {}

    if self.hookedIndex and Cap.hookmetamethod then
        pcall(hookmetamethod, game, "__index", self.oldIndex)
    end
    if self.rawIndex and self.mt then
        pcall(function()
            if Cap.setreadonly then
                setreadonly(self.mt, false)
            end
            self.mt.__index = self.oldIndex
            if Cap.setreadonly then
                setreadonly(self.mt, true)
            end
        end)
    end

    if self.hookedNewIndex and Cap.hookmetamethod and type(self.oldNewIndex) == "function" then
        pcall(hookmetamethod, game, "__newindex", self.oldNewIndex)
    end
    if self.rawNewIndex and self.mt and type(self.oldNewIndex) == "function" then
        pcall(function()
            if Cap.setreadonly then
                setreadonly(self.mt, false)
            end
            self.mt.__newindex = self.oldNewIndex
            if Cap.setreadonly then
                setreadonly(self.mt, true)
            end
        end)
    end

    for _, temp in ipairs(self.tempInstances) do
        pcall(function()
            temp:Destroy()
        end)
    end
    self.tempInstances = {}

    Guards.clear()
    self.console:info("Capture hooks restored.")
end

-- ---------------------------------------------------------------------------
-- EnvInspector
-- ---------------------------------------------------------------------------
local EnvInspector = {}
EnvInspector.__index = EnvInspector

function EnvInspector.new(deps)
    return setmetatable({
        serializer = deps.serializer,
        console = deps.console,
    }, EnvInspector)
end

function EnvInspector:decompile(scriptInstance)
    if scriptInstance == nil then
        return false, "No origin script instance was captured."
    end
    if not Cap.decompile then
        return false, "decompile() is not available in this executor."
    end
    local ok, code = pcall(decompile, scriptInstance)
    if ok and type(code) == "string" then
        return true, code
    end
    return false, "decompile failed: " .. tostring(code)
end

function EnvInspector:dump(scriptInstance, kind)
    if scriptInstance == nil then
        return false, "No origin script instance was captured."
    end
    if kind == "getsenv" then
        if not Cap.getsenv then
            return false, "getsenv() is not available in this executor."
        end
        local ok, env = pcall(getsenv, scriptInstance)
        if ok then
            return true, self.serializer:serialize(env, 0, {}, "env")
        end
        return false, "getsenv failed: " .. tostring(env)
    end

    if kind == "getupvalues" or kind == "getconstants" then
        local api
        if kind == "getupvalues" then
            api = getupvalues
        else
            api = getconstants
        end
        if type(api) ~= "function" then
            return false, kind .. "() is not available in this executor."
        end
        local fn = nil
        if Cap.getscriptclosure then
            local okClosure, closure = pcall(getscriptclosure, scriptInstance)
            if okClosure and type(closure) == "function" then
                fn = closure
            end
        end
        local ok, result = pcall(api, fn or scriptInstance)
        if not ok and fn then
            ok, result = pcall(api, scriptInstance)
        end
        if ok then
            return true, self.serializer:serialize(result, 0, {}, kind)
        end
        return false, kind .. " failed: " .. tostring(result)
    end

    return false, "Unknown inspection kind: " .. tostring(kind)
end

-- ---------------------------------------------------------------------------
-- Replay / execution
-- ---------------------------------------------------------------------------
local Replay = {}
Replay.__index = Replay

function Replay.new(deps)
    return setmetatable({
        deps = deps,
        config = deps.config,
        serializer = deps.serializer,
        console = deps.console,
        stopToken = 0,
        activeLoops = 0,
        editorArmed = false,
    }, Replay)
end

function Replay:setEditorArmed(armed)
    self.editorArmed = armed and true or false
    if self.editorArmed then
        self.console:warn("Editor execution ARMED. Arbitrary Luau will run in the executor environment; only execute trusted payloads.")
    else
        self.console:info("Editor execution disarmed.")
    end
end

function Replay:scanPayloadRisk(code)
    local patterns = {
        "HttpGet", "HttpPost", "request", "http_request", "writefile", "appendfile",
        "delfile", "loadstring", "getgenv", "setclipboard", "hookfunction", "hookmetamethod",
        "fireclickdetector", "firetouchinterest", "firesignal",
    }
    local hits = {}
    for _, pattern in ipairs(patterns) do
        if string.find(code, pattern, 1, true) then
            hits[#hits + 1] = pattern
        end
    end
    return hits
end

function Replay:stopAll()
    self.stopToken = self.stopToken + 1
    self.activeLoops = 0
    self.console:warn("STOP ALL requested; active loops cancelled.")
end

function Replay:waitInterruptible(seconds, token)
    local remaining = seconds
    while remaining > 0 and self.stopToken == token do
        local step = math.min(remaining, 0.05)
        task.wait(step)
        remaining = remaining - step
    end
end

function Replay:executeCode(code)
    if not self.editorArmed then
        return false, "Editor execution is disarmed. Enable 'Arm Exec' and confirm before running arbitrary Luau."
    end
    local risks = self:scanPayloadRisk(code)
    if #risks > 0 then
        self.console:warn("Payload references sensitive APIs: " .. table.concat(risks, ", "))
    end
    local loader = Cap.loader
    if not loader then
        return false, "loadstring/load is not available; cannot execute edited payload."
    end
    local chunk, compileErr = loader(code, "UltraSimpleSpyPayload")
    if not chunk then
        return false, "Compile error: " .. tostring(compileErr)
    end
    local th = Guards.pushInternal()
    local packed = Util.pack(pcall(chunk))
    Guards.popInternal(th)
    if packed[1] then
        return true, Util.pack(Util.unpack(packed, 2, packed.n))
    end
    return false, packed[2]
end

function Replay:executeEditor(code)
    task.spawn(function()
        local ok, result = self:executeCode(code)
        if ok then
            self.console:info("Payload executed. Results:\n" .. self.serializer:argsTable(result))
        else
            self.console:error("Payload error: " .. tostring(result))
        end
    end)
end

function Replay:replayCall(call, times, delay)
    if not call then
        return false, "No call selected."
    end
    if call.direction == "IN" then
        return false, "Incoming Server -> Client calls cannot be replayed from the client."
    end
    local remote = call.remote
    if remote == nil or Util.safeGet(remote, "Parent") == nil then
        return false, "Remote instance is destroyed or unavailable."
    end
    local maxCount = self.config.maxLoopCount or Config.maxLoopCount
    local minDelay = self.config.minLoopDelay or Config.minLoopDelay
    local maxDelay = self.config.maxLoopDelay or Config.maxLoopDelay
    local requestedTimes = math.floor(tonumber(times) or 1)
    times = Util.clamp(requestedTimes, 1, maxCount)
    if requestedTimes ~= times then
        self.console:warn(string.format("Loop count clamped to %d (max %d).", times, maxCount))
    end
    local requestedDelay = tonumber(delay) or minDelay
    delay = Util.clamp(requestedDelay, minDelay, maxDelay)
    if times > 1 and requestedDelay ~= delay then
        self.console:warn(string.format("Loop delay clamped to %.3fs (allowed %.3f-%.3fs).", delay, minDelay, maxDelay))
    end

    local token = self.stopToken
    self.activeLoops = self.activeLoops + 1
    self.console:info(string.format("Replay started: %s x%d delay=%.3fs", call.remoteName or "?", times, delay))

    task.spawn(function()
        local completed = true
        for i = 1, times do
            if self.stopToken ~= token then
                completed = false
                break
            end
            local th = Guards.pushInternal()
            local packed = Util.pack(pcall(function()
                local args = call.args
                local method = call.method
                if method == "FireServer" then
                    return remote:FireServer(Util.unpack(args, 1, args.n))
                elseif method == "InvokeServer" then
                    return remote:InvokeServer(Util.unpack(args, 1, args.n))
                elseif method == "Fire" then
                    return remote:Fire(Util.unpack(args, 1, args.n))
                elseif method == "Invoke" then
                    return remote:Invoke(Util.unpack(args, 1, args.n))
                end
                return nil
            end))
            Guards.popInternal(th)
            if not packed[1] then
                self.console:error("Replay iteration " .. tostring(i) .. ": " .. tostring(packed[2]))
                completed = false
                break
            end
            if i < times and delay > 0 then
                self:waitInterruptible(delay, token)
            end
        end
        self.activeLoops = math.max(0, self.activeLoops - 1)
        if completed then
            self.console:info("Replay finished: " .. tostring(times) .. " call(s).")
        else
            self.console:warn("Replay stopped before completion.")
        end
    end)
    return true
end

-- ---------------------------------------------------------------------------
-- Export
-- ---------------------------------------------------------------------------
local Export = {}
Export.__index = Export

function Export.new(deps)
    return setmetatable({
        config = deps.config,
        serializer = deps.serializer,
        console = deps.console,
    }, Export)
end

function Export:buildText(calls)
    local lines = {
        "Ultra Simple Spy session export",
        "Version: " .. VERSION,
        "Generated: " .. os.date("%Y-%m-%d %H:%M:%S"),
        "Executor: " .. executorName,
        "Total calls: " .. tostring(#calls),
        "",
    }
    for _, call in ipairs(calls) do
        lines[#lines + 1] = string.format("[#%s] %s | %s | %s | %s | opcode=%s | count=%s | blocked=%s",
            tostring(call.id), Util.timeText(call.time), tostring(call.direction), tostring(call.class),
            tostring(call.method), tostring(call.opcode or ""), tostring(call.count or 1), tostring(call.blocked or false))
        lines[#lines + 1] = "Remote: " .. tostring(call.remotePath)
        if call.origin then
            lines[#lines + 1] = "Origin: " .. tostring(call.origin.scriptPath or "?")
                .. " (" .. tostring(call.origin.source or "?") .. ":" .. tostring(call.origin.line or "?") .. ")"
        end
        lines[#lines + 1] = "Args:"
        lines[#lines + 1] = call.argsText or "{}"
        lines[#lines + 1] = string.rep("-", 72)
    end
    return table.concat(lines, "\n")
end

function Export:buildJson(calls)
    local safeCalls = {}
    for i, call in ipairs(calls) do
        local origin = call.origin
        safeCalls[i] = {
            id = call.id,
            time = call.time,
            timeText = Util.timeText(call.time),
            direction = call.direction,
            class = call.class,
            method = call.method,
            remoteName = call.remoteName,
            remotePath = call.remotePath,
            opcode = call.opcode or "",
            count = call.count or 1,
            blocked = call.blocked or false,
            origin = origin and {
                scriptPath = origin.scriptPath,
                scriptName = origin.scriptName,
                source = origin.source,
                line = origin.line,
                functionName = origin.functionName,
            } or JSON_NULL,
            argsLuau = call.argsText or "{}",
            args = JsonSafe.convert(call.args, self.serializer, 0, {}, "args"),
        }
    end
    return Json.encode({
        version = VERSION,
        generated = os.time(),
        executor = executorName,
        total = #calls,
        calls = safeCalls,
    })
end

function Export:save(filename, content)
    if not Cap.writefile then
        return false, "writefile() is not available in this executor."
    end
    local folder = self.config.exportFolder or Config.exportFolder
    local path = folder .. "/" .. filename
    local ok, err = pcall(function()
        if Cap.makefolder then
            pcall(makefolder, folder)
        end
        writefile(path, content)
    end)
    if ok then
        return true, path
    end
    return false, "writefile failed: " .. tostring(err)
end

-- ---------------------------------------------------------------------------
-- Built-in fallback UI (only used when Rayfield Gen2 cannot be loaded)
-- ---------------------------------------------------------------------------
local LegacyUI = {}
LegacyUI.__index = LegacyUI

local PALETTE = {
    bg = { 15, 17, 21 },
    panel = { 21, 24, 33 },
    panel2 = { 27, 31, 42 },
    border = { 42, 47, 58 },
    text = { 230, 232, 238 },
    muted = { 139, 147, 167 },
    accent = { 79, 140, 255 },
    re = { 245, 197, 66 },
    rf = { 176, 124, 255 },
    be = { 79, 163, 255 },
    bf = { 57, 208, 216 },
    incoming = { 74, 222, 128 },
    danger = { 255, 92, 92 },
    warn = { 255, 176, 32 },
    ok = { 74, 222, 128 },
}

local function rgb(name)
    local c = PALETTE[name] or PALETTE.text
    return Color3.fromRGB(c[1], c[2], c[3])
end

local function new(class, props, parent)
    local inst = Instance.new(class)
    for k, v in pairs(props or {}) do
        pcall(function()
            inst[k] = v
        end)
    end
    if parent then
        pcall(function()
            inst.Parent = parent
        end)
    end
    return inst
end

local function corner(parent, radius)
    new("UICorner", { CornerRadius = UDim.new(0, radius or 6) }, parent)
end

local function stroke(parent, colorName, thickness)
    new("UIStroke", {
        Color = rgb(colorName or "border"),
        Thickness = thickness or 1,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
    }, parent)
end

local function padding(parent, px)
    new("UIPadding", {
        PaddingTop = UDim.new(0, px),
        PaddingBottom = UDim.new(0, px),
        PaddingLeft = UDim.new(0, px),
        PaddingRight = UDim.new(0, px),
    }, parent)
end

local function hlist(parent, gap, align)
    new("UIListLayout", {
        FillDirection = Enum.FillDirection.Horizontal,
        VerticalAlignment = align or Enum.VerticalAlignment.Center,
        SortOrder = Enum.SortOrder.LayoutOrder,
        Padding = UDim.new(0, gap or 4),
    }, parent)
end

local function vlist(parent, gap)
    new("UIListLayout", {
        FillDirection = Enum.FillDirection.Vertical,
        SortOrder = Enum.SortOrder.LayoutOrder,
        Padding = UDim.new(0, gap or 4),
    }, parent)
end

local function baseLabel(props)
    props = props or {}
    props.BackgroundTransparency = 1
    props.Font = Enum.Font.Code
    props.TextColor3 = props.TextColor3 or rgb("text")
    props.TextSize = props.TextSize or 13
    props.TextXAlignment = props.TextXAlignment or Enum.TextXAlignment.Left
    props.TextYAlignment = props.TextYAlignment or Enum.TextYAlignment.Center
    return props
end

local function baseButton(props)
    props = props or {}
    props.BackgroundColor3 = props.BackgroundColor3 or rgb("panel2")
    props.TextColor3 = props.TextColor3 or rgb("text")
    props.Font = Enum.Font.Code
    props.TextSize = props.TextSize or 12
    props.BorderSizePixel = 0
    props.AutoButtonColor = false
    return props
end

local function baseBox(props)
    props = props or {}
    props.BackgroundColor3 = props.BackgroundColor3 or rgb("bg")
    props.TextColor3 = props.TextColor3 or rgb("text")
    props.PlaceholderColor3 = rgb("muted")
    props.Font = Enum.Font.Code
    props.TextSize = props.TextSize or 13
    props.BorderSizePixel = 0
    props.ClearTextOnFocus = false
    props.TextXAlignment = Enum.TextXAlignment.Left
    return props
end

local function hookButton(btn, fn, console)
    btn.Activated:Connect(function()
        local ok, err = pcall(fn)
        if not ok and console then
            console:error("LegacyUI action failed: " .. tostring(err))
        end
    end)
end

local function badgeFor(call)
    if call.direction == "IN" then
        return "IN", "incoming"
    end
    if call.class == "RemoteEvent" then
        return "RE", "re"
    elseif call.class == "RemoteFunction" then
        return "RF", "rf"
    elseif call.class == "BindableEvent" then
        return "BE", "be"
    elseif call.class == "BindableFunction" then
        return "BF", "bf"
    end
    return "??", "muted"
end

local function createVirtualList(parent, config, console, onSelect)
    local rowHeight = config.rowHeight or Config.rowHeight
    local scroll = new("ScrollingFrame", {
        Size = UDim2.new(1, 0, 1, 0),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 6,
        ScrollBarImageColor3 = rgb("border"),
        ScrollingDirection = Enum.ScrollingDirection.Y,
        CanvasSize = UDim2.new(0, 0, 0, 0),
    }, parent)

    local items = {}
    local pool = {}
    local selectedId = nil
    local groupByOpcode = true

    local function makeRow()
        local row = new("TextButton", {
            Size = UDim2.new(1, -8, 0, rowHeight - 2),
            Position = UDim2.new(0, 4, 0, 0),
            BackgroundColor3 = rgb("panel"),
            BorderSizePixel = 0,
            Text = "",
            AutoButtonColor = false,
        }, scroll)
        corner(row, 4)
        local rowStroke = new("UIStroke", {
            Color = rgb("border"),
            Thickness = 1,
            ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
        }, row)
        local badge = new("TextLabel", {
            Size = UDim2.new(0, 34, 0, 20),
            Position = UDim2.new(0, 6, 0, 4),
            BackgroundColor3 = rgb("re"),
            TextColor3 = rgb("bg"),
            Font = Enum.Font.Code,
            TextSize = 12,
            Text = "RE",
            BorderSizePixel = 0,
        }, row)
        corner(badge, 3)
        local nameLabel = new("TextLabel", baseLabel({
            Size = UDim2.new(1, -120, 0, 18),
            Position = UDim2.new(0, 46, 0, 3),
            TextSize = 14,
            TextTruncate = Enum.TextTruncate.AtEnd,
            Text = "remote",
        }), row)
        local subLabel = new("TextLabel", baseLabel({
            Size = UDim2.new(1, -120, 0, 14),
            Position = UDim2.new(0, 46, 0, 22),
            TextSize = 11,
            TextColor3 = rgb("muted"),
            TextTruncate = Enum.TextTruncate.AtEnd,
            Text = "",
        }), row)
        local countLabel = new("TextLabel", baseLabel({
            Size = UDim2.new(0, 50, 0, 18),
            Position = UDim2.new(1, -56, 0, 4),
            TextSize = 13,
            TextColor3 = rgb("accent"),
            TextXAlignment = Enum.TextXAlignment.Right,
            Text = "",
        }), row)
        local timeLabel = new("TextLabel", baseLabel({
            Size = UDim2.new(0, 50, 0, 14),
            Position = UDim2.new(1, -56, 0, 22),
            TextSize = 10,
            TextColor3 = rgb("muted"),
            TextXAlignment = Enum.TextXAlignment.Right,
            Text = "",
        }), row)
        row.Activated:Connect(function()
            if row._item then
                local ok, err = pcall(onSelect, row._item)
                if not ok then
                    console:error("select failed: " .. tostring(err))
                end
            end
        end)
        row._badge = badge
        row._name = nameLabel
        row._sub = subLabel
        row._count = countLabel
        row._time = timeLabel
        row._stroke = rowStroke
        return row
    end

    local function updateRow(row, item)
        row._item = item
        local badgeText, badgeColor = badgeFor(item)
        row._badge.Text = badgeText
        row._badge.BackgroundColor3 = rgb(badgeColor)
        local displayName = item.remoteName or "?"
        if groupByOpcode and item.opcode and item.opcode ~= "" then
            displayName = displayName .. " [" .. item.opcode .. "]"
        end
        row._name.Text = displayName
        row._name.TextColor3 = item.blocked and rgb("danger") or rgb("text")
        local sub = item.method or ""
        if item.origin and item.origin.scriptName then
            sub = sub .. "  @ " .. item.origin.scriptName
        end
        if item.direction == "IN" then
            sub = "SERVER -> CLIENT  " .. sub
        end
        row._sub.Text = sub
        row._count.Text = (item.count or 1) > 1 and ("x" .. tostring(item.count)) or ""
        row._time.Text = Util.timeText(item.lastTime or item.time)
        row.BackgroundColor3 = (selectedId == item.id) and rgb("panel2") or rgb("panel")
        row._stroke.Color = (selectedId == item.id) and rgb("accent") or rgb("border")
    end

    local function render()
        local height = scroll.AbsoluteSize.Y
        if height <= 0 then
            return
        end
        local visibleCount = math.ceil(height / rowHeight) + 4
        local first = math.floor(scroll.CanvasPosition.Y / rowHeight) + 1
        if first < 1 then
            first = 1
        end
        local last = math.min(#items, first + visibleCount - 1)
        for _, row in ipairs(pool) do
            row.Visible = false
        end
        for i = first, last do
            local slot = i - first + 1
            local row = pool[slot]
            if not row then
                row = makeRow()
                pool[slot] = row
            end
            row.Position = UDim2.new(0, 4, 0, (i - 1) * rowHeight)
            row.Visible = true
            updateRow(row, items[i])
        end
    end

    scroll:GetPropertyChangedSignal("CanvasPosition"):Connect(render)
    scroll:GetPropertyChangedSignal("AbsoluteSize"):Connect(render)

    return {
        frame = scroll,
        setItems = function(newItems, newSelectedId, newGroup)
            items = newItems or {}
            selectedId = newSelectedId
            groupByOpcode = newGroup and true or false
            scroll.CanvasSize = UDim2.new(0, 0, 0, #items * rowHeight)
            render()
        end,
        setSelected = function(id)
            selectedId = id
            render()
        end,
        refresh = render,
    }
end

function LegacyUI.new(deps)
    local self = setmetatable({
        deps = deps,
        config = deps.config,
        console = deps.console,
        store = deps.store,
        rules = deps.rules,
        capture = deps.capture,
        replay = deps.replay,
        export = deps.export,
        serializer = deps.serializer,
        envInspector = deps.envInspector,
        services = deps.services,
        connections = {},
        widgets = {},
        tabFrames = {},
        tabButtons = {},
        state = {
            activeTab = 1,
            selectedId = nil,
            editorDirty = false,
            updatingEditor = false,
            minimized = false,
            hidden = false,
            hotkey = deps.config.defaultHotkey or Config.defaultHotkey,
            searchText = "",
            enabledTypes = {
                RemoteEvent = true,
                RemoteFunction = true,
                BindableEvent = true,
                BindableFunction = true,
                IN = true,
            },
            groupByOpcode = deps.config.groupByOpcode,
            diffA = nil,
            diffB = nil,
        },
    }, LegacyUI)
    self:build()
    return self
end

function LegacyUI:track(conn)
    self.connections[#self.connections + 1] = conn
    return conn
end

function LegacyUI:makeDraggable(handle, target, mode)
    local dragging = false
    local dragStart = nil
    local startPos = nil
    local startSize = nil
    local uis = self.services.UserInputService

    handle.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            dragStart = input.Position
            startPos = target.Position
            startSize = target.Size
        end
    end)
    self:track(uis.InputChanged:Connect(function(input)
        if not dragging then
            return
        end
        if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
            local delta = input.Position - dragStart
            if mode == "move" then
                target.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
            else
                local w = math.max(720, startSize.X.Offset + delta.X)
                local h = math.max(420, startSize.Y.Offset + delta.Y)
                target.Size = UDim2.new(0, w, 0, h)
            end
        end
    end))
    self:track(uis.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = false
        end
    end))
end

function LegacyUI:build()
    local container = nil
    if Cap.gethui then
        local ok, hui = pcall(gethui)
        if ok and hui then
            container = hui
        end
    end
    if not container then
        local ok, core = pcall(function()
            return game:GetService("CoreGui")
        end)
        if ok and core then
            container = core
        end
    end
    if not container then
        local ok, playerGui = pcall(function()
            local player = self.services.Players.LocalPlayer
            if not player then
                player = self.services.Players:GetPropertyChangedSignal("LocalPlayer"):Wait()
            end
            return player:WaitForChild("PlayerGui")
        end)
        if ok and playerGui then
            container = playerGui
        end
    end
    if not container then
        error("No available GUI container (gethui/CoreGui/PlayerGui).")
    end

    local gui = new("ScreenGui", {
        Name = "UltraSimpleSpy",
        ResetOnSpawn = false,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
        DisplayOrder = 1000000,
        IgnoreGuiInset = true,
    }, container)
    if not gui.Parent then
        local ok, playerGui = pcall(function()
            return self.services.LocalPlayer:WaitForChild("PlayerGui")
        end)
        if ok and playerGui then
            pcall(function()
                gui.Parent = playerGui
            end)
        end
    end
    self.gui = gui

    local window = new("Frame", {
        Name = "Window",
        Size = UDim2.new(0, 1000, 0, 640),
        Position = UDim2.new(0.5, -500, 0.5, -320),
        BackgroundColor3 = rgb("bg"),
        BorderSizePixel = 0,
        ClipsDescendants = true,
    }, gui)
    corner(window, 8)
    stroke(window, "border", 1)
    self.window = window

    local titleBar = new("Frame", {
        Size = UDim2.new(1, 0, 0, 36),
        BackgroundColor3 = rgb("panel"),
        BorderSizePixel = 0,
    }, window)
    corner(titleBar, 8)
    self:makeDraggable(titleBar, window, "move")

    new("TextLabel", baseLabel({
        Size = UDim2.new(0, 220, 1, 0),
        Position = UDim2.new(0, 10, 0, 0),
        Text = "Ultra Simple Spy  v" .. VERSION,
        TextSize = 15,
        TextColor3 = rgb("accent"),
    }), titleBar)
    self.statusLabel = new("TextLabel", baseLabel({
        Size = UDim2.new(1, -560, 1, 0),
        Position = UDim2.new(0, 230, 0, 0),
        Text = "initializing...",
        TextSize = 12,
        TextColor3 = rgb("muted"),
        TextTruncate = Enum.TextTruncate.AtEnd,
    }), titleBar)

    local titleControls = new("Frame", {
        Size = UDim2.new(0, 300, 1, 0),
        Position = UDim2.new(1, -306, 0, 0),
        BackgroundTransparency = 1,
    }, titleBar)
    hlist(titleControls, 4)
    self.hotkeyBox = new("TextBox", baseBox({
        Size = UDim2.new(0, 90, 0, 26),
        Text = self.state.hotkey,
        PlaceholderText = "Hotkey",
        TextSize = 12,
        TextXAlignment = Enum.TextXAlignment.Center,
    }), titleControls)
    corner(self.hotkeyBox, 4)
    stroke(self.hotkeyBox, "border", 1)
    self.hotkeyBox.FocusLost:Connect(function()
        local text = self.hotkeyBox.Text
        local ok, key = pcall(function()
            return Enum.KeyCode[text]
        end)
        if ok and key then
            self.state.hotkey = text
            self.console:info("Hotkey set to " .. text)
        else
            self.hotkeyBox.Text = self.state.hotkey
            self.console:warn("Invalid hotkey: " .. tostring(text))
        end
    end)

    local minBtn = new("TextButton", baseButton({
        Size = UDim2.new(0, 36, 0, 26),
        Text = "-",
        TextSize = 16,
    }), titleControls)
    corner(minBtn, 4)
    hookButton(minBtn, function()
        self:minimize()
    end, self.console)

    local uninjectBtn = new("TextButton", baseButton({
        Size = UDim2.new(0, 100, 0, 26),
        Text = "Uninject",
        BackgroundColor3 = rgb("danger"),
        TextColor3 = rgb("bg"),
    }), titleControls)
    corner(uninjectBtn, 4)
    hookButton(uninjectBtn, function()
        self.deps.restore()
    end, self.console)

    local toolbar = new("Frame", {
        Size = UDim2.new(1, 0, 0, 40),
        Position = UDim2.new(0, 0, 0, 36),
        BackgroundColor3 = rgb("panel"),
        BorderSizePixel = 0,
    }, window)
    hlist(toolbar, 4)
    padding(toolbar, 6)

    self.searchBox = new("TextBox", baseBox({
        Size = UDim2.new(0, 210, 0, 28),
        Text = "",
        PlaceholderText = "Search remote / path / args / script",
        TextSize = 12,
    }), toolbar)
    corner(self.searchBox, 4)
    stroke(self.searchBox, "border", 1)
    self.searchBox:GetPropertyChangedSignal("Text"):Connect(function()
        self.state.searchText = self.searchBox.Text
        self:refreshList()
    end)

    local typeShort = {
        RemoteEvent = "RE",
        RemoteFunction = "RF",
        BindableEvent = "BE",
        BindableFunction = "BF",
        IN = "IN",
    }
    self.typeButtons = {}
    for _, key in ipairs({ "RemoteEvent", "RemoteFunction", "BindableEvent", "BindableFunction", "IN" }) do
        local btn = new("TextButton", baseButton({
            Size = UDim2.new(0, 36, 0, 28),
            Text = typeShort[key],
            BackgroundColor3 = rgb("accent"),
            TextColor3 = rgb("bg"),
        }), toolbar)
        corner(btn, 4)
        self.typeButtons[key] = btn
        hookButton(btn, function()
            self.state.enabledTypes[key] = not self.state.enabledTypes[key]
            self:styleToggle(btn, self.state.enabledTypes[key])
            self:refreshList()
        end, self.console)
    end

    local function makeToggle(text, width, initial, onClick)
        local btn = new("TextButton", baseButton({
            Size = UDim2.new(0, width, 0, 28),
            Text = text,
        }), toolbar)
        corner(btn, 4)
        self:styleToggle(btn, initial)
        hookButton(btn, function()
            onClick(btn)
        end, self.console)
        return btn
    end

    self.incomingToggle = makeToggle("Incoming", 72, self.capture.captureIncoming, function(btn)
        local enabled = not self.capture.captureIncoming
        self.capture:setIncoming(enabled)
        self:styleToggle(btn, enabled)
    end)
    self.antiSpamToggle = makeToggle("AntiSpam", 74, self.store.antiSpam, function(btn)
        self.store.antiSpam = not self.store.antiSpam
        self:styleToggle(btn, self.store.antiSpam)
    end)
    self.groupToggle = makeToggle("Group", 60, self.state.groupByOpcode, function(btn)
        self.state.groupByOpcode = not self.state.groupByOpcode
        self:styleToggle(btn, self.state.groupByOpcode)
        self:refreshList()
    end)
    self.pauseToggle = makeToggle("Pause", 60, self.capture.paused, function(btn)
        self.capture.paused = not self.capture.paused
        self:styleToggle(btn, self.capture.paused)
        self.console:info(self.capture.paused and "Capture paused." or "Capture resumed.")
    end)

    local clearBtn = new("TextButton", baseButton({ Size = UDim2.new(0, 52, 0, 28), Text = "Clear" }), toolbar)
    corner(clearBtn, 4)
    hookButton(clearBtn, function()
        self.store:clear()
        self.state.selectedId = nil
        self:refreshList()
        self:refreshOrigin()
        self.console:info("Call history cleared.")
    end, self.console)

    local exportTxtBtn = new("TextButton", baseButton({ Size = UDim2.new(0, 64, 0, 28), Text = "TXT" }), toolbar)
    corner(exportTxtBtn, 4)
    hookButton(exportTxtBtn, function()
        self:exportSession("txt")
    end, self.console)

    local exportJsonBtn = new("TextButton", baseButton({ Size = UDim2.new(0, 64, 0, 28), Text = "JSON" }), toolbar)
    corner(exportJsonBtn, 4)
    hookButton(exportJsonBtn, function()
        self:exportSession("json")
    end, self.console)

    local stopBtn = new("TextButton", baseButton({
        Size = UDim2.new(0, 84, 0, 28),
        Text = "STOP ALL",
        BackgroundColor3 = rgb("danger"),
        TextColor3 = rgb("bg"),
    }), toolbar)
    corner(stopBtn, 4)
    hookButton(stopBtn, function()
        self.replay:stopAll()
    end, self.console)

    local body = new("Frame", {
        Size = UDim2.new(1, 0, 1, -98),
        Position = UDim2.new(0, 0, 0, 76),
        BackgroundTransparency = 1,
    }, window)

    local left = new("Frame", {
        Size = UDim2.new(0.35, -6, 1, 0),
        BackgroundColor3 = rgb("panel"),
        BorderSizePixel = 0,
    }, body)
    corner(left, 6)
    padding(left, 6)
    self.callsHeader = new("TextLabel", baseLabel({
        Size = UDim2.new(1, 0, 0, 22),
        Text = "Calls (0)",
        TextSize = 13,
        TextColor3 = rgb("muted"),
    }), left)
    local listHolder = new("Frame", {
        Size = UDim2.new(1, 0, 1, -26),
        Position = UDim2.new(0, 0, 0, 26),
        BackgroundTransparency = 1,
    }, left)
    self.list = createVirtualList(listHolder, self.config, self.console, function(call)
        self:selectCall(call)
    end)

    local right = new("Frame", {
        Size = UDim2.new(0.65, -6, 1, 0),
        Position = UDim2.new(0.35, 6, 0, 0),
        BackgroundColor3 = rgb("panel"),
        BorderSizePixel = 0,
    }, body)
    corner(right, 6)
    padding(right, 6)

    local tabBar = new("Frame", {
        Size = UDim2.new(1, 0, 0, 30),
        BackgroundTransparency = 1,
    }, right)
    hlist(tabBar, 4)
    local tabNames = { "1 Code", "2 Origin", "3 Diff", "4 Rules", "5 Console" }
    for i, name in ipairs(tabNames) do
        local btn = new("TextButton", baseButton({
            Size = UDim2.new(0, 92, 0, 26),
            Text = name,
        }), tabBar)
        corner(btn, 4)
        self.tabButtons[i] = btn
        hookButton(btn, function()
            self:switchTab(i)
        end, self.console)
    end

    local contentHolder = new("Frame", {
        Size = UDim2.new(1, 0, 1, -34),
        Position = UDim2.new(0, 0, 0, 34),
        BackgroundTransparency = 1,
    }, right)
    for i = 1, 5 do
        local frame = new("Frame", {
            Size = UDim2.new(1, 0, 1, 0),
            BackgroundTransparency = 1,
            Visible = i == 1,
        }, contentHolder)
        self.tabFrames[i] = frame
    end
    self:buildCodeTab(self.tabFrames[1])
    self:buildOriginTab(self.tabFrames[2])
    self:buildDiffTab(self.tabFrames[3])
    self:buildRulesTab(self.tabFrames[4])
    self:buildConsoleTab(self.tabFrames[5])
    self:switchTab(1)

    local statusBar = new("Frame", {
        Size = UDim2.new(1, 0, 0, 22),
        Position = UDim2.new(0, 0, 1, -22),
        BackgroundColor3 = rgb("panel"),
        BorderSizePixel = 0,
    }, window)
    self.countLabel = new("TextLabel", baseLabel({
        Size = UDim2.new(1, -12, 1, 0),
        Position = UDim2.new(0, 6, 0, 0),
        Text = executorName,
        TextSize = 11,
        TextColor3 = rgb("muted"),
        TextTruncate = Enum.TextTruncate.AtEnd,
    }), statusBar)

    local grip = new("TextButton", {
        Size = UDim2.new(0, 18, 0, 18),
        Position = UDim2.new(1, -18, 1, -18),
        BackgroundColor3 = rgb("panel2"),
        Text = "+",
        TextColor3 = rgb("muted"),
        Font = Enum.Font.Code,
        TextSize = 14,
        BorderSizePixel = 0,
        AutoButtonColor = false,
    }, window)
    corner(grip, 4)
    self:makeDraggable(grip, window, "resize")

    self.floatBtn = new("TextButton", baseButton({
        Size = UDim2.new(0, 64, 0, 32),
        Position = UDim2.new(1, -80, 1, -60),
        Text = "[SPY]",
        BackgroundColor3 = rgb("accent"),
        TextColor3 = rgb("bg"),
        Visible = false,
        ZIndex = 10,
    }), gui)
    corner(self.floatBtn, 6)
    hookButton(self.floatBtn, function()
        self:restoreWindow()
    end, self.console)

    self:track(self.services.UserInputService.InputBegan:Connect(function(input, gameProcessed)
        if input.KeyCode and input.KeyCode.Name == self.state.hotkey then
            self:toggleHidden()
        end
    end))

    self:refreshStatus()
end

function LegacyUI:styleToggle(btn, enabled)
    btn.BackgroundColor3 = enabled and rgb("accent") or rgb("panel2")
    btn.TextColor3 = enabled and rgb("bg") or rgb("muted")
end

function LegacyUI:switchTab(index)
    self.state.activeTab = index
    for i, frame in ipairs(self.tabFrames) do
        frame.Visible = i == index
    end
    for i, btn in ipairs(self.tabButtons) do
        btn.BackgroundColor3 = i == index and rgb("accent") or rgb("panel2")
        btn.TextColor3 = i == index and rgb("bg") or rgb("text")
    end
    if index == 4 then
        self:refreshRules()
    elseif index == 5 then
        self:refreshConsole()
    end
end

function LegacyUI:minimize()
    self.state.minimized = true
    self.window.Visible = false
    self.floatBtn.Visible = true
end

function LegacyUI:restoreWindow()
    self.state.minimized = false
    self.state.hidden = false
    self.window.Visible = true
    self.floatBtn.Visible = false
end

function LegacyUI:toggleHidden()
    if self.state.hidden then
        self.state.hidden = false
        if self.state.minimized then
            self.floatBtn.Visible = true
            self.window.Visible = false
        else
            self.window.Visible = true
            self.floatBtn.Visible = false
        end
    else
        self.state.hidden = true
        self.window.Visible = false
        self.floatBtn.Visible = false
    end
end

function LegacyUI:getSelected()
    if not self.state.selectedId then
        return nil
    end
    return self.store:getById(self.state.selectedId)
end

function LegacyUI:selectCall(call)
    self.state.selectedId = call.id
    self.list.setSelected(call.id)
    self.state.editorDirty = false
    self.state.updatingEditor = true
    self.widgets.editor.Text = self.serializer:snippet(call)
    self.state.updatingEditor = false
    self:refreshOrigin()
    self:refreshDiffLabels()
    self:refreshActionStates()
end

function LegacyUI:refreshActionStates()
    local call = self:getSelected()
    local canReplay = call ~= nil and call.direction ~= "IN"
    if self.widgets.replayBtn then
        self.widgets.replayBtn.Active = canReplay
        self.widgets.replayBtn.TextColor3 = canReplay and rgb("text") or rgb("muted")
    end
    if self.widgets.loopBtn then
        self.widgets.loopBtn.Active = canReplay
        self.widgets.loopBtn.TextColor3 = canReplay and rgb("text") or rgb("muted")
    end
end

function LegacyUI:copy(text, label)
    text = tostring(text or "")
    if Cap.clipboard then
        local ok, err = pcall(Cap.clipboard, text)
        if ok then
            self.console:info(label .. " copied to clipboard.")
            return
        end
        self.console:warn("Clipboard failed: " .. tostring(err))
    end
    self:showCopyFallback(text, label)
end

function LegacyUI:showCopyFallback(text, label)
    if self.copyModal then
        pcall(function()
            self.copyModal:Destroy()
        end)
    end
    local modal = new("Frame", {
        Size = UDim2.new(0, 560, 0, 340),
        Position = UDim2.new(0.5, -280, 0.5, -170),
        BackgroundColor3 = rgb("panel"),
        BorderSizePixel = 0,
        ZIndex = 20,
    }, self.gui)
    corner(modal, 8)
    stroke(modal, "accent", 1)
    padding(modal, 10)
    self.copyModal = modal
    new("TextLabel", baseLabel({
        Size = UDim2.new(1, 0, 0, 24),
        Text = label .. " - clipboard unavailable. Select all and press Ctrl+C.",
        TextSize = 13,
        TextColor3 = rgb("warn"),
        TextWrapped = true,
    }), modal)
    local box = new("TextBox", baseBox({
        Size = UDim2.new(1, 0, 1, -64),
        Position = UDim2.new(0, 0, 0, 30),
        Text = text,
        MultiLine = true,
        TextWrapped = true,
        TextYAlignment = Enum.TextYAlignment.Top,
        TextSize = 13,
    }), modal)
    corner(box, 4)
    stroke(box, "border", 1)
    local closeBtn = new("TextButton", baseButton({
        Size = UDim2.new(0, 80, 0, 26),
        Position = UDim2.new(1, -80, 1, -26),
        Text = "Close",
    }), modal)
    corner(closeBtn, 4)
    hookButton(closeBtn, function()
        modal:Destroy()
        self.copyModal = nil
    end, self.console)
    pcall(function()
        box:CaptureFocus()
        box.SelectionStart = 1
        box.CursorPosition = #text + 1
    end)
end

function LegacyUI:buildCodeTab(frame)
    local actions = new("Frame", {
        Size = UDim2.new(1, 0, 0, 30),
        BackgroundTransparency = 1,
    }, frame)
    hlist(actions, 4)

    local function actionButton(text, width, fn)
        local btn = new("TextButton", baseButton({ Size = UDim2.new(0, width, 0, 26), Text = text }), actions)
        corner(btn, 4)
        hookButton(btn, fn, self.console)
        return btn
    end

    actionButton("Copy Code", 82, function()
        self:copy(self.widgets.editor.Text, "Code")
    end)
    actionButton("Copy Path", 80, function()
        local call = self:getSelected()
        if call then
            self:copy(call.remotePath, "Remote path")
        else
            self.console:warn("No call selected.")
        end
    end)
    actionButton("Copy Args", 80, function()
        local call = self:getSelected()
        if call then
            self:copy(call.argsText, "Args table")
        else
            self.console:warn("No call selected.")
        end
    end)
    self.widgets.replayBtn = actionButton("Replay", 64, function()
        local call = self:getSelected()
        if call then
            local ok, err = self.replay:replayCall(call, 1, 0)
            if not ok then
                self.console:warn(tostring(err))
            end
        else
            self.console:warn("No call selected.")
        end
    end)
    actionButton("Ign Name", 76, function()
        self:addRuleFromSelection("ignore", "name")
    end)
    actionButton("Ign Path", 72, function()
        self:addRuleFromSelection("ignore", "path")
    end)
    actionButton("Blk Name", 76, function()
        self:addRuleFromSelection("block", "name")
    end)
    actionButton("Blk Path", 72, function()
        self:addRuleFromSelection("block", "path")
    end)

    local editor = new("TextBox", baseBox({
        Size = UDim2.new(1, 0, 1, -76),
        Position = UDim2.new(0, 0, 0, 34),
        Text = "-- Select a call to inspect its payload.",
        MultiLine = true,
        TextWrapped = true,
        TextYAlignment = Enum.TextYAlignment.Top,
        TextSize = 14,
        TextEditable = true,
    }), frame)
    corner(editor, 4)
    stroke(editor, "border", 1)
    padding(editor, 6)
    self.widgets.editor = editor
    editor:GetPropertyChangedSignal("Text"):Connect(function()
        if not self.state.updatingEditor then
            self.state.editorDirty = true
        end
    end)

    local replayRow = new("Frame", {
        Size = UDim2.new(1, 0, 0, 34),
        Position = UDim2.new(0, 0, 1, -34),
        BackgroundTransparency = 1,
    }, frame)
    hlist(replayRow, 4)
    new("TextLabel", baseLabel({ Size = UDim2.new(0, 20, 1, 0), Text = "N:", TextColor3 = rgb("muted") }), replayRow)
    self.widgets.loopCount = new("TextBox", baseBox({
        Size = UDim2.new(0, 56, 0, 26),
        Text = tostring(self.config.defaultLoopCount or Config.defaultLoopCount),
        TextXAlignment = Enum.TextXAlignment.Center,
    }), replayRow)
    corner(self.widgets.loopCount, 4)
    new("TextLabel", baseLabel({ Size = UDim2.new(0, 40, 1, 0), Text = "Delay:", TextColor3 = rgb("muted") }), replayRow)
    self.widgets.loopDelay = new("TextBox", baseBox({
        Size = UDim2.new(0, 64, 0, 26),
        Text = tostring(self.config.defaultLoopDelay or Config.defaultLoopDelay),
        TextXAlignment = Enum.TextXAlignment.Center,
    }), replayRow)
    corner(self.widgets.loopDelay, 4)

    self.widgets.loopBtn = new("TextButton", baseButton({ Size = UDim2.new(0, 64, 0, 26), Text = "Loop" }), replayRow)
    corner(self.widgets.loopBtn, 4)
    hookButton(self.widgets.loopBtn, function()
        local call = self:getSelected()
        if not call then
            self.console:warn("No call selected.")
            return
        end
        local n = tonumber(self.widgets.loopCount.Text)
        local delay = tonumber(self.widgets.loopDelay.Text)
        if not n or not delay then
            self.console:warn("Loop count and delay must be numbers.")
            return
        end
        local ok, err = self.replay:replayCall(call, n, delay)
        if not ok then
            self.console:warn(tostring(err))
        end
    end, self.console)

    local stopBtn = new("TextButton", baseButton({
        Size = UDim2.new(0, 84, 0, 26),
        Text = "STOP ALL",
        BackgroundColor3 = rgb("danger"),
        TextColor3 = rgb("bg"),
    }), replayRow)
    corner(stopBtn, 4)
    hookButton(stopBtn, function()
        self.replay:stopAll()
    end, self.console)

    local resetBtn = new("TextButton", baseButton({ Size = UDim2.new(0, 60, 0, 26), Text = "Reset" }), replayRow)
    corner(resetBtn, 4)
    hookButton(resetBtn, function()
        local call = self:getSelected()
        if call then
            self.state.updatingEditor = true
            self.widgets.editor.Text = self.serializer:snippet(call)
            self.state.updatingEditor = false
            self.state.editorDirty = false
        end
    end, self.console)

    self.widgets.armBtn = new("TextButton", baseButton({
        Size = UDim2.new(0, 90, 0, 26),
        Text = "Arm Exec",
    }), replayRow)
    corner(self.widgets.armBtn, 4)
    hookButton(self.widgets.armBtn, function()
        self.replay:setEditorArmed(not self.replay.editorArmed)
        self:refreshExecuteArm()
    end, self.console)

    self.widgets.execBtn = new("TextButton", baseButton({
        Size = UDim2.new(0, 80, 0, 26),
        Text = "Execute",
        BackgroundColor3 = rgb("accent"),
        TextColor3 = rgb("bg"),
    }), replayRow)
    corner(self.widgets.execBtn, 4)
    hookButton(self.widgets.execBtn, function()
        if not self.replay.editorArmed then
            self.console:warn("Editor execution is disarmed. Toggle 'Arm Exec' first.")
            return
        end
        self:showExecuteConfirm(self.widgets.editor.Text)
    end, self.console)
    self:refreshExecuteArm()
end

function LegacyUI:refreshExecuteArm()
    if not self.widgets.armBtn then
        return
    end
    local armed = self.replay.editorArmed
    self.widgets.armBtn.Text = armed and "ARMED" or "Arm Exec"
    self.widgets.armBtn.BackgroundColor3 = armed and rgb("danger") or rgb("panel2")
    self.widgets.armBtn.TextColor3 = armed and rgb("bg") or rgb("muted")
    if self.widgets.execBtn then
        self.widgets.execBtn.Active = armed
        self.widgets.execBtn.BackgroundColor3 = armed and rgb("accent") or rgb("panel2")
        self.widgets.execBtn.TextColor3 = armed and rgb("bg") or rgb("muted")
    end
end

function LegacyUI:showExecuteConfirm(code)
    if self.executeModal then
        pcall(function()
            self.executeModal:Destroy()
        end)
    end
    local risks = self.replay:scanPayloadRisk(code)
    local riskText = #risks > 0 and ("Sensitive APIs detected: " .. table.concat(risks, ", ")) or "No known sensitive API names detected (heuristic only)."
    local modal = new("Frame", {
        Size = UDim2.new(0, 620, 0, 420),
        Position = UDim2.new(0.5, -310, 0.5, -210),
        BackgroundColor3 = rgb("panel"),
        BorderSizePixel = 0,
        ZIndex = 30,
    }, self.gui)
    corner(modal, 8)
    stroke(modal, "danger", 1)
    padding(modal, 10)
    self.executeModal = modal

    new("TextLabel", baseLabel({
        Size = UDim2.new(1, 0, 0, 44),
        Text = "WARNING: Execute runs arbitrary Luau in the executor environment. It can modify the game, write files, or call executor APIs. Only run trusted payloads.",
        TextSize = 13,
        TextColor3 = rgb("danger"),
        TextWrapped = true,
        TextYAlignment = Enum.TextYAlignment.Top,
    }), modal)
    new("TextLabel", baseLabel({
        Size = UDim2.new(1, 0, 0, 24),
        Position = UDim2.new(0, 0, 0, 48),
        Text = riskText,
        TextSize = 12,
        TextColor3 = rgb("warn"),
        TextWrapped = true,
        TextYAlignment = Enum.TextYAlignment.Top,
    }), modal)
    local preview = new("TextBox", baseBox({
        Size = UDim2.new(1, 0, 1, -118),
        Position = UDim2.new(0, 0, 0, 76),
        Text = code,
        MultiLine = true,
        TextWrapped = true,
        TextYAlignment = Enum.TextYAlignment.Top,
        TextEditable = false,
        TextSize = 12,
    }), modal)
    corner(preview, 4)
    stroke(preview, "border", 1)

    local cancelBtn = new("TextButton", baseButton({
        Size = UDim2.new(0, 90, 0, 28),
        Position = UDim2.new(1, -190, 1, -28),
        Text = "Cancel",
    }), modal)
    corner(cancelBtn, 4)
    hookButton(cancelBtn, function()
        modal:Destroy()
        self.executeModal = nil
    end, self.console)

    local runBtn = new("TextButton", baseButton({
        Size = UDim2.new(0, 90, 0, 28),
        Position = UDim2.new(1, -90, 1, -28),
        Text = "Run once",
        BackgroundColor3 = rgb("danger"),
        TextColor3 = rgb("bg"),
    }), modal)
    corner(runBtn, 4)
    hookButton(runBtn, function()
        modal:Destroy()
        self.executeModal = nil
        self.replay:executeEditor(code)
        self:switchTab(5)
    end, self.console)
end

function LegacyUI:addRuleFromSelection(action, mode)
    local call = self:getSelected()
    if not call then
        self.console:warn("No call selected.")
        return
    end
    if action == "block" and call.direction == "IN" then
        self.console:warn("Incoming Server -> Client traffic cannot be blocked from the client.")
        return
    end
    local value = mode == "name" and call.remoteName or call.remotePath
    if self.rules:add(action, mode, value) then
        self.console:info(string.format("%s %s added: %s", action, mode, value))
        self:refreshRules()
    end
end

function LegacyUI:buildOriginTab(frame)
    local buttons = new("Frame", {
        Size = UDim2.new(1, 0, 0, 30),
        BackgroundTransparency = 1,
    }, frame)
    hlist(buttons, 4)
    local function btn(text, width, fn)
        local b = new("TextButton", baseButton({ Size = UDim2.new(0, width, 0, 26), Text = text }), buttons)
        corner(b, 4)
        hookButton(b, fn, self.console)
        return b
    end
    btn("Copy Script", 92, function()
        local call = self:getSelected()
        if call and call.origin and call.origin.scriptPath then
            self:copy(call.origin.scriptPath, "Origin script path")
        else
            self.console:warn("No origin script path captured.")
        end
    end)
    btn("Decompile", 88, function()
        self:inspectOrigin("decompile")
    end)
    btn("getsenv", 76, function()
        self:inspectOrigin("getsenv")
    end)
    btn("getupvalues", 96, function()
        self:inspectOrigin("getupvalues")
    end)
    btn("getconstants", 100, function()
        self:inspectOrigin("getconstants")
    end)

    local scroll = new("ScrollingFrame", {
        Size = UDim2.new(1, 0, 1, -34),
        Position = UDim2.new(0, 0, 0, 34),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 6,
        ScrollingDirection = Enum.ScrollingDirection.Y,
        CanvasSize = UDim2.new(0, 0, 0, 0),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
    }, frame)
    vlist(scroll, 4)
    padding(scroll, 4)

    local function infoLabel(name, height)
        local lbl = new("TextLabel", baseLabel({
            Size = UDim2.new(1, -8, 0, height or 22),
            Text = name .. ": -",
            TextSize = 13,
            TextWrapped = true,
            TextYAlignment = Enum.TextYAlignment.Top,
        }), scroll)
        return lbl
    end
    self.originLabels = {
        remote = infoLabel("Remote", 22),
        path = infoLabel("Path", 34),
        direction = infoLabel("Direction", 22),
        opcode = infoLabel("Opcode", 22),
        time = infoLabel("Time", 22),
        script = infoLabel("Origin script", 34),
        source = infoLabel("Source", 34),
    }
    new("TextLabel", baseLabel({
        Size = UDim2.new(1, -8, 0, 20),
        Text = "Traceback:",
        TextColor3 = rgb("muted"),
    }), scroll)
    self.widgets.traceback = new("TextBox", baseBox({
        Size = UDim2.new(1, -8, 0, 150),
        Text = "",
        MultiLine = true,
        TextWrapped = true,
        TextYAlignment = Enum.TextYAlignment.Top,
        TextEditable = false,
        TextSize = 12,
    }), scroll)
    corner(self.widgets.traceback, 4)
    stroke(self.widgets.traceback, "border", 1)
end

function LegacyUI:inspectOrigin(kind)
    local call = self:getSelected()
    if not call then
        self.console:warn("No call selected.")
        return
    end
    local scriptInstance = call.origin and call.origin.script or nil
    task.spawn(function()
        local ok, result
        if kind == "decompile" then
            ok, result = self.envInspector:decompile(scriptInstance)
        else
            ok, result = self.envInspector:dump(scriptInstance, kind)
        end
        if ok then
            self.console:info(kind .. " result for " .. tostring(call.origin and call.origin.scriptPath or "?") .. ":\n" .. result)
        else
            self.console:warn(tostring(result))
        end
        self:switchTab(5)
    end)
end

function LegacyUI:refreshOrigin()
    local call = self:getSelected()
    local labels = self.originLabels
    if not labels then
        return
    end
    if not call then
        for _, lbl in pairs(labels) do
            lbl.Text = "-: no call selected"
        end
        self.widgets.traceback.Text = ""
        return
    end
    labels.remote.Text = "Remote: " .. tostring(call.remoteName) .. " (" .. tostring(call.class) .. ")"
    labels.path.Text = "Path: " .. tostring(call.remotePath)
    labels.direction.Text = "Direction: " .. tostring(call.direction) .. "  Method: " .. tostring(call.method)
        .. "  Blocked: " .. tostring(call.blocked or false)
    labels.opcode.Text = "Opcode: " .. tostring(call.opcode or "")
    labels.time.Text = "Time: " .. Util.timeText(call.time) .. "  Count: x" .. tostring(call.count or 1)
    local origin = call.origin or {}
    labels.script.Text = "Origin script: " .. tostring(origin.scriptPath or origin.scriptName or "unknown")
    labels.source.Text = "Source: " .. tostring(origin.source or "?") .. ":" .. tostring(origin.line or "?")
        .. "  Function: " .. tostring(origin.functionName or "?")
    self.widgets.traceback.Text = origin.traceback or "No traceback captured."
end

function LegacyUI:buildDiffTab(frame)
    local top = new("Frame", { Size = UDim2.new(1, 0, 0, 30), BackgroundTransparency = 1 }, frame)
    hlist(top, 4)
    local function btn(text, width, fn)
        local b = new("TextButton", baseButton({ Size = UDim2.new(0, width, 0, 26), Text = text }), top)
        corner(b, 4)
        hookButton(b, fn, self.console)
        return b
    end
    btn("Set A", 64, function()
        self:setDiff("A")
    end)
    btn("Set B", 64, function()
        self:setDiff("B")
    end)
    btn("Compare", 80, function()
        self:compareDiff()
    end)
    btn("Clear", 64, function()
        self:clearDiff()
    end)
    self.widgets.diffALabel = new("TextLabel", baseLabel({
        Size = UDim2.new(0.5, -40, 1, 0),
        Text = "A: -",
        TextSize = 12,
        TextColor3 = rgb("muted"),
        TextTruncate = Enum.TextTruncate.AtEnd,
    }), top)
    self.widgets.diffBLabel = new("TextLabel", baseLabel({
        Size = UDim2.new(0.5, -40, 1, 0),
        Text = "B: -",
        TextSize = 12,
        TextColor3 = rgb("muted"),
        TextTruncate = Enum.TextTruncate.AtEnd,
    }), top)

    local boxes = new("Frame", {
        Size = UDim2.new(1, 0, 0, 160),
        Position = UDim2.new(0, 0, 0, 34),
        BackgroundTransparency = 1,
    }, frame)
    local boxA = new("TextBox", baseBox({
        Size = UDim2.new(0.5, -4, 1, 0),
        Text = "",
        MultiLine = true,
        TextWrapped = true,
        TextYAlignment = Enum.TextYAlignment.Top,
        TextEditable = false,
        TextSize = 12,
    }), boxes)
    corner(boxA, 4)
    stroke(boxA, "border", 1)
    local boxB = new("TextBox", baseBox({
        Size = UDim2.new(0.5, -4, 1, 0),
        Position = UDim2.new(0.5, 4, 0, 0),
        Text = "",
        MultiLine = true,
        TextWrapped = true,
        TextYAlignment = Enum.TextYAlignment.Top,
        TextEditable = false,
        TextSize = 12,
    }), boxes)
    corner(boxB, 4)
    stroke(boxB, "border", 1)
    self.widgets.diffABox = boxA
    self.widgets.diffBBox = boxB

    self.widgets.diffResults = new("ScrollingFrame", {
        Size = UDim2.new(1, 0, 1, -202),
        Position = UDim2.new(0, 0, 0, 200),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 6,
        ScrollingDirection = Enum.ScrollingDirection.Y,
        CanvasSize = UDim2.new(0, 0, 0, 0),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
    }, frame)
    vlist(self.widgets.diffResults, 4)
    padding(self.widgets.diffResults, 4)
end

function LegacyUI:setDiff(which)
    local call = self:getSelected()
    if not call then
        self.console:warn("No call selected.")
        return
    end
    if which == "A" then
        self.state.diffA = call.id
        self.widgets.diffABox.Text = call.argsText or "{}"
    else
        self.state.diffB = call.id
        self.widgets.diffBBox.Text = call.argsText or "{}"
    end
    self:refreshDiffLabels()
end

function LegacyUI:refreshDiffLabels()
    local a = self.state.diffA and self.store:getById(self.state.diffA) or nil
    local b = self.state.diffB and self.store:getById(self.state.diffB) or nil
    self.widgets.diffALabel.Text = a and ("A: #" .. a.id .. " " .. a.remoteName) or "A: -"
    self.widgets.diffBLabel.Text = b and ("B: #" .. b.id .. " " .. b.remoteName) or "B: -"
end

function LegacyUI:clearDiff()
    self.state.diffA = nil
    self.state.diffB = nil
    self.widgets.diffABox.Text = ""
    self.widgets.diffBBox.Text = ""
    self:refreshDiffLabels()
    for _, child in ipairs(self.widgets.diffResults:GetChildren()) do
        if child:IsA("TextLabel") then
            child:Destroy()
        end
    end
end

function LegacyUI:compareDiff()
    local a = self.state.diffA and self.store:getById(self.state.diffA) or nil
    local b = self.state.diffB and self.store:getById(self.state.diffB) or nil
    if not a or not b then
        self.console:warn("Select both Call A and Call B first.")
        return
    end
    local entries = Diff.compareArgs(a.args, b.args, self.serializer)
    for _, child in ipairs(self.widgets.diffResults:GetChildren()) do
        if child:IsA("TextLabel") then
            child:Destroy()
        end
    end
    if #entries == 0 then
        new("TextLabel", baseLabel({
            Size = UDim2.new(1, -8, 0, 24),
            Text = "No differences.",
            TextColor3 = rgb("ok"),
        }), self.widgets.diffResults)
    else
        for _, e in ipairs(entries) do
            local color = e.kind == "added" and "ok" or (e.kind == "removed" and "danger" or "warn")
            local lbl = new("TextLabel", baseLabel({
                Size = UDim2.new(1, -8, 0, 0),
                AutomaticSize = Enum.AutomaticSize.Y,
                Text = string.format("[%s] %s\nold: %s\nnew: %s", e.kind, e.path, e.oldText, e.newText),
                TextColor3 = rgb(color),
                TextWrapped = true,
                TextYAlignment = Enum.TextYAlignment.Top,
                TextSize = 12,
                BackgroundColor3 = rgb("panel2"),
                BackgroundTransparency = 0,
            }), self.widgets.diffResults)
            corner(lbl, 4)
            padding(lbl, 4)
        end
    end
    self.console:info(string.format("Diff #%d vs #%d: %d change(s).", a.id, b.id, #entries))
end

function LegacyUI:buildRulesTab(frame)
    local top = new("Frame", { Size = UDim2.new(1, 0, 0, 30), BackgroundTransparency = 1 }, frame)
    hlist(top, 4)
    self.widgets.ruleValue = new("TextBox", baseBox({
        Size = UDim2.new(0, 190, 0, 26),
        Text = "",
        PlaceholderText = "value (empty = selected call)",
        TextSize = 12,
    }), top)
    corner(self.widgets.ruleValue, 4)
    stroke(self.widgets.ruleValue, "border", 1)
    local function btn(text, width, fn)
        local b = new("TextButton", baseButton({ Size = UDim2.new(0, width, 0, 26), Text = text }), top)
        corner(b, 4)
        hookButton(b, fn, self.console)
        return b
    end
    local function addFromInput(action, mode)
        local value = self.widgets.ruleValue.Text
        if value == "" then
            local call = self:getSelected()
            if not call then
                self.console:warn("Enter a value or select a call.")
                return
            end
            value = mode == "name" and call.remoteName or call.remotePath
        end
        if self.rules:add(action, mode, value) then
            self.console:info(string.format("%s %s added: %s", action, mode, value))
            self:refreshRules()
        end
    end
    btn("Ign Name", 76, function()
        addFromInput("ignore", "name")
    end)
    btn("Ign Path", 72, function()
        addFromInput("ignore", "path")
    end)
    btn("Blk Name", 76, function()
        addFromInput("block", "name")
    end)
    btn("Blk Path", 72, function()
        addFromInput("block", "path")
    end)
    btn("Clear All", 76, function()
        self.rules:clear()
        self.console:info("All ignore/block rules cleared.")
        self:refreshRules()
    end)

    self.widgets.rulesHeader = new("TextLabel", baseLabel({
        Size = UDim2.new(1, 0, 0, 22),
        Position = UDim2.new(0, 0, 0, 34),
        Text = "Active rules (0)",
        TextColor3 = rgb("muted"),
    }), frame)
    self.widgets.rulesList = new("ScrollingFrame", {
        Size = UDim2.new(1, 0, 1, -62),
        Position = UDim2.new(0, 0, 0, 60),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 6,
        ScrollingDirection = Enum.ScrollingDirection.Y,
        CanvasSize = UDim2.new(0, 0, 0, 0),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
    }, frame)
    vlist(self.widgets.rulesList, 4)
    padding(self.widgets.rulesList, 4)
end

function LegacyUI:refreshRules()
    if not self.widgets.rulesList then
        return
    end
    for _, child in ipairs(self.widgets.rulesList:GetChildren()) do
        if child:IsA("Frame") then
            child:Destroy()
        end
    end
    local list = self.rules:list()
    self.widgets.rulesHeader.Text = "Active rules (" .. tostring(#list) .. ")"
    for _, rule in ipairs(list) do
        local row = new("Frame", {
            Size = UDim2.new(1, -8, 0, 28),
            BackgroundColor3 = rgb("panel2"),
            BorderSizePixel = 0,
        }, self.widgets.rulesList)
        corner(row, 4)
        new("TextLabel", baseLabel({
            Size = UDim2.new(1, -70, 1, 0),
            Position = UDim2.new(0, 6, 0, 0),
            Text = string.format("[%s/%s] %s", rule.action, rule.mode, rule.value),
            TextSize = 12,
            TextTruncate = Enum.TextTruncate.AtEnd,
            TextColor3 = rule.action == "block" and rgb("danger") or rgb("muted"),
        }), row)
        local removeBtn = new("TextButton", baseButton({
            Size = UDim2.new(0, 60, 0, 22),
            Position = UDim2.new(1, -64, 0, 3),
            Text = "Remove",
            TextSize = 11,
        }), row)
        corner(removeBtn, 4)
        hookButton(removeBtn, function()
            self.rules:remove(rule.action, rule.mode, rule.value)
            self.console:info(string.format("%s %s removed: %s", rule.action, rule.mode, rule.value))
            self:refreshRules()
        end, self.console)
    end
end

function LegacyUI:buildConsoleTab(frame)
    local top = new("Frame", { Size = UDim2.new(1, 0, 0, 30), BackgroundTransparency = 1 }, frame)
    hlist(top, 4)
    local function btn(text, width, fn)
        local b = new("TextButton", baseButton({ Size = UDim2.new(0, width, 0, 26), Text = text }), top)
        corner(b, 4)
        hookButton(b, fn, self.console)
        return b
    end
    btn("Copy", 64, function()
        self:copy(self.console:getText(), "Console")
    end)
    btn("Clear", 64, function()
        self.console:clear()
        self:refreshConsole()
    end)
    btn("Export", 72, function()
        local content = self.console:getText()
        local filename = "console_" .. Util.fileTime() .. ".txt"
        local ok, result = self.export:save(filename, content)
        if ok then
            self.console:info("Console exported to " .. result)
        else
            self.console:warn(tostring(result))
            self:showCopyFallback(content, "Console export")
        end
    end)
    self.widgets.consoleBox = new("TextBox", baseBox({
        Size = UDim2.new(1, 0, 1, -34),
        Position = UDim2.new(0, 0, 0, 34),
        Text = "",
        MultiLine = true,
        TextWrapped = true,
        TextYAlignment = Enum.TextYAlignment.Top,
        TextEditable = false,
        TextSize = 13,
    }), frame)
    corner(self.widgets.consoleBox, 4)
    stroke(self.widgets.consoleBox, "border", 1)
    padding(self.widgets.consoleBox, 6)
end

function LegacyUI:refreshConsole()
    if self.widgets.consoleBox and self.console.dirty then
        self.widgets.consoleBox.Text = self.console:getText()
        self.console.dirty = false
    end
end

function LegacyUI:getFilteredCalls()
    local search = Util.lower(self.state.searchText)
    local types = self.state.enabledTypes
    local out = {}
    for _, call in ipairs(self.store:getAll()) do
        local typeKey = call.direction == "IN" and "IN" or call.class
        if types[typeKey] then
            if search == "" or string.find(call.searchBlob or "", search, 1, true) then
                out[#out + 1] = call
            end
        end
    end
    return out
end

function LegacyUI:refreshList()
    if self.state.selectedId and not self.store:getById(self.state.selectedId) then
        self.state.selectedId = nil
        if self.widgets.editor then
            self.state.updatingEditor = true
            self.widgets.editor.Text = "-- Selected call was removed by the FIFO limit."
            self.state.updatingEditor = false
        end
        self:refreshOrigin()
    end
    local items = self:getFilteredCalls()
    self.list.setItems(items, self.state.selectedId, self.state.groupByOpcode)
    self.callsHeader.Text = "Calls (" .. tostring(#items) .. "/" .. tostring(self.store:count()) .. ")"
    self.store.dirty = false
    self:refreshStatus()
end

function LegacyUI:refreshStatus()
    local directCount = 0
    for _ in pairs(self.capture.directOk) do
        directCount = directCount + 1
    end
    self.statusLabel.Text = string.format("namecall=%s direct=%d/4 index=%s incoming=%s pause=%s",
        self.capture.namecallOk and "ok" or "NO",
        directCount,
        self.capture.indexOk and "ok" or "no",
        self.capture.captureIncoming and "on" or "off",
        self.capture.paused and "on" or "off")
    self.countLabel.Text = string.format("%s | logs=%d | selected=%s | hotkey=%s",
        executorName, self.store:count(), tostring(self.state.selectedId or "-"), self.state.hotkey)
end

function LegacyUI:exportSession(format)
    local calls = self:getFilteredCalls()
    local content, filename
    if format == "json" then
        content = self.export:buildJson(calls)
        filename = "session_" .. Util.fileTime() .. ".json"
    else
        content = self.export:buildText(calls)
        filename = "session_" .. Util.fileTime() .. ".txt"
    end
    local ok, result = self.export:save(filename, content)
    if ok then
        self.console:info("Session exported to " .. result .. " (" .. tostring(#calls) .. " calls).")
    else
        self.console:warn(tostring(result))
        self:showCopyFallback(content, "Session export (" .. format .. ")")
    end
end

function LegacyUI:destroy()
    for _, conn in ipairs(self.connections) do
        pcall(function()
            conn:Disconnect()
        end)
    end
    self.connections = {}
    if self.copyModal then
        pcall(function()
            self.copyModal:Destroy()
        end)
        self.copyModal = nil
    end
    if self.executeModal then
        pcall(function()
            self.executeModal:Destroy()
        end)
        self.executeModal = nil
    end
    if self.gui then
        pcall(function()
            self.gui:Destroy()
        end)
        self.gui = nil
    end
end

-- ---------------------------------------------------------------------------
-- Rayfield Gen2 UI adapter
-- ---------------------------------------------------------------------------
local RayfieldUI = {}
RayfieldUI.__index = RayfieldUI

local RF_PALETTE = {
    bg = { 18, 20, 26 },
    panel = { 24, 27, 35 },
    panel2 = { 31, 35, 45 },
    border = { 48, 54, 68 },
    text = { 232, 235, 242 },
    muted = { 146, 154, 174 },
    accent = { 32, 201, 144 },
    re = { 245, 197, 66 },
    rf = { 176, 124, 255 },
    be = { 79, 163, 255 },
    bf = { 57, 208, 216 },
    incoming = { 74, 222, 128 },
    danger = { 255, 92, 92 },
    warn = { 255, 176, 32 },
    ok = { 74, 222, 128 },
}

local function rfRgb(name)
    local c = RF_PALETTE[name] or RF_PALETTE.text
    return Color3.fromRGB(c[1], c[2], c[3])
end

local function rfNew(class, props, parent)
    local inst = Instance.new(class)
    for k, v in pairs(props or {}) do
        pcall(function()
            inst[k] = v
        end)
    end
    if parent then
        pcall(function()
            inst.Parent = parent
        end)
    end
    return inst
end

local function rfCorner(parent, radius)
    rfNew("UICorner", { CornerRadius = UDim.new(0, radius or 6) }, parent)
end

local function rfStroke(parent, colorName, thickness)
    return rfNew("UIStroke", {
        Color = rfRgb(colorName or "border"),
        Thickness = thickness or 1,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
    }, parent)
end

local function rfPadding(parent, px)
    rfNew("UIPadding", {
        PaddingTop = UDim.new(0, px),
        PaddingBottom = UDim.new(0, px),
        PaddingLeft = UDim.new(0, px),
        PaddingRight = UDim.new(0, px),
    }, parent)
end

local function rfVList(parent, gap)
    rfNew("UIListLayout", {
        FillDirection = Enum.FillDirection.Vertical,
        SortOrder = Enum.SortOrder.LayoutOrder,
        Padding = UDim.new(0, gap or 4),
    }, parent)
end

local function rfLabelProps(props)
    props = props or {}
    props.BackgroundTransparency = 1
    props.Font = Enum.Font.Code
    props.TextColor3 = props.TextColor3 or rfRgb("text")
    props.TextSize = props.TextSize or 13
    props.TextXAlignment = props.TextXAlignment or Enum.TextXAlignment.Left
    props.TextYAlignment = props.TextYAlignment or Enum.TextYAlignment.Center
    return props
end

local function rfButtonProps(props)
    props = props or {}
    props.BackgroundColor3 = props.BackgroundColor3 or rfRgb("panel2")
    props.TextColor3 = props.TextColor3 or rfRgb("text")
    props.Font = Enum.Font.Code
    props.TextSize = props.TextSize or 12
    props.BorderSizePixel = 0
    props.AutoButtonColor = false
    return props
end

local function rfBoxProps(props)
    props = props or {}
    props.BackgroundColor3 = props.BackgroundColor3 or rfRgb("bg")
    props.TextColor3 = props.TextColor3 or rfRgb("text")
    props.PlaceholderColor3 = rfRgb("muted")
    props.Font = Enum.Font.Code
    props.TextSize = props.TextSize or 13
    props.BorderSizePixel = 0
    props.ClearTextOnFocus = false
    props.TextXAlignment = Enum.TextXAlignment.Left
    return props
end

local function rfHookButton(btn, fn, console)
    btn.Activated:Connect(function()
        local ok, err = pcall(fn)
        if not ok and console then
            console:error("UI action failed: " .. tostring(err))
        end
    end)
end

-- Rayfield orders tab elements by LayoutOrder = index * 10 (Tab:_register). A raw holder
-- inserted mid-build must take the next free slot, otherwise later elements sort above it.
local function rfTabHolder(tab, height)
    local page = tab.tabPage
    if not page then
        error("Rayfield tab page unavailable")
    end
    local order = 1000
    pcall(function()
        order = (#tab.elements * 10) + 5
    end)
    return rfNew("Frame", {
        Size = UDim2.new(1, 0, 0, height),
        BackgroundTransparency = 1,
        LayoutOrder = order,
    }, page)
end

local function rfBadgeFor(call)
    if call.direction == "IN" then
        return "IN", "incoming"
    end
    if call.class == "RemoteEvent" then
        return "RE", "re"
    elseif call.class == "RemoteFunction" then
        return "RF", "rf"
    elseif call.class == "BindableEvent" then
        return "BE", "be"
    elseif call.class == "BindableFunction" then
        return "BF", "bf"
    end
    return "??", "muted"
end

local function rfLoadRayfield(console)
    if genv.USS_RAYFIELD and type(genv.USS_RAYFIELD) == "table" and type(genv.USS_RAYFIELD.CreateWindow) == "function" then
        return genv.USS_RAYFIELD
    end
    local loader = Cap.loader
    if not loader then
        return nil, "loadstring/load unavailable; cannot load Rayfield Gen2."
    end
    local sources = {}
    if type(genv.USS_RAYFIELD_URL) == "string" and genv.USS_RAYFIELD_URL ~= "" then
        sources[#sources + 1] = genv.USS_RAYFIELD_URL
    end
    sources[#sources + 1] = "https://sirius.menu/rayfield-gen2"
    sources[#sources + 1] = "https://github.com/SiriusSoftwareLtd/rayfield-gen2/releases/download/1.2.7/bundled.luau"

    local lastErr = "no source attempted"
    for _, url in ipairs(sources) do
        local okHttp, source = pcall(function()
            return game:HttpGet(url)
        end)
        if okHttp and type(source) == "string" and #source > 0 then
            local okLoad, lib = pcall(loader, source, "RayfieldGen2")
            if okLoad and type(lib) == "table" and type(lib.CreateWindow) == "function" then
                genv.USS_RAYFIELD = lib
                if console then
                    console:info("Rayfield Gen2 loaded from " .. url)
                end
                return lib
            end
            lastErr = "loadstring failed for " .. url .. ": " .. tostring(lib)
        else
            lastErr = "HttpGet failed for " .. url .. ": " .. tostring(source)
        end
    end
    return nil, lastErr
end

local function rfCreateCallList(parent, config, console, onSelect)
    local rowHeight = config.rowHeight or Config.rowHeight
    local scroll = rfNew("ScrollingFrame", {
        Size = UDim2.new(1, 0, 1, 0),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 6,
        ScrollBarImageColor3 = rfRgb("border"),
        ScrollingDirection = Enum.ScrollingDirection.Y,
        CanvasSize = UDim2.new(0, 0, 0, 0),
    }, parent)

    local items = {}
    local pool = {}
    local selectedId = nil
    local groupByOpcode = true

    local function makeRow()
        local row = rfNew("TextButton", {
            Size = UDim2.new(1, -8, 0, rowHeight - 2),
            Position = UDim2.new(0, 4, 0, 0),
            BackgroundColor3 = rfRgb("panel"),
            BorderSizePixel = 0,
            Text = "",
            AutoButtonColor = false,
        }, scroll)
        rfCorner(row, 4)
        local rowStroke = rfStroke(row, "border", 1)
        local badge = rfNew("TextLabel", {
            Size = UDim2.new(0, 34, 0, 20),
            Position = UDim2.new(0, 6, 0, 4),
            BackgroundColor3 = rfRgb("re"),
            TextColor3 = rfRgb("bg"),
            Font = Enum.Font.Code,
            TextSize = 12,
            Text = "RE",
            BorderSizePixel = 0,
        }, row)
        rfCorner(badge, 3)
        local nameLabel = rfNew("TextLabel", rfLabelProps({
            Size = UDim2.new(1, -120, 0, 18),
            Position = UDim2.new(0, 46, 0, 3),
            TextSize = 14,
            TextTruncate = Enum.TextTruncate.AtEnd,
            Text = "remote",
        }), row)
        local subLabel = rfNew("TextLabel", rfLabelProps({
            Size = UDim2.new(1, -120, 0, 14),
            Position = UDim2.new(0, 46, 0, 22),
            TextSize = 11,
            TextColor3 = rfRgb("muted"),
            TextTruncate = Enum.TextTruncate.AtEnd,
            Text = "",
        }), row)
        local countLabel = rfNew("TextLabel", rfLabelProps({
            Size = UDim2.new(0, 50, 0, 18),
            Position = UDim2.new(1, -56, 0, 4),
            TextSize = 13,
            TextColor3 = rfRgb("accent"),
            TextXAlignment = Enum.TextXAlignment.Right,
            Text = "",
        }), row)
        local timeLabel = rfNew("TextLabel", rfLabelProps({
            Size = UDim2.new(0, 50, 0, 14),
            Position = UDim2.new(1, -56, 0, 22),
            TextSize = 10,
            TextColor3 = rfRgb("muted"),
            TextXAlignment = Enum.TextXAlignment.Right,
            Text = "",
        }), row)
        row.Activated:Connect(function()
            if row._item then
                local ok, err = pcall(onSelect, row._item)
                if not ok then
                    console:error("select failed: " .. tostring(err))
                end
            end
        end)
        row._badge = badge
        row._name = nameLabel
        row._sub = subLabel
        row._count = countLabel
        row._time = timeLabel
        row._stroke = rowStroke
        return row
    end

    local function updateRow(row, item)
        row._item = item
        local badgeText, badgeColor = rfBadgeFor(item)
        row._badge.Text = badgeText
        row._badge.BackgroundColor3 = rfRgb(badgeColor)
        local displayName = item.remoteName or "?"
        if groupByOpcode and item.opcode and item.opcode ~= "" then
            displayName = displayName .. " [" .. item.opcode .. "]"
        end
        row._name.Text = displayName
        row._name.TextColor3 = item.blocked and rfRgb("danger") or rfRgb("text")
        local sub = item.method or ""
        if item.origin and item.origin.scriptName then
            sub = sub .. "  @ " .. item.origin.scriptName
        end
        if item.direction == "IN" then
            sub = "SERVER -> CLIENT  " .. sub
        end
        row._sub.Text = sub
        row._count.Text = (item.count or 1) > 1 and ("x" .. tostring(item.count)) or ""
        row._time.Text = Util.timeText(item.lastTime or item.time)
        row.BackgroundColor3 = (selectedId == item.id) and rfRgb("panel2") or rfRgb("panel")
        row._stroke.Color = (selectedId == item.id) and rfRgb("accent") or rfRgb("border")
    end

    local function render()
        local height = scroll.AbsoluteSize.Y
        if height <= 0 then
            return
        end
        local visibleCount = math.ceil(height / rowHeight) + 4
        local first = math.floor(scroll.CanvasPosition.Y / rowHeight) + 1
        if first < 1 then
            first = 1
        end
        local last = math.min(#items, first + visibleCount - 1)
        for _, row in ipairs(pool) do
            row.Visible = false
        end
        for i = first, last do
            local slot = i - first + 1
            local row = pool[slot]
            if not row then
                row = makeRow()
                pool[slot] = row
            end
            row.Position = UDim2.new(0, 4, 0, (i - 1) * rowHeight)
            row.Visible = true
            updateRow(row, items[i])
        end
    end

    scroll:GetPropertyChangedSignal("CanvasPosition"):Connect(render)
    scroll:GetPropertyChangedSignal("AbsoluteSize"):Connect(render)

    return {
        frame = scroll,
        setItems = function(newItems, newSelectedId, newGroup)
            items = newItems or {}
            selectedId = newSelectedId
            groupByOpcode = newGroup and true or false
            scroll.CanvasSize = UDim2.new(0, 0, 0, #items * rowHeight)
            render()
        end,
        setSelected = function(id)
            selectedId = id
            render()
        end,
        refresh = render,
    }
end

function RayfieldUI.new(deps)
    local self = setmetatable({
        deps = deps,
        config = deps.config,
        console = deps.console,
        store = deps.store,
        rules = deps.rules,
        capture = deps.capture,
        replay = deps.replay,
        export = deps.export,
        serializer = deps.serializer,
        envInspector = deps.envInspector,
        services = deps.services,
        connections = {},
        widgets = {},
        state = {
            selectedId = nil,
            editorDirty = false,
            updatingEditor = false,
            searchText = "",
            enabledTypes = {
                RemoteEvent = true,
                RemoteFunction = true,
                BindableEvent = true,
                BindableFunction = true,
                IN = true,
            },
            groupByOpcode = deps.config.groupByOpcode,
            diffA = nil,
            diffB = nil,
        },
    }, RayfieldUI)

    local rayfield, loadErr = rfLoadRayfield(self.console)
    if not rayfield then
        error(loadErr or "Rayfield Gen2 unavailable")
    end
    pcall(function()
        if genv.RAYFIELD_ANALYTICS == nil then
            genv.RAYFIELD_ANALYTICS = false
        end
    end)

    self.window = rayfield:CreateWindow({
        name = "Ultra Simple Spy",
        subtitle = "Advanced Remote & Execution Inspector v" .. VERSION,
        theme = "default",
        sidebarLayout = true,
        configuration = {
            autoSave = false,
            autoLoad = false,
            fileName = "UltraSimpleSpy",
        },
    })

    local okBuild, buildErr = pcall(function()
        self:build()
    end)
    if not okBuild then
        pcall(function()
            self.window:Unload()
        end)
        error(buildErr)
    end
    pcall(function()
        self.window:Show()
    end)
    return self
end

function RayfieldUI:track(conn)
    self.connections[#self.connections + 1] = conn
    return conn
end

function RayfieldUI:build()
    local window = self.window
    window:CreateSection({ name = "Inspect" })
    self.callsTab = window:CreateTab({ name = "Calls" })
    self.payloadTab = window:CreateTab({ name = "Payload" })
    self.originTab = window:CreateTab({ name = "Origin" })
    self.diffTab = window:CreateTab({ name = "Diff" })
    window:CreateSection({ name = "Control" })
    self.rulesTab = window:CreateTab({ name = "Rules" })
    self.consoleTab = window:CreateTab({ name = "Console" })
    self.settingsTab = window:CreateTab({ name = "Settings" })

    self:buildCallsTab(self.callsTab)
    self:buildPayloadTab(self.payloadTab)
    self:buildOriginTab(self.originTab)
    self:buildDiffTab(self.diffTab)
    self:buildRulesTab(self.rulesTab)
    self:buildConsoleTab(self.consoleTab)
    self:buildSettingsTab(self.settingsTab)

    self:refreshStatus()
    self:refreshList()
    self:refreshRules()
    self:refreshConsole()
    self:refreshOrigin()
    self:refreshExecuteArm()
end

function RayfieldUI:buildCallsTab(tab)
    tab:CreateSection({ name = "Filters" })
    self.widgets.searchInput = tab:CreateInput({
        name = "Search",
        placeholder = "remote / path / args / script",
        callback = function(value)
            self.state.searchText = value
            self:refreshList()
        end,
    })
    pcall(function()
        self:track(self.widgets.searchInput.input:GetPropertyChangedSignal("Text"):Connect(function()
            self.state.searchText = self.widgets.searchInput.input.Text
            self:refreshList()
        end))
    end)

    self.widgets.typeDropdown = tab:CreateDropdown({
        name = "Types",
        multiSelect = true,
        options = { "RemoteEvent", "RemoteFunction", "BindableEvent", "BindableFunction", "Incoming" },
        value = { "RemoteEvent", "RemoteFunction", "BindableEvent", "BindableFunction", "Incoming" },
        callback = function(value)
            local selected = {}
            if type(value) == "table" then
                for _, v in ipairs(value) do
                    selected[v] = true
                end
            elseif type(value) == "string" then
                selected[value] = true
            end
            self.state.enabledTypes = {
                RemoteEvent = selected.RemoteEvent or false,
                RemoteFunction = selected.RemoteFunction or false,
                BindableEvent = selected.BindableEvent or false,
                BindableFunction = selected.BindableFunction or false,
                IN = selected.Incoming or false,
            }
            self:refreshList()
        end,
    })

    self.widgets.incomingToggle = tab:CreateToggle({
        name = "Incoming capture",
        value = self.capture.captureIncoming,
        callback = function(value)
            self.capture:setIncoming(value)
        end,
    })
    self.widgets.antiSpamToggle = tab:CreateToggle({
        name = "Anti-spam",
        value = self.store.antiSpam,
        callback = function(value)
            self.store.antiSpam = value
        end,
    })
    self.widgets.groupToggle = tab:CreateToggle({
        name = "Group by opcode",
        value = self.state.groupByOpcode,
        callback = function(value)
            self.state.groupByOpcode = value
            self:refreshList()
        end,
    })
    self.widgets.pauseToggle = tab:CreateToggle({
        name = "Pause capture",
        value = self.capture.paused,
        callback = function(value)
            self.capture.paused = value
            self.console:info(value and "Capture paused." or "Capture resumed.")
        end,
    })

    tab:CreateSection({ name = "Actions" })
    local row = tab:CreateGroup({ direction = "row" })
    row:CreateButton({
        name = "Clear",
        callback = function()
            self.store:clear()
            self.state.selectedId = nil
            self:refreshList()
            self:refreshOrigin()
            self.console:info("Call history cleared.")
        end,
    })
    row:CreateButton({
        name = "TXT",
        callback = function()
            self:exportSession("txt")
        end,
    })
    row:CreateButton({
        name = "JSON",
        callback = function()
            self:exportSession("json")
        end,
    })
    row:CreateButton({
        name = "STOP ALL",
        callback = function()
            self.replay:stopAll()
        end,
    })

    self.widgets.callsStat = tab:CreateStat({ name = "Captured", value = 0 })
    self.widgets.statusText = tab:CreateText({ name = "Hook status", text = "initializing..." })

    tab:CreateSection({ name = "Call list" })
    local listHolder = rfTabHolder(tab, 340)
    self.list = rfCreateCallList(listHolder, self.config, self.console, function(call)
        self:selectCall(call)
    end)
end

function RayfieldUI:buildPayloadTab(tab)
    tab:CreateSection({ name = "Quick actions" })
    local row = tab:CreateGroup({ direction = "row" })
    row:CreateButton({
        name = "Copy Code",
        callback = function()
            self:copy(self.widgets.editor.Text, "Code")
        end,
    })
    row:CreateButton({
        name = "Copy Path",
        callback = function()
            local call = self:getSelected()
            if call then
                self:copy(call.remotePath, "Remote path")
            else
                self.console:warn("No call selected.")
            end
        end,
    })
    row:CreateButton({
        name = "Copy Args",
        callback = function()
            local call = self:getSelected()
            if call then
                self:copy(call.argsText, "Args table")
            else
                self.console:warn("No call selected.")
            end
        end,
    })
    row:CreateButton({
        name = "Replay",
        callback = function()
            local call = self:getSelected()
            if call then
                local ok, err = self.replay:replayCall(call, 1, 0)
                if not ok then
                    self.console:warn(tostring(err))
                end
            else
                self.console:warn("No call selected.")
            end
        end,
    })
    row:CreateButton({
        name = "Ign Name",
        callback = function()
            self:addRuleFromSelection("ignore", "name")
        end,
    })
    row:CreateButton({
        name = "Ign Path",
        callback = function()
            self:addRuleFromSelection("ignore", "path")
        end,
    })
    row:CreateButton({
        name = "Blk Name",
        callback = function()
            self:addRuleFromSelection("block", "name")
        end,
    })
    row:CreateButton({
        name = "Blk Path",
        callback = function()
            self:addRuleFromSelection("block", "path")
        end,
    })

    tab:CreateSection({ name = "Payload editor" })
    local editorHolder = rfTabHolder(tab, 260)
    self.widgets.editor = rfNew("TextBox", rfBoxProps({
        Size = UDim2.new(1, 0, 1, 0),
        Text = "-- Select a call to inspect its payload.",
        MultiLine = true,
        TextWrapped = true,
        TextYAlignment = Enum.TextYAlignment.Top,
        TextSize = 14,
        TextEditable = true,
    }), editorHolder)
    rfCorner(self.widgets.editor, 6)
    rfStroke(self.widgets.editor, "border", 1)
    rfPadding(self.widgets.editor, 6)
    self:track(self.widgets.editor:GetPropertyChangedSignal("Text"):Connect(function()
        if not self.state.updatingEditor then
            self.state.editorDirty = true
        end
    end))

    tab:CreateSection({ name = "Replay" })
    self.widgets.loopCountInput = tab:CreateInput({
        name = "Loop count",
        numeric = true,
        value = tostring(self.config.defaultLoopCount or Config.defaultLoopCount),
        placeholder = "1-100",
    })
    self.widgets.loopDelayInput = tab:CreateInput({
        name = "Loop delay (s)",
        numeric = true,
        value = tostring(self.config.defaultLoopDelay or Config.defaultLoopDelay),
        placeholder = "0.05-60",
    })
    local replayRow = tab:CreateGroup({ direction = "row" })
    replayRow:CreateButton({
        name = "Loop",
        callback = function()
            local call = self:getSelected()
            if not call then
                self.console:warn("No call selected.")
                return
            end
            local n = tonumber(self.widgets.loopCountInput.value)
            local delay = tonumber(self.widgets.loopDelayInput.value)
            if not n or not delay then
                self.console:warn("Loop count and delay must be numbers.")
                return
            end
            local ok, err = self.replay:replayCall(call, n, delay)
            if not ok then
                self.console:warn(tostring(err))
            end
        end,
    })
    replayRow:CreateButton({
        name = "STOP ALL",
        callback = function()
            self.replay:stopAll()
        end,
    })
    replayRow:CreateButton({
        name = "Reset",
        callback = function()
            local call = self:getSelected()
            if call then
                self.state.updatingEditor = true
                self.widgets.editor.Text = self.serializer:snippet(call)
                self.state.updatingEditor = false
                self.state.editorDirty = false
            end
        end,
    })

    self.widgets.armToggle = tab:CreateToggle({
        name = "Arm Exec",
        value = false,
        callback = function(value)
            self.replay:setEditorArmed(value)
            self:refreshExecuteArm()
        end,
    })
    self.widgets.execButton = tab:CreateButton({
        name = "Execute",
        callback = function()
            if not self.replay.editorArmed then
                self.console:warn("Editor execution is disarmed. Toggle 'Arm Exec' first.")
                return
            end
            self:showExecuteConfirm(self.widgets.editor.Text)
        end,
    })
end

function RayfieldUI:buildOriginTab(tab)
    tab:CreateSection({ name = "Remote" })
    self.widgets.originRemote = tab:CreateText({ name = "Remote", text = "-" })
    self.widgets.originPath = tab:CreateText({ name = "Path", text = "-" })
    self.widgets.originDirection = tab:CreateText({ name = "Direction", text = "-" })
    self.widgets.originOpcode = tab:CreateText({ name = "Opcode", text = "-" })
    self.widgets.originTime = tab:CreateText({ name = "Time", text = "-" })
    tab:CreateSection({ name = "Caller" })
    self.widgets.originScript = tab:CreateText({ name = "Origin script", text = "-" })
    self.widgets.originSource = tab:CreateText({ name = "Source", text = "-" })
    self.widgets.tracebackConsole = tab:CreateConsole({
        name = "Traceback",
        text = "",
        height = 150,
        follow = false,
        maxLines = 300,
    })
    tab:CreateSection({ name = "Inspect" })
    local row = tab:CreateGroup({ direction = "row" })
    row:CreateButton({
        name = "Copy Script",
        callback = function()
            local call = self:getSelected()
            if call and call.origin and call.origin.scriptPath then
                self:copy(call.origin.scriptPath, "Origin script path")
            else
                self.console:warn("No origin script path captured.")
            end
        end,
    })
    row:CreateButton({
        name = "Decompile",
        callback = function()
            self:inspectOrigin("decompile")
        end,
    })
    row:CreateButton({
        name = "getsenv",
        callback = function()
            self:inspectOrigin("getsenv")
        end,
    })
    row:CreateButton({
        name = "getupvalues",
        callback = function()
            self:inspectOrigin("getupvalues")
        end,
    })
    row:CreateButton({
        name = "getconstants",
        callback = function()
            self:inspectOrigin("getconstants")
        end,
    })
end

function RayfieldUI:buildDiffTab(tab)
    tab:CreateSection({ name = "Compare" })
    local row = tab:CreateGroup({ direction = "row" })
    row:CreateButton({
        name = "Set A",
        callback = function()
            self:setDiff("A")
        end,
    })
    row:CreateButton({
        name = "Set B",
        callback = function()
            self:setDiff("B")
        end,
    })
    row:CreateButton({
        name = "Compare",
        callback = function()
            self:compareDiff()
        end,
    })
    row:CreateButton({
        name = "Clear",
        callback = function()
            self:clearDiff()
        end,
    })
    self.widgets.diffAText = tab:CreateText({ name = "Call A", text = "-" })
    self.widgets.diffBText = tab:CreateText({ name = "Call B", text = "-" })
    self.widgets.diffAConsole = tab:CreateConsole({ name = "Args A", text = "", height = 150, follow = false, maxLines = 600 })
    self.widgets.diffBConsole = tab:CreateConsole({ name = "Args B", text = "", height = 150, follow = false, maxLines = 600 })
    tab:CreateSection({ name = "Changes" })
    local holder = rfTabHolder(tab, 240)
    self.widgets.diffResults = rfNew("ScrollingFrame", {
        Size = UDim2.new(1, 0, 1, 0),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 6,
        ScrollingDirection = Enum.ScrollingDirection.Y,
        CanvasSize = UDim2.new(0, 0, 0, 0),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
    }, holder)
    rfVList(self.widgets.diffResults, 4)
    rfPadding(self.widgets.diffResults, 4)
end

function RayfieldUI:buildRulesTab(tab)
    tab:CreateSection({ name = "Add rule" })
    self.widgets.ruleValueInput = tab:CreateInput({
        name = "Value",
        placeholder = "empty = selected call",
    })
    local row = tab:CreateGroup({ direction = "row" })
    local function addFromInput(action, mode)
        local value = self.widgets.ruleValueInput.value
        if value == "" then
            local call = self:getSelected()
            if not call then
                self.console:warn("Enter a value or select a call.")
                return
            end
            value = mode == "name" and call.remoteName or call.remotePath
        end
        if self.rules:add(action, mode, value) then
            self.console:info(string.format("%s %s added: %s", action, mode, value))
            self:refreshRules()
        end
    end
    row:CreateButton({ name = "Ign Name", callback = function() addFromInput("ignore", "name") end })
    row:CreateButton({ name = "Ign Path", callback = function() addFromInput("ignore", "path") end })
    row:CreateButton({ name = "Blk Name", callback = function() addFromInput("block", "name") end })
    row:CreateButton({ name = "Blk Path", callback = function() addFromInput("block", "path") end })
    row:CreateButton({
        name = "Clear All",
        callback = function()
            self.rules:clear()
            self.console:info("All ignore/block rules cleared.")
            self:refreshRules()
        end,
    })
    tab:CreateSection({ name = "Active rules" })
    self.widgets.rulesHeader = tab:CreateText({ name = "Active rules", text = "0" })
    local holder = rfTabHolder(tab, 280)
    self.widgets.rulesList = rfNew("ScrollingFrame", {
        Size = UDim2.new(1, 0, 1, 0),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 6,
        ScrollingDirection = Enum.ScrollingDirection.Y,
        CanvasSize = UDim2.new(0, 0, 0, 0),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
    }, holder)
    rfVList(self.widgets.rulesList, 4)
    rfPadding(self.widgets.rulesList, 4)
end

function RayfieldUI:buildConsoleTab(tab)
    tab:CreateSection({ name = "Output" })
    local row = tab:CreateGroup({ direction = "row" })
    row:CreateButton({
        name = "Copy",
        callback = function()
            self:copy(self.console:getText(), "Console")
        end,
    })
    row:CreateButton({
        name = "Clear",
        callback = function()
            self.console:clear()
            self:refreshConsole()
        end,
    })
    row:CreateButton({
        name = "Export",
        callback = function()
            local content = self.console:getText()
            local filename = "console_" .. Util.fileTime() .. ".txt"
            local ok, result = self.export:save(filename, content)
            if ok then
                self.console:info("Console exported to " .. result)
            else
                self.console:warn(tostring(result))
                self:copyFallback(content, "Console export")
            end
        end,
    })
    self.widgets.consoleElement = tab:CreateConsole({
        name = "Console",
        text = "",
        height = 340,
        follow = true,
        maxLines = self.config.maxConsoleLines or Config.maxConsoleLines,
    })
end

function RayfieldUI:buildSettingsTab(tab)
    tab:CreateSection({ name = "Interface" })
    self.widgets.themeDropdown = tab:CreateDropdown({
        name = "Theme",
        options = { "default", "cobalt", "amethyst", "ember", "frost", "rose" },
        value = "default",
        callback = function(value)
            pcall(function()
                self.window:ChangeTheme(value)
            end)
        end,
    })
    tab:CreateText({
        name = "Menu keybind",
        text = "Use the Rayfield Settings gear (top-right) to change the menu toggle key. Close/minimise actions are built into the Rayfield title bar.",
    })
    tab:CreateSection({ name = "Session" })
    local row = tab:CreateGroup({ direction = "row" })
    row:CreateButton({
        name = "Uninject",
        callback = function()
            self.window:Popup({
                title = "Uninject Ultra Simple Spy?",
                content = "This restores hooks, disconnects listeners, stops loops and destroys the UI.",
                options = {
                    { text = "Cancel" },
                    {
                        text = "Uninject",
                        style = "danger",
                        callback = function()
                            self.deps.restore()
                        end,
                    },
                },
            })
        end,
    })
    row:CreateButton({
        name = "Copy loader",
        callback = function()
            self:copy('loadstring(game:HttpGet("https://raw.githubusercontent.com/maneulgonzalez1012-cyber/vvv/arena/3d7e97d8-vvv/roblox/ultra_simple_spy.lua"))()', "Loader")
        end,
    })
    self.widgets.clipboardConsole = tab:CreateConsole({
        name = "Clipboard fallback",
        text = "",
        height = 180,
        follow = false,
        maxLines = 3000,
    })
    tab:CreateText({
        name = "About",
        text = "Ultra Simple Spy v" .. VERSION .. " | Rayfield Gen2 | executor: " .. executorName,
    })
end

function RayfieldUI:getSelected()
    if not self.state.selectedId then
        return nil
    end
    return self.store:getById(self.state.selectedId)
end

function RayfieldUI:selectCall(call)
    self.state.selectedId = call.id
    self.list.setSelected(call.id)
    self.state.editorDirty = false
    self.state.updatingEditor = true
    self.widgets.editor.Text = self.serializer:snippet(call)
    self.state.updatingEditor = false
    self:refreshOrigin()
    self:refreshDiffLabels()
    self:refreshExecuteArm()
    pcall(function()
        self.window:Navigate(self.payloadTab)
    end)
end

function RayfieldUI:refreshExecuteArm()
    if not self.widgets.execButton then
        return
    end
    local armed = self.replay.editorArmed
    pcall(function()
        if armed then
            self.widgets.execButton:Unlock()
        else
            self.widgets.execButton:Lock("Arm Exec first")
        end
    end)
end

function RayfieldUI:copy(text, label)
    text = tostring(text or "")
    if Cap.clipboard then
        local ok, err = pcall(Cap.clipboard, text)
        if ok then
            self.console:info(label .. " copied to clipboard.")
            pcall(function()
                self.window:Toast({ title = label .. " copied", duration = 2 })
            end)
            return
        end
        self.console:warn("Clipboard failed: " .. tostring(err))
    end
    self:copyFallback(text, label)
end

function RayfieldUI:copyFallback(text, label)
    if self.widgets.clipboardConsole then
        self.widgets.clipboardConsole:Set(text)
    end
    pcall(function()
        self.window:Navigate(self.settingsTab)
        self.window:Notify({
            title = "Clipboard unavailable",
            content = label .. " placed in Settings > Clipboard fallback. Select and copy manually.",
            duration = 5,
        })
    end)
end

function RayfieldUI:showExecuteConfirm(code)
    local risks = self.replay:scanPayloadRisk(code)
    local riskText = #risks > 0 and ("Sensitive APIs detected: " .. table.concat(risks, ", ")) or "No known sensitive API names detected (heuristic only)."
    local preview = code
    if #preview > 1200 then
        preview = preview:sub(1, 1200) .. "\n-- [preview truncated]"
    end
    pcall(function()
        self.window:Popup({
            title = "Execute payload?",
            content = "WARNING: Execute runs arbitrary Luau in the executor environment. Only run trusted payloads.\n\n" .. riskText .. "\n\n" .. preview,
            options = {
                { text = "Cancel" },
                {
                    text = "Run once",
                    style = "danger",
                    callback = function()
                        self.replay:executeEditor(code)
                        pcall(function()
                            self.window:Navigate(self.consoleTab)
                        end)
                    end,
                },
            },
        })
    end)
end

function RayfieldUI:addRuleFromSelection(action, mode)
    local call = self:getSelected()
    if not call then
        self.console:warn("No call selected.")
        return
    end
    if action == "block" and call.direction == "IN" then
        self.console:warn("Incoming Server -> Client traffic cannot be blocked from the client.")
        return
    end
    local value = mode == "name" and call.remoteName or call.remotePath
    if self.rules:add(action, mode, value) then
        self.console:info(string.format("%s %s added: %s", action, mode, value))
        self:refreshRules()
    end
end

function RayfieldUI:inspectOrigin(kind)
    local call = self:getSelected()
    if not call then
        self.console:warn("No call selected.")
        return
    end
    local scriptInstance = call.origin and call.origin.script or nil
    task.spawn(function()
        local ok, result
        if kind == "decompile" then
            ok, result = self.envInspector:decompile(scriptInstance)
        else
            ok, result = self.envInspector:dump(scriptInstance, kind)
        end
        if ok then
            self.console:info(kind .. " result for " .. tostring(call.origin and call.origin.scriptPath or "?") .. ":\n" .. result)
        else
            self.console:warn(tostring(result))
        end
        pcall(function()
            self.window:Navigate(self.consoleTab)
        end)
    end)
end

function RayfieldUI:refreshOrigin()
    local call = self:getSelected()
    local w = self.widgets
    if not w.originRemote then
        return
    end
    if not call then
        w.originRemote:Set("no call selected")
        w.originPath:Set("-")
        w.originDirection:Set("-")
        w.originOpcode:Set("-")
        w.originTime:Set("-")
        w.originScript:Set("-")
        w.originSource:Set("-")
        w.tracebackConsole:Set("")
        return
    end
    w.originRemote:Set(tostring(call.remoteName) .. " (" .. tostring(call.class) .. ")")
    w.originPath:Set(tostring(call.remotePath))
    w.originDirection:Set(tostring(call.direction) .. "  Method: " .. tostring(call.method) .. "  Blocked: " .. tostring(call.blocked or false))
    w.originOpcode:Set(tostring(call.opcode or ""))
    w.originTime:Set(Util.timeText(call.time) .. "  Count: x" .. tostring(call.count or 1))
    local origin = call.origin or {}
    w.originScript:Set(tostring(origin.scriptPath or origin.scriptName or "unknown"))
    w.originSource:Set(tostring(origin.source or "?") .. ":" .. tostring(origin.line or "?") .. "  Function: " .. tostring(origin.functionName or "?"))
    w.tracebackConsole:Set(origin.traceback or "No traceback captured.")
end

function RayfieldUI:setDiff(which)
    local call = self:getSelected()
    if not call then
        self.console:warn("No call selected.")
        return
    end
    if which == "A" then
        self.state.diffA = call.id
        self.widgets.diffAConsole:Set(call.argsText or "{}")
    else
        self.state.diffB = call.id
        self.widgets.diffBConsole:Set(call.argsText or "{}")
    end
    self:refreshDiffLabels()
end

function RayfieldUI:refreshDiffLabels()
    local a = self.state.diffA and self.store:getById(self.state.diffA) or nil
    local b = self.state.diffB and self.store:getById(self.state.diffB) or nil
    self.widgets.diffAText:Set(a and ("#" .. a.id .. " " .. a.remoteName) or "-")
    self.widgets.diffBText:Set(b and ("#" .. b.id .. " " .. b.remoteName) or "-")
end

function RayfieldUI:clearDiff()
    self.state.diffA = nil
    self.state.diffB = nil
    self.widgets.diffAConsole:Set("")
    self.widgets.diffBConsole:Set("")
    self:refreshDiffLabels()
    for _, child in ipairs(self.widgets.diffResults:GetChildren()) do
        if child:IsA("TextLabel") then
            child:Destroy()
        end
    end
end

function RayfieldUI:compareDiff()
    local a = self.state.diffA and self.store:getById(self.state.diffA) or nil
    local b = self.state.diffB and self.store:getById(self.state.diffB) or nil
    if not a or not b then
        self.console:warn("Select both Call A and Call B first.")
        return
    end
    local entries = Diff.compareArgs(a.args, b.args, self.serializer)
    for _, child in ipairs(self.widgets.diffResults:GetChildren()) do
        if child:IsA("TextLabel") then
            child:Destroy()
        end
    end
    if #entries == 0 then
        rfNew("TextLabel", rfLabelProps({
            Size = UDim2.new(1, -8, 0, 24),
            Text = "No differences.",
            TextColor3 = rfRgb("ok"),
        }), self.widgets.diffResults)
    else
        for _, e in ipairs(entries) do
            local color = e.kind == "added" and "ok" or (e.kind == "removed" and "danger" or "warn")
            local lbl = rfNew("TextLabel", rfLabelProps({
                Size = UDim2.new(1, -8, 0, 0),
                AutomaticSize = Enum.AutomaticSize.Y,
                Text = string.format("[%s] %s\nold: %s\nnew: %s", e.kind, e.path, e.oldText, e.newText),
                TextColor3 = rfRgb(color),
                TextWrapped = true,
                TextYAlignment = Enum.TextYAlignment.Top,
                TextSize = 12,
                BackgroundColor3 = rfRgb("panel2"),
                BackgroundTransparency = 0,
            }), self.widgets.diffResults)
            rfCorner(lbl, 4)
            rfPadding(lbl, 4)
        end
    end
    self.console:info(string.format("Diff #%d vs #%d: %d change(s).", a.id, b.id, #entries))
end

function RayfieldUI:refreshRules()
    if not self.widgets.rulesList then
        return
    end
    for _, child in ipairs(self.widgets.rulesList:GetChildren()) do
        if child:IsA("Frame") then
            child:Destroy()
        end
    end
    local list = self.rules:list()
    self.widgets.rulesHeader:Set(tostring(#list) .. " active rule(s)")
    for _, rule in ipairs(list) do
        local row = rfNew("Frame", {
            Size = UDim2.new(1, -8, 0, 30),
            BackgroundColor3 = rfRgb("panel2"),
            BorderSizePixel = 0,
        }, self.widgets.rulesList)
        rfCorner(row, 4)
        rfNew("TextLabel", rfLabelProps({
            Size = UDim2.new(1, -76, 1, 0),
            Position = UDim2.new(0, 6, 0, 0),
            Text = string.format("[%s/%s] %s", rule.action, rule.mode, rule.value),
            TextSize = 12,
            TextTruncate = Enum.TextTruncate.AtEnd,
            TextColor3 = rule.action == "block" and rfRgb("danger") or rfRgb("muted"),
        }), row)
        local removeBtn = rfNew("TextButton", rfButtonProps({
            Size = UDim2.new(0, 64, 0, 24),
            Position = UDim2.new(1, -68, 0, 3),
            Text = "Remove",
            TextSize = 11,
        }), row)
        rfCorner(removeBtn, 4)
        rfHookButton(removeBtn, function()
            self.rules:remove(rule.action, rule.mode, rule.value)
            self.console:info(string.format("%s %s removed: %s", rule.action, rule.mode, rule.value))
            self:refreshRules()
        end, self.console)
    end
end

function RayfieldUI:refreshConsole()
    local element = self.widgets.consoleElement
    if not element or not self.console.dirty then
        return
    end
    -- Append only the new tail when possible (O(new)); full rewrite after clear/trim jumps.
    local lines = self.console.lines
    local seq = self.console.seq or 0
    local last = self.consoleSeq or 0
    local delta = seq - last
    if delta > 0 and delta <= #lines then
        element:Append(table.concat(lines, "\n", #lines - delta + 1, #lines))
    else
        element:Set(self.console:getText())
    end
    self.consoleSeq = seq
    self.console.dirty = false
end

function RayfieldUI:getFilteredCalls()
    local search = Util.lower(self.state.searchText)
    local types = self.state.enabledTypes
    local out = {}
    for _, call in ipairs(self.store:getAll()) do
        local typeKey = call.direction == "IN" and "IN" or call.class
        if types[typeKey] then
            if search == "" or string.find(call.searchBlob or "", search, 1, true) then
                out[#out + 1] = call
            end
        end
    end
    return out
end

function RayfieldUI:refreshList()
    if self.state.selectedId and not self.store:getById(self.state.selectedId) then
        self.state.selectedId = nil
        if self.widgets.editor then
            self.state.updatingEditor = true
            self.widgets.editor.Text = "-- Selected call was removed by the FIFO limit."
            self.state.updatingEditor = false
        end
        self:refreshOrigin()
    end
    local items = self:getFilteredCalls()
    self.list.setItems(items, self.state.selectedId, self.state.groupByOpcode)
    if self.widgets.callsStat then
        self.widgets.callsStat:Set(#items)
    end
    self.store.dirty = false
    self:refreshStatus()
end

function RayfieldUI:refreshStatus()
    if not self.widgets.statusText then
        return
    end
    local directCount = 0
    for _ in pairs(self.capture.directOk) do
        directCount = directCount + 1
    end
    self.widgets.statusText:Set(string.format("namecall=%s direct=%d/4 index=%s newindex=%s incoming=%s pause=%s | logs=%d | selected=%s",
        self.capture.namecallOk and "ok" or "NO",
        directCount,
        self.capture.indexOk and "ok" or "no",
        self.capture.newIndexOk and "ok" or "no",
        self.capture.captureIncoming and "on" or "off",
        self.capture.paused and "on" or "off",
        self.store:count(),
        tostring(self.state.selectedId or "-")))
end

function RayfieldUI:exportSession(format)
    local calls = self:getFilteredCalls()
    local content, filename
    if format == "json" then
        content = self.export:buildJson(calls)
        filename = "session_" .. Util.fileTime() .. ".json"
    else
        content = self.export:buildText(calls)
        filename = "session_" .. Util.fileTime() .. ".txt"
    end
    local ok, result = self.export:save(filename, content)
    if ok then
        self.console:info("Session exported to " .. result .. " (" .. tostring(#calls) .. " calls).")
        pcall(function()
            self.window:Toast({ title = "Session exported", subtitle = result, duration = 3 })
        end)
    else
        self.console:warn(tostring(result))
        self:copyFallback(content, "Session export (" .. format .. ")")
    end
end

function RayfieldUI:destroy()
    for _, conn in ipairs(self.connections) do
        pcall(function()
            conn:Disconnect()
        end)
    end
    self.connections = {}
    if self.window then
        pcall(function()
            self.window:Unload()
        end)
        self.window = nil
    end
end

-- ---------------------------------------------------------------------------
-- UI facade: Rayfield Gen2 first, built-in dark UI as fallback
-- ---------------------------------------------------------------------------
local UI = {}

function UI.new(deps)
    local ok, result = pcall(function()
        return RayfieldUI.new(deps)
    end)
    if ok and result then
        return result
    end
    deps.console:warn("Rayfield Gen2 unavailable (" .. tostring(result) .. "); falling back to built-in UI.")
    return LegacyUI.new(deps)
end

-- ---------------------------------------------------------------------------
-- Controller / public API
-- ---------------------------------------------------------------------------
Spy.VERSION = VERSION
Spy.Modules = {
    Config = Config,
    Cap = Cap,
    Util = Util,
    Serializer = Serializer,
    Json = Json,
    JsonSafe = JsonSafe,
    Diff = Diff,
    Rules = Rules,
    Store = Store,
    Guards = Guards,
    Console = Console,
    Capture = Capture,
    EnvInspector = EnvInspector,
    Replay = Replay,
    Export = Export,
    UI = UI,
}

function Spy.Start()
    if Spy._running then
        Spy.Restore()
    end

    local state = {}
    Spy._state = state

    local Players = game:GetService("Players")
    local RunService = game:GetService("RunService")
    local UserInputService = game:GetService("UserInputService")
    local localPlayer = Players.LocalPlayer
    if not localPlayer then
        localPlayer = Players:GetPropertyChangedSignal("LocalPlayer"):Wait()
    end

    state.console = Console.new(Config)
    state.serializer = Serializer.new(Config)
    state.store = Store.new(Config)
    state.rules = Rules.new()
    state.capture = Capture.new({
        config = Config,
        serializer = state.serializer,
        store = state.store,
        rules = state.rules,
        console = state.console,
    })
    state.envInspector = EnvInspector.new({
        serializer = state.serializer,
        console = state.console,
    })
    state.replay = Replay.new({
        config = Config,
        serializer = state.serializer,
        console = state.console,
    })
    state.export = Export.new({
        config = Config,
        serializer = state.serializer,
        console = state.console,
    })

    local deps = {
        config = Config,
        console = state.console,
        store = state.store,
        rules = state.rules,
        capture = state.capture,
        replay = state.replay,
        export = state.export,
        serializer = state.serializer,
        envInspector = state.envInspector,
        services = {
            Players = Players,
            RunService = RunService,
            UserInputService = UserInputService,
            LocalPlayer = localPlayer,
        },
        restore = function()
            Spy.Restore()
        end,
    }
    state.ui = UI.new(deps)
    deps.ui = state.ui

    local accum = 0
    state.heartbeatConn = RunService.Heartbeat:Connect(function(dt)
        accum = accum + dt
        if accum >= Config.refreshInterval then
            accum = 0
            local ok, err = pcall(function()
                if state.store.dirty then
                    state.ui:refreshList()
                end
                if state.console.dirty then
                    state.ui:refreshConsole()
                end
                if state.ui.state.selectedId then
                    state.ui:refreshOrigin()
                end
            end)
            if not ok then
                state.console:error("refresh: " .. tostring(err))
            end
        end
    end)

    state.capture:install()

    if not Cap.hookmetamethod and not Cap.getrawmetatable then
        state.console:error("No metamethod hook API available; capture is severely limited.")
    end
    if not Cap.getnamecallmethod then
        state.console:warn("getnamecallmethod missing; namecall method detection unavailable.")
    end
    if not Cap.hookfunction then
        state.console:warn("hookfunction missing; direct calls rely on __index fallback if possible.")
    end
    if not Cap.loader then
        state.console:warn("loadstring/load missing; edited payload execution is disabled.")
    end
    if not Cap.clipboard then
        state.console:warn("Clipboard API missing; copy actions open a manual copy box.")
    end
    if not Cap.writefile then
        state.console:warn("writefile missing; exports open a manual copy box.")
    end
    if not Cap.decompile then
        state.console:info("decompile unavailable; origin decompilation will report cleanly.")
    end
    if not Cap.getsenv and not Cap.getupvalues and not Cap.getconstants then
        state.console:info("Script environment APIs unavailable; memory inspection will report cleanly.")
    end

    state.console:info("Ultra Simple Spy v" .. VERSION .. " started on " .. executorName .. ".")
    state.ui:refreshList()
    state.ui:refreshRules()
    state.ui:refreshConsole()

    Spy._running = true
    genv.UltraSimpleSpy = Spy
    return true
end

function Spy.Restore()
    local state = Spy._state
    if not state then
        Spy._running = false
        if genv.UltraSimpleSpy == Spy then
            genv.UltraSimpleSpy = nil
        end
        return
    end
    if state.replay then
        pcall(function()
            state.replay:stopAll()
        end)
    end
    if state.capture then
        pcall(function()
            state.capture:restore()
        end)
    end
    if state.heartbeatConn then
        pcall(function()
            state.heartbeatConn:Disconnect()
        end)
        state.heartbeatConn = nil
    end
    if state.ui then
        pcall(function()
            state.ui:destroy()
        end)
        state.ui = nil
    end
    Spy._state = nil
    Spy._running = false
    if genv.UltraSimpleSpy == Spy then
        genv.UltraSimpleSpy = nil
    end
end

-- ---------------------------------------------------------------------------
-- Auto-start (guarded for tests / manual loading)
-- ---------------------------------------------------------------------------
if genv.UltraSimpleSpy and genv.UltraSimpleSpy ~= Spy and type(genv.UltraSimpleSpy.Restore) == "function" then
    pcall(genv.UltraSimpleSpy.Restore)
end

if not genv.USS_NO_AUTO_START then
    local ok, err = pcall(Spy.Start)
    if not ok then
        pcall(Spy.Restore)
        local message = "Ultra Simple Spy failed to start: " .. tostring(err)
        if type(warn) == "function" then
            warn(message)
        else
            print(message)
        end
    end
end

return Spy
