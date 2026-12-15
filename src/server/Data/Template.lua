local BigNumber = require(game.ReplicatedStorage.Shared.Modules.BigNumber)

local Template = {
	Cash = BigNumber.New( 0),

	InventoryAnimals = {},
	BaseAnimals = {},

	TrainingLevel = 1,
	BaseLevel = 1,

	-- How far down the valley the player can shoot (HuntConfig.GetMaxDistance),
	-- trained at the training dummy (TrainingService). A new player's 0 still
	-- reaches GreenFields.
	Range = 0,
	Rebirths = 0,

	OwnedPasses = {},

	-- "" means nothing equipped - the sentinel TrailsConfig/AurasConfig's
	-- GetMultiplierForEquipped already treats as a 1x multiplier.
	EquippedTrail = "",
	EquippedAura = "",

	-- Guns bought at the Gun Shop, keyed by GunsConfig.Guns name (a set, read
	-- through DataManager.Owns). GunsConfig.STARTER_GUN is owned without an entry
	-- here. EquippedGun is the one in hand; "" means the starter.
	OwnedGuns = {},
	EquippedGun = "",

	DiscoveredAnimals = {},
	ClaimedIndexRewards = {}, -- keyed by animal name, one Cash/Range claim each

	TutorialCompleted = false,
	-- Tutorial shop steps already paid for, keyed by section name (a set, read
	-- through DataManager.Owns). Tutorial progress itself lives in memory, so
	-- without this a player could rejoin before finishing and be paid again.
	TutorialCashGiven = {},

	-- Most pipes passed in one Flappy Bird run (MiniGamesService).
	FlappyBest = 0,

	-- The shop gift being bought ({ UserId, GiftId }, ShopGiftService), so its
	-- receipt knows who it's for; {} when none.
	PendingShopGift = {},

	-- The daily deal (DailyDealService): the UTC day number of the last deal
	-- bought, and of the one being bought (its receipt pays that day's deal,
	-- even if it lands after midnight).
	DailyDealBoughtDay = 0,
	DailyDealPendingDay = 0,

	-- Days claimed in the current 7-day cycle (0..7) and os.time() of the last
	-- claim (0 = never). Both scalar so they replicate to Player.PlayerData.
	DailyRewardStreak = 0,
	DailyRewardLastClaimAt = 0,

	-- os.time() last stamped while the player was in game (0 = never), and the
	-- offline earnings waiting to be claimed. See OfflineEarningsService.
	LastOnlineAt = 0,
	PendingOfflineCash = 0,
	PendingOfflineSeconds = 0,
	-- Boosted claims paid for with nothing to boost; each boosts a later claim.
	OfflineBoostCredits = 0,

	-- { { Id, Reward } } won but not yet paid - paid as the spin strip lands,
	-- or on the next join if the player left first.
	FreeGiftPending = {},
}

return Template
