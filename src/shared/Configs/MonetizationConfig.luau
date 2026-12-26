-- GamePasses: permanent one-time unlocks (ownership-tracked, idempotent).
-- Names must be globally unique across all GamePasses categories - they all
-- write into the same flat DataManager "OwnedPasses" store.

-- DevProducts: repeatable/consumable purchases, fulfilled dynamically via
-- MonetizationService.RegisterConsumable by whichever feature owns them.

-- Every id is a Developer Product of this game (universe 10780759306). A
-- product only sells in the game that owns it, so a copy of the game needs its
-- own. All but OfflineEarningsBoost were created through Open Cloud on
-- 2026-12-26 at 1 Robux each - set the real prices on the Creator Dashboard.
-- An entry at 0 is a placeholder; MonetizationService.Start() warns about it.
return {
	GamePasses = {
		RangePass = {
			Tier2 = 3753038622,
			Tier4 = 3753038958,
			Tier8 = 3753038981,
			Tier16 = 3753039004,
		},

		-- Permanent multiplier unlocks sold in the Shop's Gamepasses section.
		-- Keys must stay in sync with BoostPassesConfig.
		Boosts = {
			Money2x = 3753039022,
			Range2x = 3753039039,
		},
		
		Trails = {
			Green = 3753039059,
			Blue = 3753039082,
			Purple = 3753039097,
			Red = 3753039123,
			Yellow = 3753039142,
		},
		Auras = {
			Purple = 3753039166,
			Red = 3753039190,
			Yellow = 3753039203,
			Green = 3753039223,
			Blue = 3753039241,
		},
	},

	DevProducts = {
		-- The offline earnings popup's x5 claim (OfflineEarningsConfig.BOOST).
		OfflineEarningsBoost = 3745009948,

		ServerBoost = {
			3753039535, --2x
			3753039553, --4x
			3753039558, -- 6x
			3753039582, --8x
			3753039609, --10x
		},

		RangeBoost = {
			3753039637, -- 10 minutes
			3753039662, -- 30 minutes
			3753039685, -- 60 minutes
		},
		
		MoneyPack = {
			3753039711,
			3753039734,
			3753039752,
			3753039774,
			3753039803,
		},

		RangePack = { 3753039839, 3753039870, 3753039907, 3753039928, 3753039956 },

		-- The Robux daily deal (OffersConfig, DailyDealService).
		DailyDeal = 3753039983,

		-- Gifting a shop item to another player (ShopGiftService), one product
		-- per ShopGiftConfig.Items gift id. A gift id left at 0 is free in
		-- Studio and hides its Gift button live.
		Gifts = {
			Money2x = 3753040192,
			Range2x = 3753040225,
			MoneyPack1 = 3753040256,
			MoneyPack2 = 3753040285,
			MoneyPack3 = 3753040307,
			MoneyPack4 = 3753040321,
			MoneyPack5 = 3753040333,
			RangePack1 = 3753040352,
			RangePack2 = 3753040369,
			RangePack3 = 3753040394,
			RangePack4 = 3753040418,
			RangePack5 = 3753040447,
		},
	},

	-- A one-off offer (the daily deal, the starter pack) refuses a second
	-- prompt while one is still on its way (MonetizationService.
	-- IsPurchasePending): while Roblox's prompt is open, at most PROMPT_TIMEOUT
	-- seconds, and after a purchase until its receipt is paid, at most
	-- RECEIPT_WAIT seconds. Without it a quick second press could charge twice.
	PendingPurchase = {
		PROMPT_TIMEOUT = 120,
		RECEIPT_WAIT = 20,
	},
}
