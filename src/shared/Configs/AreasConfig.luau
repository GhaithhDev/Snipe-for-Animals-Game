--[[
	AreasConfig

	The areas the player shoots into. They sit in one straight line down the
	valley, starting at the shooting line (Workspace.Functional.ShootingLine,
	the glowing strip players step onto to aim) and running out along its
	LookVector, GreenFields first. Each area ends where its marker in
	Workspace.Functional.AreaEndAt sits (AreaEnds), so areas can be any length,
	and starts exactly where the one before it ends - so which area a point is
	in is a lookup on its distance down the line (GetAreaAtDistance), the same
	on server and client. Range (HuntConfig.GetMaxDistance) is measured on the
	same line.

	Areas lists each area's animals weakest first, each with its spawn Weight:
	a relative weight among that area's wild animals (WildAnimalsService), and
	the same falloff rewards hand animals out with (RollRewardAnimal). The
	area's floor, where its wild animals roam, is the part named after it in
	Workspace.Functional.AreaFloors.
]]

local AreaEnds = require(script.Parent.AreaEnds)

local AreasConfig = {}

export type AreaAnimal = { Name: string, Weight: number }

-- Nearest the shooting line first.
AreasConfig.AreaOrder = {
	"GreenFields",
	"WetLands",
	"SandLands",
	"WildWoods",
	"FrozenLands",
	"LavaLands",
	"OceanDepths",
	"AncientLands",
	"CosmicLands",
	"CherryBlossom",
	"Enchanted Mushroom Forest",
	"Stormpeak Highlands",
}

-- Each area's animals, weakest first, with their spawn weight. The last one of
-- the later areas is Eternal: a weight far below the rest makes it a rare
-- sighting rather than never.
AreasConfig.Areas = {
	GreenFields = {
		{ Name = "Chicken", Weight = 1 },
		{ Name = "Pipi Avocado", Weight = 0.8 },
		{ Name = "Pipi Kiwi", Weight = 0.6 },
		{ Name = "CapyBara", Weight = 0.5 },
		{ Name = "Raccoon", Weight = 0.4 },
		{ Name = "Wolf", Weight = 0.2 },
	},
	WetLands = {
		{ Name = "Goose", Weight = 1 },
		{ Name = "Bombardino Crocodilo", Weight = 0.8 },
		{ Name = "Bombombini Gusini", Weight = 0.6 },
		{ Name = "Ruota Rana", Weight = 0.5 },
		{ Name = "Turtle", Weight = 0.4 },
		{ Name = "Frog", Weight = 0.2 },
	},
	SandLands = {
		{ Name = "Camel", Weight = 1 },
		{ Name = "Elephant", Weight = 0.8 },
		{ Name = "Fragilo Camilo", Weight = 0.6 },
		{ Name = "Spider", Weight = 0.5 },
		{ Name = "Lirili Larila", Weight = 0.4 },
		{ Name = "Scorpion", Weight = 0.2 },
	},
	WildWoods = {
		{ Name = "Orangutini Ananasini", Weight = 1 },
		{ Name = "Udin Din Din Dun", Weight = 0.8 },
		{ Name = "Pandaccini Bananini", Weight = 0.6 },
		{ Name = "Chimpanzini Bananini", Weight = 0.4 },
		{ Name = "Big Foot", Weight = 0.3 },
		{ Name = "Tiger", Weight = 0.05 },
	},
	FrozenLands = {
		{ Name = "Frozen Tiger", Weight = 1 },
		{ Name = "Polar Bear", Weight = 0.8 },
		{ Name = "Penguin", Weight = 0.6 },
		{ Name = "Frozen Scorpion", Weight = 0.4 },
		{ Name = "Mammoth", Weight = 0.3 },
		{ Name = "Yeti", Weight = 0.05 },
	},
	LavaLands = {
		{ Name = "Lava Frog", Weight = 1 },
		{ Name = "Lava Tiger", Weight = 0.8 },
		{ Name = "Lava Spider", Weight = 0.6 },
		{ Name = "Lava Scorpion", Weight = 0.4 },
		{ Name = "Lava Mammoth", Weight = 0.3 },
		{ Name = "Lava Turtle", Weight = 0.05 },
	},
	OceanDepths = {
		{ Name = "PufferFish", Weight = 1 },
		{ Name = "Trippi Troppie", Weight = 0.8 },
		{ Name = "Bananita Dolphinita", Weight = 0.6 },
		{ Name = "Tralalero Tralala", Weight = 0.4 },
		{ Name = "MantaRay", Weight = 0.05 },
		{ Name = "Kraken", Weight = 0.01 },
	},
	AncientLands = {
		{ Name = "Dodo", Weight = 1 },
		{ Name = "Nuclearo Dinossauro", Weight = 0.8 },
		{ Name = "Pterodactyl", Weight = 0.6 },
		{ Name = "Stegosaurus", Weight = 0.4 },
		{ Name = "Triceratops", Weight = 0.05 },
		{ Name = "T-Rex", Weight = 0.01 },
	},
	CosmicLands = {
		{ Name = "Meteor Axolotl", Weight = 1 },
		{ Name = "Nebula Owl", Weight = 0.8 },
		{ Name = "Moon Rabbit", Weight = 0.6 },
		{ Name = "Comet Fox", Weight = 0.4 },
		{ Name = "Star Whale", Weight = 0.05 },
		{ Name = "Saturn Turtle", Weight = 0.01 },
	},
	CherryBlossom = {
		{ Name = "Spring Hedgehog", Weight = 1 },
		{ Name = "Cherry Crane", Weight = 0.8 },
		{ Name = "Petal Moth", Weight = 0.6 },
		{ Name = "Sakura Red Panda", Weight = 0.4 },
		{ Name = "Blossom Deer", Weight = 0.05 },
		{ Name = "Sakura Kitsune", Weight = 0.01 },
	},
	["Enchanted Mushroom Forest"] = {
		{ Name = "Mushroom Snail", Weight = 1 },
		{ Name = "GlowCap Frog", Weight = 0.8 },
		{ Name = "Spore Beetle", Weight = 0.6 },
		{ Name = "Bluecap Salamander", Weight = 0.4 },
		{ Name = "Mushroom Bat", Weight = 0.05 },
		{ Name = "Mushroom Golem", Weight = 0.01 },
	},
	["Stormpeak Highlands"] = {
		{ Name = "Storm Eagle", Weight = 1 },
		{ Name = "Thunder Deer", Weight = 0.8 },
		{ Name = "Lightining Lizard", Weight = 0.6 },
		{ Name = "Thunder Bear", Weight = 0.4 },
		{ Name = "Cloud Lynx", Weight = 0.05 },
		{ Name = "Storm Griffin", Weight = 0.01 },
	},
} :: { [string]: { AreaAnimal } }

