--!strict
--[[
	IntroConfig

	Everything tunable about the loading screen (src/first). Ported from Throw
	Food for Animals.

	default.project.json maps this one file to two places: Shared.Configs, and
	ReplicatedFirst.Intro, because the loading screen starts before Shared has
	replicated. For the same reason it must not require anything.

	The look is ReplicatedFirst.IntroScreen, authored in Studio.
]]

export type StageKey = "Game" | "Data" | "Controllers" | "UI" | "Images" | "Map" | "Assets"

export type StageDefinition = {
	Key: StageKey,
	Text: string,
	Weight: number,
	Timeout: number,
	Essential: boolean,
}

local IntroConfig = {}

-- Live servers always show the loading screen. false skips it in Studio
-- playtests, where it would hold up every test run.
IntroConfig.SHOW_IN_STUDIO = true

-- Seconds the script waits for ReplicatedFirst.IntroScreen before giving up
-- and letting the player straight in.
IntroConfig.GUI_TIMEOUT = 10

IntroConfig.TEXT = {
	Skip = "Skip", -- on the button
	GettingReady = "Getting ready...", -- status after a skip, while the essentials finish
	Ready = "Ready!", -- status once everything is in
}

-- Names under SoundService.SFX. A missing one plays nothing.
IntroConfig.SOUNDS = {
	SkipHover = "Hover", -- pointer moves onto Skip
	Skip = "Click", -- Skip pressed
	Ready = "Pop_Up_Sound", -- the bar reaches 100%
	Reveal = "Slide", -- the circle closes over the screen
}

------------------------------------------------------------------------
-- The screen
------------------------------------------------------------------------

-- Seconds the screen stays up at least, so a fast join doesn't flash it.
IntroConfig.MINIMUM_SECONDS = 2

-- The picture itself is set on ReplicatedFirst.IntroScreen.Loading.Picture.
IntroConfig.PICTURE = {
	-- How see-through it is while it loads. Just under 1 (invisible): Roblox
	-- doesn't prepare a picture that isn't drawn at all.
	WaitingTransparency = 0.99,
	FadeTime = 0.25, -- seconds it takes to fade in once it's ready
}

IntroConfig.BAR = {
	Speed = 6, -- how quickly the bar catches up to real progress (higher = snappier)
	SettledAt = 0.995, -- how full it must be drawn to count as 100%, 0 to 1
	SettleTimeout = 0.6, -- the longest it waits to visibly reach 100%, in seconds
	ShineBase = Color3.fromRGB(95, 205, 65), -- the fill's colour
	ShineBright = Color3.fromRGB(205, 255, 150), -- the band of light that sweeps across it
	ShineWidth = 0.2, -- the band's width, as a share of the fill
	ShineRotation = 20, -- the band's tilt, in degrees
	ShineSeconds = 1.8, -- seconds one sweep takes
}

IntroConfig.TIPS = {
	Seconds = 4, -- seconds each tip stays up
	FadeTime = 0.25, -- seconds a tip takes to fade in or out
	-- One line under the bar, starting at a random one.
	Lines = {
		"Hit the dummy in your base to train your Range.",
		"More Range means you can reach rarer animals.",
		"Place animals in your pen to earn Cash, even while you're away.",
		"Buy better guns at the Gun Shop.",
		"Fuse 3 animals into one heavier animal.",
		"Look out for rare Gold, Diamond and Rainbow animals.",
	},
}

IntroConfig.SKIP = {
	Delay = 0, -- seconds before the button appears (0: straight away)
	PopTime = 0.25, -- seconds the button takes to pop in
	-- For players without a pointer: a press counts as a click on Skip.
	Keys = { Enum.KeyCode.ButtonA, Enum.KeyCode.Space, Enum.KeyCode.Return },
}

------------------------------------------------------------------------
-- The way out: 100% pops, a circle closes, the game opens up behind it
------------------------------------------------------------------------
IntroConfig.FINALE = {
	PopScale = 1.12, -- how big the bar swells at 100% (1 = its normal size)
	PopTime = 0.12, -- seconds it takes to swell
	SettleTime = 0.3, -- seconds it springs back over
	ReadyHold = 0.5, -- seconds "Ready!" stays up before the circle closes
	CoverTime = 0.3, -- seconds the circle takes to cover the screen, and to clear it
	CoverHold = 0.15, -- seconds the screen stays black
	FovKick = 12, -- degrees wider the camera starts, easing in as the game appears
	-- Seconds the camera takes to ease in. Keep it under 0.8: a player who runs
	-- straight to the dummy or the shooting line gets there about then, and those
	-- cameras remember the FOV they start from.
	FovTime = 0.7,
	PopupDelay = 1.2, -- seconds of plain game before a reward popup may open by itself (IntroGate.IsSettled)
	Haptic = Enum.HapticEffectType.UINotification, -- buzz at 100%, on phones and gamepads
}

