--!strict
--[[
	RevealState

	What every phase of the gun reveal (WeaponRevealController) shares: which
	reveal is the current one, the Reveal record the phases pass along, and
	Animate, the per-frame loop their motion runs on.

	A new purchase, a death or an error moves the session on, and whatever was
	playing under the old one stops at its next check.
]]

--//Services
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

--//Modules
local RevealDisplay = require(script.Parent.RevealDisplay)

-- One reveal, from the purchase to the weapon landing in the hand.
export type Reveal = {
	Session: number,
	WeaponId: string,
	Character: Model,
	Humanoid: Humanoid,
	Root: BasePart,
	-- Everything it puts in the world, destroyed with it.
	Folder: Folder,
	-- The world's dimming (in Lighting).
	Dim: ColorCorrectionEffect,
	Display: RevealDisplay.Display?,
	-- Where the weapon shows, the camera's view of it, and the view to go back to.
	WeaponPosition: Vector3,
	View: CFrame,
	StartView: CFrame,
}

local RevealState = {}

local session = 0

-- Starts a new session, ending the one before it, and returns its number.
function RevealState.Begin(): number
	session += 1
	return session
end

-- Ends whatever is playing.
function RevealState.Abandon()
	session += 1
end

function RevealState.IsCurrent(mySession: number): boolean
	return session == mySession
end

function RevealState.Eased(alpha: number, style: Enum.EasingStyle, direction: Enum.EasingDirection?): number
	return TweenService:GetValue(alpha, style, direction or Enum.EasingDirection.Out)
end

-- Calls step(alpha, dt) every frame for `duration`, alpha 0 to 1. Returns
-- false early if the session ended.
function RevealState.Animate(mySession: number, duration: number, step: (alpha: number, dt: number) -> ()): boolean
	local start = os.clock()
	local last = start
	while true do
		if session ~= mySession then
			return false
		end
		local now = os.clock()
		local alpha = if duration > 0 then math.min(1, (now - start) / duration) else 1
		step(alpha, now - last)
		last = now
		if alpha >= 1 then
			return true
		end
		RunService.RenderStepped:Wait()
	end
end

return RevealState
