local RebirthConfig = {}

export type Tier = {
	RangeRequired: number,
	Multiplier: number,
}

-- Rebirths[n] is the n-th rebirth: the Range stat the player must have reached
-- to perform it, and the training dummy Range multiplier they keep once it's done.
-- A rebirth resets Range back to a new player's, so each RangeRequired is
-- re-earned from scratch with the previous tier's Multiplier helping.
RebirthConfig.Rebirths = {
	[1] = { RangeRequired = 100_000, Multiplier = 1.5 },
	[2] = { RangeRequired = 500_000, Multiplier = 2 },
	[3] = { RangeRequired = 2_500_000, Multiplier = 2.5 },
	[4] = { RangeRequired = 10_000_000, Multiplier = 3 },
	[5] = { RangeRequired = 50_000_000, Multiplier = 4 },
	[6] = { RangeRequired = 250_000_000, Multiplier = 5 },
	[7] = { RangeRequired = 1_000_000_000, Multiplier = 6 },
	[8] = { RangeRequired = 5_000_000_000, Multiplier = 8 },
	[9] = { RangeRequired = 20_000_000_000, Multiplier = 10 },
	[10] = { RangeRequired = 50_000_000_000, Multiplier = 12 },
} :: { [number]: Tier }

RebirthConfig.MAX_REBIRTHS = #RebirthConfig.Rebirths

-- The training dummy multiplier for a player who has done `rebirths` rebirths.
function RebirthConfig.GetMultiplier(rebirths: number): number
	if rebirths <= 0 then
		return 1
	end
	return RebirthConfig.Rebirths[math.min(rebirths, RebirthConfig.MAX_REBIRTHS)].Multiplier
end

-- The rebirth a player who has done `rebirths` would do next, nil once maxed.
function RebirthConfig.GetNext(rebirths: number): Tier?
	return RebirthConfig.Rebirths[rebirths + 1]
end

return RebirthConfig
