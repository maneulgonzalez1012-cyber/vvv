--[[
	tools/verify/harness_esp.luau — runs roblox/volt_esp.lua against the stub and
	checks what an ESP has to do: draw something, keep drawing, change when the
	config changes, and leave nothing behind.

	The payload is passed in as __PAYLOAD__ (a compiled chunk) and the loader as
	__LOADER__ (source string) so both entry points are exercised.
]]

local Stub = __STUBX__

------------------------------------------------------------------------
-- scheduler
------------------------------------------------------------------------

local queue = {}
local deferred = {}
local micro = {}

function wait(_) coroutine.yield() end
task = task or {}
function task.wait(_) coroutine.yield() end
function task.spawn(fn, ...)
	local co = coroutine.create(fn)
	table.insert(queue, { co = co, args = table.pack(...) })
	return co
end
function task.defer(fn, ...) table.insert(micro, { fn = fn, args = table.pack(...) }) end
function task.delay(_, fn, ...) table.insert(deferred, { fn = fn, args = table.pack(...) }) end
function task.cancel(_) end
function task.synchronize(fn) return fn() end
function task.desynchronize(fn) return fn() end

local function drain(passes)
	passes = passes or 2
	local errors = {}
	for _ = 1, passes do
		local batch = {}
		for _, j in ipairs(micro) do table.insert(batch, j) end
		table.clear(micro)
		for _, j in ipairs(queue) do table.insert(batch, j) end
		table.clear(queue)
		for _, j in ipairs(deferred) do table.insert(batch, j) end
		table.clear(deferred)
		for _, job in ipairs(batch) do
			local ok, err
			if job.co then
				if coroutine.status(job.co) ~= "dead" then
					ok, err = coroutine.resume(job.co, table.unpack(job.args, 1, job.args.n))
				else
					ok = true
				end
			else
				ok, err = pcall(job.fn, table.unpack(job.args, 1, job.args.n))
			end
			if not ok then table.insert(errors, tostring(err)) end
		end
	end
	return errors
end

------------------------------------------------------------------------
-- checks
------------------------------------------------------------------------

local results = {}
local function check(name, ok, detail)
	local line = string.format("CHECK %s %s %s", name, ok and "ok" or "fail", detail or "")
	print(line)
	table.insert(results, ok)
end

