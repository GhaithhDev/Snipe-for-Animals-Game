local Vector3Utils = {}

--Sets the up vector of a model to the given direction. The model will be rotated around its pivot point.
function Vector3Utils.setModelUpVector(model: Model, direction: Vector3)
	direction = direction.Unit

	local pivot = model:GetPivot()
	local delta = CFrame.fromRotationBetweenVectors(pivot.UpVector, direction)

	model:PivotTo(CFrame.new(pivot.Position) * delta * pivot.Rotation)
end

--Sets the look vector of a model to the given direction. The model will be rotated around its pivot point.
function Vector3Utils.setModelRightVectorMinus90(model: Model, direction: Vector3)
	direction = direction.Unit

	local pivot = model:GetPivot()
	local delta = CFrame.fromRotationBetweenVectors(pivot.RightVector, direction)
	model:PivotTo(CFrame.new(pivot.Position) * delta * pivot.Rotation * CFrame.Angles(0, math.rad(-90), 0))
end

function Vector3Utils.isInsideBox(position: Vector3, box: BasePart): boolean
	local halfSize = box.Size / 2
	local localPosition = box.CFrame:PointToObjectSpace(position)
	return math.abs(localPosition.X) <= halfSize.X
		and math.abs(localPosition.Y) <= halfSize.Y
		and math.abs(localPosition.Z) <= halfSize.Z
end

-- Same local-space test as isInsideBox with the Y term dropped - "is this over
-- the part", not "inside it" - plus optional `padding` grown onto both
-- horizontal half-sizes (in the box's own axes, so a rotated box still works).
function Vector3Utils.isInsideBoxXZ(position: Vector3, box: BasePart, padding: number?): boolean
	local halfSize = box.Size / 2
	local pad = padding or 0
	local localPosition = box.CFrame:PointToObjectSpace(position)
	return math.abs(localPosition.X) <= halfSize.X + pad
		and math.abs(localPosition.Z) <= halfSize.Z + pad
end

return Vector3Utils