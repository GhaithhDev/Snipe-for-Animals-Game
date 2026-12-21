--[[
	AreaGradient

	Each area's own look, reused: the UIGradient on its banner's name,
	HuntGui.AreaBanners.<Area>.AreaName. Found by class, not by name - several
	are named differently from their area ("Green Fields", "Wetlands").
	Used by the range adjuster (area name, slider ticks).
]]

--//Controllers
local UIRef = require(script.Parent.UIRef)

local AreaGradient = {}

-- Name a clone gets on the label it's applied to, so the next Apply replaces it.
local APPLIED_NAME = "AreaGradient"

-- The area banner's name gradient, nil if the area has no banner.
function AreaGradient.Get(area: string): UIGradient?
	local gui = UIRef.PlayerGui():FindFirstChild("HuntGui")
	local banners = gui and gui:FindFirstChild("AreaBanners")
	local banner = banners and banners:FindFirstChild(area)
	local nameLabel = banner and banner:FindFirstChild("AreaName")
	return nameLabel and nameLabel:FindFirstChildWhichIsA("UIGradient")
end

-- Gives `label` the area's gradient, replacing one an earlier Apply put there.
function AreaGradient.Apply(label: GuiObject, area: string)
	local old = label:FindFirstChild(APPLIED_NAME)
	if old then
		old:Destroy()
	end
	local gradient = AreaGradient.Get(area)
	if gradient then
		local clone = gradient:Clone()
		clone.Name = APPLIED_NAME
		clone.Parent = label
	end
end

return AreaGradient
