export type BoostPass = {
	PassId: string,
	FrameName: string,
	Multiplier: number,
}

-- Permanent multiplier passes sold in the Shop's Gamepasses section. PassId
-- must match the MonetizationConfig.GamePasses.Boosts key exactly; FrameName is
-- the tile's child name under Shop.ScrollingFrame.GamepassesFrame.Background.
--
-- Shared by ShopController (tile wiring), AnimalsService (Money2x on passive
-- income) and TrainingService (Range2x on training gains) so the multiplier is
-- defined once.
return {
	Money2x = {
		PassId = "Money2x",
		FrameName = "2xMoney",
		Multiplier = 2,
	},

	Range2x = {
		PassId = "Range2x",
		FrameName = "2xRange",
		Multiplier = 2,
	},
} :: { [string]: BoostPass }
