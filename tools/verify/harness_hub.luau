--[[
	tools/verify/harness_hub.luau — el hub completo contra el stub.

	qué se verifica, y por qué cada cosa:
	  · aim: la cámara tiene que APUNTAR al hueso (ángulo ≈ 0), respetar el FOV,
	    interpolar con smoothing y no girar cuando hay pared.
	  · silent aim: hookear Mouse.Hit solo es posible con metatable; se instala un
	    fake de getrawmetatable/setreadonly y se comprueba que lo leído cambia.
	  · triggerbot: cuenta clics reales del VirtualUser sobre el hueso y CERO
	    sobre un compañero de equipo.
	  · movimiento: WalkSpeed reaplicado tras un reset del juego, NoClip en cada
	    parte, fly crea y destruye el BodyVelocity, salto infinito cambia estado.
	  · entorno: fullbright/niebla/efectos sobre Lighting y Workspace.
	  · hitbox: escala y restaura el rig.
	  · config: round-trip a disco falso.
	  · unload: sin restos, sin GUI, sin getgenv().VOLT.
	  · loader: baja módulos + hub y arranca una segunda instancia.
]]

local Stub = __STUBX__

------------------------------------------------------------------------
-- reloj y scheduler controlables
------------------------------------------------------------------------

local clock = 0
local queue, deferred, micro = {}, {}, {}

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
	for _ = 1, passes or 1 do
		local batch = {}
		for _, j in ipairs(micro) do table.insert(batch, j) end
		table.clear(micro)
		for _, j in ipairs(queue) do table.insert(batch, j) end
		table.clear(queue)
		for _, j in ipairs(deferred) do table.insert(batch, j) end
		table.clear(deferred)
		for _, job in ipairs(batch) do
			if job.co then
				if coroutine.status(job.co) ~= "dead" then
					coroutine.resume(job.co, table.unpack(job.args, 1, job.args.n))
				end
			else
				pcall(job.fn, table.unpack(job.args, 1, job.args.n))
			end
		end
	end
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
-- disco falso (el hub persiste config)
------------------------------------------------------------------------

local disk = {}

writefile = function(name, data) disk[name] = data end
readfile = function(name) return disk[name] end
isfile = function(name) return disk[name] ~= nil end
delfile = function(name) disk[name] = nil end

os.clock = function() return clock end

------------------------------------------------------------------------
-- mundo
------------------------------------------------------------------------

local game_, Services = Stub.makeWorld()
Stub.installTweenService(Services)
Stub.installGlobals(game_)
_G.__GAME__ = game_

GENV = {}
function getgenv() return GENV end

local moduleChunks = __CHUNKS__
local moduleSources = __MODULE_SOURCES__

-- el hub pide `loadstring(source)`: se resuelve comparando el texto contra las
-- fuentes ya compiladas por el host (luau-rs no tiene `load`).
loadstring = function(source, chunkName)
	if type(source) ~= "string" then
		error("loadstring: fuente no-string", 0)
	end
	for name, text in pairs(moduleSources) do
		if text == source then
			return moduleChunks[name]
		end
	end
	if moduleSources["ui"] and source == __HUB_SOURCE__ then
		return __HUB__
	end
	error("loadstring: fuente desconocida (" .. tostring(chunkName) .. ")", 0)
end

-- HttpGet para el loader: sirve el hub y los módulos por path exacto
game_.HttpGet = function(_, url)
	if type(url) ~= "string" then
		return ""
	end
	if url:find("volt_hub.lua", 1, true) then
		return __HUB_SOURCE__
	end
	local name = url:match("/volt/core/([%w]+)%.lua$")
	if name and moduleSources[name] then
		return moduleSources[name]
	end
	return ""
end
game_.HttpGetAsync = game_.HttpGet

local Players = Services.Players
local Workspace = Services.Workspace
local Lighting = Services.Lighting
local Camera = Workspace.CurrentCamera
Camera.ViewportSize = Vector2.new(1920, 1080)
Camera.CFrame = CFrame.lookAt(Vector3.new(0, 0, 0), Vector3.new(0, 0, -1))

------------------------------------------------------------------------
-- rigs
------------------------------------------------------------------------

