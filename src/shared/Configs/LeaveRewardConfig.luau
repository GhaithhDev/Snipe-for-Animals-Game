--[[
	LeaveRewardConfig

	The one-off gift offered when a player opens the Roblox escape menu and then
	comes back (LeaveRewardService + LeaveRewardController). Roblox gives no way
	to know they pressed "Leave" - and no way to close its menu - so the popup
	is armed on GuiService.MenuOpened and shown on MenuClosed, which is the same
	thing from the game's side: if they really left, nothing was spent.

	Rewards use the shared vocabulary in DailyRewardsConfig, so this pays through
	RewardsService.Grant and labels itself through DailyRewardsConfig.GetDisplay
	exactly like the daily and playtime cards do.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DailyRewardsConfig = require(ReplicatedStorage.Shared.Configs.DailyRewardsConfig)

local LeaveRewardConfig = {}

-- Paid together, in order, on a single claim. The cash is progress-scaled (10
-- minutes of their own income, never under Amount) so it's worth stopping for at
-- every stage without ever skipping an area - the same sizing as the Day 4 daily
-- reward. The boost is the part that actually buys retention: it's only worth
-- anything if they stay and let it run.
LeaveRewardConfig.Rewards = {
	{ Type = "CashMinutes", Minutes = 10, Amount = 10_000, Image = "rbxassetid://79110240248425" },
	{ Type = "MoneyBoost", DurationMinutes = 5, Multiplier = 2, Image = "rbxassetid://72395019481669" },
} :: { DailyRewardsConfig.DailyReward }

-- Gates, checked server-side in LeaveRewardService. Both double as the test
-- switches: RequireTutorial = false and MIN_SESSION_SECONDS = 0 make the popup
-- appear on the first Escape of a fresh Play session.
LeaveRewardConfig.RequireTutorial = true

-- The offer is once per session, so a player could rejoin to farm it. This is
-- what stops that being worth doing: five minutes of play costs more than the
-- ten minutes of income it pays, once travel and the boost they'd be throwing
-- away are counted.
--
-- Waived for one case (LeaveRewardService.waivesSessionGate): a player who
-- joined with the tutorial unfinished and completed it this session. They have
-- put in real time but the session clock says otherwise, and they are the most
-- likely of anyone to walk. It costs nothing to allow, because TutorialCompleted
-- is persisted and set once ever - so the waiver can only ever fire on a
-- profile's first session, and a farmer's profile has it set already.
LeaveRewardConfig.MIN_SESSION_SECONDS = 3 * 60

-- Seconds between the Roblox menu dismissing and the popup bouncing in. The
-- menu fades rather than cutting, and opening underneath that fade loses the
-- bounce and the sound - the whole point of the beat.
LeaveRewardConfig.SHOW_DELAY = 0

return LeaveRewardConfig
