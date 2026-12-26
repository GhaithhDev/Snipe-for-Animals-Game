--[[
	HuntConfig

	Everything about a hunt that both sides need to agree on.

	The player steps onto the shooting line (Workspace.Functional.ShootingLine,
	AreasConfig.LINE_NAME) and aims down the valley. Each player has their own
	wild animals (WildAnimalsService rolls them, WildAnimalsController draws
	them), ANIMALS_PER_AREA in every area, each crossing the valley from a gate
	on one side to the gate opposite (WildCrossing has the path, CROSSING its
	numbers). Clicking one shoots it, if it's within reach:

	  Range   the player's PlayerData.Range (the training dummy, packs,
	          boosts). AREA_RANGE gives the Range that reaches exactly each
	          area's starting edge, and GetMaxDistance interpolates linearly
	          between those breakpoints, so "Range 250 reaches SandLands" is a
	          table lookup, and retuning one area never shifts another's.

	The shot's luck comes from the gun's dice (GunsConfig.RollDice) and goes
	into the egg's size and mutation rolls. The server
	(HuntService) rolls the result; the client (HuntController) only plays it
	out, so nothing below the "Presentation" line affects what a player wins.

	Every number below is a placeholder to tune.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AreasConfig = require(ReplicatedStorage.Shared.Configs.AreasConfig)

local HuntConfig = {}

-- One wild animal on a player's roster.
export type WildAnimal = {
	Id: string,
	AnimalName: string,
	Area: string,
	Entrance: Vector3, -- where it starts, on the ground behind its gate
	Destination: Vector3, -- where it ends, behind the gate opposite
	Home: Vector3, -- halfway between the two
	Sway: number, -- studs it zigzags either side of the straight path (the sign is which side first)
	JumpAt: number?, -- how far along (0-1) it stops to hop, nil if it doesn't
	StartsAt: number, -- Workspace:GetServerTimeNow() when it sets off
	EndsAt: number, -- and when it arrives
}

-- What the server rolled for a shot.
export type Result = {
	WildId: string, -- the wild animal that was shot
	AnimalName: string,
	Mutation: string?,
	Area: string,
	Dice: { number }, -- each die's face, in the gun's GunsConfig.Dice order
	DiceNames: { string }, -- which die each face came from
	Luck: number, -- the faces multiplied
	Roll: number, -- the size roll (AnimalsConfig.RollScale with that luck)
	Scale: number, -- AnimalsConfig.GetScaleForRoll(AnimalName, Roll)
	AnimalId: string, -- its InventoryAnimals id
	MoneyPerSecond: number,
	IsNew: boolean, -- first time the player has had this animal
}

------------------------------------------------------------------------
-- Range -> distance
------------------------------------------------------------------------

-- The Range that reaches exactly each area's starting edge. Must rise with
-- AreasConfig.AreaOrder.
HuntConfig.AREA_RANGE = {
	GreenFields = 0,
	WetLands = 50,
	SandLands = 250,
	WildWoods = 1_200,
	FrozenLands = 5_000,
	LavaLands = 20_000,
	OceanDepths = 75_000,
	AncientLands = 250_000,
	CosmicLands = 1_000_000,
	CherryBlossom = 4_000_000,
	["Enchanted Mushroom Forest"] = 15_000_000,
	["Stormpeak Highlands"] = 50_000_000,
}

-- Range that reaches the far end of the last area; nothing goes further.
HuntConfig.MAX_RANGE = 200_000_000

-- How far a Range-0 shot reaches into GreenFields, studs - the first few
-- animals, not the whole area.
HuntConfig.MIN_DISTANCE = 80

-- (range, distance) pairs, ascending, built once from the table above.
local breakpoints: { { Range: number, Distance: number } } = {}
for index, area in AreasConfig.AreaOrder do
	local range = HuntConfig.AREA_RANGE[area]
	assert(range, `HuntConfig.AREA_RANGE has no entry for "{area}"`)
	table.insert(breakpoints, {
		Range = range,
		Distance = if index == 1 then HuntConfig.MIN_DISTANCE else AreasConfig.GetAreaStart(area),
	})
end
table.insert(breakpoints, { Range = HuntConfig.MAX_RANGE, Distance = AreasConfig.LINE_LENGTH })
for index = 2, #breakpoints do
	assert(breakpoints[index].Range > breakpoints[index - 1].Range, "HuntConfig.AREA_RANGE must rise with AreaOrder")
end

-- How far down the line (0 = where GreenFields begins) a player with this
-- much Range can shoot.
function HuntConfig.GetMaxDistance(range: number): number
	if range <= breakpoints[1].Range then
		return breakpoints[1].Distance
	end
	for index = 1, #breakpoints - 1 do
		local lower, upper = breakpoints[index], breakpoints[index + 1]
		if range <= upper.Range then
			local progress = (range - lower.Range) / (upper.Range - lower.Range)
			return lower.Distance + (upper.Distance - lower.Distance) * progress
		end
	end
	return breakpoints[#breakpoints].Distance
end

-- GetMaxDistance backwards: the least Range that reaches `distance` - the
-- "Need 250 Range" the Too Far! message and the Range offer quote.
function HuntConfig.GetRangeForDistance(distance: number): number
	if distance <= breakpoints[1].Distance then
		return breakpoints[1].Range
	end
	for index = 1, #breakpoints - 1 do
		local lower, upper = breakpoints[index], breakpoints[index + 1]
		if distance <= upper.Distance then
			local span = upper.Distance - lower.Distance
			local progress = if span > 0 then (distance - lower.Distance) / span else 1
			return math.ceil(lower.Range + (upper.Range - lower.Range) * progress)
		end
	end
	return breakpoints[#breakpoints].Range
end

------------------------------------------------------------------------
-- Wild animals
------------------------------------------------------------------------

-- Wild animals each player has in every area at once.
HuntConfig.ANIMALS_PER_AREA = 12

-- Seconds after an animal is shot, or reaches the far gate, before its
-- replacement sets off from the same gate.
HuntConfig.RESPAWN_DELAY = 1

-- The Eternal: one animal the whole server shares, won by whoever shoots it
-- first. ETERNAL_INTERVAL is the seconds between two of them,
-- ETERNAL_CROSSING_TIME how many seconds it takes to cross the valley.
HuntConfig.ETERNAL_INTERVAL = 6 * 60
HuntConfig.ETERNAL_CROSSING_TIME = 45
-- The toast announcing it: Before, Rarity, the animal, After, the area, End.
-- RarityColors and AnimalColors are each word's first and last letter colour.
HuntConfig.ETERNAL_TOAST = {
	Before = "An ",
	Rarity = "Eternal",
	After = " has spawned in",
	End = "!",
	RarityColors = { Color3.fromRGB(255, 136, 237), Color3.fromRGB(223, 130, 255) },
	AnimalColors = { Color3.fromRGB(179, 138, 255), Color3.fromRGB(57, 238, 255) },
	TextWidth = 0.96, -- the text's share of the toast's width
	TextHeight = 0.77, -- and of its height
	TextMargin = 0.02, -- the gap left of the text, as a share of the width
	Stroke = 1 / 245, -- the outline's thickness as a share of the screen's height
	StrokeMin = 1.5, -- the thinnest it gets, in pixels
	StrokeMax = 4, -- the thickest it gets, in pixels
}

-- How much bigger a wild animal is drawn than its normal size, so it reads
-- from the line. Only the crossing model: the one won is its real size.
HuntConfig.WILD_DISPLAY_SCALE = 1.35

-- Studs above (and below) a point the floor is looked for (AreaGround), for
-- placing animals, eggs and the Max Range wall on Functional.AreaFloors.
HuntConfig.GROUND_RAY_HEIGHT = 150

-- Studs a second a wild animal walks across.
HuntConfig.WILD_WALK_SPEED = 10
-- Seconds its walk animation takes to fade in (after a hop, say).
HuntConfig.WILD_WALK_FADE = 0.08
-- Only animals crossing within this many studs of the camera are built and
-- moved; the far areas cost nothing until the camera rides up to them.
HuntConfig.WILD_ACTIVE_DISTANCE = 700
-- Studs past that before one already drawn is let go, so a swaying camera
-- doesn't keep dropping and rebuilding the animals right at the edge.
HuntConfig.WILD_ACTIVE_MARGIN = 60
-- Most animals built in one frame, nearest first, so the camera jumping to a
-- new part of the valley doesn't hitch.
HuntConfig.WILD_BUILDS_PER_FRAME = 2
-- While the egg and the reveal play, wild animals nearer to it than the camera
-- has been are faded out so none walks through the shot. Studs past that
-- distance that are kept clear too, so one walking in is gone before it gets
-- there.
HuntConfig.WILD_CLEAR_MARGIN = 4
-- Seconds one takes to fade out, or back in once it's over.
HuntConfig.WILD_CLEAR_FADE = 0.2

-- The crossing (WildCrossing): the same path moves the animal on screen and
-- is what the server measures a shot against. Gates are the parts West<n> and
-- East<n> in Map.Areas.<Area>.<GATES_NAME>, one pair per lane, each with its
-- ground spot in an Exit attribute (Vector3).
HuntConfig.CROSSING = {
	GATES_NAME = "AnimalEntrances",
	-- Studs behind the gate it starts and ends at, out of sight inside.
	GATE_DEPTH = 13,
	-- Seconds each lane's first animal sets off after the lane before it.
	LANE_STAGGER = 0.6,
	-- Least seconds between two animals leaving the same gate.
	MIN_GAP = 1.8,

	-- The zigzag, between these fractions of the way across: the ends are
	-- walked straight, through the middle of the gate and clear of the scenery.
	ZIGZAG_FROM = 0.24,
	ZIGZAG_TO = 0.76,
	ZIGZAGS = 2, -- full left-right swings across
	SWAY = NumberRange.new(6, 9), -- studs either side, rolled per animal
	TURN_SHARPNESS = 0.97, -- 0-1: higher turns on sharper corners, lower on rounder ones
	ZIGZAG_EASE = 0.1, -- fraction of the zigzag it takes to swell in, and to fade out
	FACING_STEP = 0.009, -- fraction of the way it looks ahead and behind to face where it's going

	-- The hop: it stops, jumps on the spot and walks on.
	JUMP_CHANCE = 0.65, -- 0-1, rolled per animal
	JUMP_AT = NumberRange.new(0.33, 0.67), -- how far across (0-1) it can happen
	JUMP_DURATION = 0.82, -- seconds
	JUMP_HEIGHT = 5, -- studs
}

-- Times the client asks for its animals before giving up, and the seconds
-- between tries.
HuntConfig.ROSTER_TRIES = 5
HuntConfig.ROSTER_RETRY_DELAY = 3

-- Name of the client's folder of wild animal models, under Workspace.
HuntConfig.WILD_FOLDER_NAME = "WildAnimals"

------------------------------------------------------------------------
-- Server rules
------------------------------------------------------------------------

-- Server-side slack past the shooting line's own extent, so a shot fired from
-- across the map is refused but one from its edge isn't.
HuntConfig.LINE_SLACK = 10

-- Studs of slack on the range check, for latency (the client checks the
-- animal where it saw it, the server where it is when the shot arrives).
HuntConfig.RANGE_SLACK = 6

-- Seconds an animal that has reached the far gate can still be shot, so a
-- shot fired as it arrived isn't refused for the time it took to get here.
HuntConfig.ARRIVAL_GRACE = 0.5

-- Seconds a hunt holds the player before the server gives up on its Finish
-- (a client that left mid-reveal, or never answered) and hands the animal over.
HuntConfig.MAX_SEQUENCE_TIME = 60

-- Minimum seconds between two shots by the same player - shorter than any
-- real sequence, so it only ever stops a spammed remote.
HuntConfig.MIN_SHOT_INTERVAL = 3

-- Seconds the fastest real sequence spends after the bullet hits, with every
-- skip pressed: the fall, the egg pop, the hatch wobble and a skipped reveal.
-- With the launch, the bullet's flight and the stance and home transitions this makes
-- GetMinSequenceTime, the soonest the server allows the next shot, so a
-- client that skips the whole show (Shoot, then Finish at once) can't farm.
HuntConfig.MIN_SEQUENCE_AFTER_HIT = 3

-- Minimum seconds between two Too Far reports counted toward the Range offer.
HuntConfig.TOO_FAR_REPORT_INTERVAL = 2

------------------------------------------------------------------------
-- Presentation (client only)
------------------------------------------------------------------------

-- Circle transitions (client UIEffects/CircleTransition) hiding the cuts -
-- Time to cover the screen (and to shrink back), Hold covered between:
--   STANCE  stepping onto the line -> aiming down the valley
--   LEAVE   aiming -> back on the line, free to walk
--   HOME    the reveal dismissed -> at home holding the animal; it stays
--           covered until the server has moved the player off the line,
--           MaxWait seconds at most, then holds Hold more
HuntConfig.STANCE_TRANSITION = { Time = 0.35, Hold = 0.2 }
HuntConfig.LEAVE_TRANSITION = { Time = 0.3, Hold = 0.15 }
-- Leaving puts the player this many studs behind the line's back edge (the
-- side away from the valley), so standing still doesn't start another hunt.
HuntConfig.LEAVE_PUSH = 7
HuntConfig.HOME_TRANSITION = { Time = 0.35, Hold = 0.35, MaxWait = 4 }

-- Aiming camera: it rides a rail down the valley above the player's spot on
-- the line, AIM_CAMERA_HEIGHT studs up and AIM_CAMERA_BACK behind, pitched
-- AIM_CAMERA_PITCH degrees down. W/S (or the on-screen zoom buttons, or the
-- gamepad's stick) slide it forward/back at AIM_RAIL_SPEED studs a second, as
-- far as the player's Range reaches less AIM_RAIL_SHORT_OF_WALL, easing in
-- at AIM_RAIL_SMOOTHING (higher = snappier). It eases into place over
-- AIM_CAMERA_TWEEN_TIME and drifts a little so the shot never sits dead still.
HuntConfig.AIM_CAMERA_HEIGHT = 16
HuntConfig.AIM_CAMERA_BACK = 14
HuntConfig.AIM_CAMERA_PITCH = 16
HuntConfig.AIM_RAIL_SPEED = 220
HuntConfig.AIM_RAIL_SHORT_OF_WALL = 60
HuntConfig.AIM_RAIL_SMOOTHING = 8
-- A fresh aim glides the camera all the way out on its own once the entry
-- wipe has opened, over its rail length / (AIM_RAIL_SPEED * TRAVEL_SPEEDUP)
-- seconds, clamped to MIN_TIME..MAX_TIME. Pressing back or the wheel stops it.
HuntConfig.AIM_AUTO_ADVANCE = { TRAVEL_SPEEDUP = 4, MIN_TIME = 0.7, MAX_TIME = 1.5 }
-- The ZoomIn / ZoomOut buttons' Keycap: its size and centre Y (scales) and
-- its Main face's height and colour in each look, and the tween times. It
-- shows pressed for keys, the stick and the auto-advance too, not only taps.
HuntConfig.AIM_KEYCAP = {
	Up = { Size = 1, Y = 0.5, FaceHeight = 0.93, Color = Color3.fromRGB(255, 255, 255) },
	Over = { Size = 1.075, Y = 0.465, FaceHeight = 0.93, Color = Color3.fromRGB(219, 244, 255) },
	Down = { Size = 0.9, Y = 0.575, FaceHeight = 0.985, Color = Color3.fromRGB(255, 157, 132) },
	PRESS_TIME = 0.065, -- seconds into the pressed look
	RELEASE_TIME = 0.14, -- seconds back to up / over
	HOVER_SOUND = "Hover", -- SoundService.SFX sound on mouse-over
}
-- Studs the rail slides per notch of the mouse wheel (forward = further down
-- the valley); with the mouse locked as the crosshair, the wheel stands in for
-- the on-screen zoom buttons.
HuntConfig.AIM_RAIL_WHEEL_STEP = 40
HuntConfig.AIM_CAMERA_TWEEN_TIME = 0.4
-- The aim's idle sway (a held rifle never sits dead still): up to
-- AIM_CAMERA_SWAY_DISTANCE studs and AIM_CAMERA_SWAY_ANGLE degrees, about
-- AIM_CAMERA_SWAY_SPEED swings a second. The crosshair sways with it, and
-- what's under the crosshair is what gets shot.
HuntConfig.AIM_CAMERA_SWAY_DISTANCE = 0.3
HuntConfig.AIM_CAMERA_SWAY_ANGLE = 1
HuntConfig.AIM_CAMERA_SWAY_SPEED = 0.4

-- Looking around while aiming (HuntAimLook), first-person style: the mouse is
-- locked in the middle of the screen as the crosshair and moving it turns the
-- camera; the right stick does it on a gamepad, dragging a finger on touch.
-- Bounded so it never turns back toward the player: AIM_LOOK_YAW_LIMIT
-- degrees either side of straight down the valley (90 = facing the side
-- wall), up to AIM_LOOK_PITCH_UP degrees above level (the sky) and
-- AIM_LOOK_PITCH_DOWN below it (the ground). It starts AIM_CAMERA_PITCH
-- degrees down, looking over the animals.
HuntConfig.AIM_LOOK_YAW_LIMIT = 90
HuntConfig.AIM_LOOK_PITCH_UP = 88
HuntConfig.AIM_LOOK_PITCH_DOWN = 88
-- Degrees the camera turns per pixel the mouse moves.
HuntConfig.AIM_LOOK_MOUSE_SENSITIVITY = 0.18
-- Degrees a second at full stick tilt (gamepad).
HuntConfig.AIM_LOOK_STICK_SPEED = 120
-- Degrees per pixel a finger drags (touch).
HuntConfig.AIM_LOOK_TOUCH_SENSITIVITY = 0.25
-- Pixels a touch may drift and still count as a tap (a shot where it
-- landed) rather than a drag (a look).
HuntConfig.AIM_TAP_SLOP = 12
-- How fast the view catches up with the input (per second; higher = more
-- direct). Just enough to take the jitter out of a mouse.
HuntConfig.AIM_LOOK_SMOOTHING = 30
-- The mouse cursor while aiming, locked in the middle of the screen: a
-- crosshair image ("White Crosshair Cursor", the one Kill Zombies aims with).
HuntConfig.AIM_CURSOR_IMAGE = "rbxassetid://9102463858"
-- A gamepad with no mouse has no cursor, so HuntGui.Aim.Crosshair (an
-- ImageLabel in the middle of the screen) shows this same image instead.

-- Picking a target: the animal under the crosshair (or a tap), or failing
-- that the nearest one whose middle is within AIM_PICK_RADIUS pixels of it on
-- screen - a light aim assist for animals far down the valley that are only
-- a few pixels across. The hovered one gets a Highlight in its rarity's
-- colour (AIM_HIGHLIGHT_FILL / _OUTLINE transparency) and its rarity floats
-- above it: StarterGui.<HOVER_TAG_GUI>.Rarity, a Studio-built TextLabel
-- (its HeightPerWidth attribute keeps its shape as it's resized).
HuntConfig.AIM_PICK_RADIUS = 14
-- The same assist for a touch tap, in pixels: wider, since a fingertip covers
-- far more of the screen than a crosshair's point.
HuntConfig.AIM_TAP_PICK_RADIUS = 40
-- The tag is sized every frame to how big the animal looks: HOVER_TAG_WIDTH
-- times the animal's width on screen, in pixels, kept between
-- HOVER_TAG_MIN_WIDTH (still readable far away) and HOVER_TAG_MAX_WIDTH (not
-- swamping the screen up close). Its height keeps the template's proportions.
HuntConfig.HOVER_TAG_WIDTH = 2.2
HuntConfig.HOVER_TAG_MIN_WIDTH = 60
HuntConfig.HOVER_TAG_MAX_WIDTH = 320
HuntConfig.AIM_HIGHLIGHT_FILL = 0.6
HuntConfig.AIM_HIGHLIGHT_OUTLINE = 1 -- 1 = no outline: the black world outline already traces it
-- The rarity tag is at least this many pixels wide and tall, and floats this
-- share of its height (but at least TAG_GAP_MIN pixels) above the animal.
HuntConfig.HOVER_TAG_LABEL_MIN_WIDTH = 160
HuntConfig.HOVER_TAG_MIN_HEIGHT = 20
HuntConfig.HOVER_TAG_GAP = 0.2
HuntConfig.HOVER_TAG_GAP_MIN = 6
HuntConfig.HOVER_TAG_GUI = "WildHoverRarity"
HuntConfig.HOVER_SOUND = "UI_Tick"

-- The Max Range wall: Shared.Assets.Hunt.MaxRangeWall (a Model, its pivot at
-- the bottom middle, its front facing back up the valley) stood across the
-- valley where the player's reach ends, AreasConfig.LINE_START_OFFSET
-- included. Clicking an animal past it flashes it TOO_FAR_COLOR over
-- TOO_FAR_FLASH_TIME, shows HuntGui.Aim.TooFar ("Too Far!") for
-- TOO_FAR_HOLD_TIME, plays TOO_FAR_SOUND and a light shake.
HuntConfig.MAX_RANGE_WALL = "MaxRangeWall"
HuntConfig.TOO_FAR_COLOR = Color3.fromRGB(255, 60, 40)
HuntConfig.TOO_FAR_FLASH_TIME = 0.5
HuntConfig.TOO_FAR_HOLD_TIME = 1.2
HuntConfig.TOO_FAR_SOUND = "Error"
HuntConfig.TOO_FAR_SHAKE = "ThrowPress"
HuntConfig.TOO_FAR_TEXT = "Too Far! Need {range} Range"
-- Shown instead when the animal is within the player's full Range but past the
-- shorter range they picked with the range adjuster (RangeChoice).
HuntConfig.TOO_FAR_SELECTED_TEXT = "Increase your selected Range with the gear"

-- Clicking an animal with the inventory full (InventoryConfig.MAX_ANIMALS)
-- shows this in the same label, with the same sound and shake, instead of
-- shooting.
HuntConfig.INVENTORY_FULL_TEXT = "Inventory full! Sell or place animals"
-- Shown the same way when the server refuses a shot (out of reach by its
-- count, or too soon after the last); aiming carries on from the same view.
HuntConfig.SHOT_REFUSED_TEXT = "Missed! Try again"

-- The shot: the gun fires (HeldGunController.Fire: its shoot animation and
-- muzzle flash, GunsConfig.MUZZLE_VFX), a field-of-view
-- kick, a shake, a vibration and the bang. The bullet leaves SHOT_DELAY
-- seconds after the click (the animation's recoil).
HuntConfig.SHOT_DELAY = 0.12
HuntConfig.SHOT_FOV_PUNCH = 8
HuntConfig.SHOT_FOV_IN_TIME = 0.05
HuntConfig.SHOT_FOV_OUT_TIME = 0.35
HuntConfig.SHOT_SHAKE = "ThrowPress"
HuntConfig.SHOT_HAPTIC = Enum.HapticEffectType.GameplayCollision
HuntConfig.SHOT_SOUND = "GunShot"

-- The launch shot: LAUNCH_TIME seconds of the bullet leaving the muzzle, seen
-- from the side, while the luck dice roll. The chase starts after it.
-- LAUNCH_TRAIL_TIME is how long the bullet's trail lasts once it does.
HuntConfig.LAUNCH_TIME = 3.58
HuntConfig.LAUNCH_TRAIL_TIME = 0.35

-- Bullet: Shared.Assets.Hunt.Bullet (a Model) trailing
-- Shared.Assets.VFX.<BULLET_TRAIL>, flying straight at the animal. Seconds in
-- the air = BULLET_TIME_BASE + distance / BULLET_STUDS_PER_SECOND, capped at
-- BULLET_TIME_MAX - a far shot flies faster rather than taking forever. It
-- spins BULLET_SPIN degrees a second about its flight.
HuntConfig.BULLET = "Bullet"
HuntConfig.BULLET_TRAIL = "BulletTrail"
HuntConfig.BULLET_TIME_BASE = 1.3
HuntConfig.BULLET_STUDS_PER_SECOND = 500
HuntConfig.BULLET_TIME_MAX = 5
HuntConfig.BULLET_SPIN = 720

-- Chase camera: held at a three-quarter angle behind (BACK) and above (UP) the
-- bullet, in studs, all the way to the hit.
HuntConfig.CHASE_CAMERA_BACK = 7
HuntConfig.CHASE_CAMERA_UP = 1.6
HuntConfig.FOV_SMOOTHING = 8

-- Speed feel on long shots: through the middle of the flight the field of view
-- widens by up to SPEED_FOV_WIDEN degrees and HuntGui.SpeedLines flicker in
-- along the screen's edges, up to SPEED_LINES_OPACITY, swapping
-- SPEED_LINES_FLICKER times a second (each line reaching in by its own Reach
-- attribute times SPEED_LINES_REACH_SCALE). Both scale with the shot's length,
-- from nothing at SPEED_FEEL_FROM studs to full at SPEED_FEEL_FULL.
HuntConfig.SPEED_FEEL_FROM = 150
HuntConfig.SPEED_FEEL_FULL = 900
HuntConfig.SPEED_FOV_WIDEN = 18
HuntConfig.SPEED_LINES_OPACITY = 0.7
HuntConfig.SPEED_LINES_FLICKER = 20
HuntConfig.SPEED_LINES_REACH_SCALE = 1

-- Slow motion: the last SLOWMO_TIME seconds before the bullet hits play at
-- SLOWMO_SCALE speed, the camera zooming in by SLOWMO_FOV_ZOOM degrees.
HuntConfig.SLOWMO_TIME = 0.3
HuntConfig.SLOWMO_SCALE = 0.3
HuntConfig.SLOWMO_FOV_ZOOM = 12

-- A wind loop while it flies: faded in and out over FLIGHT_WIND_FADE, its
-- volume (FLIGHT_WIND_QUIET of FLIGHT_WIND_VOLUME up to all of it) and pitch
-- rising with the speed feel.
HuntConfig.FLIGHT_WIND_SOUND = "wind_loop"
HuntConfig.FLIGHT_WIND_VOLUME = 0.7
HuntConfig.FLIGHT_WIND_QUIET = 0.35
HuntConfig.FLIGHT_WIND_PITCH = NumberRange.new(0.85, 1.25)
HuntConfig.FLIGHT_WIND_FADE = 0.25

-- Area banners: as the bullet crosses into an area, HuntGui.AreaBanners.<Area>
-- slides BANNER_SLIDE screen heights down into place and fades in, holds, then
-- slides on down and fades out. AREA_SOUND plays with each, its pitch rising
-- AREA_PITCH_STEP per area further out.
HuntConfig.BANNER_IN_TIME = 0.25
HuntConfig.BANNER_HOLD_TIME = 2
HuntConfig.BANNER_OUT_TIME = 0.4
HuntConfig.BANNER_SLIDE = 0.018
HuntConfig.AREA_SOUND = "Count"
HuntConfig.AREA_PITCH_STEP = 0.04

-- Luck dice (HuntDice), over the launch shot: the dice tumble, the face
-- flicking to a random one every DICE_FLICK_INTERVAL seconds with
-- DICE_FLICK_SOUND, then land one after another with DICE_LAND_SOUND, each
-- pitched higher than the last through DICE_LAND_PITCH.
HuntConfig.DICE_FLICK_INTERVAL = 0.073
HuntConfig.DICE_FLICK_SOUND = "UI_Tick"
HuntConfig.DICE_LAND_SOUND = "Pop_Up_Sound"
HuntConfig.DICE_LAND_PITCH = NumberRange.new(0.9, 1.4)

-- The dice's whole sequence. Moments are seconds since the dice are shown,
-- times are seconds, and positions and sizes are shares of the screen (X of its
-- width, Y and heights of its height) unless a comment says otherwise.
HuntConfig.DICE_SEQUENCE = {
	-- The dark layer behind it all, and how see-through it gets.
	SHADE_IN_TIME = 0.2,
	SHADE_OUT_TIME = 0.38,
	SHADE_TRANSPARENCY = 0.47,

	-- "Luck x1" swells in at TITLE_START_Y, TITLE_SWELL times its docked size,
	-- then moves up to TITLE_Y.
	SWELL_TIME = 0.16,
	DOCK_START = 0.38,
	DOCK_TIME = 0.35,
	TITLE_SWELL = 1.95,
	TITLE_START_Y = 0.45,
	TITLE_Y = 0.165,
	TITLE_HEIGHT = 0.073,
	-- The total and its clovers never get wider than this; the clovers take
	-- TITLE_CLOVER_ROOM times its height.
	TITLE_MAX_WIDTH = 0.94,
	TITLE_CLOVER_ROOM = 2.8,
	-- The clovers' size and their distance from the text, times its height.
	CLOVER_SIZE = 1.17,
	CLOVER_GAP = 0.73,
	-- The outline of every text, a share of the screen's height kept between
	-- these pixels.
	OUTLINE = 0.005,
	OUTLINE_PIXELS = NumberRange.new(2, 6),

	-- The dice tumble in at ROLL_START, the first lands at FIRST_LAND and the
	-- last LAND_SPREAD later; they shrink away from DICE_LEAVE.
	ROLL_START = 0.64,
	FIRST_LAND = 1.34,
	LAND_SPREAD = 0.33,
	DICE_GROW_TIME = 0.18,
	DICE_LEAVE = 2.63,
	DICE_LEAVE_TIME = 0.25,
	-- Where they land, how high they hop and how many times they flip over.
	DICE_Y = 0.6,
	DICE_HOP = 0.19,
	DICE_FLIPS = 3,
	DIE_HEIGHT = 0.12,
	-- From one die to the next: at most DIE_GAP, or DIE_GAP_HEIGHT of the
	-- screen's height, and the whole row within DICE_ROW_WIDTH. A die is
	-- DIE_WIDTH of that gap wide.
	DIE_GAP = 0.16,
	DIE_GAP_HEIGHT = 0.15,
	DICE_ROW_WIDTH = 0.84,
	DIE_WIDTH = 0.87,

	-- Each landed die's "x5" lifts off it from TAG_Y by TAG_LIFT, then flies
	-- into the total: the first arrives at FIRST_COUNT, the last COUNT_SPREAD
	-- later.
	TAG_Y = 0.49,
	TAG_LIFT = 0.08,
	TAG_LIFT_TIME = 0.16,
	TAG_FLY_TIME = 0.29,
	FIRST_COUNT = 1.86,
	COUNT_SPREAD = 0.64,
	-- The total jumps to this many times its size as each arrives, and settles.
	COUNT_POP = 1.25,
	COUNT_POP_TIME = 0.24,

	-- The sparks as a die lands or counts: how many, how far they fly and for
	-- how long.
	SPARKS = { Count = 14, Spread = Vector2.new(0.08, 0.135), Time = 0.42 },

	-- The total slides up to DISMISS_Y, off the screen, as the egg takes over.
	DISMISS_TIME = 0.18,
	DISMISS_Y = -0.15,
}

-- The hit: Shared.Assets.VFX.<HIT_VFX> bursts on the animal in its rarity's
-- colour, with a shake, a vibration and HIT_SOUND, and the bullet is gone.
-- The animal then keels over sideways over FALL_TIME (squashing FALL_SQUASH
-- as it lands, FALL_SOUND), lies there FALL_HOLD seconds and poofs away
-- (Shared.Assets.VFX.<POOF_VFX>, its dust tinted to the ground), dropping its
-- egg.
HuntConfig.HIT_VFX = "AnimalHit"
HuntConfig.HIT_SHAKE = "FoodLand"
HuntConfig.HIT_HAPTIC = Enum.HapticEffectType.GameplayExplosion
HuntConfig.HIT_SOUND = "GroundSmash"
HuntConfig.FALL_TIME = 0.35
HuntConfig.FALL_SQUASH = 0.25
HuntConfig.FALL_SOUND = "WoodUILand"
HuntConfig.FALL_HOLD = 0.35
HuntConfig.POOF_VFX = "FoodImpact"
-- How far toward white the poof's dust is pushed from the ground's colour (0-1),
-- so it reads against the ground it rises from.
HuntConfig.POOF_DUST_LIGHTEN = 0.25
HuntConfig.POOF_SOUND = "Pop_Up_Sound"

-- The egg (Shared.Assets.Eggs.<animal> Egg) pops out of the poof: it starts
-- EGG_START_SIZE studs long, springs EGG_POP_HEIGHT up and lands EGG_POP_TIME
-- later (squash EGG_LAND_SQUASH, a dust puff at EGG_LAND_DUST of the full
-- burst, EGG_LAND_SOUND). From the hit until the egg lands, the camera frames
-- the spot from the side the shot came from: EGG_CAMERA_DISTANCE times the
-- animal's size away, EGG_CAMERA_HEIGHT of that up, easing in over
-- EGG_CAMERA_TIME seconds. The climb then moves in to EGG_FRAMING, over the
-- same time.
HuntConfig.EGG_START_SIZE = 3
HuntConfig.EGG_POP_HEIGHT = 5
HuntConfig.EGG_POP_TIME = 0.45
HuntConfig.EGG_LAND_SQUASH = 0.3
HuntConfig.EGG_LAND_DUST = 0.5
HuntConfig.EGG_LAND_SOUND = "WoodUILand"
HuntConfig.EGG_CAMERA_DISTANCE = 2.6
HuntConfig.EGG_CAMERA_HEIGHT = 0.3
HuntConfig.EGG_CAMERA_TIME = 0.5

-- The close-up that holds the egg through the climb and the hatch
-- (HuntCamera.FillFrame). It follows the size the egg settles at, so it doesn't
-- cancel out each growth pop.
HuntConfig.EGG_FRAMING = {
	-- How much of the screen's height the egg fills at its starting size (0-1).
	Height = 0.42,
	-- Added to Height as the egg grows (0-1), nearing the full amount for an
	-- egg many times its starting size, so a big egg also looks bigger.
	Growth = 0.08,
	-- The most of the screen's width the egg may fill (0-1). Wide eggs and
	-- portrait phones are framed by this instead of Height.
	Width = 0.82,
	-- The camera settles at least about this many times the egg's half depth
	-- away (a little less while it lags or pushes in), so parts reaching toward
	-- it (Kraken Egg's tentacles) don't loom into the lens.
	Clearance = 2,
	-- Studs the camera stands above the egg's middle per stud it stands back.
	Slope = 0.18,
	-- How fast the camera catches up with a growing egg, per second (higher is
	-- snappier).
	FollowRate = 9,
	-- The egg may look at most this many times its framed size while the camera
	-- catches up.
	MaxLag = 1.15,
}

-- How the fallen animal and the landed egg wobble back into shape after their
-- squash: SQUASH_SPRING wobbles a second, dying away at SQUASH_DAMPING per
-- second (higher settles sooner).
HuntConfig.SQUASH_SPRING = 2.5
HuntConfig.SQUASH_DAMPING = 6

-- The size climb: the egg grows a step at a time from roll 1 to the rolled
-- size, HuntGui.Egg.Odds reading "[1 in N]" (AnimalsConfig.GetRollOdds) and
-- HuntGui.Egg.Size the size tier (AnimalsConfig.SIZE_TIERS, in its colour)
-- for each whole step. A step takes CLIMB_STEP_TIME, shortened so the whole
-- climb fits in CLIMB_MAX_TIME. Every step pops the egg (EGG_STEP_POP of its
-- size) and the labels, and ticks CLIMB_SOUND higher (CLIMB_PITCH across the
-- climb); a new tier plays TIER_SOUND with sparks, and the first step and every
-- new tier burst Shared.Assets.VFX.<EGG_PULSE_VFX> round the egg in the tier's
-- colour (an egg EGG_PULSE_SIZE studs tall = 1x). The egg is
-- EGG_START_SIZE * roll ^ EGG_GROW_EXPONENT studs long at each roll, capped at
-- EGG_MAX_SIZE.
HuntConfig.CLIMB_STEP_TIME = 0.35
HuntConfig.CLIMB_MAX_TIME = 4
HuntConfig.CLIMB_START_DELAY = 0.3
HuntConfig.EGG_STEP_POP = 1.15
HuntConfig.EGG_GROW_EXPONENT = 0.5
HuntConfig.EGG_MAX_SIZE = 14
HuntConfig.EGG_PULSE_VFX = "EggPulse"
HuntConfig.EGG_PULSE_SIZE = 5
HuntConfig.CLIMB_SOUND = "Count"
HuntConfig.CLIMB_PITCH = NumberRange.new(0.9, 1.6)
HuntConfig.TIER_SOUND = "Sparkle"
HuntConfig.TIER_SPARKS = 14
HuntConfig.LABEL_POP = 1.25
HuntConfig.LABEL_POP_TIME = 0.25
-- The odds label's text; {odds} is N in "1 in N". Hidden while the odds are 1 in 1.
HuntConfig.EGG_ODDS_TEXT = "[1 in {odds}]"

-- The hatch: the egg wobbles harder and harder for HATCH_WOBBLE_TIME (up to
-- HATCH_WOBBLE_ANGLE degrees, speeding up from HATCH_WOBBLE_START of its speed to
-- HATCH_WOBBLE_SPEED swings a second, HATCH_SOUND ticking), then bursts in a
-- quick white flash (a FlashScreen mode, HATCH_FLASH, short enough not to hide
-- the reveal's pull-out) with Shared.Assets.VFX.<HATCH_VFX>, HATCH_BURST_SOUND,
-- a shake and a vibration, and the animal is standing where it was.
HuntConfig.HATCH_WOBBLE_TIME = 1.28
HuntConfig.HATCH_WOBBLE_ANGLE = 18
HuntConfig.HATCH_WOBBLE_SPEED = 5
HuntConfig.HATCH_WOBBLE_START = 0.5
-- Degrees the egg has turned about its upright axis by the end of the wobble.
HuntConfig.HATCH_TURN = 32
-- How much closer the camera has pushed in by the end of the wobble, as a
-- fraction of its distance.
HuntConfig.HATCH_PUSH_IN = 0.06
-- The colour the egg heats up to over the wobble, and how solid that colour is
-- by the end (0 invisible, 1 solid).
HuntConfig.HATCH_CHARGE_COLOR = Color3.fromRGB(255, 92, 45)
HuntConfig.HATCH_CHARGE_FILL = 0.48
HuntConfig.HATCH_SOUND = "UI_Tick"
-- HATCH_SOUND's pitch, rising from Min to Max as the wobble builds.
HuntConfig.HATCH_PITCH = NumberRange.new(1, 1.5)
HuntConfig.HATCH_FLASH = "Burst"
HuntConfig.HATCH_VFX = "AnimalReveal"
HuntConfig.HATCH_BURST_SOUND = "GroundSmash"
HuntConfig.HATCH_SHAKE = "AnimalReveal"
HuntConfig.HATCH_HAPTIC = Enum.HapticEffectType.GameplayExplosion

-- Reveal: the camera pulls out from close on the egg's spot (at a
-- REVEAL_ZOOM_START_FOV field of view, REVEAL_ZOOM_START_DISTANCE egg-sizes
-- away) to the animal's framing over the zoom time (REVEAL_ZOOM_TIME, or the
-- rarity's REVEAL_HYPE ZoomTime): in front of it, swung REVEAL_CAMERA_ANGLE
-- degrees to one side, REVEAL_CAMERA_DISTANCE times its largest side away (at
-- least REVEAL_CAMERA_MIN_DISTANCE), REVEAL_CAMERA_HEIGHT of that up, then
-- drifting. HuntGui.Reveal spells the name out over the zoom (a letter at a
-- time, REVEAL_LETTER_SOUND climbing through REVEAL_LETTER_PITCH) with a
-- drum roll under it; a press skips to the end.
HuntConfig.REVEAL_ZOOM_TIME = 1.6
HuntConfig.REVEAL_ZOOM_START_DISTANCE = 1.4
HuntConfig.REVEAL_ZOOM_START_FOV = 40
HuntConfig.REVEAL_CAMERA_DISTANCE = 1.6
HuntConfig.REVEAL_CAMERA_MIN_DISTANCE = 8
HuntConfig.REVEAL_CAMERA_HEIGHT = 0.35
HuntConfig.REVEAL_CAMERA_ANGLE = 25
HuntConfig.REVEAL_DRIFT_DISTANCE = 0.12
HuntConfig.REVEAL_DRIFT_ANGLE = 0.5
HuntConfig.REVEAL_DRIFT_SPEED = 0.25
HuntConfig.REVEAL_DRUMROLL_SOUND = "DrumRoll"
HuntConfig.REVEAL_DRUMROLL_PITCH = NumberRange.new(0.95, 1.2)
HuntConfig.REVEAL_DRUMROLL_FADE = 0.12
HuntConfig.REVEAL_SKIP_SOUND = "UI_click"
HuntConfig.REVEAL_SKIP_FADE_TIME = 0.2
HuntConfig.REVEAL_LETTER_SOUND = "UI_Tick"
HuntConfig.REVEAL_LETTER_PITCH = NumberRange.new(0.9, 1.6)
HuntConfig.REVEAL_LETTER_POP = 1.12
HuntConfig.REVEAL_LETTER_POP_TIME = 0.15

-- The last letter: the mutation in the name takes its colours, the name pops to
-- REVEAL_NAME_POP, bursting REVEAL_NAME_SPARKS rarity-coloured sparks;
-- REVEAL_VFX bursts on the animal (REVEAL_VFX_SIZE studs = 1x) and REVEAL_GLOW
-- glows under it (REVEAL_GLOW_SIZE times its footprint, its light reaching
-- REVEAL_GLOW_LIGHT_RANGE times its largest side at
-- REVEAL_GLOW_LIGHT_BRIGHTNESS, easing in over REVEAL_GLOW_IN_TIME); the camera
-- kicks REVEAL_FOV_PUNCH degrees and shakes; the rarity's sting plays
-- (REVEAL_SOUND, or its REVEAL_HYPE Sound); the animal hops for joy.
HuntConfig.REVEAL_NAME_POP = 1.5
HuntConfig.REVEAL_NAME_POP_TIME = 0.5
HuntConfig.REVEAL_NAME_SPARKS = 18
HuntConfig.REVEAL_VFX = "AnimalReveal"
HuntConfig.REVEAL_VFX_SIZE = 5
HuntConfig.REVEAL_GLOW = "RevealGlow"
HuntConfig.REVEAL_GLOW_SIZE = 1.15
HuntConfig.REVEAL_GLOW_LIGHT_RANGE = 0.75
HuntConfig.REVEAL_GLOW_LIGHT_BRIGHTNESS = 0.18
HuntConfig.REVEAL_GLOW_IN_TIME = 0.4
HuntConfig.REVEAL_FOV_PUNCH = 6
HuntConfig.REVEAL_SHAKE = "AnimalReveal"
HuntConfig.REVEAL_HAPTIC = Enum.HapticEffectType.GameplayExplosion
HuntConfig.REVEAL_SOUND = "Success"

-- The hop: it crouches REVEAL_HOP_CROUCH over REVEAL_HOP_CROUCH_TIME, springs
-- REVEAL_HOP_HEIGHT of its height (at least REVEAL_HOP_MIN_HEIGHT studs) up
-- over REVEAL_HOP_TIME, stretched REVEAL_HOP_STRETCH, and lands with a
-- REVEAL_HOP_LAND_SQUASH that springs back over REVEAL_HOP_SETTLE_TIME.
HuntConfig.REVEAL_HOP_CROUCH = 0.2
HuntConfig.REVEAL_HOP_CROUCH_TIME = 0.1
HuntConfig.REVEAL_HOP_HEIGHT = 0.35
HuntConfig.REVEAL_HOP_MIN_HEIGHT = 1
HuntConfig.REVEAL_HOP_TIME = 0.45
HuntConfig.REVEAL_HOP_STRETCH = 0.15
HuntConfig.REVEAL_HOP_LAND_SQUASH = 0.25
HuntConfig.REVEAL_HOP_SETTLE_TIME = 0.5
HuntConfig.REVEAL_HOP_SOUND = "HopBoing"
HuntConfig.REVEAL_HOP_LAND_SOUND = "WoodUILand"
-- REVEAL_HOP_LAND_SOUND's volume, as a multiple of the sound's own (a softer echo of the hatch).
HuntConfig.REVEAL_HOP_LAND_VOLUME = 0.5
-- CameraShakePresets name played as it lands.
HuntConfig.REVEAL_HOP_SHAKE = "AnimalStep"

-- Hype by rarity (anything not listed gets the plain reveal): a longer zoom, a
-- screen flash (HuntGui.Flash) in the rarity's colour from Flash transparency
-- fading over REVEAL_FLASH_TIME, the confetti shower, its own sting (Sound)
-- and a cheer (Cheer).
HuntConfig.REVEAL_HYPE = {
	Legendary = { ZoomTime = 2.2, Flash = 0.6, Confetti = false, Sound = "Success" },
	Mythic = { ZoomTime = 2.8, Flash = 0.4, Confetti = false, Sound = "Success", Cheer = "congrats" },
	Secret = { ZoomTime = 3.3, Flash = 0.25, Confetti = true, Sound = "Secret/Eternal Spawning", Cheer = "congrats2" },
	Cosmic = { ZoomTime = 3.3, Flash = 0.25, Confetti = true, Sound = "Secret/Eternal Spawning", Cheer = "congrats2" },
	Eternal = { ZoomTime = 3.8, Flash = 0.1, Confetti = true, Sound = "Secret/Eternal Spawning" },
}
HuntConfig.REVEAL_FLASH_TIME = 0.6
-- Every reveal: a sunburst behind the animal, sized by REVEAL_RAYS_SPREAD (times
-- the animal's largest side), turning once every REVEAL_RAYS_PERIOD seconds.
HuntConfig.REVEAL_RAYS_SPREAD = 1.1
HuntConfig.REVEAL_RAYS_PERIOD = 6

-- Then the rest of the card, REVEAL_DETAIL_STAGGER apart: Rarity fades in under
-- the name; Income pops in and counts up from $0 over REVEAL_INCOME_COUNT_TIME;
-- Size shows the size tier ("LARGE") in its colour; NEW! bursts in the first
-- time this animal's been had, spinning REVEAL_BADGE_SPIN degrees into place
-- with REVEAL_BADGE_SPARKS sparks. Last, Continue fades in and breathes
-- between 1 and REVEAL_CONTINUE_PULSE every REVEAL_CONTINUE_PULSE_TIME; only
-- then does a press dismiss it.
HuntConfig.REVEAL_DETAIL_STAGGER = 0.2
HuntConfig.REVEAL_RARITY_FADE_TIME = 0.25
HuntConfig.REVEAL_INCOME_POP_TIME = 0.35
HuntConfig.REVEAL_INCOME_COUNT_TIME = 0.6
HuntConfig.REVEAL_INCOME_SOUND = "Pop_Up_Sound"
-- The income label's text; {money} is the formatted $ per second.
HuntConfig.REVEAL_INCOME_TEXT = "+${money}/s"
HuntConfig.REVEAL_SIZE_POP_TIME = 0.35
HuntConfig.REVEAL_SIZE_SOUND = "Count"
HuntConfig.REVEAL_NEW_SOUND = "Sparkle"
HuntConfig.REVEAL_BADGE_TIME = 0.5
HuntConfig.REVEAL_BADGE_SPIN = 25
HuntConfig.REVEAL_BADGE_SPARKS = 14
HuntConfig.REVEAL_CONTINUE_SOUND = "PopupOpen"
HuntConfig.REVEAL_CONTINUE_FADE_TIME = 0.3
HuntConfig.REVEAL_CONTINUE_PULSE = 1.06
HuntConfig.REVEAL_CONTINUE_PULSE_TIME = 0.8

-- Small presentation details:
--   PICK_DISTANCE    studs the click/tap ray reaches looking for an animal
--   STICK_DEADZONE   gamepad stick tilt (0 to 1) ignored by the W/S rail
--                    and the look
--   DUST_LIFT        studs a ground burst is raised so its flat ring
--                    doesn't z-fight the floor
--   CHEER_DELAY      seconds after a hyped reveal's sting that its cheer plays
--   SPEED_LINE_OVERSHOOT  pixels each speed line carries on past the screen
--                    edge, so its outer end never shows
HuntConfig.PICK_DISTANCE = 5000
HuntConfig.STICK_DEADZONE = 0.2
HuntConfig.DUST_LIFT = 0.15
-- Studs above a dust burst the ray that picks its tint starts from: just
-- enough to find the ground there, never a tree or roof overhead.
HuntConfig.DUST_TINT_RAY_HEIGHT = 3
HuntConfig.CHEER_DELAY = 0.15
HuntConfig.SPEED_LINE_OVERSHOOT = 8
-- The aim hint ("Shoot an animal!") breathes down to HINT_PULSE_SCALE of its
-- size and back, HINT_PULSE_TIME seconds each way.
HuntConfig.HINT_PULSE_SCALE = 0.9
HuntConfig.HINT_PULSE_TIME = 0.75

-- Seconds in the air for a bullet travelling `distance` studs.
function HuntConfig.GetBulletTime(distance: number): number
	return math.min(HuntConfig.BULLET_TIME_BASE + distance / HuntConfig.BULLET_STUDS_PER_SECOND, HuntConfig.BULLET_TIME_MAX)
end

-- The soonest, in seconds after a shot `distance` studs down the line, that
-- the same player may shoot again (see MIN_SEQUENCE_AFTER_HIT).
function HuntConfig.GetMinSequenceTime(distance: number): number
	local transitions = HuntConfig.HOME_TRANSITION.Time + HuntConfig.HOME_TRANSITION.Hold
		+ HuntConfig.STANCE_TRANSITION.Time + HuntConfig.STANCE_TRANSITION.Hold
	local sequence = HuntConfig.LAUNCH_TIME + HuntConfig.GetBulletTime(distance) + HuntConfig.MIN_SEQUENCE_AFTER_HIT + transitions
	return math.max(sequence, HuntConfig.MIN_SHOT_INTERVAL)
end

-- The egg's length in studs at size roll `roll`.
function HuntConfig.GetEggSize(roll: number): number
	return math.min(HuntConfig.EGG_START_SIZE * roll ^ HuntConfig.EGG_GROW_EXPONENT, HuntConfig.EGG_MAX_SIZE)
end

return HuntConfig