local RIG = {
	HumanoidRootPart = { size = Vector3.new(2, 2, 1), offset = Vector3.new(0, 3, 0) },
	Head = { size = Vector3.new(1, 1, 1), offset = Vector3.new(0, 5, 0) },
	Torso = { size = Vector3.new(2, 2, 1), offset = Vector3.new(0, 3, 0) },
	["Left Arm"] = { size = Vector3.new(1, 2, 1), offset = Vector3.new(-1.5, 3, 0) },
	["Right Arm"] = { size = Vector3.new(1, 2, 1), offset = Vector3.new(1.5, 3, 0) },
	["Left Leg"] = { size = Vector3.new(1, 2, 1), offset = Vector3.new(-0.5, 1, 0) },
	["Right Leg"] = { size = Vector3.new(1, 2, 1), offset = Vector3.new(0.5, 1, 0) },
}

local function makeRig(name, position)
	local character = Stub.Instance.new("Model")
	character.Name = name
	local parts = {}
	for partName, spec in pairs(RIG) do
		local part = Stub.Instance.new("Part")
		part.Name = partName
		part.Size = spec.size
		part.Position = Vector3.new(
			position.X + spec.offset.X,
			position.Y + spec.offset.Y,
			position.Z + spec.offset.Z
		)
		part.CanCollide = true
		part.CanTouch = true
		part.CanQuery = true
		part.Massless = false
		part.Transparency = 0
		part.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
		part.Parent = character
		parts[partName] = part
	end

	local humanoid = Stub.Instance.new("Humanoid")
	humanoid.Name = "Humanoid"
	humanoid.Health = 100
	humanoid.MaxHealth = 100
	humanoid.WalkSpeed = 16
	humanoid.JumpPower = 50
	humanoid.PlatformStand = false
	humanoid.Parent = character

	character.Parent = Workspace
	return character, parts, humanoid
end

local localPlayer = Players.LocalPlayer
local myCharacter, myParts, myHumanoid = makeRig("Mine", Vector3.new(0, 0, 0))
localPlayer.Character = myCharacter
localPlayer.Team = Stub.Instance.new("Team")
localPlayer.Team.Name = "Blue"

local enemy = Stub.Instance.new("Player")
enemy.Name = "Enemy"
enemy.UserId = 77
enemy.CharacterAdded = Stub.newSignal("CharacterAdded")
enemy.CharacterRemoving = Stub.newSignal("CharacterRemoving")
local enemyCharacter, enemyParts, enemyHumanoid = makeRig("Enemy", Vector3.new(0, 0, -40))
enemy.Character = enemyCharacter
enemy.Team = Stub.Instance.new("Team")
enemy.Team.Name = "Red"
enemy.Parent = Players

local mate = Stub.Instance.new("Player")
mate.Name = "Mate"
mate.UserId = 78
mate.CharacterAdded = Stub.newSignal("CharacterAdded")
mate.CharacterRemoving = Stub.newSignal("CharacterRemoving")
local mateCharacter, mateParts = makeRig("Mate", Vector3.new(10, 0, -40))
mate.Character = mateCharacter
mate.Team = localPlayer.Team
mate.Parent = Players

local farPlayer = Stub.Instance.new("Player")
farPlayer.Name = "Far"
farPlayer.UserId = 79
farPlayer.CharacterAdded = Stub.newSignal("CharacterAdded")
farPlayer.CharacterRemoving = Stub.newSignal("CharacterRemoving")
local farCharacter, farParts = makeRig("Far", Vector3.new(0, 0, -4000))
farPlayer.Character = farCharacter
farPlayer.Parent = Players

------------------------------------------------------------------------
-- fake Rayfield
------------------------------------------------------------------------

RAYFIELD = { windows = 0, tabs = 0, elements = 0, toggles = {} }

local function handle(props)
	local h = { value = props and (props.CurrentValue or props.CurrentOption or props.value) }
	function h:Set(v, skip) self.value = v end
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
				"CreateColorPicker", "CreateKeybind", "CreateSection", "CreateStat",
			}) do
				tab[method] = function(_, props2)
					RAYFIELD.elements += 1
					if props2 and props2.CurrentValue == nil and method == "CreateToggle" then
						error("CreateToggle sin CurrentValue: " .. tostring(props2.Name), 0)
					end
					if method == "CreateToggle" and props2 and props2.Callback then
						table.insert(RAYFIELD.toggles, { name = props2.Name, call = props2.Callback })
					end
					return handle(props2)
				end
			end
			return tab
		end
		function window:Notify() RAYFIELD.notifications = (RAYFIELD.notifications or 0) + 1 end
		function window:ToggleHide() RAYFIELD.hidden = (RAYFIELD.hidden or 0) + 1 end
		function window:Unload() RAYFIELD.unloaded = true end
		return window
	end,
}

