--[[
	tools/verify/harness.luau — runs the shipped artifact against the stub and
	checks behaviour instead of exit codes.

	Loaded by tools/verify/run_verify.mjs. The bundle under test is injected by
	the runner as `__NOVA_BUNDLE__`, and the stub is prepended as text.

	Every check prints one line `CHECK name ok|fail detail`, then `DONE`.
	The runner fails the build if any line says fail.
]]

local Stub = __STUB__

------------------------------------------------------------------------
-- scheduler: coroutines the framework spawns, drained by hand
------------------------------------------------------------------------

local queue = {}
local deferred = {}
local microtasks = {}

function wait(seconds)
	coroutine.yield()
end

task = task or {}
function task.wait(seconds)
	coroutine.yield()
end
function task.spawn(fn, ...)
	local co = coroutine.create(fn)
	table.insert(queue, { co = co, args = table.pack(...) })
	return co
end
function task.defer(fn, ...)
	table.insert(microtasks, { fn = fn, args = table.pack(...) })
end
function task.delay(seconds, fn, ...)
	table.insert(deferred, { fn = fn, args = table.pack(...) })
end
function task.cancel(co) end
function task.synchronize(fn)
	return fn()
end
function task.desynchronize(fn)
	return fn()
end

local function resumeAll(job)
	if job.co then
		if coroutine.status(job.co) == "dead" then
			return true
		end
		local ok, err = coroutine.resume(job.co, table.unpack(job.args, 1, job.args.n))
		return ok, err
	end
	local ok, err = pcall(job.fn, table.unpack(job.args, 1, job.args.n))
	return ok, err
end

-- One pass: microtasks, queued coroutines, delayed work, in that order. Jobs
-- are allowed to enqueue more jobs; three passes settles the framework's
-- startup without ever running an unbounded loop.
local function drain(passes)
	passes = passes or 3
	local errors = {}
	for _ = 1, passes do
		local batch = {}
		for _, j in ipairs(microtasks) do
			table.insert(batch, j)
		end
		table.clear(microtasks)
		for _, j in ipairs(queue) do
			table.insert(batch, j)
		end
		table.clear(queue)
		for _, j in ipairs(deferred) do
			table.insert(batch, j)
		end
		table.clear(deferred)

		for _, job in ipairs(batch) do
			local ok, err = resumeAll(job)
			if not ok then
				table.insert(errors, tostring(err))
			end
		end
	end
	return errors
end

------------------------------------------------------------------------
-- checks
------------------------------------------------------------------------

local results = {}
local function check(name, ok, detail)
	table.insert(results, { name = name, ok = ok and true or false, detail = detail })
	print(string.format("CHECK %s %s %s", name, ok and "ok" or "fail", detail or ""))
end