local captured = {}
local realWarn = warn
warn = function(...)
	local parts = {}
	for i = 1, select("#", ...) do parts[#parts + 1] = tostring(select(i, ...)) end
	table.insert(captured, table.concat(parts, " "))
end

local function countWarns(pattern)
	local n = 0
	for _, w in ipairs(captured) do
		if not pattern or w:find(pattern, 1, true) then n += 1 end
	end
	return n
end

------------------------------------------------------------------------
-- world
------------------------------------------------------------------------

local game_, Services = Stub.makeWorld()
Stub.installTweenService(Services)
Stub.installGlobals(game_)
_G.__GAME__ = game_

-- the loader fetches the payload through game:HttpGet; serve it from the file
-- the runner already read so the loader path is exercised for real
game_.HttpGet = function(_, url)
	if type(url) == "string" and url:find("volt_esp.lua", 1, true) then
		return __PAYLOAD_SOURCE__
	end
	return ""
end
game_.HttpGetAsync = game_.HttpGet

function getgenv() return GENV end
GENV = {}
-- Luau's standalone wasm build has no `load`, so loadstring is served from the
-- chunk the host pre-compiled: the loader's fetch → compile → run path stays
-- real, only the compiler lives on the host side.
loadstring = function(source, name)
	if type(source) == "string" and source == __PAYLOAD_SOURCE__ then
		return __PAYLOAD__
	end
	error("loadstring: fuente desconocida (" .. tostring(name or "?") .. ")", 0)
end
-- Luau's standalone build has no task/warn/loadstring/os.clock; offer the
-- executor-shaped names so the payload's own guards are what gets tested
if not warn then warn = print end
if not os.clock then os.clock = function() return 0 end end

local Players = Services.Players
local Camera = Services.Workspace.CurrentCamera
Camera.ViewportSize = Vector2.new(1920, 1080)

local function spawnPlayer(name, position, health, maxHealth)
	local p = Stub.Instance.new("Player")
	p.Name = name
	p.UserId = #Players:GetChildren() + 10
	p.DisplayName = name
	p.CharacterAdded = Stub.newSignal("CharacterAdded")
	p.CharacterRemoving = Stub.newSignal("CharacterRemoving")
	p.Team = nil

	local char = Stub.Instance.new("Model")
	char.Name = name .. "Character"
	local hum = Stub.Instance.new("Humanoid")
	hum.Name = "Humanoid"
	hum.Health = health or 100
	hum.MaxHealth = maxHealth or 100
	hum.Parent = char

	local root = Stub.Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Position = position
	root.Parent = char

	local head = Stub.Instance.new("Part")
	head.Name = "Head"
	head.Position = Vector3.new(position.X, position.Y + 1.5, position.Z)
	head.Parent = char

	local torso = Stub.Instance.new("Part")
	torso.Name = "Torso"
	torso.Position = position
	torso.Parent = char

	for _, limb in ipairs({ "Left Arm", "Right Arm", "Left Leg", "Right Leg" }) do
		local part = Stub.Instance.new("Part")
		part.Name = limb
		part.Position = Vector3.new(position.X + (limb:find("Left") and -1 or 1), position.Y, position.Z)
		part.Parent = char
	end

	-- R6 rig: no UpperTorso, so the payload picks the R6 joint table
	p.Character = char
	char.Parent = Services.Workspace
	p.Parent = Players
	return p
end

local enemyA = spawnPlayer("EnemyA", Vector3.new(0, 0, -30), 70, 100)
local enemyB = spawnPlayer("EnemyB", Vector3.new(20, 0, -60), 100, 100)
local enemyC = spawnPlayer("EnemyC", Vector3.new(-30, 0, -120), 25, 100)

------------------------------------------------------------------------
-- fake Rayfield Gen 2
------------------------------------------------------------------------

RAYFIELD_CALLS = { windows = 0, tabs = 0, elements = 0, notifications = 0, toggles = {} }

local function handle(props)
	local h = { value = props and (props.CurrentValue or props.value) }
	function h:Set(v, skip) self.value = v end
	function h:Get() return self.value end
	function h:Destroy() end
	return h
end

RAYFIELD_CALLS.module = {
	CreateWindow = function(_, props)
		RAYFIELD_CALLS.windows += 1
		RAYFIELD_CALLS.windowName = props.Name or props.name
		local window = {}
		function window:CreateTab(tabProps)
			RAYFIELD_CALLS.tabs += 1
			local tab = {}
			for _, method in ipairs({
				"CreateToggle", "CreateSlider", "CreateDropdown", "CreateButton",
				"CreateColorPicker", "CreateKeybind", "CreateSection", "CreateStat",
				"CreateText", "CreateLabel", "CreateDivider", "CreateInput",
			}) do
				tab[method] = function(_, props2)
					RAYFIELD_CALLS.elements += 1
					if method == "CreateToggle" and props2 and props2.Callback then
						local name = props2.Name or props2.name
						table.insert(RAYFIELD_CALLS.toggles, { name = name, call = props2.Callback })
					end
					-- a callback that is not a function is a bug in the payload,
					-- not in Rayfield: surface it the way the library would
					if props2 and props2.Callback ~= nil and type(props2.Callback) ~= "function" then
						error("Callback inválido en " .. tostring(props2.Name or props2.name), 0)
					end
									return handle(props2)
				end
			end
			return tab
		end
		function window:Notify(_) RAYFIELD_CALLS.notifications += 1 end
		function window:ToggleHide() RAYFIELD_CALLS.hidden = true end
		function window:Minimize() RAYFIELD_CALLS.hidden = true end
		function window:Unload() RAYFIELD_CALLS.unloaded = true end
		return window
	end,
}

GENV.Rayfield = RAYFIELD_CALLS.module

------------------------------------------------------------------------
-- 1. payload loads
------------------------------------------------------------------------

local okLoad, err = pcall(__PAYLOAD__)
check("esp_loads", okLoad, okLoad and "" or tostring(err))
if not okLoad then
	print("DONE")
	return
end

local api = GENV.VOLT_ESP
check("esp_api_exported", type(api) == "table" and type(api.Unload) == "function", "getgenv().VOLT_ESP")

local playerGui = Players.LocalPlayer:FindFirstChild("PlayerGui")
local gui
for _, child in ipairs(playerGui:GetChildren()) do
	if child.Name == "VOLT_ESP" then gui = child end
end
check("screengui_created", gui ~= nil, gui and gui.Name or "no gui")
if gui then
	check("screengui_flags", gui.IgnoreGuiInset == true and gui.ResetOnSpawn == false,
		tostring(gui.IgnoreGuiInset) .. "/" .. tostring(gui.ResetOnSpawn))
end

check("rayfield_window", RAYFIELD_CALLS.windows == 1 and RAYFIELD_CALLS.tabs == 3,
	string.format("windows=%d tabs=%d", RAYFIELD_CALLS.windows, RAYFIELD_CALLS.tabs))
check("rayfield_elements", RAYFIELD_CALLS.elements >= 20, tostring(RAYFIELD_CALLS.elements) .. " elementos")

------------------------------------------------------------------------
-- 2. one render frame draws the players
------------------------------------------------------------------------

local function fireRender(times)
	for _ = 1, times or 1 do
		local ok, err = pcall(function()
			Services.RunService.RenderStepped:Fire(1 / 60)
		end)
		if not ok then
			print("RENDERERR " .. tostring(err))
		end
		drain(1)
	end
end

fireRender(2)

local function visibleCount()
	local n = 0
	for _, child in ipairs(gui:GetDescendants()) do
		if child.Visible == true and (child.ClassName == "Frame" or child.ClassName == "TextLabel") then
			n += 1
		end
	end
	return n
end

local drawn = visibleCount()
check("renders_players", drawn >= 9, tostring(drawn) .. " elementos visibles")

-- the boxes must sit inside the viewport, not at 0,0 or off-screen
local inside, outside = 0, 0
for _, child in ipairs(gui:GetDescendants()) do
	if child.Visible == true and child.ClassName == "Frame" and child.Size.X.Offset > 2 then
		local x = child.Position.X.Offset
		local y = child.Position.Y.Offset
		if x >= -8 and y >= -24 and x <= 1928 and y <= 1104 then
			inside += 1
		else
			outside += 1
		end
	end
end
check("boxes_on_screen", inside > 0 and outside == 0, string.format("in=%d out=%d", inside, outside))

------------------------------------------------------------------------
-- 3. toggle everything off, then on
------------------------------------------------------------------------

api.Config.Enabled = false
fireRender(2)
check("disable_hides", visibleCount() == 0, tostring(visibleCount()))
api.Config.Enabled = true
fireRender(2)
check("enable_redraws", visibleCount() >= 9, tostring(visibleCount()))

api.Config.Chams = true
fireRender(2)
local highlights = 0
for _, p in ipairs({ enemyA, enemyB, enemyC }) do
	for _, d in ipairs(p.Character:GetDescendants()) do
		if d.ClassName == "Highlight" then highlights += 1 end
	end
end
check("chams_attach", highlights == 3, highlights .. " Highlight")
api.Config.Chams = false
fireRender(2)
highlights = 0
for _, p in ipairs({ enemyA, enemyB, enemyC }) do
	for _, d in ipairs(p.Character:GetDescendants()) do
		if d.ClassName == "Highlight" then highlights += 1 end
	end
end
check("chams_detach", highlights == 0, highlights .. " Highlight")

api.Config.Boxes = false
api.Config.Skeleton = false
fireRender(2)
local afterOff = visibleCount()
check("boxes_off_leaves_text", afterOff > 0 and afterOff < drawn, tostring(afterOff))
api.Config.Boxes = true
api.Config.Skeleton = true
fireRender(2)

------------------------------------------------------------------------
-- 4. rayfield callbacks write through to the config
------------------------------------------------------------------------

local toggled = false
for _, t in ipairs(RAYFIELD_CALLS.toggles) do
	if t.name and t.name:find("Chams", 1, true) then
		t.call(true)
		toggled = api.Config.Chams == true
	end
end
check("callback_writes_config", toggled, "toggle Chams -> Config.Chams")
api.Config.Chams = false
fireRender(1)

local sliderOK = pcall(function()
	api.Config.MaxDistance = 20
	api.Config.TeamCheck = false
	fireRender(2)
end)
check("distance_filter", sliderOK and visibleCount() == 0, tostring(visibleCount()) .. " dentro de 20 studs")
api.Config.MaxDistance = 2000
fireRender(2)

------------------------------------------------------------------------
-- 5. team check
------------------------------------------------------------------------

api.Config.TeamCheck = true
enemyA.Team = "RED"
Players.LocalPlayer.Team = "RED"
fireRender(2)
-- allies are skipped entirely: with only enemyA in range and on the same team,
-- nothing of his may be visible
api.Config.MaxDistance = 20
fireRender(2)
check("team_check_skips_ally", visibleCount() == 0, tostring(visibleCount()))
api.Config.MaxDistance = 2000
Players.LocalPlayer.Team = nil
fireRender(2)
check("team_check_ffa_shows_all", visibleCount() >= 9, tostring(visibleCount()))
api.Config.TeamCheck = false
fireRender(1)

------------------------------------------------------------------------
-- 6. player leaves mid-session
------------------------------------------------------------------------

local beforeLeave = visibleCount()
local guiChildrenBefore = #gui:GetChildren()
enemyC.Parent = nil
drain(2)
fireRender(2)
local afterLeave = visibleCount()
local guiChildrenAfter = #gui:GetChildren()
check(
	"player_leaves_cleanup",
	afterLeave < beforeLeave and (beforeLeave - afterLeave) >= 5 and guiChildrenAfter < guiChildrenBefore,
	string.format("visibles %d->%d · hijos %d->%d", beforeLeave, afterLeave, guiChildrenBefore, guiChildrenAfter)
)

------------------------------------------------------------------------
-- 7. unload
------------------------------------------------------------------------

local okUnload = pcall(api.Unload)
check("unload_runs", okUnload, "")
drain(2)

local guiGone = true
for _, child in ipairs(playerGui:GetChildren()) do
	if child.Name == "VOLT_ESP" then guiGone = false end
end
check("unload_removes_gui", guiGone, "")
check("unload_clears_env", GENV.VOLT_ESP == nil, tostring(GENV.VOLT_ESP))

local highlightsLeft = 0
for _, p in ipairs({ enemyA, enemyB }) do
	for _, d in ipairs(p.Character:GetDescendants()) do
		if d.ClassName == "Highlight" then highlightsLeft += 1 end
	end
end
check("unload_removes_chams", highlightsLeft == 0, tostring(highlightsLeft))

------------------------------------------------------------------------
-- 8. loader path: fetch -> compile -> run, with Rayfield already present
------------------------------------------------------------------------

local loaderOK, loaderErr = pcall(__LOADER_RUN__)
check("loader_runs", loaderOK, loaderOK and "" or tostring(loaderErr))

local reinstated = GENV.VOLT_ESP
check("loader_boots_payload", type(reinstated) == "table", tostring(reinstated))
if type(reinstated) == "table" then
	fireRender(2)
	local n = 0
	for _, child in ipairs(playerGui:GetDescendants()) do
		if child.Visible == true and child.ClassName == "Frame" then n += 1 end
	end
	check("loader_payload_renders", n > 0, tostring(n))
	pcall(reinstated.Unload)
end

------------------------------------------------------------------------
-- 9. transport fallbacks and the visible error path
------------------------------------------------------------------------

-- a) game:HttpGet dies -> request() must be used
local gitSaved = game_.HttpGet
game_.HttpGet = nil
GENV.request = function(req)
	if type(req) == "table" and type(req.Url) == "string" then
		return { StatusCode = 200, Body = __PAYLOAD_SOURCE__ }
	end
	return nil
