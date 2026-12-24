--[[
	TutorialConfig

	The new-player tutorial (TutorialService, TutorialController): hunt an
	animal, put it in the pen, train on the dummy, step off it, buy a better
	gun, then a trail and the daily reward.
]]

local TutorialConfig = {}

-- Hits on the training dummy that finish the Train step.
TutorialConfig.TrainingShotsRequired = 3

-- Order the client walks through; TutorialService builds each player's progress table
-- from this list, so adding a section here is all it takes server-side (plus a
-- CompleteSection call wherever it is achieved). The shop steps are UI steps: the
-- server hands the player the cash they need when each becomes active
-- (TutorialService's activation hooks) and the client spotlights the button.
TutorialConfig.Sections = {
	"Hunt", -- HuntService: an animal shot (and so won)
	"PlacePet", -- AnimalsService: animal placed in the pen
	"Train", -- TrainingService: required dummy hits reached
	"Leave", -- TrainingService: stepped off the dummy (Leave, a jump, or a respawn)
	"BuyGun", -- GunService: the next gun bought (its price is given first)
	"BuyTrail", -- TrailsAndAurasService: a trail granted (cheapest unowned one's cost is given first)
	"DailyReward", -- DailyRewardsService: a reward claimed (skipped when none is claimable)
}

-- Banner title (StarterGui.Tutorial.Banner.Title).
TutorialConfig.Text = {
	Hunt = "Hunt your first animal!",
	PlacePet = "Place your animal in your pen.",
	Train = "Train on your dummy",
	Leave = "Press Leave!",
	BuyGun = "Buy a new gun!",
	BuyTrail = "Buy a new trail at the Trail Shop!",
	DailyReward = "Claim your daily reward!",
}

-- The smaller line under it (Subtitle): how to do it.
TutorialConfig.Hints = {
	Hunt = "Shoot from the starting platform.",
	PlacePet = "Follow the arrow back to your base.",
	Train = "Stand in the circle to shoot automatically.",
	Leave = "Use the highlighted button to stop training.",
	BuyGun = "Follow the arrow to the Gun Shop.",
	BuyTrail = "Choose a trail in the Aura & Trail Shop.",
	DailyReward = "Press CLAIM on today's reward.",
}

-- The step count in the banner's corner (StepBadge.Counter).
TutorialConfig.STEP_TEXT = "STEP {step}/{total}"

-- The picture beside the title (StepIcon).
local GUN_ICON = "rbxassetid://81426247564096"
local PET_ICON = "rbxassetid://97165827243638"
local REWARD_ICON = "rbxassetid://108470961834199"
TutorialConfig.StepIcons = {
	Hunt = GUN_ICON,
	PlacePet = PET_ICON,
	Train = GUN_ICON,
	Leave = GUN_ICON,
	BuyGun = GUN_ICON,
	BuyTrail = PET_ICON,
	DailyReward = REWARD_ICON,
}

-- Banner title while a UI section is done but its frame is still open: the X is
-- spotlit and the next section waits for the frame to close.
TutorialConfig.CloseText = {
	BuyGun = "Close the shop to continue",
	BuyTrail = "Close the shop to continue",
	DailyReward = "Close the rewards to continue",
}

-- The line under it meanwhile.
TutorialConfig.CLOSE_HINT = "Press the highlighted X."

-- Label under the ObjectiveIndicator arrow. Sections without one get no indicator.
TutorialConfig.IndicatorLabel = {
	Hunt = "Shoot from here",
	PlacePet = "Place your animal here",
	Train = "Train here",
	BuyGun = "Gun Shop",
	BuyTrail = "Trail Shop",
}

-- The gun stall the BuyGun step leads to: its model at Map.Hub.<GUN_SHOP>.<GUN_SHOP>,
-- or, while that's streamed out, the walk-up box Functional.OpenFrames.GunShop.
TutorialConfig.GUN_SHOP = "Gun Shop"

TutorialConfig.TargetRefreshInterval = 0.25 -- seconds between target re-picks
TutorialConfig.ReopenDelay = 1.5 -- seconds before a frame the tutorial opened itself (DailyRewards) is reopened after being closed early

return TutorialConfig
