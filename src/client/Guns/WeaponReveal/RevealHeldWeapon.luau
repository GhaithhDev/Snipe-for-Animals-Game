--!strict
--[[
	RevealHeldWeapon

	The server equips a gun at the purchase, so the real one is already in the
	player's hand while the reveal shows its copy. This hides it, on this
	client only, until the copy lands there.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

--//Configs
local GunsConfig = require(ReplicatedStorage.Shared.Configs.GunsConfig)

--//Packages
local Trove = require(ReplicatedStorage.Shared.Packages.Trove)

local RevealHeldWeapon = {}

local function heldParts(character: Model, weaponId: string): { BasePart }
	local parts = {}
	for _, child in character:GetChildren() do
		if child:IsA("Model") and child:GetAttribute(GunsConfig.GUN_ATTRIBUTE) == weaponId then
			for _, part in child:GetDescendants() do
				if part:IsA("BasePart") then
					table.insert(parts, part)
				end
			end
		end
	end
	return parts
end

-- Hides `weaponId` in `character`'s hand. Returns the function that shows it
-- again (safe to call twice).
function RevealHeldWeapon.Hide(character: Model, weaponId: string): () -> ()
	local trove = Trove.new()
	-- Only looked up again when the server swaps the model in hand.
	local parts = heldParts(character, weaponId)
	trove:Connect(character.ChildAdded, function()
		parts = heldParts(character, weaponId)
	end)
	-- Every frame, since the camera scripts put the character's transparency back.
	trove:Connect(RunService.Heartbeat, function()
		for _, part in parts do
			part.LocalTransparencyModifier = 1
		end
	end)
	trove:Add(function()
		for _, part in parts do
			part.LocalTransparencyModifier = 0
		end
	end)
	return function()
		trove:Destroy()
	end
end

return RevealHeldWeapon
