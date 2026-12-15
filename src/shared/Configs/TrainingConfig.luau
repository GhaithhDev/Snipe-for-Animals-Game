--[[
	TrainingConfig

	The training dummy on every base (TrainingService, TrainingController,
	TrainingShotsController, X2TrainingController): the player walks into it,
	is stood in front of it and shoots it over and over, gaining Range - how
	far down the valley they can shoot (HuntConfig.GetMaxDistance).
]]

local TrainingConfig = {}

TrainingConfig.MAX_LEVEL = 7

-- The folder in ReplicatedStorage.Shared.Assets.BaseModels holding one training
-- dummy model per level, each named after its level ("1", "2", ...).
TrainingConfig.MODELS_FOLDER = "TrainingDummies"

-- Per level: RangePerSecond is the Range gained per RANGE_TICK_INTERVAL while
-- training on a dummy of that level. UpgradeCost is the Cash cost to upgrade
-- INTO that level (level 1 has none - it's the starting level). ShotsPerSecond
-- is how fast the player fires at it (looks only; the x2 boost doubles it).
-- Placeholder balance - tune against HuntConfig.AREA_RANGE.
TrainingConfig.Levels = {
	[1] = { RangePerSecond = 2, ShotsPerSecond = 1.5 },
	[2] = { UpgradeCost = 12_000, RangePerSecond = 6, ShotsPerSecond = 2 },
	[3] = { UpgradeCost = 100_000, RangePerSecond = 20, ShotsPerSecond = 2.5 },
	[4] = { UpgradeCost = 600_000, RangePerSecond = 60, ShotsPerSecond = 3 },
	[5] = { UpgradeCost = 6_000_000, RangePerSecond = 200, ShotsPerSecond = 3.5 },
	[6] = { UpgradeCost = 100_000_000, RangePerSecond = 700, ShotsPerSecond = 4 },
	[7] = { UpgradeCost = 1_600_000_000, RangePerSecond = 2500, ShotsPerSecond = 5 },
}

TrainingConfig.RANGE_TICK_INTERVAL = 1 -- seconds between Range-stat gains while training

-- Where a training player stands, relative to the plot's TrainingCFrame
-- marker (the dummy's pivot): this offset in the marker's own space, turned
-- to face the dummy. The marker's -Z (its LookVector) is the dummy's front.
-- The Y lets gravity settle them on the floor (the lock only pins X/Z).
TrainingConfig.STAND_OFFSET = Vector3.new(0, -3.5, -10)

-- Each shot at the dummy (TrainingShotsController, client side): the gun
-- fires (HeldGunController.Fire: shoot animation and muzzle flash), SHOT_SOUND at
-- SHOT_VOLUME times its own volume (a quieter cousin of the hunt's bang), and
-- on the dummy HIT_VFX (a Shared.Assets.VFX attachment) and a squash of
-- HIT_SQUASH (share of its height) springing back at HIT_SPRING swings a
-- second, damped by HIT_DAMPING, over HIT_SETTLE_TIME seconds.
TrainingConfig.SHOT_SOUND = "GunShot"
TrainingConfig.SHOT_VOLUME = 0.35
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
-- on the dummy. Keep it under STAND_OFFSET's distance, or a player stood
-- there after leaving would be put straight back on. The owner sees this
-- circle on the floor as a dashed ring (TrainingRangeRing, client): the
-- Studio-built ReplicatedStorage.Shared.Assets.BaseModels.<RANGE_RING_MODEL>
-- (pivot at its centre), its dashes laid out at exactly this radius, its
-- centre RANGE_RING_LIFT studs above the floor found straight under the
-- marker (looked for up to RANGE_RING_FLOOR_RAY studs down), so the dashes
-- sit half-sunk into it.
TrainingConfig.TRIGGER_RADIUS = 6.5
TrainingConfig.RANGE_RING_MODEL = "TrainingRangeRing"
TrainingConfig.RANGE_RING_LIFT = 0.05
TrainingConfig.RANGE_RING_FLOOR_RAY = 30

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
