--[[
	HuntEntryConfig

	The gun toss that plays between stepping onto the shooting line and
	aiming (client HuntEntryController): the circle opens on the player
	facing the camera, they flick the gun straight up, it spins end over end
	with a trail behind it while the camera tilts up to follow it, then it
	drops back into the raised hand. A press skips ahead to the catch. Then a
	second circle transition (HuntConfig.STANCE_TRANSITION) cuts to aiming.

	Presentation only: nothing here changes what a hunt rolls or wins.
]]

local HuntEntryConfig = {}

------------------------------------------------------------------------
-- The throw (the right arm, posed in code on the shoulder joint)
------------------------------------------------------------------------

-- Seconds the circle has been open before the arm starts moving, so the
-- player sees the stance first.
HuntEntryConfig.START_DELAY = 0.2
-- Seconds the arm takes to swing from the gun's hold pose up to THROW_ANGLE;
-- the gun leaves the hand at the end of it.
HuntEntryConfig.THROW_TIME = 0.16
-- Degrees the arm is raised from hanging at the side at the moment of
-- release (180 = straight up), forward through the shoulder.
HuntEntryConfig.THROW_ANGLE = 170
-- Degrees the elbow stays bent while the arm is posed (0 = straight, the
-- arm reaching right up; R15 only).
HuntEntryConfig.ELBOW_ANGLE = 10
-- Degrees the arm sinks to while the gun is up (still raised, waiting).
HuntEntryConfig.WAIT_ANGLE = 150
-- Seconds the arm takes to sink from THROW_ANGLE to WAIT_ANGLE.
HuntEntryConfig.WAIT_SETTLE_TIME = 0.25
-- Seconds before the catch the arm reaches back up to CATCH_ANGLE.
HuntEntryConfig.REACH_TIME = 0.2
-- Degrees the arm is raised to at the moment of the catch (180 = straight
-- up): a touch above WAIT_ANGLE, reaching for the falling gun.
HuntEntryConfig.CATCH_ANGLE = 165
-- Seconds after the catch the arm takes to blend back into the gun's hold
-- animation (Quad Out: quick off the catch, settling in).
HuntEntryConfig.LOWER_TIME = 0.35

------------------------------------------------------------------------
-- The gun's flight
------------------------------------------------------------------------

-- Studs the gun rises above the hand at the top of its flight.
HuntEntryConfig.TOSS_HEIGHT = 14
-- Seconds from release to the top; it falls back for as long (constant
-- gravity, so it slows into the top and speeds out of it).
HuntEntryConfig.TOSS_UP_TIME = 0.55
-- Full turns the gun makes end over end between release and catch.
HuntEntryConfig.SPINS = 2
-- Shared.Assets.VFX.<TRAIL>: an invisible part carrying the Trail, moved with
-- the gun but not spun with it, so the ribbon never twists.
HuntEntryConfig.TRAIL = "GunTossTrail"

------------------------------------------------------------------------
-- Sound, shake and feel (SoundService.SFX names, CameraShakePresets names)
------------------------------------------------------------------------

-- The flick as the gun leaves the hand.
HuntEntryConfig.THROW_SOUND = "Slide"
HuntEntryConfig.THROW_HAPTIC = Enum.HapticEffectType.UIClick
-- A whoosh SPIN_SOUNDS_PER_TURN times a turn, from the release on, its pitch
-- climbing from Min to Max across the flight so the fall reads as building
-- to the catch.
HuntEntryConfig.SPIN_SOUND = "UI_Tick"
HuntEntryConfig.SPIN_SOUNDS_PER_TURN = 2
HuntEntryConfig.SPIN_PITCH = NumberRange.new(0.9, 1.4)
-- The catch: a slap, a light shake, a vibration and an FOV kick of
-- CATCH_FOV_PUNCH degrees (in HuntConfig.SHOT_FOV_IN_TIME, out
-- SHOT_FOV_OUT_TIME).
HuntEntryConfig.CATCH_SOUND = "WoodUILand"
HuntEntryConfig.CATCH_SHAKE = "ThrowPress"
HuntEntryConfig.CATCH_HAPTIC = Enum.HapticEffectType.GameplayCollision
HuntEntryConfig.CATCH_FOV_PUNCH = 5
-- A skip jumps the timeline to this many seconds before the catch, so the
-- gun still visibly drops into the hand.
HuntEntryConfig.SKIP_LEAD = 0.15
-- Seconds the caught pose holds before the circle cuts to aiming.
HuntEntryConfig.END_HOLD = 0.25

------------------------------------------------------------------------
-- Camera
------------------------------------------------------------------------

-- In front of the player, looking back at them: CAMERA_DISTANCE studs out
-- from their root along the way they face, CAMERA_SIDE studs to their left
-- (from the camera's view, the gun hand's side), CAMERA_HEIGHT studs up.
HuntEntryConfig.CAMERA_DISTANCE = 9
HuntEntryConfig.CAMERA_SIDE = 2.5
HuntEntryConfig.CAMERA_HEIGHT = 0.5
-- Where it looks before the throw and after the catch: CAMERA_LOOK_HEIGHT
-- studs above the root (the chest).
HuntEntryConfig.CAMERA_LOOK_HEIGHT = 1.5
-- How fast the look follows the gun (higher = tighter, per second): loose
-- enough that the camera trails it a little, so the climb reads.
HuntEntryConfig.CAMERA_FOLLOW_SMOOTHING = 9
-- Studs the camera itself rises by as the gun reaches its top (a crane up
-- with the gun), eased by the same follow.
HuntEntryConfig.CAMERA_RISE = 3
-- The camera's idle drift: studs, degrees, swings a second.
HuntEntryConfig.CAMERA_SWAY_DISTANCE = 0.12
HuntEntryConfig.CAMERA_SWAY_ANGLE = 0.6
HuntEntryConfig.CAMERA_SWAY_SPEED = 0.35

-- Seconds from release to catch.
function HuntEntryConfig.GetFlightTime(): number
	return HuntEntryConfig.TOSS_UP_TIME * 2
end

-- Studs above the hand the gun is `elapsed` seconds after release (a
-- parabola peaking at TOSS_HEIGHT at TOSS_UP_TIME, back at 0 on the catch).
function HuntEntryConfig.GetHeight(elapsed: number): number
	local t = elapsed / HuntEntryConfig.TOSS_UP_TIME
	return HuntEntryConfig.TOSS_HEIGHT * (1 - (t - 1) ^ 2)
end

return HuntEntryConfig
