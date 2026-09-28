local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local ModelUtils = {}

function ModelUtils.AnchorModel(model: Model)
	for _, part in model:GetDescendants() do 
		if part:IsA("BasePart") then
			part.Anchored = true
		end
	end
end

function ModelUtils.UnAnchorModel(model: Model)
	for _, part in model:GetDescendants() do 
		if part:IsA("BasePart") then
			part.Anchored = false
		end
	end
end

function ModelUtils.GetModelBottom(model: Model)
	local boundingCFrame, boundingSize = model:GetBoundingBox()
	local bottomY = boundingCFrame.Position.Y - boundingSize.Y / 2
	return bottomY
end

function ModelUtils.GetModelTop(model: Model)
	local boundingCFrame, boundingSize = model:GetBoundingBox()
	local topY = boundingCFrame.Position.Y + boundingSize.Y / 2
	return Vector3.new(boundingCFrame.Position.X, topY, boundingCFrame.Position.Z)
end

function ModelUtils.GetModelFront(model: Model)
	local boundingCFrame, boundingSize = model:GetBoundingBox()
	return boundingCFrame.Position + model:GetPivot().LookVector * boundingSize.Z/2
end

function ModelUtils.GetModelBack(model: Model)
	local boundingCFrame, boundingSize = model:GetBoundingBox()
	return boundingCFrame.Position - model:GetPivot().LookVector * boundingSize.Z/2
end

--Returns the model length (bounding box size on the z)
function ModelUtils.GetModelLength(model: Model)
	local _, boundingSize = model:GetBoundingBox()
	return boundingSize.Z
end

--Returns the model length (bounding box size on the z)
function ModelUtils.GetModelHeight(model: Model)
	local _, boundingSize = model:GetBoundingBox()
	return boundingSize.Y
end

function ModelUtils.AlignModelBottom(model: Model, targetPosition: Vector3)
	local boundingCFrame , _ = model:GetBoundingBox()
	local bottomY = ModelUtils.GetModelBottom(model)

	local delta = Vector3.new(
		targetPosition.X - boundingCFrame.Position.X,
		targetPosition.Y - bottomY,
		targetPosition.Z - boundingCFrame.Position.Z
	)
	model:PivotTo(model:GetPivot() + delta)
end

function ModelUtils.AlignModelCenter(model: Model, targetPosition: Vector3)
	local boundingCFrame = model:GetBoundingBox()
	local delta = targetPosition - boundingCFrame.Position
	model:PivotTo(model:GetPivot() + delta)
end

-- Shape-agnostic "how big does this bounding box read overall" - cube root of its
-- volume. Unlike a footprint radius (max(X,Z)/2), this isn't skewed by aspect ratio,
-- so it's the right metric for scaling one model to visually match another
-- differently-shaped model's size (see AnimalsService.ComputeAnimalScale).
function ModelUtils.GetOverallSize(size: Vector3): number
	return (size.X * size.Y * size.Z) ^ (1 / 3)
end

-- Sets CanCollide = false on every BasePart descendant of `model`, with
-- CanQuery set to `canQuery` on each - for spawned models that shouldn't
-- physically collide with players/props but may still need to be hit by
-- raycasts or mouse/ProximityPrompt targeting.
function ModelUtils.DisableDescendantsCollision(model: Model, canQuery: boolean)
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.CanCollide = false
			part.CanQuery = canQuery
		end
	end
end

-- Drives `model`'s pivot from its current CFrame to `targetCFrame` over
-- `duration` seconds via RunService.Heartbeat, using CFrame:Lerp (correct
-- position lerp + rotation slerp) with TweenService:GetValue purely for the
-- easing curve - PivotTo has to be called every frame, so this can't just be
-- a TweenService:Create the way tweening a BasePart's own CFrame can.
-- Auto-cancels if the model is destroyed mid-tween. Returns the connection
-- so the caller can disconnect early if needed.
function ModelUtils.TweenPivot(
	model: Model,
	targetCFrame: CFrame,
	duration: number,
	easingStyle: Enum.EasingStyle,
	easingDirection: Enum.EasingDirection,
	onComplete: (() -> ())?
): RBXScriptConnection
	local startCFrame = model:GetPivot()
	local elapsed = 0
	local connection: RBXScriptConnection
	connection = RunService.Heartbeat:Connect(function(deltaTime: number)
		if not model.Parent then
			connection:Disconnect()
			return
		end

		elapsed += deltaTime
		local alpha = math.clamp(elapsed / duration, 0, 1)
		local easedAlpha = TweenService:GetValue(alpha, easingStyle, easingDirection)
		model:PivotTo(startCFrame:Lerp(targetCFrame, easedAlpha))

		if alpha >= 1 then
			connection:Disconnect()
			if onComplete then
				onComplete()
			end
		end
	end)
	return connection
end

-- Drives `model`'s Scale from its current value to `targetScale` over
-- `duration` seconds via RunService.Heartbeat, calling Model:ScaleTo every
-- frame - Model.Scale isn't a TweenService-supported property (a
-- TweenService:Create to it silently no-ops), so this has to be driven
-- manually the same way TweenPivot is, again using TweenService:GetValue
-- purely for the easing curve. Auto-cancels if the model is destroyed
-- mid-tween. Returns the connection so the caller can disconnect early if
-- needed.
function ModelUtils.TweenScale(
	model: Model,
	targetScale: number,
	duration: number,
	easingStyle: Enum.EasingStyle,
	easingDirection: Enum.EasingDirection,
	onComplete: (() -> ())?
): RBXScriptConnection
	local startScale = model:GetScale()
	local elapsed = 0
	local connection: RBXScriptConnection
	connection = RunService.Heartbeat:Connect(function(deltaTime: number)
		if not model.Parent then
			connection:Disconnect()
			return
		end

		elapsed += deltaTime
		local alpha = math.clamp(elapsed / duration, 0, 1)
		local easedAlpha = TweenService:GetValue(alpha, easingStyle, easingDirection)
		model:ScaleTo(startScale + (targetScale - startScale) * easedAlpha)

		if alpha >= 1 then
			connection:Disconnect()
			if onComplete then
				onComplete()
			end
		end
	end)
	return connection
end

return ModelUtils
