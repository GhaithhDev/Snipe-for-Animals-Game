--!strict
--[[
	GunShopConfig

	The gun shop's presentation (GunShopController, GunLadderClient), ported
	from Kill Zombies' WeaponShopConfig. Prices, dice and the ladder's order
	are GunsConfig's.
]]

local GunShopConfig = {}

-- Main.Frames.GunShop: every gun as a tall card in a sideways-scrolling strip.
GunShopConfig.CARD = {
	-- The card's luck pill: the best luck its dice can roll ({luck}, e.g.
	-- "x36") and how many dice it rolls ({dice}).
	LUCK_TEXT = "Luck up to x{luck}",
	-- The raised button: the price while it's the next one to buy ({price}
	-- filled in), LOCKED_TEXT further up the ladder, EQUIP once owned; hidden
	-- on the one in hand, where the "Equipped" label shows.
	PRICE_TEXT = "${price}",
	LOCKED_TEXT = "LOCKED",
	EQUIP_TEXT = "EQUIP",
	BUYING_TEXT = "...",
	-- The gun in each card's ViewportFrame, side on (ViewportPreview.ShowSide).
	PREVIEW = {
		FieldOfView = 24,
		Tilt = 18, -- degrees, barrel raised
		HeightFromWidth = 1 / 1.32,
		DepthPadding = 0.27,
		Fill = 0.51, -- share of the fitted size that spans half the frame; lower = bigger gun
		Ambient = Color3.new(1, 1, 1),
		LightDirection = Vector3.new(-0.4, -0.8, -1),
	},
	-- How many cards fill the strip's width at once, and their height as a
	-- share of the strip's.
	CARDS_VISIBLE = 3,
	CARD_HEIGHT = 0.94,
	-- Opening scrolls so the card to show sits this many cards in from the
	-- strip's left end (1 = second slot, centred of three).
	SCROLL_LEAD = 1,
	-- Gap between cards and at the strip's ends, as a share of the strip's
	-- visible width.
	CARD_GAP = 0.017,
	STRIP_EDGE = 0.011,
	-- The card's background (Content.UIGradient, bottom to top) runs from its
	-- rarity's colour (RarityGradient) darkened by BACKGROUND_DARKEN (0 none,
	-- 1 black) up to the colour itself; the luck pill takes PILL_DARKEN.
	BACKGROUND_DARKEN = 0.45,
	PILL_DARKEN = 0.6,
}

-- The moment a gun is bought (GunLadderClient): the shop closes, the screen
-- flashes (a FlashScreen mode), confetti falls and the sting plays (an
-- SoundService.SFX name).
GunShopConfig.BOUGHT = {
	FLASH = "Burst",
	CONFETTI = true,
	SOUND = "Levelup",
}

return GunShopConfig
