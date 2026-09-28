local TreadmillConfig = {}

TreadmillConfig.MAX_LEVEL = 7

-- SpeedPerSecond = Speed-stat gained per SPEED_TICK_INTERVAL while locked on a
-- treadmill of that level. UpgradeCost = Cash cost to upgrade INTO that level
-- (level 1 has none - it's the starting level). Balanced against
-- WalkSpeedConfig's per-area breakpoints (balance pass 2026-09-22). AnimationSpeed scales the player's
-- PLAYER_RUN_ANIMATION_NAME track while locked - kept modest (1.0 -> 3.1)
-- since a run animation looks broken well before a stat multiplier would.
TreadmillConfig.Levels = {
	[1] = { SpeedPerSecond = 2, AnimationSpeed = 1.0 },
	[2] = { UpgradeCost = 12_000, SpeedPerSecond = 6, AnimationSpeed = 1.35 },
	[3] = { UpgradeCost = 100_000, SpeedPerSecond = 20, AnimationSpeed = 1.7 },
	[4] = { UpgradeCost = 600_000, SpeedPerSecond = 60, AnimationSpeed = 2.05 },
	[5] = { UpgradeCost = 6_000_000, SpeedPerSecond = 200, AnimationSpeed = 2.4 },
	[6] = { UpgradeCost = 100_000_000, SpeedPerSecond = 700, AnimationSpeed = 2.75 },
	[7] = { UpgradeCost = 1_600_000_000, SpeedPerSecond = 2500, AnimationSpeed = 3.1 },
}

-- Shared between SetupPlayer's spawn-time warm-up and LockPlayer/ReleaseLock,
-- so the animation only needs to change in one place if swapped out later.
TreadmillConfig.PLAYER_RUN_ANIMATION_NAME = "PlayerTreadmillRun"

TreadmillConfig.SPEED_TICK_INTERVAL = 1 -- seconds between Speed-stat gains while locked

-- Proximity trigger + lock-in-place mechanics. Trigger zone itself isn't a
-- fixed radius - it's the current-level treadmill model's own bounding box
-- at the TreadmillCFrame marker (see TreadmillService.GetTreadmillBoundingSize).
TreadmillConfig.STAND_HEIGHT_OFFSET = 1 -- studs above the marker's position a locked HumanoidRootPart sits at
TreadmillConfig.RELEASE_COOLDOWN = 1 -- seconds after a jump-release before re-triggering is allowed

-- Client-local model swap juice: old model scales up with a white highlight,
-- then gets swapped for the new one, which settles in from slightly below.
TreadmillConfig.MODEL_POP_SCALE_MULTIPLIER = 1.3 -- old model grows 30% before being swapped out
TreadmillConfig.MODEL_POP_HIGHLIGHT_FILL_TRANSPARENCY = 0.7
TreadmillConfig.MODEL_POP_HIGHLIGHT_OUTLINE_TRANSPARENCY = 0.3
TreadmillConfig.MODEL_POP_OUT_HEIGHT = 4
TreadmillConfig.MODEL_POP_OUT_TIME = 0.15
TreadmillConfig.MODEL_POP_IN_TIME = 0.45

-- Tap-to-boost while locked: Main.Frames.X2Treadmill pops in at a random spot
-- near screen centre and swings left/right until pressed; a press doubles the
-- per-tick Speed gain (and the run animation's speed) for DURATION, then the
-- button comes back REAPPEAR_DELAY later somewhere else. The server enforces
-- the reappear gap too (minus a small tolerance for latency) so a spammed
-- remote can't hold the boost up permanently.
TreadmillConfig.X2Boost = {
	MULTIPLIER = 2,
	DURATION = 5, -- seconds the boost lasts
	REAPPEAR_DELAY = 0, -- seconds after a boost ends before the button shows again
	FIRST_APPEAR_DELAY = 1, -- seconds after locking on before the first show
	RETRY_DELAY = 1, -- if a press never turns into a boost (server rejected), re-show after this
	SERVER_COOLDOWN_TOLERANCE = 0.25, -- seconds of slack the server gives the client's reappear timer

	-- Synced through DataManager.SyncToClient into Player.PlayerData.<name>
	ON_TREADMILL_VALUE = "OnTreadmill",
	X2_ACTIVE_VALUE = "TreadmillX2Active",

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

return TreadmillConfig
