--!strict
--[[
	GunRevealConfig

	The cutscene after buying a gun (client Guns/WeaponRevealController, ported
	from Kill Zombies): its timings, camera, colours, sounds and text. Seconds
	and studs unless a comment says otherwise.
]]

return {
	-- Camera: this far from the weapon along +Z and this much higher, looking
	-- along -Z at the weapon; eased in and out over these times. It comes in
	-- short of a wall in the way.
	CAMERA_DISTANCE = 9,
	CAMERA_HEIGHT = 0.5,
	CAMERA_IN_TIME = 0.3,
	CAMERA_OUT_TIME = 0.35,
	CAMERA_WALL_GAP = 1,
	-- Where the weapon shows: this far from the player along +Z and this high,
	-- at DISPLAY_SIZE studs long.
	WEAPON_DISTANCE = 5,
	WEAPON_HEIGHT = 5.5,
	DISPLAY_SIZE = 5.4,

	-- 1. Charge.
	CHARGE_TIME = 1,
	-- The world while charging (a ColorCorrectionEffect in Lighting).
	DIM_BRIGHTNESS = -0.25,
	DIM_SATURATION = -0.7,
	DIM_TIME = 0.4,
	SILHOUETTE_COLOR = Color3.fromRGB(10, 10, 20),
	-- Spin speed (degrees per second) from the start of the charge to its end.
	CHARGE_SPIN_START = 90,
	CHARGE_SPIN_END = 1800,
	-- Energy pulled in from a sphere this big, this many particles a second.
	CHARGE_RADIUS = 7,
	CHARGE_PARTICLE_RATE = 60,
	CHARGE_COLOR = Color3.fromRGB(255, 220, 110),
	-- Beats: from BEAT_START to BEAT_END seconds apart, each a little higher.
	BEAT_SOUND = "ShakeTrophy",
	BEAT_START = 0.18,
	BEAT_END = 0.05,
	BEAT_PITCH_RISE = 0.8,
	CHARGE_SHAKE = 0.15,
	-- The camera creeps this many studs in over the charge.
	CHARGE_PUSH = 1.6,
	-- At the top of the charge the weapon freezes mid-spin in silence this
	-- long, then the boom lands.
	PEAK_HOLD = 0.12,

	-- 2. Reveal.
	-- The hit: the camera kicks back KICK_PUSH studs (negative is back) over
	-- KICK_TIME and recovers over KICK_RECOVER; the weapon punches up to
	-- POP_SCALE of its size and snaps back over POP_TIME.
	KICK_PUSH = -1.2,
	KICK_TIME = 0.06,
	KICK_RECOVER = 0.35,
	POP_SCALE = 1.45,
	POP_TIME = 0.3,
	FLASH_TRANSPARENCY = 0.72,
	FLASH_FADE = 0.22,
	REVEAL_SOUND = "Explosion",
	REVEAL_STING = "Levelup",
	REVEAL_SHAKE = 0.4,
	-- The world flashes this bright, then settles back.
	FLASH_BRIGHTNESS = 0.05,
	GLOW_COLOR = Color3.fromRGB(255, 220, 80),
	-- Light, so the weapon itself stays easy to see.
	GLOW_TRANSPARENCY = 0.8,
	BURST_COLOR = Color3.fromRGB(255, 230, 120),
	BURST_PARTICLES = 60,
	-- A ring of light that swells out from the weapon and fades (a second,
	-- white one follows, LOOK.SECOND_RING_DELAY later, at 60%).
	SHOCKWAVE_SIZE = 10,
	SHOCKWAVE_TIME = 0.5,
	-- The sunburst behind the weapon turns this many degrees a second (each
	-- layer times its LOOK.SUNBURST Spin); twinkles take this colour.
	RAY_SPIN_SPEED = 12,
	RAY_COLOR = Color3.fromRGB(255, 235, 150),
	FADE_TIME = 0.5,
	-- The world while the weapon is on show (after the flash).
	SHOW_BRIGHTNESS = 0,
	SHOW_SATURATION = -0.06,

	-- 3. Showcase. The weapon sways SHOW_SWAY degrees either side of facing
	-- the camera (the sway's cycle advancing SHOW_SWAY_SPEED degrees a
	-- second), leaned SHOW_TILT degrees.
	SHOW_SWAY = 22,
	SHOW_SWAY_SPEED = 38,
	SHOW_TILT = 17,
	BANNER_TITLE = "NEW WEAPON!",
	BANNER_SLAM_SCALE = 0.84,
	BANNER_SLAM_TIME = 0.3,
	BANNER_FADE_TIME = 0.35,
	BANNER_SHAKE = 0.25,
	-- The banner sits at least this far (a share of the screen) below the
	-- top black bar.
	BANNER_BAR_GAP = 0.035,
	-- Seconds after the reveal before input continues (so the click that
	-- bought it can't skip it), when the prompt appears.
	CONTINUE_DELAY = 0.8,
	CONTINUE_TEXT = "Press anything to continue",
	CONTINUE_TEXT_TOUCH = "Tap anywhere to continue",
	-- The prompt fades in over this long, then pulses this many times a
	-- second, growing up to CONTINUE_PULSE_SIZE (a share of its size).
	CONTINUE_FADE_TIME = 0.3,
	CONTINUE_PULSE_SPEED = 0.6,
	CONTINUE_PULSE_SIZE = 0.06,
	-- Played on the press that continues (an SFX name).
	CONTINUE_SOUND = "Click",

	-- 4. Finale.
	FLY_TIME = 0.22,
	TRAIL_LIFETIME = 0.25,
	LAND_SOUND = "Sparkle",
	LAND_SHAKE = 0.5,
	LAND_PARTICLES = 24,
	LAND_RING_SIZE = 14,
	-- The player flashes this colour as the weapon lands.
	LAND_FLASH_COLOR = Color3.fromRGB(255, 255, 255),
	LAND_FLASH_TIME = 0.25,
	CONFETTI = true,

	-- The screen during the reveal: the HUD is held hidden and black bars
	-- slide in; these core UIs and the backpack go too.
	HIDDEN_CORE_GUI = {
		Enum.CoreGuiType.PlayerList,
		Enum.CoreGuiType.Chat,
		Enum.CoreGuiType.EmotesMenu,
		Enum.CoreGuiType.Health,
	},

	-- The look: camera-facing images (BillboardGuis, studs across) and
	-- particles on VFX textures already in Shared.Assets.Effects.
	LOOK = {
		-- How bright the glowing images draw (BillboardGui.Brightness).
		BRIGHTNESS = 1,
		GLOW_IMAGE = "rbxasset://textures/particles/flare_main.dds",
		RING_IMAGE = "rbxassetid://12402878232",
		SPARK_TEXTURE = "rbxassetid://8030734851",
		TWINKLE_TEXTURE = "rbxassetid://114082716877453",
		CHARGE_TEXTURE = "rbxasset://textures/particles/sparkles_main.dds",
		-- Charge streaks are stretched along their flight (ParticleEmitter.Squash).
		CHARGE_STRETCH = -1.5,
		-- The core glow swells to this size through the charge, then flares
		-- out to FLARE_SCALE times that as it bursts.
		CHARGE_GLOW_SIZE = 6,
		FLARE_SCALE = 1.45,
		SECOND_RING_DELAY = 0.12,
		LIGHT_RANGE = 16,
		LIGHT_BRIGHTNESS = 1,
		TWINKLE_RATE = 14,
		-- The sunburst sits this far behind the weapon, grows in over
		-- SUNBURST_GROW_TIME (Back easing), fades in over SUNBURST_FADE_IN and
		-- breathes by this share. Its layers, back to front: Size in studs,
		-- Spin (times RAY_SPIN_SPEED, negative turns the other way), Offset
		-- toward the camera, and Transparency once shown. A Glow is an Image;
		-- Rays are Count bars through the middle (2 rays each), Width a share
		-- of the layer, every other one ShortShare as long.
		-- The showcase's backdrop: a billboard BACKDROP_SIZE studs (wide, tall)
		-- BACKDROP_BEHIND studs behind the weapon, a gradient from BACKDROP_TOP
		-- to BACKDROP_BOTTOM, fading in to BACKDROP_TRANSPARENCY with the dim
		-- and out over FLY_TIME as the weapon flies home.
		BACKDROP_BEHIND = 3.5,
		BACKDROP_SIZE = Vector2.new(180, 110),
		BACKDROP_TOP = Color3.fromRGB(37, 44, 72),
		BACKDROP_BOTTOM = Color3.fromRGB(14, 11, 28),
		BACKDROP_TRANSPARENCY = 0.1,
		SUNBURST_BEHIND = 2.65,
		SUNBURST_GROW_TIME = 0.45,
		SUNBURST_FADE_IN = 0.3,
		SUNBURST_BREATHE = 0.04,
		SUNBURST = {
			{ Kind = "Glow", Image = "rbxasset://textures/particles/flare_main.dds", Size = 10, Spin = 0, Offset = -0.3, Transparency = 0.68, Color = Color3.fromRGB(255, 170, 40) },
			{ Kind = "Rays", Count = 14, Width = 0.235, ShortShare = 0.82, Size = 15, Color = Color3.new(1, 1, 1) },
			{ Kind = "Glow", Image = "rbxasset://textures/particles/flare_main.dds", Size = 5, Spin = 0, Offset = 0, Transparency = 0.78, Color = Color3.fromRGB(255, 240, 190) },
		},
	},
}
