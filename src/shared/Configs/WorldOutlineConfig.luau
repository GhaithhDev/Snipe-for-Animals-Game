--!strict
--[[
	WorldOutlineConfig

	The outline styles WorldOutlineController draws round models in the world.
	A model asks for one by name through its WorldOutline attribute. To add a
	style, add an entry here and set that name on the model.
]]

local WorldOutlineConfig = {}

export type Style = {
	-- The outline's colour.
	Color: Color3,
	-- How see-through the outline is, 0 (solid) to 1 (invisible).
	Transparency: number,
}

-- By WorldOutline attribute value, which is also the name the Highlight gets.
-- Other scripts find it by that name to hide it under an outline of their own
-- (WeightHoverController, FuseRevealController, TrainingController), so rename
-- them together.
WorldOutlineConfig.STYLES = {
	-- Animals, eggs in a hunt and the sell booth.
	AnimalOutline = { Color = Color3.new(0, 0, 0), Transparency = 0 },
	-- Training dummies.
	DummyOutline = { Color = Color3.new(0, 0, 0), Transparency = 0 },
	-- Guns.
	WeaponOutline = { Color = Color3.new(0, 0, 0), Transparency = 0 },
} :: { [string]: Style }

return WorldOutlineConfig