------------------------------------------------------------------------
-- What it waits for
------------------------------------------------------------------------

--[[
	Stages run at once; each fills its Weight of the bar. Timeout (seconds)
	stops one stage holding a player at the door: Game counts from the start,
	the others from when the game finished replicating.

	Essential stages must finish (or time out) before the game opens, skip or
	no skip: they are what makes the HUD and data work.
]]
IntroConfig.STAGES = {
	{ Key = "Game", Text = "Connecting...", Weight = 0.1, Timeout = 60, Essential = true },
	{ Key = "Data", Text = "Loading your save...", Weight = 0.15, Timeout = 30, Essential = true },
	{ Key = "Controllers", Text = "Starting up...", Weight = 0.15, Timeout = 30, Essential = true },
	{ Key = "UI", Text = "Preparing menus...", Weight = 0.1, Timeout = 20, Essential = true },
	-- The menus' pictures, so no panel opens with a blank button or icon.
	{ Key = "Images", Text = "Loading menus...", Weight = 0.1, Timeout = 15, Essential = true },
	{ Key = "Map", Text = "Loading the map...", Weight = 0.2, Timeout = 30, Essential = false },
	{ Key = "Assets", Text = "Loading assets...", Weight = 0.2, Timeout = 30, Essential = false },
} :: { StageDefinition }

-- Share of the Map stage done once the character is in, 0 to 1; streaming in the
-- ground around it is the rest.
IntroConfig.MAP_CHARACTER_SHARE = 0.3

-- ScreenGuis under PlayerGui that the UI stage waits for.
IntroConfig.REQUIRED_GUIS = { "Main", "HUD", "HuntGui", "CircleTransition" }

IntroConfig.PRELOAD = {
	-- Folders the Assets stage downloads, each a service then a path down.
	-- What a player meets in the first minutes. Animals, Eggs and
	-- MutationModels are left out on purpose: thousands of parts, most for
	-- animals met hours later, and they load on demand anyway.
	Roots = {
		{ "ReplicatedStorage", "Shared", "Assets", "Hunt" },
		{ "ReplicatedStorage", "Shared", "Assets", "VFX" },
		{ "ReplicatedStorage", "Shared", "Assets", "BillBoards" },
		{ "ReplicatedStorage", "Shared", "Assets", "Tutorial" },
		{ "ReplicatedStorage", "Shared", "Assets", "Dice" },
		{ "ReplicatedStorage", "Shared", "Assets", "ClaimShowcase" },
		{ "SoundService" },
	},
	Workers = 6, -- how many batches download at once
	BatchSize = 8, -- assets per batch
	ScanBudget = 1 / 120, -- seconds of searching for assets per frame
}

------------------------------------------------------------------------
-- Holding the game back meanwhile
------------------------------------------------------------------------

-- Seconds to wait for the PlayerModule, which switches the player's controls
-- off. Past this they can move behind the screen.
IntroConfig.CONTROLS_TIMEOUT = 30

-- Core UI hidden while loading. Backpack is left out: our own hotbar owns it.
IntroConfig.HIDDEN_CORE_GUI = {
	Enum.CoreGuiType.PlayerList,
	Enum.CoreGuiType.Chat,
	Enum.CoreGuiType.EmotesMenu,
	Enum.CoreGuiType.Health,
}

-- The client bootstrap (init.client.luau) reporting how far it has got.
IntroConfig.BOOT = {
	InitShare = 0.5, -- share of "Starting up" given to the Inits, 0 to 1; the Starts get the rest
	YieldEvery = 1 / 30, -- seconds of Init between frames, so the screen keeps moving
}

-- LocalPlayer attributes linking the loading screen and the client.
IntroConfig.ATTRIBUTES = {
	Finished = "IntroFinished", -- false behind the loading screen, true after it
	BootProgress = "BootProgress", -- 0 to 1 through every Init and Start
	BootDone = "BootDone", -- true once every controller has started
}

return IntroConfig