-- The same lists as names only, weakest first (the Index, admin pickers).
AreasConfig.AnimalsPerArea = {} :: { [string]: { string } }
for area, animals in AreasConfig.Areas do
	local names = {}
	for _, animal in animals do
		table.insert(names, animal.Name)
	end
	AreasConfig.AnimalsPerArea[area] = names
end

-- The shooting line part and the folders beside it, all under
-- Workspace.Functional.
AreasConfig.LINE_NAME = "ShootingLine"
AreasConfig.END_MARKERS_NAME = "AreaEndAt"
AreasConfig.FLOORS_NAME = "AreaFloors"

-- Studs from the ShootingLine's centre to where GreenFields begins, measured
-- down the valley. The line sits just inside the hub at z = -48; the valley
-- (Map.Hub.StartLine) starts at z = -55.
AreasConfig.LINE_START_OFFSET = 7

-- Studs each area spans while the map can't be measured (no ShootingLine yet,
-- or an AreaEndAt marker missing) - a stand-in so the game runs before the
-- map is built; AreaEnds warns whenever it's used.
AreasConfig.FALLBACK_AREA_LENGTH = 500

-- Where each area ends, studs along the line, in AreaOrder.
local areaEnds = AreaEnds.Load({
	AreaOrder = AreasConfig.AreaOrder,
	StartOffset = AreasConfig.LINE_START_OFFSET,
	LineName = AreasConfig.LINE_NAME,
	MarkersName = AreasConfig.END_MARKERS_NAME,
	FallbackLength = AreasConfig.FALLBACK_AREA_LENGTH,
})

