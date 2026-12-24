local ClaimShowcaseConfig = {}

-- What a showcase card can be. Each one names its card template under
-- Assets.ClaimShowcase.
ClaimShowcaseConfig.Kinds = {
	Cash = "Cash",
	Range = "Range",
	Animal = "Animal",
}

-- How long a card stays up between popping in and popping out.
ClaimShowcaseConfig.DISPLAY_TIME = 3

-- More cards than this at once and the oldest pops out early to make room.
ClaimShowcaseConfig.MAX_VISIBLE = 6

-- Cards grow in from nothing to their template size, and shrink back out.
ClaimShowcaseConfig.POP_IN_TWEEN = TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
ClaimShowcaseConfig.POP_OUT_TWEEN = TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.In)

-- An animal card's colour by rarity, where the rarity's own headline colour
-- (RarityGradient.Color) doesn't suit a card. Cash and Range cards are coloured
-- in Studio.
ClaimShowcaseConfig.RARITY_COLORS = {
	Common = Color3.fromRGB(166, 186, 212),
	Legendary = Color3.fromRGB(255, 188, 29),
	Secret = Color3.fromRGB(81, 75, 107),
}

-- Rarities whose card face shows their full gradient instead of one colour.
ClaimShowcaseConfig.GRADIENT_RARITIES = { Eternal = true }

-- How a card is tinted from that colour: its base darkened toward black by
-- BASE_SHADE, its face lightened toward white by Lighten at each point down it
-- (0 is the top, 1 the bottom).
ClaimShowcaseConfig.BASE_SHADE = 0.58
ClaimShowcaseConfig.FACE_TINT = {
	{ At = 0, Lighten = 0.12 },
	{ At = 0.72, Lighten = 0.32 },
	{ At = 1, Lighten = 0.64 },
}

return ClaimShowcaseConfig
