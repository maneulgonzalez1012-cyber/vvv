--[[
	tools/verify/harness_hitbox.luau — what a hitbox expander has to prove:

	  · escala las partes correctas y deja las demás intactas
	  · reaplica cuando el juego revierte Size en el mismo frame
	  · restaura el tamaño ORIGINAL exacto (no un default)
	  · no toca CanCollide en tu propio personaje (o te caes al vacío)
	  · respeta alcance / modo / distancia / multiplicadores
	  · aguanta respawn, jugador que entra, jugador que sale
	  · Unload deja el mundo como estaba

	El "anticheat" del harness es explícito: cada frame del test reescribe
	Size a su valor original antes de que corra el tick, que es exactamente lo
	que hace un script de juego con un loop de integrity check.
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

local function drain(passes)
	local errors = {}
	for _ = 1, passes or 2 do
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

local function check(name, ok, detail)
	print(string.format("CHECK %s %s %s", name, ok and "ok" or "fail", detail or ""))
end

local captured = {}
warn = function(...)
	local parts = {}
	for i = 1, select("#", ...) do parts[#parts + 1] = tostring(select(i, ...)) end
	table.insert(captured, table.concat(parts, " "))
end

------------------------------------------------------------------------
-- world
------------------------------------------------------------------------

local game_, Services = Stub.makeWorld()
Stub.installTweenService(Services)
Stub.installGlobals(game_)
_G.__GAME__ = game_

function getgenv() return GENV end
GENV = {}
loadstring = function(source, name)
	if type(source) == "string" and source == __PAYLOAD_SOURCE__ then
		return __PAYLOAD__
	end
	error("loadstring: fuente desconocida", 0)
end
if not warn then warn = print end
if not os.clock then os.clock = function() return 0 end end

-- the loader fetches through game:HttpGet; serve the payload we already read
game_.HttpGet = function(_, url)
	if type(url) == "string" and url:find("hitbox_expander.lua", 1, true) then
		return __PAYLOAD_SOURCE__
	end
	return ""
end
game_.HttpGetAsync = game_.HttpGet

local Players = Services.Players
local Workspace = Services.Workspace
local Camera = Workspace.CurrentCamera
Camera.ViewportSize = Vector2.new(1920, 1080)

--- R6 rig with the exact part names the expander classifies, and non-default
--- sizes so "restored to the original" is distinguishable from "restored to 2,1,1".
local function makeRig(name, position)
	local character = Stub.Instance.new("Model")
	character.Name = name

	local sizes = {
		HumanoidRootPart = Vector3.new(2, 2, 1),
		Head = Vector3.new(1.25, 1.25, 1.25),
		Torso = Vector3.new(2, 2.2, 1),
		["Left Arm"] = Vector3.new(0.85, 1.9, 0.85),
		["Right Arm"] = Vector3.new(0.85, 1.9, 0.85),
		["Left Leg"] = Vector3.new(0.9, 2.05, 0.9),
		["Right Leg"] = Vector3.new(0.9, 2.05, 0.9),
	}

	local parts = {}
	for partName, size in pairs(sizes) do
		local part = Stub.Instance.new("Part")
		part.Name = partName
		part.Size = size
		part.Position = Vector3.new(position.X, position.Y, position.Z)
		part.CanCollide = partName ~= "HumanoidRootPart"
		part.CanTouch = true
		part.CanQuery = true
		part.Massless = false
		part.Transparency = 0
		part.Parent = character
		parts[partName] = part
	end

	local humanoid = Stub.Instance.new("Humanoid")
	humanoid.Name = "Humanoid"
	humanoid.Health = 100
	humanoid.MaxHealth = 100
	humanoid.Parent = character

	-- an accessory with a BasePart inside must NOT be scaled
	local accessory = Stub.Instance.new("Accessory")
	accessory.Name = "Hat"
	accessory.Parent = character
	local hatPart = Stub.Instance.new("Part")
	hatPart.Name = "Handle"
	hatPart.Size = Vector3.new(1, 1, 1)
	hatPart.Parent = accessory

	character.Parent = Workspace
	return character, parts, humanoid, hatPart
end

local function attachPlayer(name, position)
	local player = Stub.Instance.new("Player")
	player.Name = name
	player.UserId = #Players:GetChildren() + 50
	player.CharacterAdded = Stub.newSignal("CharacterAdded")
	player.Team = nil
	local character, parts, humanoid, hatPart = makeRig(name, position)
	player.Character = character
	player.Parent = Players
	return player, character, parts, humanoid, hatPart
end

local localPlayer = Players.LocalPlayer
local myCharacter, myParts, myHumanoid = makeRig("Mine", Vector3.new(0, 0, 0))
localPlayer.Character = myCharacter
myCharacter.Parent = Workspace

local enemy, enemyCharacter, enemyParts, enemyHumanoid, enemyHat = attachPlayer("EnemyA", Vector3.new(0, 0, -40))
local farEnemy, farCharacter, farParts = attachPlayer("EnemyB", Vector3.new(0, 0, -600))

------------------------------------------------------------------------
-- fake Rayfield
------------------------------------------------------------------------

RAYFIELD = { windows = 0, tabs = 0, elements = 0, toggles = {}, dropdowns = {}, sliders = {} }

local function handle(props)
	local h = { value = props and (props.CurrentValue or props.CurrentOption or props.value) }
	function h:Set(v) self.value = v end
	function h:Get() return self.value end
	function h:Destroy() end
	return h
end

GENV.Rayfield = {
	CreateWindow = function(_, props)
		RAYFIELD.windows += 1
		local window = {}
		function window:CreateTab()
			RAYFIELD.tabs += 1
			local tab = {}
			for _, method in ipairs({
				"CreateToggle", "CreateSlider", "CreateDropdown", "CreateButton",
				"CreateColorPicker", "CreateKeybind", "CreateSection",
			}) do
				tab[method] = function(_, props2)
					RAYFIELD.elements += 1
					if props2 and props2.Callback ~= nil and type(props2.Callback) ~= "function" then
						error("Callback inválido en " .. tostring(props2.Name or props2.name), 0)
					end
					if method == "CreateToggle" and props2 and props2.Callback then
						table.insert(RAYFIELD.toggles, { name = props2.Name or props2.name, call = props2.Callback })
					elseif method == "CreateSlider" and props2 and props2.Callback then
						table.insert(RAYFIELD.sliders, { name = props2.Name or props2.name, call = props2.Callback })
					elseif method == "CreateDropdown" and props2 and props2.Callback then
						table.insert(RAYFIELD.dropdowns, { name = props2.Name or props2.name, call = props2.Callback })
					end
					return handle(props2)
				end
			end
			return tab
		end
		function window:Notify() RAYFIELD.notifications = (RAYFIELD.notifications or 0) + 1 end
		function window:Unload() RAYFIELD.unloaded = true end
		return window
	end,
}

------------------------------------------------------------------------
-- 1. load
------------------------------------------------------------------------

local ok, err = pcall(__PAYLOAD__)
check("hitbox_loads", ok, ok and "" or tostring(err))
if not ok then
	print("DONE")
	return
end

local api = GENV.HITBOX
check("hitbox_api", type(api) == "table" and type(api.Unload) == "function", "getgenv().HITBOX")
check("rayfield_window", RAYFIELD.windows == 1 and RAYFIELD.tabs == 3,
	string.format("windows=%d tabs=%d", RAYFIELD.windows, RAYFIELD.tabs))
check("rayfield_elements", RAYFIELD.elements >= 18, tostring(RAYFIELD.elements))

local function fireFrames(n)
	for _ = 1, n or 1 do
		Services.RunService.RenderStepped:Fire(1 / 60)
	end
	drain(1)
end

local RIG_SIZES = {
	HumanoidRootPart = Vector3.new(2, 2, 1),
	Head = Vector3.new(1.25, 1.25, 1.25),
	Torso = Vector3.new(2, 2.2, 1),
	["Left Arm"] = Vector3.new(0.85, 1.9, 0.85),
	["Right Arm"] = Vector3.new(0.85, 1.9, 0.85),
	["Left Leg"] = Vector3.new(0.9, 2.05, 0.9),
	["Right Leg"] = Vector3.new(0.9, 2.05, 0.9),
}

local function originalSize(part)
	return RIG_SIZES[part.Name]
end

local function differs(part)
	local original = originalSize(part)
	if not original then
		return false
	end
	return part.Size.X ~= original.X or part.Size.Y ~= original.Y or part.Size.Z ~= original.Z
end

------------------------------------------------------------------------
-- 2. disabled by default: nothing moves
------------------------------------------------------------------------

fireFrames(2)
local untouched = true
for _, part in pairs(enemyParts) do
	if differs(part) then untouched = false end
end
check("idle_leaves_rig_alone", untouched, "sin cambios con Enabled=false")

------------------------------------------------------------------------
-- 3. enemies scope, body mode
------------------------------------------------------------------------

api.Config.Enabled = true
api.Config.Scope = "Enemies"
api.Config.PartMode = "Body"
api.Config.RootBoost = 2
api.Config.HeadBoost = 1.5
api.Config.TorsoBoost = 1.8
api.Config.LimbBoost = 1.4
fireFrames(2)

local function near(a, b)
	return math.abs(a - b) < 0.01
end

local torso = enemyParts["Torso"]
check("scales_enemy_torso", near(torso.Size.X, 2 * 1.8) and near(torso.Size.Y, 2.2 * 1.8) and near(torso.Size.Z, 1 * 1.8),
	string.format("%.2f x %.2f x %.2f", torso.Size.X, torso.Size.Y, torso.Size.Z))

local rootPart = enemyParts["HumanoidRootPart"]
check("scales_enemy_root", near(rootPart.Size.X, 4), string.format("%.2f", rootPart.Size.X))

check("massless_and_query", torso.Massless == true and torso.CanQuery == true,
	tostring(torso.Massless) .. "/" .. tostring(torso.CanQuery))

check("accessory_untouched", not differs(enemyHat),
	string.format("hat %.2f", enemyHat.Size.X))

check("self_untouched_when_enemies_only", not differs(myParts["Torso"]),
	string.format("mine %.2f", myParts["Torso"].Size.X))

local outline = 0
for _, d in ipairs(enemyCharacter:GetDescendants()) do
	if d.ClassName == "Highlight" then outline += 1 end
end
check("outline_attached", outline == 1, outline .. " Highlight")

------------------------------------------------------------------------
-- 4. the game fights back: rewrite Size every frame, the expander must win
------------------------------------------------------------------------

local originals = {}
for name, part in pairs(enemyParts) do
	originals[part] = originalSize(part)
end

for _ = 1, 5 do
	-- what a client-side integrity loop does, right before our tick
	for part, size in pairs(originals) do
		part.Size = size
	end
	Services.RunService.RenderStepped:Fire(1 / 60)
	drain(1)
end

check("reapplies_after_revert", near(enemyParts["Torso"].Size.X, 3.6),
	string.format("%.2f tras 5 reverts", enemyParts["Torso"].Size.X))

------------------------------------------------------------------------
-- 5. revert scope -> restores EXACT original, not a default
------------------------------------------------------------------------

api.Config.Scope = "Self"
fireFrames(2)

local restoredExactly = true
for name, part in pairs(enemyParts) do
	local original = originalSize(part)
	if part.Size.X ~= original.X or part.Size.Y ~= original.Y or part.Size.Z ~= original.Z then
		restoredExactly = false
	end
end
check("restores_exact_original", restoredExactly, "tamaños de fábrica del rig")

local outlinesLeft = 0
for _, d in ipairs(enemyCharacter:GetDescendants()) do
	if d.ClassName == "Highlight" then outlinesLeft += 1 end
end
check("outline_removed_on_revert", outlinesLeft == 0, outlinesLeft .. " Highlight")

------------------------------------------------------------------------
-- 6. self scope keeps collision
------------------------------------------------------------------------

api.Config.Scope = "Self"
api.Config.KeepCollision = true
fireFrames(2)
check("self_scales", near(myParts["Torso"].Size.X, 3.6), string.format("%.2f", myParts["Torso"].Size.X))
check("self_keeps_collision", myParts["Torso"].CanCollide == true, tostring(myParts["Torso"].CanCollide))

api.Config.KeepCollision = false
fireFrames(2)
check("collision_can_be_dropped", myParts["Torso"].CanCollide == false, tostring(myParts["Torso"].CanCollide))
api.Config.KeepCollision = true
fireFrames(1)
check("collision_restored", myParts["Torso"].CanCollide == true, tostring(myParts["Torso"].CanCollide))

------------------------------------------------------------------------
-- 7. root-only mode and custom groups
------------------------------------------------------------------------

api.Config.Scope = "Enemies"
api.Config.PartMode = "Root"
fireFrames(2)
check("root_mode_only_root", differs(enemyParts["HumanoidRootPart"]) and not differs(enemyParts["Torso"]),
	string.format("root %.2f torso %.2f", enemyParts["HumanoidRootPart"].Size.X, enemyParts["Torso"].Size.X))

api.Config.PartMode = "Custom"
api.Config.UseRoot = false
api.Config.UseHead = true
api.Config.UseTorso = false
api.Config.UseLimb = false
fireFrames(2)
check("custom_mode_head_only",
	not differs(enemyParts["HumanoidRootPart"]) and differs(enemyParts["Head"]) and not differs(enemyParts["Torso"]),
	string.format("head %.2f", enemyParts["Head"].Size.X))

------------------------------------------------------------------------
-- 8. distance filter
------------------------------------------------------------------------

api.Config.PartMode = "Body"
api.Config.MaxDistance = 100
fireFrames(2)
check("distance_skips_far_player", not differs(farParts["Torso"]) and differs(enemyParts["Torso"]),
	string.format("cerca %.2f lejos %.2f", enemyParts["Torso"].Size.X, farParts["Torso"].Size.X))
api.Config.MaxDistance = 0
fireFrames(2)
check("distance_zero_means_all", differs(farParts["Torso"]), string.format("%.2f", farParts["Torso"].Size.X))

------------------------------------------------------------------------
-- 9. respawn
------------------------------------------------------------------------

local oldCharacter = enemyCharacter
enemyCharacter = makeRig("EnemyA", Vector3.new(0, 0, -40))
enemy.Parent = nil
enemy.Character = enemyCharacter
enemy.Parent = Players
enemy.CharacterAdded:Fire(enemyCharacter)
fireFrames(3)

local respawnPart
for _, d in ipairs(enemyCharacter:GetDescendants()) do
	if d.Name == "Torso" then respawnPart = d end
end
check("respawn_scales_new_rig", respawnPart and near(respawnPart.Size.X, 3.6),
	respawnPart and string.format("%.2f", respawnPart.Size.X) or "sin torso")

------------------------------------------------------------------------
-- 10. player leaves
------------------------------------------------------------------------

api.Config.Scope = "Enemies"
farEnemy.Parent = nil
fireFrames(3)
check("leaving_player_frees_parts", not differs(farParts["Torso"]),
	string.format("lejos %.2f", farParts["Torso"].Size.X))

------------------------------------------------------------------------
-- 11. unload restores everything
------------------------------------------------------------------------

local okUnload = pcall(api.Unload)
check("unload_runs", okUnload, "")
fireFrames(2)

local leftovers = 0
for _, character in ipairs({ myCharacter, enemyCharacter }) do
	for _, d in ipairs(character:GetDescendants()) do
		if d:IsA("BasePart") then
			local original = originalSize(d)
			if original and (d.Size.X ~= original.X or d.Size.Y ~= original.Y or d.Size.Z ~= original.Z) then
				leftovers += 1
			end
		end
		for _, d in ipairs(character:GetDescendants()) do
			if d.ClassName == "Highlight" then leftovers += 1 end
		end
	end
end
check("unload_restores_all", leftovers == 0, leftovers .. " partes/outlines fuera de lugar")
check("unload_clears_env", GENV.HITBOX == nil, tostring(GENV.HITBOX))
check("unload_closes_window", RAYFIELD.unloaded == true, tostring(RAYFIELD.unloaded))

------------------------------------------------------------------------
-- 12. loader path
------------------------------------------------------------------------

local loaderOK, loaderErr = pcall(__LOADER_RUN__)
check("loader_runs", loaderOK, loaderOK and "" or tostring(loaderErr))

local reloaded = GENV.HITBOX
check("loader_boots_payload", type(reloaded) == "table", tostring(reloaded))
if type(reloaded) == "table" then
	reloaded.Config.Enabled = true
	reloaded.Config.Scope = "Self"
	fireFrames(3)
	check("loader_payload_scales", near(myParts["Torso"].Size.X, 3.6),
		string.format("%.2f", myParts["Torso"].Size.X))
	pcall(reloaded.Unload)
	fireFrames(1)
	local back = myParts["Torso"].Size.X == 2
	check("loader_unload_restores", back, string.format("%.2f", myParts["Torso"].Size.X))
end

------------------------------------------------------------------------
-- 13. stray warnings
------------------------------------------------------------------------

local stray = {}
for _, w in ipairs(captured) do
	if not w:find("no se pudo descargar", 1, true)
		and not w:find("sin API de disco", 1, true)
		and not w:find("isfile", 1, true) then
		table.insert(stray, w)
	end
end
check("no_stray_warns", #stray == 0, table.concat(stray, " | "))
check("no_unknown_props", #Stub.unknownProps == 0, table.concat(Stub.unknownProps, ","))

print("DONE")