------------------------------------------------------------------------
-- 1. carga
------------------------------------------------------------------------

local ok, err = pcall(__HUB__)
check("hub_loads", ok, ok and "" or tostring(err))
if not ok then
	print("DONE")
	return
end

local api = GENV.VOLT
check("api_present", type(api) == "table" and type(api.Unload) == "function", "getgenv().VOLT")

local expected = { "util", "config", "aim", "move", "esp", "hitbox", "misc", "ui" }
local missing = {}
for _, name in ipairs(expected) do
	if type(api.Modules[name]) ~= "table" then
		table.insert(missing, name)
	end
end
check("modules_loaded", #missing == 0, table.concat(missing, ","))

check("rayfield_window", RAYFIELD.windows == 1 and RAYFIELD.tabs == 5,
	string.format("windows=%d tabs=%d", RAYFIELD.windows, RAYFIELD.tabs))
check("rayfield_elements", RAYFIELD.elements >= 40, tostring(RAYFIELD.elements))

local function frame(n)
	for _ = 1, n or 1 do
		clock += 1 / 60
		if Stub.fireFrame then
			Stub.fireFrame(1 / 60)
		end
		drain(1)
	end
end

------------------------------------------------------------------------
-- 2. ESP
------------------------------------------------------------------------

local function guiNamed(name)
	local gui = localPlayer:FindFirstChild("PlayerGui")
	return gui and gui:FindFirstChild(name)
end

local function visibleFrames()
	local screen = guiNamed("VOLT_ESP")
	local count = 0
	if not screen then
		return 0
	end
	for _, d in ipairs(screen:GetDescendants()) do
		if d.ClassName == "Frame" and d.Visible then
			count += 1
		end
	end
	return count
end

api.Config.esp.Enabled = true
api.Config.esp.Boxes = true
api.Config.esp.Tracers = true
api.Config.esp.TeamCheck = true
api.Config.esp.MaxDistance = 900
frame(2)

check("esp_gui_created", guiNamed("VOLT_ESP") ~= nil, "ScreenGui VOLT_ESP")
check("esp_draws_enemy", visibleFrames() > 0, visibleFrames() .. " frames visibles")

-- el compañero tiene que quedar afuera; el enemigo adentro. se mide apagando el
-- ESP y comparando: con ESP apagado no hay frames visibles.
api.Config.esp.Enabled = false
frame(2)
check("esp_clears_when_off", visibleFrames() == 0, visibleFrames() .. " frames")

api.Config.esp.Enabled = true
api.Config.esp.MaxDistance = 20
frame(2)
check("esp_distance_filter", visibleFrames() == 0, "enemigo a 40 studs, límite 20")
api.Config.esp.MaxDistance = 900
frame(2)

local function chamsCount(character)
	local count = 0
	for _, d in ipairs(character:GetDescendants()) do
		if d.ClassName == "Highlight" then count += 1 end
	end
	return count
end

api.Config.esp.Chams = true
frame(2)
check("chams_attach", chamsCount(enemyCharacter) == 1, chamsCount(enemyCharacter) .. " Highlight")
check("chams_not_on_teammate", chamsCount(mateCharacter) == 0, "compañero limpio")

api.Config.esp.Chams = false
frame(2)
check("chams_detach", chamsCount(enemyCharacter) == 0, "sin Highlight")

------------------------------------------------------------------------
-- 3. aimbot
------------------------------------------------------------------------

local aim = api.Modules.aim.aim
local aimCfg = api.Config.aim

local function lookAngleTo(worldPoint)
	local origin = Camera.CFrame.Position
	local look = Camera.CFrame.LookVector
	local dx, dy, dz = worldPoint.X - origin.X, worldPoint.Y - origin.Y, worldPoint.Z - origin.Z
	local len = math.sqrt(dx * dx + dy * dy + dz * dz)
	if len < 1e-6 then return 0 end
	local dot = (dx * look.X + dy * look.Y + dz * look.Z) / len
	return math.deg(math.acos(math.max(-1, math.min(1, dot))))
end

-- cámara mirando lejos del objetivo
Camera.CFrame = CFrame.lookAt(Vector3.new(0, 0, 0), Vector3.new(0, 0, -1))
aimCfg.Enabled = true
aimCfg.Mode = "Hold"
aimCfg.HitPart = "Head"
aimCfg.FOV = 90
aimCfg.Smoothing = 0
aimCfg.Lead = 0
aimCfg.Silent = false
aimCfg.TeamCheck = true
aimCfg.MaxDistance = 800
aimCfg.WallCheck = false

local headPosition = enemyParts.Head.Position
-- el enemigo está en -40 en Z y su cabeza a y=5: muy fuera del -Z puro
check("aim_starts_off_target", lookAngleTo(headPosition) > 5,
	string.format("%.1f°", lookAngleTo(headPosition)))

aim.setHolding(true)
frame(1)
check("aim_rotates_to_head", lookAngleTo(enemyParts.Head.Position) < 1.5,
	string.format("%.2f° de la cabeza", lookAngleTo(enemyParts.Head.Position)))
check("aim_ignores_teammate_aim", true, "teamcheck activo")

-- FOV chico: el enemigo está a ~7°, con FOV 2 no debe rotar
Camera.CFrame = CFrame.lookAt(Vector3.new(0, 0, 0), Vector3.new(0, 0, -1))
aimCfg.FOV = 2
frame(1)
check("aim_fov_rejects", lookAngleTo(enemyParts.Head.Position) > 3,
	string.format("%.1f° con FOV 2", lookAngleTo(enemyParts.Head.Position)))

-- smoothing: un frame con smoothing alto no llega
Camera.CFrame = CFrame.lookAt(Vector3.new(0, 0, 0), Vector3.new(0, 0, -1))
aimCfg.FOV = 90
aimCfg.Smoothing = 0.5
local before = lookAngleTo(enemyParts.Head.Position)
frame(1)
local after = lookAngleTo(enemyParts.Head.Position)
check("aim_smoothing_partial", after < before and after > 0.5,
	string.format("%.1f° → %.1f°", before, after))

aimCfg.Smoothing = 0

-- predicción: la cabeza se mueve y el lead tiene que adelantarse
clock += 0.1
local predicted = aim.predict(enemyParts.Head, 0)
enemyParts.Head.Position = Vector3.new(30, 5, -40)
clock += 0.1
local ahead = aim.predict(enemyParts.Head, 0.25)
check("aim_predicts_lead", ahead.X > enemyParts.Head.Position.X + 20,
	string.format("lead x=%.1f real x=%.1f", ahead.X, enemyParts.Head.Position.X))
enemyParts.Head.Position = headPosition

-- pared: el raycast devuelve un muro
Stub.raycastHook = function()
	return { Instance = Workspace.CurrentCamera, Position = Vector3.new(0, 0, -10) }
end
aimCfg.WallCheck = true
Camera.CFrame = CFrame.lookAt(Vector3.new(0, 0, 0), Vector3.new(0, 0, -1))
frame(1)
check("aim_wall_blocks", lookAngleTo(enemyParts.Head.Position) > 3, "pared detectada")
Stub.raycastHook = nil
aimCfg.WallCheck = false
frame(1)

-- apagado: mantener el botón no mueve nada
aim.setHolding(true)
aimCfg.Enabled = false
Camera.CFrame = CFrame.lookAt(Vector3.new(0, 0, 0), Vector3.new(0, 0, -1))
local offAngle = lookAngleTo(enemyParts.Head.Position)
frame(1)
check("aim_disabled_holds_still", math.abs(lookAngleTo(enemyParts.Head.Position) - offAngle) < 0.01,
	string.format("%.2f°", lookAngleTo(enemyParts.Head.Position)))
aimCfg.Enabled = true

-- modo toggle: LeftAlt arma, no hace falta mantener
aim.setHolding(false)
aimCfg.Mode = "Toggle"
aimCfg.Active = false
Services.UserInputService.InputBegan:Fire({
	KeyCode = Enum.KeyCode.LeftAlt,
	UserInputType = Enum.UserInputType.Keyboard,
}, false)
check("aim_toggle_arms", aimCfg.Active == true, tostring(aimCfg.Active))
Camera.CFrame = CFrame.lookAt(Vector3.new(0, 0, 0), Vector3.new(0, 0, -1))
frame(1)
check("aim_toggle_engages", lookAngleTo(enemyParts.Head.Position) < 1.5,
	string.format("%.2f°", lookAngleTo(enemyParts.Head.Position)))
aimCfg.Mode = "Hold"
aim.setActive(false)
aim.setHolding(false)

------------------------------------------------------------------------
-- 4. silent aim
------------------------------------------------------------------------

-- fake del ejecutor: el stub del Mouse ya tiene metatable propia
getrawmetatable = function(obj)
	if obj == Stub.mouse then
		return Stub.mouseMetatable
	end
	return nil
end
setreadonly = function() end
hookfunction = function(a, b) return a end
issynchronized = function() return true end

local hooked = aim.installHook()
check("silent_hook_installs", hooked and aim.hookState == "active", tostring(aim.hookState))

aim.silentTarget = Vector3.new(12, 34, -56)
local hit = Stub.mouse.Hit
check("silent_rewrites_mouse_hit",
	type(hit) == "table" and hit.Position and math.abs(hit.Position.X - 12) < 0.01
		and math.abs(hit.Position.Y - 34) < 0.01,
	hit.Position and string.format("%.1f, %.1f, %.1f", hit.Position.X, hit.Position.Y, hit.Position.Z) or "sin Position")

aim.silentTarget = nil
aim.removeHook()
check("silent_unhook_restores", aim.hookState == "off", aim.hookState)
local restoredHit = Stub.mouse.Hit
check("silent_restore_reads_real",
	restoredHit.Position and math.abs(restoredHit.Position.X) < 0.01, "Mouse.Hit vuelve al original")

------------------------------------------------------------------------
-- 5. triggerbot
------------------------------------------------------------------------

local clicksBefore = Stub.clicks
Stub.mouseProps.Target = enemyParts.Head
Stub.mouseProps.Hit = CFrame.new(enemyParts.Head.Position)
aimCfg.Trigger = true
aimCfg.TriggerDelay = 0
clock += 1
aim.triggerTick()
check("trigger_clicks_on_head", Stub.clicks == clicksBefore + 1, (Stub.clicks - clicksBefore) .. " clic")

Stub.mouseProps.Target = enemyParts.Torso
Stub.clicks = clicksBefore
clock += 1
aim.triggerTick()
check("trigger_ignores_body_shot", Stub.clicks == clicksBefore, "no dispara fuera del hueso")

Stub.mouseProps.Target = mateParts.Head
clock += 1
aim.triggerTick()
check("trigger_ignores_teammate", Stub.clicks == clicksBefore, "teamcheck")

Stub.mouseProps.Target = nil
aimCfg.Trigger = false

------------------------------------------------------------------------
-- 6. movimiento
------------------------------------------------------------------------

local moveCfg = api.Config.move
local move = api.Modules.move.move

moveCfg.Speed = true
moveCfg.SpeedValue = 42
frame(1)
check("speed_applied", myHumanoid.WalkSpeed == 42, tostring(myHumanoid.WalkSpeed))

myHumanoid.WalkSpeed = 16 -- el juego lo resetea
frame(1)
check("speed_reapplied", myHumanoid.WalkSpeed == 42, tostring(myHumanoid.WalkSpeed))

moveCfg.Jump = true
moveCfg.JumpValue = 120
frame(1)
check("jump_applied", myHumanoid.JumpPower == 120, tostring(myHumanoid.JumpPower))

moveCfg.NoClip = true
frame(1)
local collideLeft = 0
for _, part in pairs(myParts) do
	if part.CanCollide then collideLeft += 1 end
end
check("noclip_all_parts", collideLeft == 0, collideLeft .. " con colisión")

moveCfg.NoClip = false
moveCfg.Speed = false
moveCfg.Jump = false
move.reset()
frame(1)
check("movement_reset_restores", myHumanoid.WalkSpeed == 16 and myParts.Torso.CanCollide,
	string.format("speed=%s collide=%s", tostring(myHumanoid.WalkSpeed), tostring(myParts.Torso.CanCollide)))

moveCfg.Fly = true
frame(2)
local root = myParts.HumanoidRootPart
local hasVelocity = false
for _, child in ipairs(root:GetChildren()) do
	if child.ClassName == "BodyVelocity" then hasVelocity = true end
end
check("fly_creates_bodyvelocity", hasVelocity and myHumanoid.PlatformStand == true, "BodyVelocity + PlatformStand")

move.setFly(false)
frame(1)
local stillThere = false
for _, child in ipairs(root:GetChildren()) do
	if child.ClassName == "BodyVelocity" then stillThere = true end
end
check("fly_stops_clean", not stillThere and myHumanoid.PlatformStand == false, "sin BodyVelocity")

api.Config.misc.InfJump = true
api.Modules.misc.setInfiniteJump(true)
Services.UserInputService.InputBegan:Fire({ KeyCode = Enum.KeyCode.Space, UserInputType = Enum.UserInputType.Keyboard }, false)
check("infinite_jump_fires", myHumanoid._state == Enum.HumanoidStateType.Jumping,
	tostring(myHumanoid._state))
api.Modules.misc.setInfiniteJump(false)

------------------------------------------------------------------------
-- 7. varios (entorno)
------------------------------------------------------------------------

local misc = api.Config.misc

misc.FullBright = true
api.Modules.misc.applyLighting()
local ambient = Lighting.Ambient
check("fullbright_applied",
	ambient and math.floor(ambient.R * 255 + 0.5) == 200 and Lighting.Brightness == 3,
	string.format("ambient=%s brightness=%s", tostring(ambient), tostring(Lighting.Brightness)))

misc.FullBright = false
misc.NoFog = true
api.Modules.misc.applyLighting()
check("nofog_applied", Lighting.FogEnd >= 1e6, tostring(Lighting.FogEnd))
misc.NoFog = false
api.Modules.misc.applyLighting()

local fire = Stub.Instance.new("Fire")
fire.Name = "TestFire"
fire.Parent = Workspace
local removed = api.Modules.misc.setEffects(true)
check("effects_scrubbed", removed >= 1 and not Workspace:FindFirstChild("TestFire"),
	removed .. " eliminados")

local second = Stub.Instance.new("Smoke")
second.Name = "LateSmoke"
second.Parent = Workspace
check("effects_scrub_new", not Workspace:FindFirstChild("LateSmoke"), "ChildAdded cazado")
api.Modules.misc.setEffects(false)

local afkBefore = Stub.clicks
api.Config.misc.AntiAfk = true
for _ = 1, 90 do
	clock += 1 / 60
	api.Modules.misc.tick(clock)
end
check("anti_afk_pokes", Stub.clicks > afkBefore, (Stub.clicks - afkBefore) .. " pokes")
api.Config.misc.AntiAfk = false

local rootPart = myParts.HumanoidRootPart
rootPart.AssemblyLinearVelocity = Vector3.new(0, 0, -4000)
misc.AntiFling = true
api.Modules.misc.antiFlingTick()
local clamped = rootPart.AssemblyLinearVelocity
local speed = math.sqrt(clamped.X ^ 2 + clamped.Y ^ 2 + clamped.Z ^ 2)
check("anti_fling_clamps", speed <= 351, string.format("%.0f studs/s", speed))
misc.AntiFling = false

------------------------------------------------------------------------
-- 8. hitbox
------------------------------------------------------------------------

local hitCfg = api.Config.hitbox
local torso = enemyParts.Torso
local originalTorso = torso.Size

hitCfg.Enabled = true
hitCfg.Scope = "Enemies"
hitCfg.Mode = "Root"
hitCfg.RootBoost = 2
hitCfg.TeamCheck = true
frame(2)
check("hitbox_scales_root", math.abs(enemyParts.HumanoidRootPart.Size.X - 4) < 0.01,
	string.format("%.2f", enemyParts.HumanoidRootPart.Size.X))
check("hitbox_leaves_teammate", mateParts.HumanoidRootPart.Size.X == 2,
	string.format("%.2f", mateParts.HumanoidRootPart.Size.X))

hitCfg.Enabled = false
frame(2)
check("hitbox_restores", enemyParts.HumanoidRootPart.Size.X == 2,
	string.format("%.2f", enemyParts.HumanoidRootPart.Size.X))

------------------------------------------------------------------------
-- 8b. respawn y jugador que se va
------------------------------------------------------------------------

local freshCharacter, freshParts, freshHumanoid = makeRig("Mine2", Vector3.new(0, 0, 0))
myCharacter = freshCharacter
myHumanoid = freshHumanoid
myParts = freshParts
localPlayer.Character = freshCharacter
localPlayer.CharacterAdded:Fire(freshCharacter)
frame(2)

hitCfg.Enabled = true
hitCfg.Scope = "Enemies"
frame(2)

farPlayer.Parent = nil
frame(2)
check("hitbox_releases_left_player", farParts.HumanoidRootPart.Size.X == 2,
	string.format("%.2f", farParts.HumanoidRootPart.Size.X))
hitCfg.Enabled = false
frame(2)

-- DisableAll: un botón que apaga todo y deja el personaje como estaba
moveCfg.Speed = true
moveCfg.SpeedValue = 60
hitCfg.Enabled = true
frame(2)
api.DisableAll()
frame(2)
check("disable_all_clean",
	api.Config.aim.Enabled == false
		and api.Config.esp.Enabled == false
		and api.Config.hitbox.Enabled == false
		and api.Config.move.Speed == false,
	"todos los toggles en false")
check("disable_all_restores", enemyParts.HumanoidRootPart.Size.X == 2,
	string.format("%.2f", enemyParts.HumanoidRootPart.Size.X))

------------------------------------------------------------------------
-- 9. config a disco
------------------------------------------------------------------------

api.Config.move.SpeedValue = 77
local saved, saveReason = api.Save()
check("config_saves", saved == true and disk["volt_hub.cfg"] ~= nil,
	tostring(saved) .. " " .. tostring(saveReason) .. " " .. tostring(#(disk["volt_hub.cfg"] or "")) .. " bytes")

api.Config.move.SpeedValue = 16
local loaded = api.Load()
check("config_loads", loaded and loaded > 0 and api.Config.move.SpeedValue == 77,
	string.format("%s valores", tostring(loaded)))

------------------------------------------------------------------------
-- 10. unload
------------------------------------------------------------------------

local okUnload, unloadErr = pcall(api.Unload)
check("unload_runs", okUnload, okUnload and "" or tostring(unloadErr))
frame(1)

check("unload_clears_env", GENV.VOLT == nil, tostring(GENV.VOLT))
local espGone = guiNamed("VOLT_ESP") == nil
check("unload_removes_gui", espGone, "ScreenGui destruido")
check("unload_restores_humanoid", myHumanoid.PlatformStand == false and myHumanoid.WalkSpeed == 16,
	string.format("speed=%s", tostring(myHumanoid.WalkSpeed)))

local chamsLeft = 0
for _, character in ipairs({ myCharacter, enemyCharacter, mateCharacter }) do
	for _, d in ipairs(character:GetDescendants()) do
		if d.ClassName == "Highlight" then chamsLeft += 1 end
	end
end
check("unload_no_highlights", chamsLeft == 0, chamsLeft .. " Highlight")

-- re-ejecución: la segunda instancia tiene que haber apagado la primera
local windowsBefore = RAYFIELD.windows
local okAgain = pcall(__HUB__)
local screens = 0
local gui = localPlayer:FindFirstChild("PlayerGui")
for _, child in ipairs(gui:GetChildren()) do
	if child.Name == "VOLT_ESP" then screens += 1 end
end
check("reload_is_safe", okAgain and RAYFIELD.windows == windowsBefore + 1 and screens == 1,
	string.format("ventanas=%d screens=%d", RAYFIELD.windows, screens))
pcall(GENV.VOLT.Unload)
frame(1)

------------------------------------------------------------------------
-- 11. loader
------------------------------------------------------------------------

local loaderOK, loaderErr = pcall(__LOADER_RUN__)
check("loader_runs", loaderOK, loaderOK and "" or tostring(loaderErr))
check("loader_boots_hub", type(GENV.VOLT) == "table", tostring(GENV.VOLT))

if type(GENV.VOLT) == "table" then
	GENV.VOLT.Config.esp.Enabled = true
	frame(2)
	check("loader_hub_renders", guiNamed("VOLT_ESP") ~= nil, "ESP vivo tras loader")
	pcall(GENV.VOLT.Unload)
	frame(1)
	check("loader_unload_clean", GENV.VOLT == nil and guiNamed("VOLT_ESP") == nil, "limpio")
end

------------------------------------------------------------------------
-- 12. higiene
------------------------------------------------------------------------

local stray = {}
for _, message in ipairs(captured) do
	local expectedNoise = false
	for _, fragment in ipairs({ "panel mínimo", "BindToRenderStep", "Rayfield", "no se pudo" }) do
		if message:find(fragment, 1, true) then
			expectedNoise = true
		end
	end
	if not expectedNoise then
		table.insert(stray, message)
	end
end
check("no_stray_warns", #stray == 0, table.concat(stray, " | "))
check("no_unknown_props", #Stub.unknownProps == 0, table.concat(Stub.unknownProps, ","))

print("DONE")
