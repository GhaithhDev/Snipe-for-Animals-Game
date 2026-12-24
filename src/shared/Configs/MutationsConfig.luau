--!strict
--[[
	MutationsConfig

	Gold, Diamond and Rainbow animals: how often each turns up, what it's worth
	and how it looks. HuntService rolls once after a hit using the shot's final luck;
	its egg, the animal won and everything done with it after (placing, riding,
	selling, gifting, fusing) keep that roll, saved as Mutation beside the
	animal's name. A fuse keeps the rarest mutation among the pets put in (Best).

	Adding one: a name in ORDER, an entry in Mutations, its model folders under
	Shared.Assets.MutationModels, and its pictures in AnimalsConfig's
	MutationImages.

	Ported from Steal An Egg.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Tags = require(ReplicatedStorage.Shared.Configs.Tags)

local C = Color3.fromRGB

local MutationsConfig = {}

-- Every mutation, weakest first. Each name is also the name of its model
-- folder under Shared.Assets.MutationModels.Eggs and Shared.Assets.MutationModels.Animals.
MutationsConfig.ORDER = { "Gold", "Diamond", "Rainbow" }

export type Mutation = {
	DisplayName: string,
	-- The mutation's signature colour, for its name text.
	Color: Color3,
	-- Optional UIGradient in Shared.Assets.Gradients laid over the name text
	-- in place of Color, for a mutation one flat colour can't show.
	LabelGradient: string?,
	-- The colours of the mutation's word in the reveal's name, one per letter
	-- (starting over when the word is longer).
	TitleColors: { Color3 },
	-- Optional CollectionService tag for a held animal's Tool, for a mutation
	-- with a live effect (RainbowController). Its model templates carry their
	-- tag already, but a held animal's parts sit straight in the Tool.
	ToolTag: string?,
	-- Base chance at 1x luck with normal dice. 0.05 = 5%. The
	-- chances add up, so keep their sum below 1.
	Chance: number,
	-- How much more the animal earns per second and sells for than a normal
	-- one of the same size (2 = double).
	Multiplier: number,
}

MutationsConfig.Mutations = {
	Gold = {
		DisplayName = "Gold",
		Color = C(255, 190, 20),
		TitleColors = { C(255, 212, 67) },
		Chance = 0.3,
		Multiplier = 2,
	},
	Diamond = {
		DisplayName = "Diamond",
		Color = C(85, 200, 255),
		TitleColors = { C(112, 238, 255) },
		Chance = 0.2,
		Multiplier = 3,
	},
	Rainbow = {
		DisplayName = "Rainbow",
		Color = C(255, 255, 255),
		LabelGradient = "Rainbow",
		TitleColors = { C(255, 120, 137), C(255, 180, 86), C(255, 234, 101), C(120, 255, 134), C(101, 245, 255), C(153, 173, 255), C(237, 154, 255) },
		ToolTag = Tags.RainbowAnimal,
		Chance = 0.1,
		Multiplier = 5,
	},
} :: { [string]: Mutation }

-- Attribute on each recoloured part of a Rainbow animal or egg: the
-- brightness (HSV value, 0-1) it keeps while its hue cycles. Parts without
-- it never change.
MutationsConfig.RAINBOW_VALUE_ATTRIBUTE = "RainbowValue"

-- Optional attribute on a Rainbow part: its starting hue (0-1). Parts that
-- have it turn round the colour wheel together from their own colours (a
-- Rainbow egg's painted shell pieces); parts without it ripple by height.
MutationsConfig.RAINBOW_HUE_ATTRIBUTE = "RainbowHue"

-- Optional attribute on a Rainbow part: the saturation (0-1) it keeps while
-- its hue cycles, so a pastel piece stays pastel. Without it a part uses
-- Rainbow.Saturation.
MutationsConfig.RAINBOW_SATURATION_ATTRIBUTE = "RainbowSaturation"

MutationsConfig.Rainbow = {
	-- Seconds for one part to go all the way round the colour wheel.
	CycleSeconds = 3,
	-- How colourful the parts are, 0 (grey) to 1 (fully saturated), for parts
	-- without their own RAINBOW_SATURATION_ATTRIBUTE.
	Saturation = 0.85,
	-- How much of the colour wheel spans the animal from feet to head, as a
	-- fraction of one full turn. Measured against the animal's own height, so
	-- a Kraken ripples the same as a Chicken.
	HueSpreadPerBody = 0.35,
	-- Colour updates per second. Lower is cheaper; 20 still looks smooth.
	UpdateRate = 20,
	-- Rainbow models farther than this from the camera (studs) stop cycling.
	MaxDistance = 250,
	-- Rainbow models off screen still cycle when closer than this (studs), so
	-- a big animal whose middle is just off screen doesn't freeze half in view.
	OffScreenRange = 30,
}

function MutationsConfig.IsMutation(mutation: any): boolean
	return typeof(mutation) == "string" and MutationsConfig.Mutations[mutation] ~= nil
end

-- `mutation` if it's a known mutation, else nil: what saved data and Tools
-- keep, so bad data never reaches a template lookup or a multiplier.
function MutationsConfig.Clean(mutation: any): string?
	return if MutationsConfig.IsMutation(mutation) then mutation else nil
end

-- The income and sell multiplier for `mutation`: 1 for a normal one or
-- anything that isn't a known mutation (old or tampered data).
function MutationsConfig.GetMultiplier(mutation: any): number
	return if MutationsConfig.IsMutation(mutation) then MutationsConfig.Mutations[mutation].Multiplier else 1
end

-- The tag a held animal's Tool gets for `mutation`, nil for none.
function MutationsConfig.GetToolTag(mutation: any): string?
	return if MutationsConfig.IsMutation(mutation) then MutationsConfig.Mutations[mutation].ToolTag else nil
end

-- What an animal is called with its mutation in front ("Gold
-- Chicken"), or just its name for a normal one.
function MutationsConfig.DisplayName(name: string, mutation: any): string
	if not MutationsConfig.IsMutation(mutation) then
		return name
	end
	return `{MutationsConfig.Mutations[mutation].DisplayName} {name}`
end

-- The rarer of two mutations (later in ORDER), either of which may be nil.
function MutationsConfig.Best(a: string?, b: string?): string?
	local function Rank(mutation: string?): number
		return if mutation then table.find(MutationsConfig.ORDER, mutation) or 0 else 0
	end
	return if Rank(b) > Rank(a) then b else a
end

-- Bonus probabilities come from the unmutated share. Luck grows with the
-- product of the faces, with diminishing returns and a 15-point ceiling.
MutationsConfig.LUCK_BONUS = { Gold = 0.05, Diamond = 0.05, Rainbow = 0.05 } :: { [string]: number }

-- Each mutation's chance (0-1) for a shot whose dice multiplied to `luck`.
function MutationsConfig.ShotChances(luck: number): { [string]: number }
	local logLuck = math.log(math.max(1, luck)) / math.log(6)
	local factor = logLuck / (1 + logLuck)
	local chances: { [string]: number } = {}
	for _, name in MutationsConfig.ORDER do
		local chance = MutationsConfig.Mutations[name].Chance + factor * (MutationsConfig.LUCK_BONUS[name] or 0)
		chances[name] = chance
	end
	return chances
end

-- The mutation a shot with `luck` rolls, or nil for a normal animal. One roll
-- against the chances stacked rarest first. Server only.
function MutationsConfig.Roll(rng: Random, luck: number): string?
	local chances = MutationsConfig.ShotChances(luck)
	local roll = rng:NextNumber()
	local stacked = 0
	for index = #MutationsConfig.ORDER, 1, -1 do
		local name = MutationsConfig.ORDER[index]
		stacked += chances[name]
		if roll < stacked then return name end
	end
	return nil
end

return MutationsConfig
