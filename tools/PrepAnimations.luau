--[[
	PrepAnimations

	Edit-mode tool, not synced by Rojo. Copies every AnimationsConfig entry that
	has no KeyframeSequence yet into Shared.Assets.AnimationsToReupload, so
	whoever takes over the template can republish it. A clip already in any of
	its subfolders counts, so running it again adds nothing twice. Animal clips
	(<Animal>Walk/Run/Sleep/Wakeup) go to Animations, player clips to Others.
	Roblox-owned ids play in any game, so they're skipped.

	Run: paste it into a ModuleScript in Studio, then
	require(thatScript).PrepAnimations() from the command bar.
]]

local module = {}

local GUARD_AND_PET_SUFFIXES = { "Walk", "Run", "Sleep", "Wakeup" }

local function IsAnimalClip(animationName, pets)
	for _, suffix in GUARD_AND_PET_SUFFIXES do
		local animal = string.match(animationName, "^(.+)" .. suffix .. "$")
		if animal and pets[animal] then
			return true
		end
	end
	return false
end

local function IsRobloxOwned(animationId)
	local assetId = tonumber(string.match(animationId, "%d+$"))
	local ok, info = pcall(function()
		return game:GetService("MarketplaceService"):GetProductInfo(assetId, Enum.InfoType.Asset)
	end)
	return ok and info.Creator.CreatorType == "User" and info.Creator.CreatorTargetId == 1
end

function module.PrepAnimations()
	local reuploadFolder = game.ReplicatedStorage.Shared.Assets.AnimationsToReupload
	local animationsFolder = reuploadFolder.Animations
	local othersFolder = reuploadFolder.Others
	local KeyFrameSequenceProvider = game:GetService("KeyframeSequenceProvider")
	local AnimationsConfig = require(game.ReplicatedStorage.Shared.Configs.Animations.AnimationsConfig)
	local AnimalsConfig = require(game.ReplicatedStorage.Shared.Configs.AnimalsConfig)

	local added, skipped, failed = {}, {}, {}
	for animationName, animationId in AnimationsConfig do
		if reuploadFolder:FindFirstChild(animationName, true) then continue end
		if IsRobloxOwned(animationId) then
			table.insert(skipped, animationName)
			continue
		end

		local ok, animation = pcall(KeyFrameSequenceProvider.GetKeyframeSequenceAsync, KeyFrameSequenceProvider, animationId)
		if not ok then
			table.insert(failed, `{animationName} ({animation})`)
			continue
		end
		animation.Name = animationName
		animation.Parent = if IsAnimalClip(animationName, AnimalsConfig.Pets) then animationsFolder else othersFolder
		table.insert(added, `{animation.Parent.Name}/{animationName}`)
	end

	print(`[PrepAnimations] added {#added}: {table.concat(added, ", ")}`)
	print(`[PrepAnimations] skipped Roblox-owned: {table.concat(skipped, ", ")}`)
	if #failed > 0 then
		warn(`[PrepAnimations] failed: {table.concat(failed, ", ")}`)
	end
	return added, skipped, failed
end

return module
