local InventoryConfig = {}

InventoryConfig.CATEGORY_ATTRIBUTE = "Category"
InventoryConfig.RARITY_ATTRIBUTE = "Rarity"
InventoryConfig.ACTIVE_CATEGORY_ATTRIBUTE = "ActiveCategory"

InventoryConfig.Categories = {
	Pets = "Pets",
}

InventoryConfig.DEFAULT_CATEGORY = InventoryConfig.Categories.Pets

-- Most animals a player can carry (InventoryAnimals, one Backpack Tool each).
-- A hunt or a received gift is refused at this many, so saved data and the
-- Tools rebuilt on every respawn can't grow without end; selling or placing
-- makes room.
InventoryConfig.MAX_ANIMALS = 100

-- A mutation's name on slots and cards, where it isn't white under its own
-- gradient (Shared.Assets.Gradients).
InventoryConfig.MUTATION_TEXT_COLORS = {
	Gold = Color3.fromRGB(255, 208, 57),
	Diamond = Color3.fromRGB(95, 242, 255),
}

-- The star on a backpack card, pinned and not (Transparency: 1 is invisible).
InventoryConfig.PIN_ON = { Color = Color3.fromRGB(255, 216, 60), Transparency = 0 }
InventoryConfig.PIN_OFF = { Color = Color3.fromRGB(164, 171, 179), Transparency = 0.28 }

return InventoryConfig
