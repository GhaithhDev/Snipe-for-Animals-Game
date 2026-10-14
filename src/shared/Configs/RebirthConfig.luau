local RebirthConfig = {}

export type Tier = {
	SpeedRequired: number,
	Multiplier: number,
}

-- Rebirths[n] is the n-th rebirth: the Speed stat the player must have reached
-- to perform it, and the treadmill Speed multiplier they keep once it's done.
-- A rebirth resets Speed back to a new player's, so each SpeedRequired is
-- re-earned from scratch with the previous tier's Multiplier helping.
RebirthConfig.Rebirths = {
	[1] = { SpeedRequired = 100_000, Multiplier = 1.5 },
	[2] = { SpeedRequired = 500_000, Multiplier = 2 },
	[3] = { SpeedRequired = 2_500_000, Multiplier = 2.5 },
	[4] = { SpeedRequired = 10_000_000, Multiplier = 3 },
	[5] = { SpeedRequired = 50_000_000, Multiplier = 4 },
	[6] = { SpeedRequired = 250_000_000, Multiplier = 5 },
	[7] = { SpeedRequired = 1_000_000_000, Multiplier = 6 },
	[8] = { SpeedRequired = 5_000_000_000, Multiplier = 8 },
	[9] = { SpeedRequired = 20_000_000_000, Multiplier = 10 },
	[10] = { SpeedRequired = 50_000_000_000, Multiplier = 12 },
} :: { [number]: Tier }

RebirthConfig.MAX_REBIRTHS = #RebirthConfig.Rebirths

-- The treadmill multiplier for a player who has done `rebirths` rebirths.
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
