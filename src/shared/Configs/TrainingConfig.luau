--[[
	TrainingConfig

	The training dummy on every base (TrainingService, TrainingController,
	TrainingShotsController, X2TrainingController): the player walks into it,
	is stood in front of it and shoots it over and over, gaining Range - how
	far down the valley they can shoot (HuntConfig.GetMaxDistance).
]]

local TrainingConfig = {}

TrainingConfig.MAX_LEVEL = 15

-- The folder in ReplicatedStorage.Shared.Assets.BaseModels holding one training
-- dummy model per level, each named after its level ("1", "2", ...).
TrainingConfig.MODELS_FOLDER = "TrainingDummies"

-- Per level: RangePerSecond is the Range gained per RANGE_TICK_INTERVAL while
-- training on a dummy of that level. UpgradeCost is the Cash cost to upgrade
-- INTO that level (level 1 has none - it's the starting level). ShotsPerSecond
-- is how fast the player fires at it (looks only; the x2 boost doubles it).
-- Placeholder balance - tune against HuntConfig.AREA_RANGE.
TrainingConfig.Levels = {
	[1] = { RangePerSecond = 2, ShotsPerSecond = 1 },
	[2] = { UpgradeCost = 12_000, RangePerSecond = 6, ShotsPerSecond = 1.5 },
	[3] = { UpgradeCost = 100_000, RangePerSecond = 20, ShotsPerSecond = 2 },
	[4] = { UpgradeCost = 600_000, RangePerSecond = 60, ShotsPerSecond = 2 },
	[5] = { UpgradeCost = 6_000_000, RangePerSecond = 200, ShotsPerSecond = 2 },
	[6] = { UpgradeCost = 100_000_000, RangePerSecond = 700, ShotsPerSecond = 2 },
	[7] = { UpgradeCost = 1_600_000_000, RangePerSecond = 2500, ShotsPerSecond = 2 },
	[8] = { UpgradeCost = 6_000_000_000, RangePerSecond = 5000, ShotsPerSecond = 2 },
	[9] = { UpgradeCost = 20_000_000_000, RangePerSecond = 9900, ShotsPerSecond = 2 },
	[10] = { UpgradeCost = 65_000_000_000, RangePerSecond = 16500, ShotsPerSecond = 2 },
	[11] = { UpgradeCost = 200_000_000_000, RangePerSecond = 27000, ShotsPerSecond = 2 },
	[12] = { UpgradeCost = 600_000_000_000, RangePerSecond = 42000, ShotsPerSecond = 2 },
	[13] = { UpgradeCost = 2000_000_000_000, RangePerSecond = 65000, ShotsPerSecond = 2 },
	[14] = { UpgradeCost = 6000_000_000_000, RangePerSecond = 98000, ShotsPerSecond = 2 },
	[15] = { UpgradeCost = 18000_000_000_000, RangePerSecond = 150000, ShotsPerSecond = 2 },
}

TrainingConfig.RANGE_TICK_INTERVAL = 1 -- seconds between Range-stat gains while training

-- Training's own sounds (shots, the Range collect, the x2 boost) play into
-- this Studio-built SoundService.Groups SoundGroup, which the minigames mute
-- while they're open (SoundController.SetGroupMuted).
TrainingConfig.SOUND_GROUP = "Training"

-- Where a training player stands, relative to the plot's TrainingCFrame
-- marker (the ring center): this offset in the marker's own space, turned
-- to face the dummy. The marker's -Z (its LookVector) is the dummy's front.
-- The Y lets gravity settle them on the floor (the lock only pins X/Z).
TrainingConfig.STAND_OFFSET = Vector3.new(0, -3.5, -4.5)

-- Each shot at the dummy (TrainingShotsController, client side): the gun
-- fires (HeldGunController.Fire: shoot animation and muzzle flash), SHOT_SOUND at
-- SHOT_VOLUME times its own volume (a quieter cousin of the hunt's bang), and
-- on the dummy HIT_VFX (a Shared.Assets.VFX attachment) and a squash of
-- HIT_SQUASH (share of its height) springing back at HIT_SPRING swings a
-- second, damped by HIT_DAMPING, over HIT_SETTLE_TIME seconds.
TrainingConfig.SHOT_SOUND = "GunShot"
TrainingConfig.SHOT_VOLUME = 0.35
-- The streak each shot draws from the muzzle to the dummy: its colour, its
-- thickness in studs and the seconds it fades over.
TrainingConfig.TRACER = { Color = Color3.fromRGB(255, 246, 193), Width = 0.065, FadeTime = 0.085 }

-- The "+12.5" off the dummy on each shot (TrainingGainPopup). Times are
-- seconds; heights and offsets up the screen are in popup heights.
TrainingConfig.GAIN_POPUP = {
	Lift = 0.38, -- studs above the dummy's top it starts
	Height = 0.047, -- its height, a share of the screen's, kept between these pixels
	HeightPixels = NumberRange.new(20, 60),
	Aspect = 5, -- times as wide as it is tall
	LetterWidth = 0.106, -- share of its width each character takes, up to MaxTextWidth
	MaxTextWidth = 0.78,
	Outline = 0.065, -- the text's outline, a share of its height
	-- Pops in from StartScale past full size to PopScale, then settles, flashing
	-- from HitColor to its own colour as the crosshair turns upright from
	-- IconTilt degrees.
	StartScale = 0.22,
	PopScale = 1.13,
	PopTime = 0.115,
	SettleTime = 0.1,
	HitColor = Color3.fromRGB(255, 222, 164),
	IconTilt = -32,
	TiltTime = 0.16,
	-- The glint's rays fly GlintReach out from the crosshair's middle (a share
	-- of its size), shrinking to GlintEndSize.
	GlintTime = 0.17,
	GlintReach = 0.86,
	GlintEndSize = Vector2.new(0.06, 0.035),
	-- It stays up Linger seconds past the next shot, within Lifetime, floating
	-- to FloatTo; then it fades and shrinks to EndScale.
	Linger = 0.23,
	Lifetime = NumberRange.new(0.54, 0.92),
	FloatTo = Vector2.new(-0.075, 1.58),
	FadeTime = 0.19,
	EndScale = 0.84,
	-- Older ones are pushed up to PushTo, each PushSpacing above the next; past
	-- MaxShown the oldest goes at once.
	PushTo = Vector2.new(-0.09, 1.76),
	PushSpacing = 0.97,
	PushTime = 0.22,
	MaxShown = 3,
}

TrainingConfig.HIT_VFX = "AnimalHit"
TrainingConfig.HIT_SQUASH = 0.12
TrainingConfig.HIT_SETTLE_TIME = 0.35
TrainingConfig.HIT_SPRING = 2.5
TrainingConfig.HIT_DAMPING = 6

-- The Leave button while training (Main.Frames.TrainingLeave, a GuiButton):
-- shown only while training; a press (or a jump) steps off, playing this
-- SoundService.SFX sound.
TrainingConfig.LEAVE_SOUND = "UI_click"

-- The trigger zone: a player whose root comes within TRIGGER_RADIUS studs of
-- their plot's TrainingCFrame marker (measured flat, height ignored) is put
-- into training until released. Walk outside to rearm. The owner sees this
-- circle on the floor as a dashed ring (TrainingRangeRing, client): the
-- Studio-built ReplicatedStorage.Shared.Assets.BaseModels.<RANGE_RING_MODEL>
-- (pivot at its centre), its dashes laid out at exactly this radius, its
-- centre RANGE_RING_LIFT studs above the floor found straight under the
-- marker (looked for up to RANGE_RING_FLOOR_RAY studs down), so the dashes
-- sit half-sunk into it.
TrainingConfig.TRIGGER_RADIUS = 6.5

-- Where the dummy rests before training, in the TrainingCFrame marker's own
-- space: on the ring's edge (Z = TRIGGER_RADIUS, behind the marker), Y down
-- from the marker to the dummy's pivot. The Y is only a fallback while the
-- floor streams in - TrainingController re-measures it from the ring.
TrainingConfig.DUMMY_OFFSET = Vector3.new(0, -1.2869, 6.5)

-- When training starts the dummy turns its back, hops Distance studs away
-- and turns to face the player again before the first shot
-- (TrainingDummyRun.Pose).
TrainingConfig.DUMMY_RUN = {
	Distance = 12, -- studs it hops away from its rest spot
	Turn = 0.25, -- seconds for each half-turn (away, then back)
	TurnLift = 0.55, -- studs it bobs up mid-turn away
	TurnBackLift = 0.6, -- studs it bobs up mid-turn back
	Hops = 3, -- hops to cover Distance
	HopTime = 0.32, -- seconds per hop
	Height = 1.45, -- studs each hop rises at its peak
	HopRoll = 8, -- degrees it rocks side to side per hop
	Settle = 0.12, -- seconds of stillness after the turn back, before shots
}
local run = TrainingConfig.DUMMY_RUN
-- The whole run-out, in seconds. The server grants no Range until it's over
-- (TrainingService, readyAt), so the first gain lands with the first shot.
TrainingConfig.DUMMY_RUN_TIME = 2 * run.Turn + run.Hops * run.HopTime + run.Settle

-- The dummy's rest CFrame for a ring centred on `center` (the marker's CFrame).
function TrainingConfig.DummyCFrame(center: CFrame): CFrame
	return center * CFrame.new(TrainingConfig.DUMMY_OFFSET)
end

-- The ShotReward board on each dummy ("+<range per shot>"): its amount is
-- right-aligned against a fixed-width unit, so short amounts shift the board
-- left by SHIFT_PER_CHAR (board widths) per character under FULL_CHARS, up to
-- MAX_SHIFT, to keep the pair centred over the dummy.
TrainingConfig.SHOT_REWARD = { FULL_CHARS = 5, SHIFT_PER_CHAR = 0.033, MAX_SHIFT = 0.1 }

-- The over-the-shoulder camera while training (TrainingCamera). Distances
-- are studs from the dummy's rest spot; the *_PER_LEVEL values add per
-- level above 1, up to LEVEL_CAP, since bigger dummies need a wider view.
TrainingConfig.CAMERA = {
	FIELD_OF_VIEW = 64, -- degrees
	DEPTH = 17.5, -- studs out in front of the dummy (towards the player)
	DEPTH_PER_LEVEL = 0.58,
	SIDE = 5.3, -- studs to the right, on a WIDE_ASPECT screen
	SIDE_PER_LEVEL = 0.45,
	HEIGHT = 0.35, -- studs above the dummy's pivot
	HEIGHT_PER_LEVEL = 0.18,
	TILT_DOWN = 0.035, -- how far the look dips below level (direction Y)
	TILT_DOWN_PER_LEVEL = 0.014, -- less dip per level (it's higher up already)
	LEVEL_CAP = 7, -- levels past this frame like this one
	-- The side shift scales with the screen's aspect against WIDE_ASPECT,
	-- clamped to these, so portrait phones don't push the dummy off screen.
	WIDE_ASPECT = 1.35,
	SIDE_SCALE_MIN = 0.35,
	SIDE_SCALE_MAX = 1.15,
	-- The look aims this share of the way towards the run-out's end spot
	-- (RUN_END_INSET studs short of it), the rest towards the rest spot.
	AIM_AT_RUN_END = 0.56,
	RUN_END_INSET = 1,
}

-- The training progress panel (TrainingProgressPanel). It's laid out at
-- DESIGN_SIZE pixels and scaled to fill SCREEN_WIDTH / SCREEN_HEIGHT of the
-- screen, whichever is smaller.
TrainingConfig.PROGRESS = {
	DESIGN_SIZE = Vector2.new(540, 165),
	SCREEN_WIDTH = 0.87,
	SCREEN_HEIGHT = 0.205,
	-- The header's text size: HEADER_TEXT_WIDTH / its length in characters
	-- (HEADER_FIXED_CHARS for "RANGE: " plus the amount), at most the max.
	HEADER_MAX_TEXT_SIZE = 46,
	HEADER_TEXT_WIDTH = 735,
	HEADER_FIXED_CHARS = 7,
	RANGE_TEXT = "RANGE: ",
	NEXT_TEXT = "NEXT: ",
	-- The next area and its bar show once Range is this share of what it needs.
	GOAL_FROM = 0.7,
	-- The Range amount's text size, times the title's.
	AMOUNT_TEXT_SCALE = 1.3,
	AMOUNT_COLOR = "#FF5543", -- the Range amount
	AREA_COLOR = "#FFCA64", -- the next area's name
}

-- While training, every HUD child and LeftIcons button is hidden except
-- these (TrainingHUD), and so is the Hide GUI button.
TrainingConfig.HUD_KEEP = { "Stats", "MiniGames", "X2Range", "LeftIcons" }
TrainingConfig.HUD_KEEP_LEFT_ICONS = { "Store" }
TrainingConfig.RANGE_RING_MODEL = "TrainingRangeRing"
TrainingConfig.RANGE_RING_LIFT = 0.05
TrainingConfig.RANGE_RING_FLOOR_RAY = 30
-- The ring turns RANGE_RING_SPIN_SPEED degrees a second and its dashes'
-- PointLights pulse between Brightness - Swing and Brightness + Swing,
-- Speed radians a second - only while the camera is within
-- RANGE_RING_ANIMATE_DISTANCE studs of it.
TrainingConfig.RANGE_RING_SPIN_SPEED = 18
TrainingConfig.RANGE_RING_PULSE = { Brightness = 0.75, Swing = 0.2, Speed = 2.6 }
TrainingConfig.RANGE_RING_ANIMATE_DISTANCE = 150

-- Whether `position` is inside the trigger zone of the dummy at `marker`
-- (the plot's TrainingCFrame), so the server's check and the ring agree.
function TrainingConfig.IsInTriggerRange(marker: Vector3, position: Vector3): boolean
	local offset = (position - marker) * Vector3.new(1, 0, 1)
	return offset.Magnitude <= TrainingConfig.TRIGGER_RADIUS
end

TrainingConfig.RELEASE_COOLDOWN = 1 -- seconds after a jump-release before re-triggering is allowed

-- Client-local model swap juice: old model scales up with a white highlight,
-- then gets swapped for the new one, which settles in from slightly below.
TrainingConfig.MODEL_POP_SCALE_MULTIPLIER = 1.3 -- old model grows 30% before being swapped out
TrainingConfig.MODEL_POP_HIGHLIGHT_FILL_TRANSPARENCY = 0.7
TrainingConfig.MODEL_POP_HIGHLIGHT_OUTLINE_TRANSPARENCY = 0.3
TrainingConfig.MODEL_POP_OUT_HEIGHT = 4
TrainingConfig.MODEL_POP_OUT_TIME = 0.15
TrainingConfig.MODEL_POP_IN_TIME = 0.45

-- Tap-to-boost while locked: Main.Frames.X2Training pops in at a random spot
-- near screen centre and swings left/right until pressed; a press doubles the
-- per-tick Range gain (and the shooting speed) for DURATION, then the
-- button comes back REAPPEAR_DELAY later somewhere else. The server enforces
-- the reappear gap too (minus a small tolerance for latency) so a spammed
-- remote can't hold the boost up permanently.
TrainingConfig.X2Boost = {
	MULTIPLIER = 2,
	DURATION = 5, -- seconds the boost lasts
	REAPPEAR_DELAY = 0, -- seconds after a boost ends before the button shows again
	FIRST_APPEAR_DELAY = 1, -- seconds after locking on before the first show
	RETRY_DELAY = 1, -- if a press never turns into a boost (server rejected), re-show after this
	SERVER_COOLDOWN_TOLERANCE = 0.25, -- seconds of slack the server gives the client's reappear timer

	-- Synced through DataManager.SyncToClient into Player.PlayerData.<name>
	ON_TRAINING_VALUE = "OnTraining",
	X2_ACTIVE_VALUE = "TrainingX2Active",

	-- Button placement: random offset (fraction of the screen) around the centre.
	SPAWN_OFFSET = Vector2.new(0.2, 0.15),
	POP_IN_TIME = 0.3, -- UIScale 0 -> 1, Back/Out
	POP_OUT_TIME = 0.2, -- UIScale 1 -> 0, Back/In
	ROTATION_ANGLE = 25, -- swings -angle <-> +angle
	ROTATION_TIME = 0.6, -- one half-swing, Sine/InOut, repeating + reversing forever

	HIGHLIGHT_COLOR = Color3.fromRGB(0, 170, 255),
	HIGHLIGHT_FILL_TRANSPARENCY = 0.6,
	HIGHLIGHT_OUTLINE_TRANSPARENCY = 0,
}

return TrainingConfig
