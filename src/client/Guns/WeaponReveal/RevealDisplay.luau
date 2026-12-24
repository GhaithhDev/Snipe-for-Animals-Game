--!strict
--[[
	RevealDisplay

	The weapon on show in the gun reveal: a copy of Shared.Assets.Guns.<gun>
	at GunRevealConfig.DISPLAY_SIZE, its long side turned to the camera and
	leaned SHOW_TILT degrees. A phase turns it by changing Spin and calling
	Place each frame.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local GunsConfig = require(ReplicatedStorage.Shared.Configs.GunsConfig)
local REVEAL = require(ReplicatedStorage.Shared.Configs.GunRevealConfig)

-- A weapon lies with its barrel (Handle +Y) across the view and its top up.
local DISPLAY_ROTATION = CFrame.fromMatrix(Vector3.zero, Vector3.zAxis, Vector3.xAxis, Vector3.yAxis)
local SHOW_TILT = CFrame.Angles(0, 0, math.rad(REVEAL.SHOW_TILT))
-- Models can't be scaled to nothing.
local MIN_SCALE = 0.01

export type Display = {
	Model: Model,
	-- Radians turned about the vertical.
	Spin: number,
	FullScale: number,
	-- From the bounding box to the model's pivot, at full scale.
	BoxOffset: CFrame,
	Orientation: CFrame,
}

local RevealDisplay = {}

local function makeInert(model: Model)
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.CastShadow = false
		end
	end
end

local function scaleToLength(model: Model, length: number)
	local _, extents = model:GetBoundingBox()
	local longest = math.max(extents.X, extents.Y, extents.Z)
	if longest > 0 then
		model:ScaleTo(model:GetScale() * length / longest)
	end
end

-- Unparented; nil for a gun without a model.
function RevealDisplay.new(weaponId: string): Display?
	local template = GunsConfig.Guns[weaponId] and ReplicatedStorage.Shared.Assets.Guns:FindFirstChild(weaponId)
	if not template then
		return nil
	end
	local model = template:Clone() :: Model
	makeInert(model)
	scaleToLength(model, REVEAL.DISPLAY_SIZE)

	local box, bounds = model:GetBoundingBox()
	-- A model built along X instead of Z is turned, so every weapon shows its
	-- long side to the camera.
	local turned = bounds.X > bounds.Z
	return {
		Model = model,
		Spin = 0,
		FullScale = model:GetScale(),
		BoxOffset = box:ToObjectSpace(model:GetPivot()),
		Orientation = if turned then DISPLAY_ROTATION * CFrame.Angles(0, math.pi / 2, 0) else DISPLAY_ROTATION,
	}
end

-- Puts its middle at `position`, at `scale` of its full size.
function RevealDisplay.Place(display: Display?, position: Vector3, scale: number)
	if not display then
		return
	end
	local clamped = math.max(scale, MIN_SCALE)
	display.Model:ScaleTo(display.FullScale * clamped)
	-- The box offset shrinks with the model.
	local offset = display.BoxOffset.Rotation + display.BoxOffset.Position * clamped
	display.Model:PivotTo(CFrame.new(position) * SHOW_TILT * CFrame.Angles(0, display.Spin, 0) * display.Orientation * offset)
end

return RevealDisplay
