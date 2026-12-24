--!strict
--[[
	MovementLock

	Holds the local character still for a cutscene (the gun reveal):
	WalkSpeed, JumpPower and JumpHeight go to 0, and Unlock puts back what they were. Each caller locks under its own key, and
	the character moves again only once every key is unlocked, so two
	cutscenes overlapping can't free it early. A character that respawned
	meanwhile keeps its fresh values.
]]

--//Services
local Players = game:GetService("Players")

type Saved = { Humanoid: Humanoid, WalkSpeed: number, JumpPower: number, JumpHeight: number }

local MovementLock = {}

local saved: Saved? = nil
local holders: { [string]: true } = {}

-- Stops the local character moving, under `key`.
function MovementLock.Lock(key: string)
	holders[key] = true
	if saved then
		return
	end
	local character = Players.LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end
	saved = {
		Humanoid = humanoid,
		WalkSpeed = humanoid.WalkSpeed,
		JumpPower = humanoid.JumpPower,
		JumpHeight = humanoid.JumpHeight,
	}
	humanoid.WalkSpeed = 0
	humanoid.JumpPower = 0
	humanoid.JumpHeight = 0
end

-- Releases `key`'s lock; the character moves again once no key holds it.
function MovementLock.Unlock(key: string)
	holders[key] = nil
	if next(holders) ~= nil then
		return
	end
	local old = saved
	saved = nil
	if old and old.Humanoid.Parent then
		old.Humanoid.WalkSpeed = old.WalkSpeed
		old.Humanoid.JumpPower = old.JumpPower
		old.Humanoid.JumpHeight = old.JumpHeight
	end
end

return MovementLock
