--!strict
--[[
	HuntAimPicker

	Which wild animal the crosshair (or a tap) is on while aiming: the one a
	ray from that screen point hits, or failing that the nearest one on screen
	within HuntConfig.AIM_PICK_RADIUS pixels (AIM_TAP_PICK_RADIUS for a
	touch tap) - a light aim assist, since small animals far down the valley
	are only a few pixels across. With a crosshair (mouse or gamepad), the
	one under it is outlined in its rarity's colour with
	Shared.Assets.Hunt.<HOVER_TAG> over it (a BillboardGui: AnimalName and
	Rarity TextLabels), ticking HOVER_SOUND as it changes. The tag is resized
	every frame to how big the animal looks on screen (HOVER_TAG_WIDTH and its
	bounds), so a far animal gets a small tag and a near one a big one.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

--//Configs
local AnimalsConfig = require(ReplicatedStorage.Shared.Configs.AnimalsConfig)
local HuntConfig = require(ReplicatedStorage.Shared.Configs.HuntConfig)

--//Packages
local MutationLabel = require(ReplicatedStorage.Shared.Packages.MutationLabel)
local RarityGradient = require(ReplicatedStorage.Shared.Packages.RarityGradient)
local ScreenBounds = require(ReplicatedStorage.Shared.Packages.ScreenBounds)

--//Controllers
local WildAnimalsController = require(script.Parent.Parent.WildAnimals.WildAnimalsController)

--//Modules
local HuntSounds = require(script.Parent.HuntSounds)


local HuntAimPicker = {}

local hoveredId: string? = nil
local hoveredModel: Model? = nil
local highlight: Highlight? = nil
local tag: BillboardGui? = nil
-- The template's height over its width, kept as the tag is resized.
local tagAspect = 0
local hoverConnection: RBXScriptConnection? = nil

-- The animal a ray through viewport point `point` hits first.
local function RayPick(point: Vector2): string?
	local camera = Workspace.CurrentCamera
	local ray = camera:ViewportPointToRay(point.X, point.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { WildAnimalsController.Folder() }
	local hit = Workspace:Raycast(ray.Origin, ray.Direction * HuntConfig.PICK_DISTANCE, params)
	return hit and WildAnimalsController.FromInstance(hit.Instance)
end

-- The animal whose middle is nearest `point` on screen, within `radius`
-- pixels.
local function NearestOnScreen(point: Vector2, radius: number): string?
	local camera = Workspace.CurrentCamera
	local bestId, bestDistance = nil, radius
	for id, model in WildAnimalsController.All() do
		local boundingBox = model:GetBoundingBox()
		local screen, onScreen = camera:WorldToViewportPoint(boundingBox.Position)
		if onScreen then
			local distance = (Vector2.new(screen.X, screen.Y) - point).Magnitude
			if distance < bestDistance then
				bestId, bestDistance = id, distance
			end
		end
	end
	return bestId
end

-- The animal at viewport point `point`, nil if none is within `radius`
-- pixels (default AIM_PICK_RADIUS, the crosshair's assist).
function HuntAimPicker.Pick(point: Vector2, radius: number?): string?
	return RayPick(point) or NearestOnScreen(point, radius or HuntConfig.AIM_PICK_RADIUS)
end

local function ClearHover()
	hoveredId = nil
	hoveredModel = nil
	if highlight then
		highlight:Destroy()
		highlight = nil
	end
	if tag then
		tag:Destroy()
		tag = nil
	end
end

local function BuildTag(model: Model, animalName: string, mutation: string?, rarity: string?): BillboardGui?
	local hunt = ReplicatedStorage.Shared.Assets:FindFirstChild("Hunt")
	local template = hunt and hunt:FindFirstChild(HuntConfig.HOVER_TAG)
	if not (template and template:IsA("BillboardGui")) then
		return nil
	end
	local billboard = template:Clone()
	local width = template.Size.X.Offset
	tagAspect = if width > 0 then template.Size.Y.Offset / width else 0
	local nameLabel = billboard:FindFirstChild("AnimalName", true)
	if nameLabel and nameLabel:IsA("TextLabel") then
		MutationLabel.Apply(nameLabel, animalName, mutation)
	end
	local rarityLabel = billboard:FindFirstChild("Rarity", true)
	if rarityLabel and rarityLabel:IsA("TextLabel") then
		rarityLabel.Text = rarity or ""
		RarityGradient.Apply(rarityLabel, rarity)
	end
	billboard.Adornee = model
	billboard.Parent = model
	return billboard
end

local function Hover(id: string?)
	if id == hoveredId then
		return
	end
	ClearHover()
	if not id then
		return
	end
	local wild, model = WildAnimalsController.Get(id)
	if not (wild and model) then
		return
	end
	hoveredId = id
	hoveredModel = model
	local rarity = AnimalsConfig.GetRarity(wild.AnimalName)
	local outline = Instance.new("Highlight")
	outline.FillColor = RarityGradient.Color(rarity)
	outline.OutlineColor = RarityGradient.Color(rarity)
	outline.FillTransparency = HuntConfig.AIM_HIGHLIGHT_FILL
	outline.OutlineTransparency = HuntConfig.AIM_HIGHLIGHT_OUTLINE
	outline.Parent = model
	highlight = outline
	tag = BuildTag(model, wild.AnimalName, wild.Mutation, rarity)
	HuntSounds.Play(HuntConfig.HOVER_SOUND)
end

-- Sizes the tag to the hovered animal's width on screen.
local function FitTag()
	local billboard, model = tag, hoveredModel
	if not (billboard and model and tagAspect > 0) then
		return
	end
	local camera = Workspace.CurrentCamera
	local box, size = model:GetBoundingBox()
	local center = camera:WorldToViewportPoint(box.Position)
	local minX, _, maxX = ScreenBounds.Project(camera, Vector2.zero, box, size, Vector2.new(center.X, center.Y))
	local width = math.clamp(
		(maxX - minX) * HuntConfig.HOVER_TAG_WIDTH,
		HuntConfig.HOVER_TAG_MIN_WIDTH,
		HuntConfig.HOVER_TAG_MAX_WIDTH
	)
	billboard.Size = UDim2.fromOffset(width, width * tagAspect)
end

-- Follows `getPoint` (the crosshair) every frame until Stop. Touch alone
-- has no crosshair, so no hover; a mouse or a gamepad does.
function HuntAimPicker.Begin(getPoint: () -> Vector2)
	HuntAimPicker.Stop()
	if not (UserInputService.MouseEnabled or UserInputService.GamepadEnabled) then
		return
	end
	hoverConnection = RunService.RenderStepped:Connect(function()
		Hover(HuntAimPicker.Pick(getPoint()))
		FitTag()
	end)
end

function HuntAimPicker.Stop()
	if hoverConnection then
		hoverConnection:Disconnect()
		hoverConnection = nil
	end
	ClearHover()
end

return HuntAimPicker
