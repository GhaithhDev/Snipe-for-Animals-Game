--!strict
--[[
	HuntProps

	The models a hunt puts in the world - the bullet and its trail, the egg,
	the won animal - as inert local copies of their Shared.Assets templates:
	  Assets.Hunt.<HuntConfig.BULLET>    the bullet
	  Assets.Eggs.<animal> Egg           the egg a shot animal drops
	  Assets.Animals.<animal>            the animal it hatches into
	  Assets.VFX.<name>                  bursts, trails and glows
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local AnimalsConfig = require(ReplicatedStorage.Shared.Configs.AnimalsConfig)
local HuntConfig = require(ReplicatedStorage.Shared.Configs.HuntConfig)

--//Packages
local MutationModels = require(ReplicatedStorage.Shared.Packages.MutationModels)

local Assets = ReplicatedStorage.Shared.Assets

local HuntProps = {}

local function Find(folderName: string, name: string): Instance?
	local folder = Assets:FindFirstChild(folderName)
	return folder and folder:FindFirstChild(name)
end

-- An inert copy of `template` scaled so its longest side is `size` (or to
-- `scale`): nothing on it collides, gets raycast or runs.
function HuntProps.BuildProp(template: Instance, size: number?, scale: number?): Model?
	if not template:IsA("Model") then
		return nil
	end
	local model = template:Clone()
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.Anchored = true
			descendant.CanCollide = false
			descendant.CanQuery = false
			descendant.CanTouch = false
		elseif descendant:IsA("BaseScript") or descendant:IsA("ProximityPrompt") or descendant:IsA("BillboardGui") then
			descendant:Destroy()
		end
	end
	-- No floating name over a rig's Humanoid.
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	end

	if scale then
		model:ScaleTo(scale)
	elseif size then
		HuntProps.SetLength(model, size)
	end
	return model
end

-- Scales `model` so its longest side is `size` studs.
function HuntProps.SetLength(model: Model, size: number)
	local _, extents = model:GetBoundingBox()
	local longest = math.max(extents.X, extents.Y, extents.Z)
	if longest > 0 then
		model:ScaleTo(model:GetScale() * size / longest)
	end
end

-- The template Shared.Assets.VFX.<name>, nil if it's missing.
function HuntProps.GetVFX(name: string): Instance?
	return Find("VFX", name)
end

function HuntProps.BuildBullet(): Model?
	local template = Find("Hunt", HuntConfig.BULLET)
	if not template then
		warn(`[HuntProps] Shared.Assets.Hunt has no "{HuntConfig.BULLET}" model`)
		return nil
	end
	return HuntProps.BuildProp(template)
end

-- The bullet's trail, Shared.Assets.VFX.<BULLET_TRAIL>: a prebuilt invisible
-- part carrying the Trail, moved along with the bullet but not spun, so the
-- ribbon doesn't twist.
function HuntProps.BuildTrail(): BasePart?
	local template = HuntProps.GetVFX(HuntConfig.BULLET_TRAIL)
	if not (template and template:IsA("BasePart")) then
		return nil
	end
	return template:Clone()
end

-- `animalName`'s egg, `size` studs long. Nil without a model.
function HuntProps.BuildEgg(animalName: string, size: number, mutation: string?): Model?
	local template = MutationModels.GetEgg(AnimalsConfig.GetEggName(animalName), mutation)
	if not template then
		warn(`[HuntProps] Shared.Assets.Eggs has no "{AnimalsConfig.GetEggName(animalName)}"`)
		return nil
	end
	local egg = HuntProps.BuildProp(template, size)
	if egg then egg:SetAttribute("WorldOutline", "AnimalOutline") end
	return egg
end

-- `animalName` at its rolled `scale` (its Model:ScaleTo factor).
function HuntProps.BuildAnimal(animalName: string, scale: number, mutation: string?): Model?
	local template = MutationModels.GetAnimal(animalName, mutation)
	return template and HuntProps.BuildProp(template, nil, scale)
end

return HuntProps