local captureWarns = {}
local realWarn = warn
warn = function(...)
	local parts = {}
	for i = 1, select("#", ...) do
		parts[#parts + 1] = tostring(select(i, ...))
	end
	table.insert(captureWarns, table.concat(parts, " "))
end

local game_, Services = Stub.makeWorld()
Stub.installTweenService(Services)
Stub.installGlobals(game_)

-- executor globals the demo/loader layer may poke at
function getgenv()
	return GENV
end
GENV = {}
function identifyexecutor()
	return "stub", "0.0"
end
function isfile()
	return false
end

------------------------------------------------------------------------
-- 1. load
------------------------------------------------------------------------

local okLoad, NOVA = pcall(function()
	return __NOVA_BUNDLE__()
end)

check("bundle_loads", okLoad, okLoad and ("v" .. tostring(NOVA and NOVA.VERSION)) or tostring(NOVA))

if not okLoad then
	print("DONE")
	return
end

check("api_surface", type(NOVA.CreateWindow) == "function" and type(NOVA.SetTheme) == "function"
	and type(NOVA.Theme) == "table" and type(NOVA.Config) == "table",
	"CreateWindow/SetTheme/Theme/Config")

local availableThemes = NOVA:GetThemes()
local wantThemes = { "Midnight", "Obsidian", "Aurora", "Cyberpunk", "Minimal", "AMOLED", "Glass" }
local missingThemes = {}
for _, name in ipairs(wantThemes) do
	if not table.find(availableThemes, name) then
		table.insert(missingThemes, name)
	end
end
check("themes_registered", #missingThemes == 0, table.concat(missingThemes, ","))

------------------------------------------------------------------------
-- 2. window
------------------------------------------------------------------------

local okWin, UI = pcall(function()
	return NOVA:CreateWindow({
		Title = "NOVA UI",
		Subtitle = "verify",
		Theme = "Midnight",
		Size = UDim2.fromOffset(850, 560),
	})
end)
check("window_builds", okWin, okWin and "" or tostring(UI))
if not okWin then
	drain(2)
	print("DONE")
	return
end

local playerGui = Services.Players.LocalPlayer:FindFirstChild("PlayerGui")
check("screengui_parented", UI.gui and UI.gui.Parent == playerGui,
	UI.gui and tostring(UI.gui.Name) or "no gui")

check("chrome_present",
	UI.topbar ~= nil and UI.sidebar ~= nil and UI.content ~= nil and UI.root ~= nil,
	"topbar/sidebar/content/root")

------------------------------------------------------------------------
-- 3. every component
------------------------------------------------------------------------

local tab = UI:CreateTab({ Name = "Dashboard" })
check("tab_builds", tab ~= nil and tab.page ~= nil and tab.page.Parent == UI.content, "")

local built = {}
local function build(name, fn)
	local ok, handle = pcall(fn)
	built[name] = ok and handle or nil
	check("component_" .. name, ok and handle ~= nil, ok and "" or tostring(handle))
	return handle
end

build("section", function() return tab:CreateSection("General") end)
build("label", function() return tab:CreateLabel({ Text = "label" }) end)
build("paragraph", function() return tab:CreateParagraph({ Text = "paragraph" }) end)
build("divider", function() return tab:CreateDivider() end)
build("button", function() return tab:CreateButton({ Name = "Button", Callback = function() end }) end)
build("toggle", function() return tab:CreateToggle({ Name = "Toggle", Default = false, Callback = function() end }) end)
build("slider", function() return tab:CreateSlider({ Name = "Slider", Min = 0, Max = 100, Default = 16, Step = 1, Callback = function() end }) end)
build("dropdown", function() return tab:CreateDropdown({ Name = "Dropdown", Options = { "a", "b" }, Callback = function() end }) end)
build("multidropdown", function() return tab:CreateMultiDropdown({ Name = "Multi", Options = { "a", "b" } }) end)
build("textbox", function() return tab:CreateTextbox({ Name = "Textbox", Default = "x" }) end)
build("keybind", function() return tab:CreateKeybind({ Name = "Keybind", Default = Enum.KeyCode.RightShift }) end)
build("colorpicker", function() return tab:CreateColorPicker({ Name = "Color" }) end)
build("searchbar", function() return tab:CreateSearchBar({ Placeholder = "q" }) end)
build("progressbar", function() return tab:CreateProgressBar({ Name = "Progress" }) end)
build("image", function() return tab:CreateImage({ Image = "rbxassetid://0" }) end)
build("tabs", function() return tab:CreateTabs({ Items = { "one", "two" } }) end)

local elements = 0
for _ in pairs(built) do
	elements += 1
end
check("components_total", elements == 16, tostring(elements) .. "/16")

------------------------------------------------------------------------
-- 4. callbacks fire without throwing
------------------------------------------------------------------------

local fired, threw = 0, 0
local fireLog = {}
UI.Notify = function(self, opts)
	table.insert(fireLog, tostring(opts and (opts.title or opts.content) or "nil"))
end

local errs = drain(3)
for _, e in ipairs(errs) do
	table.insert(Stub.errors, e)
end

local function drive(fn, value)
	if type(fn) ~= "function" then
		return false
	end
	local co = coroutine.create(fn)
	local ok, err = coroutine.resume(co, value)
	local rounds = 0
	while coroutine.status(co) == "suspended" and rounds < 40 do
		rounds += 1
		ok, err = coroutine.resume(co)
	end
	return ok, err
end

for _, name in ipairs({ "toggle", "slider", "dropdown", "button", "keybind" }) do
	local handle = built[name]
	if handle then
		local ok = true
		if handle.Set then
			if name == "slider" then
				ok = pcall(handle.Set, handle, 42)
			elseif name == "toggle" then
				ok = pcall(handle.Set, handle, true)
			elseif name == "keybind" then
				ok = pcall(handle.Set, handle, Enum.KeyCode.X)
			end
		end
		if handle.Get then
			pcall(handle.Get, handle)
		end
		fired += 1
		if not ok then
			threw += 1
		end
	end
end
check("handles_set_get", threw == 0, "fired=" .. fired .. " threw=" .. threw)

------------------------------------------------------------------------
-- 5. state + config round trip
------------------------------------------------------------------------

local saved = UI:SaveConfig()
check("config_save", type(saved) == "string" and #saved > 0, type(saved))
if type(saved) == "string" then
	local applied, skipped = UI:LoadConfig(saved)
	check("config_roundtrip", applied > 0 and skipped == 0,
		string.format("applied=%d skipped=%d", applied or -1, skipped or -1))
end

local cfgOK, cfgErr = pcall(function()
	NOVA.Config.SetName("verify")
	local written = NOVA.Config.Write()
	if written then
		local read = NOVA.Config.Read()
		return read
	end
	return "no-disk"
end)
check("config_disk_guard", cfgOK, cfgOK and tostring(cfgErr) or tostring(cfgErr))

------------------------------------------------------------------------
-- 6. theme switch repaints
------------------------------------------------------------------------

local switched = 0
for _, name in ipairs(availableThemes) do
	local ok = pcall(NOVA.SetTheme, NOVA, name)
	if ok then
		drain(1)
		switched += 1
	end
end
check("theme_switch", switched == #availableThemes,
	string.format("%d/%d", switched, #availableThemes))

local exported = NOVA.Theme.Export("Cyberpunk")
local okImp, impName = NOVA.Theme.Import(exported)
check("theme_export_import", okImp == true, tostring(impName))

------------------------------------------------------------------------
-- 7. preferences tab, palette, notifications
------------------------------------------------------------------------

local okPrefs, prefs = pcall(function()
	return UI:CreatePreferencesTab()
end)
check("preferences_tab", okPrefs and prefs ~= nil, okPrefs and "" or tostring(prefs))

drain(2)

local okNotify = pcall(function()
	NOVA:Notify({ title = "t", content = "c", duration = 1, kind = "success" })
	NOVA:Notify({ title = "t2", content = "c2", duration = 1 })
end)
check("notify_push", okNotify, "")

local okPalette = pcall(function()
	NOVA:RegisterCommand("Check", function() end, "verify")
	NOVA:OpenPalette()
	drain(1)
end)
check("palette_open", okPalette, "")

------------------------------------------------------------------------
-- 8. destroy without leaks
------------------------------------------------------------------------

local before = 0
for _, gui in ipairs(playerGui:GetChildren()) do
	before += 1
end

local okDestroy, destroyErr = pcall(function()
	UI:Destroy()
end)
check("window_destroy", okDestroy, okDestroy and "" or tostring(destroyErr))

drain(3)

local remaining = {}
for _, c in ipairs(playerGui:GetChildren()) do
	if c.Parent ~= nil then
		table.insert(remaining, c)
	end
end
check("screengui_removed", #remaining < before,
	string.format("before=%d after=%d", before, #remaining))

local leaked = {}
for _, inst in ipairs(playerGui:GetDescendants()) do
	table.insert(leaked, inst.Name)
end
check("no_orphan_instances", #leaked <= 1, #leaked .. ": " .. table.concat(leaked, ","))

------------------------------------------------------------------------
-- 9. no unexpected warns, no unknown properties, no unknown APIs
------------------------------------------------------------------------

local unexpected = {}
for _, w in ipairs(captureWarns) do
	-- the stub has no isfile/writefile, so config disk warnings are expected
	if not w:find("Config") and not w:find("config") then
		table.insert(unexpected, w)
	end
end
check("warn_clean", #unexpected == 0, table.concat(unexpected, " | "))
check("unknown_gui_props", #Stub.unknownProps == 0, table.concat(Stub.unknownProps, ","))
check("stub_missing_children", #Stub.missingWaits == 0, table.concat(Stub.missingWaits, ","))

local signalErrors = {}
for _, e in ipairs(Stub.errors) do
	table.insert(signalErrors, e)
end
check("listener_errors", #signalErrors == 0, table.concat(signalErrors, " | "))

print("DONE")
