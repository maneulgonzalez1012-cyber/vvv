--!strict
-- VantaReady — tells clients the server is done setting up, so the boot
-- screen hands off on the real moment instead of running to its ceiling.
--
-- Transport is an attribute on ReplicatedStorage, not an event. An event
-- fired before the client subscribes is lost forever; an attribute is state,
-- so a late listener still sees it. This is the whole reason it works.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- false until setup completes. The boot screen reads this at mount, then
-- watches it change.
ReplicatedStorage:SetAttribute("VantaReady", false)

local function markReady()
	ReplicatedStorage:SetAttribute("VantaReady", true)
end

-- Default: ready on the next frame. Swap this for your own setup:
--
--	local Players = game:GetService("Players")
--	Players.PlayerAdded:Connect(function(player)
--		player:LoadCharacter()
--		-- ...other setup...
--		markReady()
--	end)
task.defer(markReady)
