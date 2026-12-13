-- Vanta — Rayfield Gen 2 GUI con WalkSpeed (Roblox / executor)
--
-- Loadstring (una línea):
--   loadstring(game:HttpGet("https://raw.githubusercontent.com/maneulgonzalez1012-cyber/vvv/arena/db48e9ad-vvv/examples/rayfield_walkspeed.lua"))()
--
-- Rayfield Gen 2 se carga desde https://sirius.menu/gen2 (build stable oficial,
-- repo SiriusSoftwareLtd/rayfield-gen2). La API usada aquí fue verificada contra
-- example.client.luau y docs.sirius.menu/rayfield-gen2 (CreateWindow/CreateTab/
-- CreateSection/CreateSlider, configuration autoSave/autoLoad).

local Rayfield = loadstring(game:HttpGet("https://sirius.menu/gen2"))()

local Players = game:GetService("Players")
local LocalPlayer = Players.LocalPlayer

local DEFAULT_WALKSPEED = 16
local CurrentWalkSpeed = DEFAULT_WALKSPEED

local function GetHumanoid()
	local Character = LocalPlayer.Character
	if not Character then
		return nil
	end
	return Character:FindFirstChildOfClass("Humanoid")
end

local function ApplyWalkSpeed()
	local Humanoid = GetHumanoid()
	if Humanoid then
		Humanoid.WalkSpeed = CurrentWalkSpeed
	end
end

local window = Rayfield:CreateWindow({
	name = "Vanta",
	subtitle = "Rayfield Gen 2",
	sidebarLayout = true,
	configuration = {
		autoSave = true,
		autoLoad = true,
		fileName = "VantaWalkSpeed",
	},
})

local PlayerTab = window:CreateTab({ name = "Player" })

PlayerTab:CreateSection({ name = "Movement" })

PlayerTab:CreateSlider({
	name = "WalkSpeed",
	description = "Velocidad de movimiento del personaje.",
	range = { 16, 250 },
	increment = 1,
	value = DEFAULT_WALKSPEED,
	suffix = "Speed",
	flag = "WalkSpeed",
	callback = function(Value)
		CurrentWalkSpeed = Value
		ApplyWalkSpeed()
	end,
})

-- autoLoad aplica el valor guardado disparando el callback; sin config,
-- CurrentWalkSpeed sigue en el default y esto lo fija en el Humanoid actual.
ApplyWalkSpeed()

-- El Humanoid del respawn vuelve a 16; reaplica el valor elegido.
local function BindCharacter(Character)
	local Humanoid = Character:WaitForChild("Humanoid", 10)
	if Humanoid then
		Humanoid.WalkSpeed = CurrentWalkSpeed
	end
end

LocalPlayer.CharacterAdded:Connect(BindCharacter)

if LocalPlayer.Character then
	task.spawn(BindCharacter, LocalPlayer.Character)
end