-- The far end of the last area.
AreasConfig.LINE_LENGTH = areaEnds[#areaEnds]

local areaIndex: { [string]: number } = {}
for index, area in AreasConfig.AreaOrder do
	areaIndex[area] = index
end

local areaOfAnimal: { [string]: string } = {}
for area, animals in AreasConfig.Areas do
	for _, animal in animals do
		areaOfAnimal[animal.Name] = area
	end
end

function AreasConfig.GetAreaIndex(area: string): number?
	return areaIndex[area]
end

-- The area an animal lives in, nil for one no area lists.
function AreasConfig.GetAreaOfAnimal(animalName: string): string?
	return areaOfAnimal[animalName]
end

-- Display name of an area key: "CherryBlossom" -> "Cherry Blossom".
function AreasConfig.DisplayName(area: string): string
	return (area:gsub("(%l)(%u)", "%1 %2"))
end

-- Distance along the line (0 = where GreenFields begins) at which an area
-- starts: where the one before it ends.
function AreasConfig.GetAreaStart(area: string): number
	local index = areaIndex[area] or 1
	return if index == 1 then 0 else areaEnds[index - 1]
end

-- Distance along the line at which an area ends - its AreaEndAt marker.
function AreasConfig.GetAreaEnd(area: string): number
	return areaEnds[areaIndex[area] or 1]
end

-- The area under a point `distance` studs along the line, clamped to the
-- first/last area outside it. A point exactly on an edge belongs to the
-- area after it.
function AreasConfig.GetAreaAtDistance(distance: number): string
	for index, areaEnd in areaEnds do
		if distance < areaEnd then
			return AreasConfig.AreaOrder[index]
		end
	end
	return AreasConfig.AreaOrder[#AreasConfig.AreaOrder]
end

-- A weighted pick from `animals` (AreaAnimal entries). `weightOf` can scale an
-- entry's weight; returning 0 leaves it out.
local function PickWeighted(animals: { AreaAnimal }, weightOf: (AreaAnimal, number) -> number, rng: Random?): string
	local totalWeight = 0
	for index, animal in animals do
		totalWeight += weightOf(animal, index)
	end

	local roll = (if rng then rng:NextNumber() else math.random()) * totalWeight
	for index, animal in animals do
		local weight = weightOf(animal, index)
		roll -= weight
		if weight > 0 and roll <= 0 then
			return animal.Name
		end
	end
	return animals[1].Name
end

-- A wild animal for `area`, by spawn weight (WildAnimalsService).
function AreasConfig.RollWildAnimal(area: string, rng: Random?): string
	local animals = AreasConfig.Areas[area]
	assert(animals, `No animals configured for area "{area}"`)
	return PickWeighted(animals, function(animal)
		return animal.Weight
	end, rng)
end

-- How many of an area's last (rarest) animals a reward's RareOdds boosts.
AreasConfig.RARE_ODDS_ANIMAL_COUNT = 2

-- Rewards never hand out an animal of this rarity; it only comes from the wild.
AreasConfig.REWARD_EXCLUDED_RARITY = "Eternal"

-- A weighted-random animal of `area` for a reward (daily, playtime, free gift).
-- rareOdds (optional, 1 = none) multiplies the weight of the area's
-- RARE_ODDS_ANIMAL_COUNT rarest rewardable animals.
function AreasConfig.RollRewardAnimal(area: string, rareOdds: number?): string
	local animals = AreasConfig.Areas[area]
	assert(animals, `No animals configured for area "{area}"`)

	-- Required here, not at the top: AnimalsConfig requires this module, and by
	-- the time anything rolls a reward both have finished loading.
	local AnimalsConfig = require(script.Parent.AnimalsConfig) :: any
	local rewardable = {}
	for _, animal in animals do
		if AnimalsConfig.GetRarity(animal.Name) ~= AreasConfig.REWARD_EXCLUDED_RARITY then
			table.insert(rewardable, animal)
		end
	end

	local firstBoosted = #rewardable - AreasConfig.RARE_ODDS_ANIMAL_COUNT + 1
	return PickWeighted(rewardable, function(animal, index)
		return if rareOdds and index >= firstBoosted then animal.Weight * rareOdds else animal.Weight
	end)
end

return AreasConfig
