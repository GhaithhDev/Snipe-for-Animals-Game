--!strict
--[[
	MutationModels

	The model template an animal or its egg is cloned from, in its mutation's
	look: Shared.Assets.MutationModels.<Animals|Eggs>.<mutation>.<name>, or the
	plain Shared.Assets.<Animals|Eggs>.<name> for a normal one (and, with a
	warning, for a mutated one that's missing). Mutated templates carry a
	Mutation attribute, so a clone knows what it is.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local MutationsConfig = require(ReplicatedStorage.Shared.Configs.MutationsConfig)

local MutationModels = {}

local function FindModel(path: { string }): Model?
	local found: Instance? = ReplicatedStorage.Shared.Assets
	for _, name in path do
		found = found and found:FindFirstChild(name)
	end
	return if found and found:IsA("Model") then found else nil
end

local function Get(kind: string, name: string, mutation: any): Model?
	local mutationName = MutationsConfig.Clean(mutation)
	if mutationName then
		local mutated = FindModel({ "MutationModels", kind, mutationName, name })
		if mutated then
			return mutated
		end
		warn(`[MutationModels] no {mutationName} "{name}" in Shared.Assets.MutationModels.{kind}; using the normal one`)
	end
	return FindModel({ kind, name })
end

function MutationModels.GetAnimal(animalName: string, mutation: any): Model?
	return Get("Animals", animalName, mutation)
end

-- `eggName` as AnimalsConfig.GetEggName gives it.
function MutationModels.GetEgg(eggName: string, mutation: any): Model?
	return Get("Eggs", eggName, mutation)
end

return MutationModels
