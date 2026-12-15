--!strict
--[[
	HuntState

	What every phase of a hunt shares: which phase the sequence is in, the
	instances it created (destroyed together when it ends), and Animate, the
	per-frame loop every phase's motion runs on.

	  Idle      not hunting
	  Entering  on the line, the gun-toss cutscene playing
	  Aiming    on the shooting line, looking down the valley for a target
	  Shooting  the shot is fired and the server is rolling it
	  Playing   bullet, hit, egg climb and hatch
	  Reveal    the animal's card, until it's dismissed
]]

--//Services
local RunService = game:GetService("RunService")

export type Phase = "Idle" | "Entering" | "Aiming" | "Shooting" | "Playing" | "Reveal"

local HuntState = {}

HuntState.Phase = "Idle" :: Phase

local tracked: { Instance } = {}

-- For checks after a yield: the phase may have moved on meanwhile (a death
-- cleans up), which comparing the field straight after setting it hides from
-- the type checker.
function HuntState.Is(phase: Phase): boolean
	return HuntState.Phase == phase
end

-- Keeps `instance` until the sequence ends.
function HuntState.Track<T>(instance: T): T
	table.insert(tracked, instance :: any)
	return instance
end

-- Calls `step` every frame for `duration` seconds with how far through it is
-- (0 to 1) and the seconds elapsed, ending on exactly 1. Stops early, returning
-- false, as soon as the sequence leaves `phase` (a death cleaned up).
function HuntState.Animate(phase: Phase, duration: number, step: (alpha: number, elapsed: number) -> ()): boolean
	local elapsed = 0
	while elapsed < duration do
		elapsed = math.min(elapsed + RunService.RenderStepped:Wait(), duration)
		if HuntState.Phase ~= phase then
			return false
		end
		step(elapsed / duration, elapsed)
	end
	return true
end

function HuntState.DestroyTracked()
	for _, instance in tracked do
		instance:Destroy()
	end
	table.clear(tracked)
end

return HuntState
