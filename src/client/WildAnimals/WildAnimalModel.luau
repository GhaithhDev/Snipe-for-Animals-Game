--!strict
--[[
	WildAnimalModel

	One wild animal in the world, client-side only: a copy of its model
	(MutationModels, in its mutation's look) drawn HuntConfig.WILD_DISPLAY_SCALE
	times its base size, held up by its anchored root with nothing on it
	colliding, but still hit by raycasts so the aim can pick it. Stood on the
	ground with its bottom at the given height, facing where it's headed, and
	walking with its <Animal>Walk animation (AnimationsConfig) when it has an
	Animator to play it on. It can be faded out where it walks (SetFade).
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local AnimalsConfig = require(ReplicatedStorage.Shared.Configs.AnimalsConfig)
local AnimationsConfig = require(ReplicatedStorage.Shared.Configs.Animations.AnimationsConfig)
local HuntConfig = require(ReplicatedStorage.Shared.Configs.HuntConfig)

--//Packages
local ModelUtils = require(ReplicatedStorage.Shared.Packages.ModelUtils)
local MutationModels = require(ReplicatedStorage.Shared.Packages.MutationModels)

--//Controllers
local AnimationController = require(script.Parent.Parent.Animation.AnimationController)

local WildAnimalModel = {}

export type Body = {
	Model: Model,
	-- The pivot's height above the model's bottom, upright.
	PivotHeight: number,
	-- How far it reaches sideways from its middle, in studs.
	Reach: number,
	Parts: { BasePart },
	-- 0 fully visible, 1 gone.
	Fade: number,
	-- Whether it has an Animator and a configured walk to play on it.
	CanAnimate: boolean,
	WalkAnimation: string,
	Walking: boolean,
}

local function MakeInert(model: Model)
	local root = model.PrimaryPart or model:FindFirstChild("HumanoidRootPart")
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			-- The limbs hang off the root by their Motor6Ds, free to animate;
			-- with no root to hang from, everything is held still instead.
			descendant.Anchored = root == nil or descendant == root
			descendant.Massless = not descendant.Anchored
			descendant.CanCollide = false
			descendant.CanTouch = false
			descendant.CanQuery = true
		elseif descendant:IsA("BaseScript") or descendant:IsA("ProximityPrompt") or descendant:IsA("BillboardGui") then
			descendant:Destroy()
		end
	end
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	end
end

local function GetParts(model: Model): { BasePart }
	local parts = {}
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			table.insert(parts, descendant)
		end
	end
	return parts
end

local function HasAnimator(model: Model): boolean
	local controller = model:FindFirstChildOfClass("Humanoid") or model:FindFirstChildOfClass("AnimationController")
	return controller ~= nil and controller:FindFirstChildOfClass("Animator") ~= nil
end

-- A body for `animalName`, not parented yet. Nil if it has no model.
function WildAnimalModel.Build(animalName: string, mutation: string?): Body?
	local template = MutationModels.GetAnimal(animalName, mutation)
	if not template then
		warn(`[WildAnimalModel] no model for "{animalName}"`)
		return nil
	end
	local model = template:Clone()
	model:SetAttribute("WorldOutline", nil) -- The reward is cloned separately.
	MakeInert(model)
	-- Some source rigs have a Humanoid without an Animator.
	local rig = model:FindFirstChildOfClass("Humanoid") or model:FindFirstChildOfClass("AnimationController")
	if rig and not rig:FindFirstChildOfClass("Animator") then
		Instance.new("Animator", rig)
	end
	local pet = AnimalsConfig.Pets[animalName]
	-- Only the one crossing is drawn bigger; the one won is cloned afresh.
	local normalScale: number = (pet and pet.BaseScale :: number?) or model:GetScale()
	model:ScaleTo(normalScale * HuntConfig.WILD_DISPLAY_SCALE)
	model:PivotTo(CFrame.new())
	local extents = model:GetExtentsSize()
	local walkAnimation = animalName .. "Walk"
	return {
		Model = model,
		PivotHeight = -ModelUtils.GetModelBottom(model),
		Reach = math.max(extents.X, extents.Z) / 2,
		Parts = GetParts(model),
		Fade = 0,
		CanAnimate = HasAnimator(model) and (AnimationsConfig :: any)[walkAnimation] ~= nil,
		WalkAnimation = walkAnimation,
		Walking = false,
	}
end

-- Stands `body` with its bottom on `ground`, facing along `facing` (flat).
function WildAnimalModel.Place(body: Body, ground: Vector3, facing: Vector3)
	local position = ground + Vector3.yAxis * body.PivotHeight
	local flat = facing * Vector3.new(1, 0, 1)
	if flat.Magnitude < 1e-3 then
		flat = body.Model:GetPivot().LookVector * Vector3.new(1, 0, 1)
	end
	if flat.Magnitude < 1e-3 then
		flat = -Vector3.zAxis
	end
	body.Model:PivotTo(CFrame.lookAt(position, position + flat.Unit))
end

-- Fades `body` to `fade` (0 fully visible, 1 gone), on top of whatever
-- transparency its parts have of their own.
function WildAnimalModel.SetFade(body: Body, fade: number)
	if body.Fade == fade then
		return
	end
	body.Fade = fade
	for _, part in body.Parts do
		part.LocalTransparencyModifier = fade
	end
end

function WildAnimalModel.SetWalking(body: Body, walking: boolean)
	if body.Walking == walking or not body.CanAnimate then
		return
	end
	body.Walking = walking
	if walking then
		AnimationController.Play(body.Model, body.WalkAnimation, true, Enum.AnimationPriority.Movement, HuntConfig.WILD_WALK_FADE)
	else
		AnimationController.Stop(body.Model, body.WalkAnimation)
	end
end

return WildAnimalModel
