--!strict
--[[
	GunsConfig

	The guns a player can buy at the gun stall (GunShopController,
	GunService). A gun never changes which animal a shot hits or how far it
	reaches (that's Range, HuntConfig.GetMaxDistance). It decides the shot's
	luck: every shot rolls the gun's dice (RollDice), and the faces multiplied
	together are the luck multiplier the egg's size roll gets
	(AnimalsConfig.RollScale). Tiers improve dice count or minimum roll.

	Every gun is a model in ReplicatedStorage.Shared.Assets.Guns named after
	its key, held in the right hand (HeldGunController) with its animation
	set's hold pose, and fired with its shoot animation. Its Muzzle attachment
	(any descendant Attachment named Muzzle) is where the bullet leaves.

	To add a gun: an entry below with the next Order, and its model in
	Assets.Guns. A renamed gun goes in LegacyNames.
]]

local GunsConfig = {}

export type Die = {
	-- The face values, one per side, each as likely as the others.
	Faces: { number },
	-- The colour of its sparks when it lands.
	Color: Color3,
	-- Which artwork it's drawn with (client DiceArt: Normal, Gold or Rainbow).
	Style: string,
}

export type Gun = {
	-- Its place in the shop, cheapest first. Each must be one more than the
	-- one before; only the next unowned gun can be bought.
	Order: number,
	-- Cash price. The starter gun is free and owned by everyone.
	Price: number,
	-- The card's rarity colour (RarityGradient).
	Rarity: string,
	-- The dice a shot rolls, by GunsConfig.Dice name. Their faces multiply.
	Dice: { string },
	-- Its icon on the shop card and the HUD.
	Image: string,
	-- Which AnimationSets entry it's held and fired with.
	Animations: string,
	-- Where the model sits in the hand, relative to the hand's
	-- RightGripAttachment (DEFAULT_GRIP when not set).
	Grip: CFrame?,
	-- Aims through the scope overlay (StarterGui.HuntScope) instead of the
	-- crosshair.
	Scoped: boolean?,
}

-- Roll uniformly from the listed faces. Only the final product affects mutations.
GunsConfig.Dice = {
	Normal = { Faces = table.freeze({1,2,3,4,5,6}), Color = Color3.fromRGB(255,255,255), Style = "Normal" },
	Gold = { Faces = table.freeze({2,3,4,5,6}), Color = Color3.fromRGB(255,205,60), Style = "Gold" },
	Rainbow = { Faces = table.freeze({3,4,5,6}), Color = Color3.fromRGB(100,240,255), Style = "Rainbow" },
} :: { [string]: Die }

-- How each kind of gun is held and fired: AnimationsConfig keys (the Kill
-- Zombies gun animations).
GunsConfig.AnimationSets = {
	Pistol = { Hold = "PistolHold", Shoot = "PistolShoot" },
	Rifle = { Hold = "RifleHold", Shoot = "RifleShoot" },
	Shotgun = { Hold = "ShotgunHold", Shoot = "ShotgunShoot" },
	MiniGun = { Hold = "MiniGunHold", Shoot = "MiniGunShoot" },
} :: { [string]: { Hold: string, Shoot: string } }

-- Where a gun's PrimaryPart pivot sits relative to the hand's
-- RightGripAttachment, unless the gun sets its own Grip.
-- The gun models are built pointing up their Handle's
-- Y axis, so they're turned -90 degrees about X to point forward out of the hand.
GunsConfig.DEFAULT_GRIP = CFrame.Angles(math.rad(-90), 0, 0)

-- Toasts (Notify) from GunService.
GunsConfig.TEXT = {
	NOT_ENOUGH = "Not enough Cash!",
	BOUGHT = "{gun} bought!",
	LOCKED = "Buy the guns before it first!",
}

-- Seconds between two gun swaps by the same player (Guns.Equip); a swap
-- rebuilds and re-welds the gun model for everyone, so a spammed remote is
-- refused.
GunsConfig.EQUIP_COOLDOWN = 0.5

-- What every player starts with and falls back to.
GunsConfig.STARTER_GUN = "Firefly"

-- The gun in hand, as GunService builds it and the client finds it: a Model
-- named HELD_MODEL_NAME in the character, its gun's name in the GUN_ATTRIBUTE
-- attribute, HIDDEN_ATTRIBUTE true while a Tool is held, and the bullet leaving
-- from its descendant Attachment named MUZZLE_NAME.
GunsConfig.HELD_MODEL_NAME = "HeldGun"
GunsConfig.GUN_ATTRIBUTE = "GunName"
GunsConfig.HIDDEN_ATTRIBUTE = "Hidden"
GunsConfig.MUZZLE_NAME = "Muzzle"
-- The player attribute (and PlayerData key) holding the gun in hand's name.
GunsConfig.EQUIPPED_ATTRIBUTE = "EquippedGun"
-- The flash every shot bursts at the muzzle: a Shared.Assets.VFX attachment
-- of particle emitters (VFXUtils.Burst).
GunsConfig.MUZZLE_VFX = "MuzzleFlash"

-- Old gun name -> the gun that took its place in the ladder. GunService gives
-- the new one to saves that own the old one.
GunsConfig.LegacyNames = {
	["Sidekick"] = "Firefly",
	["Bandit Six"] = "High Noon",
	["Thumper"] = "Bubblegum",
	["Longshot"] = "Viper",
	["Marksman"] = "Hornet",
	["Hawkeye"] = "Tundra",
	["Thunderbolt"] = "Clockwork",
	["Nova"] = "Reef Fang",
	["Eclipse"] = "Glacier",
	["Celestial"] = "Red Comet",
} :: { [string]: string }

GunsConfig.Guns = {
	["Firefly"] = { Scoped = true, Order = 1, Price = 0, Rarity = "Common", Dice = { "Normal" }, Image = "", Animations = "Pistol" },
	["High Noon"] = { Scoped = true, Order = 2, Price = 2_500, Rarity = "UnCommon", Dice = { "Gold" }, Image = "", Animations = "Pistol" },
	["Bubblegum"] = { Scoped = true, Order = 3, Price = 25_000, Rarity = "Rare", Dice = { "Gold", "Normal" }, Image = "", Animations = "Pistol" },
	["Viper"] = { Scoped = true, Order = 4, Price = 250_000, Rarity = "Rare", Dice = { "Gold", "Gold" }, Image = "", Animations = "Rifle" },
	["Hornet"] = { Scoped = true, Order = 5, Price = 2_500_000, Rarity = "Epic", Dice = { "Gold", "Gold", "Normal" }, Image = "", Animations = "Rifle" },
	["Tundra"] = { Scoped = true, Order = 6, Price = 25_000_000, Rarity = "Epic", Dice = { "Gold", "Gold", "Gold" }, Image = "", Animations = "Rifle" },
	["Clockwork"] = { Scoped = true, Order = 7, Price = 250_000_000, Rarity = "Legendary", Dice = { "Gold", "Gold", "Gold", "Normal" }, Image = "", Animations = "Rifle" },
	["Reef Fang"] = { Scoped = true, Order = 8, Price = 2_500_000_000, Rarity = "Mythic", Dice = { "Gold", "Gold", "Gold", "Rainbow" }, Image = "", Animations = "Rifle" },
	["Glacier"] = { Scoped = true, Order = 9, Price = 25_000_000_000, Rarity = "Secret", Dice = { "Gold", "Gold", "Gold", "Rainbow", "Normal" }, Image = "", Animations = "Rifle" },
	["Red Comet"] = { Scoped = true, Order = 10, Price = 250_000_000_000, Rarity = "Cosmic", Dice = { "Gold", "Gold", "Gold", "Rainbow", "Rainbow" }, Image = "", Animations = "Rifle" },
	["Cherry Blossom"] = { Scoped = true, Order = 11, Price = 750_000_000_000, Rarity = "Cosmic", Dice = { "Gold", "Gold", "Rainbow", "Rainbow", "Rainbow" }, Image = "", Animations = "Rifle" },
	["Drakefire"] = { Scoped = true, Order = 12, Price = 2250_000_000_000, Rarity = "Cosmic", Dice = { "Gold", "Rainbow", "Rainbow", "Rainbow", "Rainbow" }, Image = "", Animations = "Rifle" },
	["Aurora"] = { Scoped = true, Order = 13, Price = 6750_000_000_000, Rarity = "Eternal", Dice = { "Rainbow", "Rainbow", "Rainbow", "Rainbow", "Rainbow" }, Image = "", Animations = "Rifle" },
	["Solar Lance"] = { Scoped = true, Order = 14, Price = 20250_000_000_000, Rarity = "Eternal", Dice = { "Gold", "Rainbow", "Rainbow", "Rainbow", "Rainbow", "Rainbow" }, Image = "", Animations = "Rifle" },
	["Event Horizon"] = { Scoped = true, Order = 15, Price = 60750_000_000_000, Rarity = "Eternal", Dice = { "Rainbow", "Rainbow", "Rainbow", "Rainbow", "Rainbow", "Rainbow" }, Image = "", Animations = "Rifle" },
} :: { [string]: Gun }

-- Every gun name, cheapest first.
GunsConfig.Ordered = {} :: { string }
for name in GunsConfig.Guns do
	table.insert(GunsConfig.Ordered, name)
end
table.sort(GunsConfig.Ordered, function(a, b)
	return GunsConfig.Guns[a].Order < GunsConfig.Guns[b].Order
end)

for index, name in GunsConfig.Ordered do
	local gun = GunsConfig.Guns[name]
	assert(gun.Order == index, `GunsConfig: "{name}" has Order {gun.Order}, expected {index}`)
	assert(GunsConfig.AnimationSets[gun.Animations], `GunsConfig: "{name}" uses unknown animation set "{gun.Animations}"`)
	for _, die in gun.Dice do
		assert(GunsConfig.Dice[die], `GunsConfig: "{name}" rolls unknown die "{die}"`)
	end
end
assert(GunsConfig.Guns[GunsConfig.STARTER_GUN], "GunsConfig: STARTER_GUN isn't a gun")

-- The gun called `name`, or the starter gun for anything else (an empty or
-- stale EquippedGun).
function GunsConfig.Resolve(name: string?): (string, Gun)
	local gun = name and GunsConfig.Guns[name]
	if gun then
		return name :: string, gun
	end
	return GunsConfig.STARTER_GUN, GunsConfig.Guns[GunsConfig.STARTER_GUN]
end

-- The gun after `name` in the shop, nil after the last.
function GunsConfig.Next(name: string): string?
	local gun = GunsConfig.Guns[name]
	return gun and GunsConfig.Ordered[gun.Order + 1]
end

-- Rolls `gun`'s dice: each die's face, in the gun's order, and their product
-- (the shot's luck multiplier). Server only - a client's roll means nothing.
function GunsConfig.RollDice(gun: Gun, rng: Random): ({ number }, number)
	local faces = {}
	local luck = 1
	for _, dieName in gun.Dice do
		local die = GunsConfig.Dice[dieName]
		local face = die.Faces[rng:NextInteger(1, #die.Faces)]
		table.insert(faces, face)
		luck *= face
	end
	return faces, luck
end

-- The most a gun's dice can roll together (the shop's "up to x36 Luck").
function GunsConfig.MaxLuck(gun: Gun): number
	local luck = 1
	for _, dieName in gun.Dice do
		luck *= math.max(table.unpack(GunsConfig.Dice[dieName].Faces))
	end
	return luck
end

return GunsConfig
