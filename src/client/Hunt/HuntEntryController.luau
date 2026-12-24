--!strict
--[[
	HuntEntryController

	Entry: the cutscene between stepping onto the shooting line and aiming.
	The camera stands in front of the player looking back at them; they flick
	the gun straight up, it spins end over end with a trail behind it while
	the camera tilts (and cranes) up after it, then it drops back into the
	raised hand with a slap, a light shake and an FOV kick, and the arm
	brings it down into the hold. A click, tap, Space or gamepad A skips
	ahead to just before the catch, so the payoff still plays.

	The whole thing is one timeline, a function of the seconds `t` since it
	started (HuntEntryConfig): every frame poses the arm (HuntArmPose) and
	places the flying gun (HuntTossedGun) for `t`, and the one-off beats
	(release, each spin's whoosh, the catch) fire as `t` crosses them, even
	when a skip jumps over them.

	HuntController letterboxes it and hides the cuts in and out behind circle
	transitions. It runs in the "Entering" phase and bails out (cleaned up) if
	that ends, as on a death.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

--//Configs
local HuntEntryConfig = require(ReplicatedStorage.Shared.Configs.HuntEntryConfig)

--//Packages
local HapticUtils = require(ReplicatedStorage.Shared.Packages.HapticUtils)
local TweenUtils = require(ReplicatedStorage.Shared.Packages.TweenUtils)

--//Controllers
local CameraShakeController = require(script.Parent.Parent.Camera.CameraShakeController)

--//Modules
local HuntArmPose = require(script.Parent.HuntArmPose)
local HuntCamera = require(script.Parent.HuntCamera)
local HuntInput = require(script.Parent.HuntInput)
local HuntSounds = require(script.Parent.HuntSounds)
local HuntState = require(script.Parent.HuntState)
local HuntTossedGun = require(script.Parent.HuntTossedGun)

local Ease = TweenUtils.Ease
local Config = HuntEntryConfig

local HuntEntryController = {}

-- Seconds into the cutscene each beat lands.
type Timeline = { Throw: number, Release: number, Catch: number, End: number }

-- Where the flying gun is this frame, for the camera to follow; nil while
-- it's in the hand.
local flyingPosition: Vector3? = nil
local skipRequested = false

local function GetTimeline(): Timeline
	local release = Config.START_DELAY + Config.THROW_TIME
	local catch = release + Config.GetFlightTime()
	return {
		Throw = Config.START_DELAY,
		Release = release,
		Catch = catch,
		End = catch + Config.LOWER_TIME + Config.END_HOLD,
	}
end

-- The arm at `t`: degrees raised at the shoulder, degrees bent at the
-- elbow, and how far the code pose is blended over the hold animation.
local function ArmAt(t: number, timeline: Timeline): (number, number, number)
	if t < timeline.Release then
		-- The flick: a fast swing up into the release, accelerating.
		local alpha = (t - timeline.Throw) / Config.THROW_TIME
		return Config.THROW_ANGLE, Config.ELBOW_ANGLE, Ease(alpha, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	elseif t < timeline.Catch then
		local untilCatch = timeline.Catch - t
		if untilCatch < Config.REACH_TIME then
			local reach = Ease(1 - untilCatch / Config.REACH_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
			return Config.WAIT_ANGLE + (Config.CATCH_ANGLE - Config.WAIT_ANGLE) * reach, Config.ELBOW_ANGLE, 1
		end
		local settle = Ease((t - timeline.Release) / Config.WAIT_SETTLE_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		return Config.THROW_ANGLE + (Config.WAIT_ANGLE - Config.THROW_ANGLE) * settle, Config.ELBOW_ANGLE, 1
	end
	local lower = Ease((t - timeline.Catch) / Config.LOWER_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	return Config.CATCH_ANGLE, Config.ELBOW_ANGLE, 1 - lower
end

-- The flying gun `t` seconds in: on its way from where it left the hand
-- (`release`) to wherever the hand is now, lifted by the toss's parabola and
-- spun end over end about the player's sideways axis `right` - whole turns,
-- so it lands in exactly the orientation it left with.
local function GunAt(t: number, timeline: Timeline, release: CFrame, right: Vector3): CFrame
	local elapsed = t - timeline.Release
	local progress = math.clamp(elapsed / Config.GetFlightTime(), 0, 1)
	local base = release:Lerp(HuntTossedGun.HandCFrame() or release, progress)
	local lift = Vector3.yAxis * Config.GetHeight(elapsed)
	local spin = CFrame.fromAxisAngle(right, -2 * math.pi * Config.SPINS * progress)
	return CFrame.new(base.Position + lift) * spin * base.Rotation
end

-- In front of the player looking back at them, the look trailing the gun
-- while it flies and the camera craning up with it.
local function StartCamera(root: BasePart)
	local stance = root.CFrame
	local chest = stance.Position + Vector3.yAxis * Config.CAMERA_LOOK_HEIGHT
	local eye = stance.Position
		+ stance.LookVector * Config.CAMERA_DISTANCE
		+ stance.RightVector * Config.CAMERA_SIDE
		+ Vector3.yAxis * Config.CAMERA_HEIGHT
	local look = chest
	HuntCamera.Drive(function(elapsed, deltaTime)
		local goal = flyingPosition or chest
		look = look:Lerp(goal, 1 - math.exp(-Config.CAMERA_FOLLOW_SMOOTHING * deltaTime))
		local rise = math.clamp((look.Y - chest.Y) / Config.TOSS_HEIGHT, 0, 1) * Config.CAMERA_RISE
		return CFrame.lookAt(eye + Vector3.yAxis * rise, look)
			* HuntCamera.Sway(elapsed, Config.CAMERA_SWAY_SPEED, Config.CAMERA_SWAY_DISTANCE, Config.CAMERA_SWAY_ANGLE)
	end)
end

local function ListenForSkip()
	skipRequested = false
	task.spawn(function()
		if HuntInput.WaitForPress() then
			skipRequested = true
		end
	end)
end

local function OnRelease(character: Model)
	HuntTossedGun.Release(character)
	HuntSounds.Play(Config.THROW_SOUND)
	HapticUtils.Play(Config.THROW_HAPTIC)
end

-- Whoosh number `index` of `count` across the flight (0 at the release),
-- each pitched higher, the last at SPIN_PITCH.Max.
local function OnSpin(index: number, count: number)
	local alpha = if count > 1 then index / (count - 1) else 1
	HuntSounds.Play(Config.SPIN_SOUND, HuntSounds.PitchAt(Config.SPIN_PITCH, alpha))
end

local function OnCatch()
	flyingPosition = nil
	HuntTossedGun.Catch()
	HuntSounds.Play(Config.CATCH_SOUND)
	CameraShakeController.Shake(Config.CATCH_SHAKE)
	HapticUtils.Play(Config.CATCH_HAPTIC)
	HuntCamera.Punch(Config.CATCH_FOV_PUNCH)
end

-- Plays the cutscene on `character` (stood and locked on the line by now,
-- `root` facing down the valley). Yields until it ends; the camera keeps
-- drifting on its last framing for the transition after. Returns false if
-- the hunt was cleaned up meanwhile.
function HuntEntryController.Play(character: Model, root: BasePart, beginStance: () -> ()): boolean
	if not HuntTossedGun.FindHeld(character) then
		-- Nothing in hand to toss (the gun hasn't arrived yet): straight to aiming.
		if HuntState.Is("Entering") then beginStance() end
		return HuntState.Is("Entering")
	end
	local timeline = GetTimeline()
	local right = root.CFrame.RightVector
	HuntArmPose.Begin(character)
	StartCamera(root)
	ListenForSkip()

	local t = 0
	local releaseCFrame: CFrame? = nil
	local caught = false
	local kneeling = false
	local whooshes = math.max(math.floor(Config.SPINS * Config.SPIN_SOUNDS_PER_TURN), 1)
	local lastWhoosh = -1
	while t < timeline.End do
		t += RunService.RenderStepped:Wait()
		if not HuntState.Is("Entering") then
			HuntEntryController.Stop()
			return false
		end
		if skipRequested then
			skipRequested = false
			t = math.max(t, timeline.Catch - Config.SKIP_LEAD)
		end

		if not releaseCFrame and t >= timeline.Release then
			local held = HuntTossedGun.FindHeld(character)
			releaseCFrame = if held then held:GetPivot() else root.CFrame
			OnRelease(character)
		end
		if releaseCFrame and not caught then
			if t >= timeline.Catch then
				caught = true
				OnCatch()
			else
				local cframe = GunAt(t, timeline, releaseCFrame, right)
				HuntTossedGun.Place(cframe)
				flyingPosition = cframe.Position
				local whoosh = math.floor((t - timeline.Release) / Config.GetFlightTime() * whooshes)
				if whoosh > lastWhoosh then
					lastWhoosh = whoosh
					OnSpin(whoosh, whooshes)
				end
			end
		end
		-- Blend into the stance as the caught gun comes down, before the camera cuts.
		if not kneeling and t >= timeline.Catch + Config.LOWER_TIME * .3 then
			kneeling = true
			beginStance()
		end
		HuntArmPose.Set(ArmAt(t, timeline))
	end
	HuntEntryController.Stop()
	return HuntState.Is("Entering")
end

-- Ends the cutscene however far it got: the arm back to its animation, the
-- real gun back in hand, the skip listener gone. The camera is left to
-- whoever drives it next.
function HuntEntryController.Stop()
	HuntArmPose.Stop()
	HuntTossedGun.Catch()
	HuntInput.Stop()
	flyingPosition = nil
	skipRequested = false
end

return HuntEntryController