end
local okReq, errReq = pcall(__LOADER_RUN__)
check("transport_request_fallback", okReq and type(GENV.VOLT_ESP) == "table",
	okReq and "" or tostring(errReq))
if type(GENV.VOLT_ESP) == "table" then
	pcall(GENV.VOLT_ESP.Unload)
end
GENV.request = nil
game_.HttpGet = gitSaved

-- b) every transport returns 404 HTML -> the loader must draw an on-screen box
local savedGet = game_.HttpGet
game_.HttpGet = function() return "<!DOCTYPE html><html>404</html>" end
local savedReq = GENV.request
GENV.request = function() return { StatusCode = 404, Body = "<html>404</html>" } end

local errorGuiBefore = 0
for _, c in ipairs(playerGui:GetChildren()) do
	if c.Name == "VOLT_ESP_Error" then errorGuiBefore += 1 end
end

local ok404 = pcall(__LOADER_RUN__)
local errorGuiAfter = 0
local errorText = ""
for _, c in ipairs(playerGui:GetChildren()) do
	if c.Name == "VOLT_ESP_Error" then
		errorGuiAfter += 1
		for _, d in ipairs(c:GetDescendants()) do
			if d.ClassName == "TextLabel" and (d.Text or ""):find("no cargó", 1, true) then
				for _, e in ipairs(c:GetDescendants()) do
					if e.ClassName == "TextLabel" and (e.Text or ""):find("probado", 1, true) then
						errorText = e.Text
					end
				end
			end
		end
	end
end
check("404_draws_error_box", ok404 and errorGuiAfter == 1,
	string.format("gui=%d", errorGuiAfter))
check("404_names_the_branches", errorText:find("arena/55585de6", 1, true) ~= nil
	and errorText:find("main", 1, true) ~= nil, "lista de ramas probadas")
for _, c in ipairs(playerGui:GetChildren()) do
	if c.Name == "VOLT_ESP_Error" then c:Destroy() end
end

game_.HttpGet = savedGet
GENV.request = savedReq

------------------------------------------------------------------------
-- 10. warnings and unknown writes
------------------------------------------------------------------------

local warnings = {}
for _, w in ipairs(captured) do
	if not w:find("sin API de disco", 1, true) and not w:find("isfile", 1, true)
		and not w:find("no se pudo descargar el payload", 1, true) then
		table.insert(warnings, w)
	end
end
check("no_stray_warns", #warnings == 0, table.concat(warnings, " | "))
check("no_unknown_props", #Stub.unknownProps == 0, table.concat(Stub.unknownProps, ","))

print("DONE")
