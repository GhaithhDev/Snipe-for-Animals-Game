local BatsConfig = {}

export type Item = {
	Name: string,
	-- nil means the bat needs no unlock. Otherwise it's an EggsConfig.AreaOrder
	-- key, and the bat is available exactly while that biome is complete in the
	-- index (IndexService.IsBiomeComplete) - availability is derived from
	-- DiscoveredAnimals rather than stored, so it can never desync.
	Area: string?,
}

-- Everyone holds this one whenever no biome bat is equipped.
BatsConfig.DEFAULT_BAT = "Normal"

-- Keyed by name - must match the ReplicatedStorage.Shared.Assets.Bats Tool's
-- BatId attribute exactly, and (for the six biome bats) an EggsConfig.AreaOrder
-- key exactly. Sharing the area key means IndexConfig.BiomeButtonToArea stays
-- the one place the GUI's casing ("Wetlands") is translated to the data's
-- ("WetLands"), so nothing here has to special-case it.
--
-- Bats are purely cosmetic: every one of them swings with the tunables below.
BatsConfig.Items = {
	Normal = { Name = "Normal Bat", Image = "rbxassetid://88484610682019" },
	GreenFields = { Name = "GreenFields Bat", Image = "rbxassetid://92211187621741", Area = "GreenFields" },
	WetLands = { Name = "WetLands Bat", Image = "rbxassetid://123849945487438", Area = "WetLands" },
	SandLands = { Name = "SandLands Bat", Image = "rbxassetid://133598401753871", Area = "SandLands" },
	WildWoods = { Name = "WildWoods Bat", Image = "rbxassetid://136157160887171", Area = "WildWoods" },
	FrozenLands = { Name = "FrozenLands Bat", Image = "rbxassetid://100192388675273", Area = "FrozenLands" },
	LavaLands = { Name = "LavaLands Bat", Image = "rbxassetid://98251002891280", Area = "LavaLands" },
	OceanDepths = { Name = "OceanDepths Bat", Image = "rbxassetid://108871217138048", Area = "OceanDepths" },
	AncientLands = { Name = "AncientLands Bat", Image = "rbxassetid://122606190925662", Area = "AncientLands"},
	CosmicLands = { Name = "CosmicLands Bat", Image = "rbxassetid://80282157030967", Area = "CosmicLands"},
	CherryBlossom = { Name = "CherryBlossom Bat", Image = "rbxassetid://104204769102518", Area = "CherryBlossom"},
	["Enchanted Mushroom Forest"] = { Name = "Enchanted Mushroom Forest Bat", Image = "rbxassetid://72827816559988", Area = "Enchanted Mushroom Forest"},
	["Stormpeak Highlands"] = { Name = "Stormpeak Highlands Bat", Image = "rbxassetid://135015145727942", Area = "Stormpeak Highlands"},
} :: { [string]: Item }

BatsConfig.SWING_ANIMATION_NAME = "BatSwing"

BatsConfig.SWING_COOLDOWN = 0.8 -- seconds between accepted swings

-- Windup: how long after Activated the hitbox is tested. Deliberately a timer
-- rather than an animation marker so swinging works fully before a real swing
-- clip exists (AnimationsConfig.BatSwing is still a placeholder id) - retune to
-- the clip's impact frame once it does.
BatsConfig.SWING_HIT_DELAY = 0.15

BatsConfig.HITBOX_SIZE = Vector3.new(6, 6, 7)
BatsConfig.HITBOX_FORWARD_OFFSET = 3.5 -- studs in front of the swinger's HumanoidRootPart

-- Matches EggGuardsConfig's catch numbers, so being batted feels the same as
-- being caught by a guard. Separate constants so the two can diverge later.
BatsConfig.KNOCKBACK_FORCE = 145
BatsConfig.KNOCKBACK_UPWARD_FORCE = 15
BatsConfig.STUN_DURATION = 0.5

-- Returns DEFAULT_BAT for "" (nothing equipped) or an unknown id.
function BatsConfig.Resolve(id: string): string
	local item = id ~= "" and BatsConfig.Items[id]
	return item and id or BatsConfig.DEFAULT_BAT
end

return BatsConfig
