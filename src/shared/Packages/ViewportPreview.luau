--[[
	ViewportPreview

	Shows a copy of a model in a ViewportFrame, framed from a three-quarter
	view sized to the model: the new-item popup's picture (a treadmill level).
	Spin turns it in place. ShowSide instead lays a long model (a gun) flat
	across the frame, seen from the side and tilted, fitted to the frame.
]]

--//Services
local ContentProvider = game:GetService("ContentProvider")
local RunService = game:GetService("RunService")

local ViewportPreview = {}

-- Where the camera sits, in units of the model's longest side.
local CAMERA_OFFSET = Vector3.new(0.9, 0.7, 1.2)
local CAMERA_DISTANCE = 1.15
local FIELD_OF_VIEW = 40

-- A ViewportFrame draws a MeshPart whose mesh hasn't downloaded yet as
-- nothing, and doesn't redraw when it arrives - so a model never seen in the
-- world stayed blank. Loads the model's meshes, then re-parents it, which
-- makes the viewport draw it again.
local function RedrawWhenLoaded(model: Model, viewport: ViewportFrame)
	ContentProvider:PreloadAsync({ model })
	if model.Parent == viewport then
		model.Parent = nil
		model.Parent = viewport
	end
end

local function FrameCamera(model: Model, viewport: ViewportFrame)
	local center, size = model:GetBoundingBox()
	local longest = math.max(size.X, size.Y, size.Z)
	local camera = Instance.new("Camera")
	camera.FieldOfView = FIELD_OF_VIEW
	camera.CFrame = CFrame.lookAt(center.Position + CAMERA_OFFSET * longest * CAMERA_DISTANCE, center.Position)
	camera.Parent = viewport
	viewport.CurrentCamera = camera
end

-- Puts a clone of `template` in `viewport` and points a camera at it.
function ViewportPreview.Show(viewport: ViewportFrame, template: Model): Model
	local model = template:Clone()
	model:PivotTo(CFrame.new())
	model.Parent = viewport
	task.spawn(RedrawWhenLoaded, model, viewport)
	FrameCamera(model, viewport)
	return model
end

export type SideView = {
	FieldOfView: number, -- degrees, vertical
	Tilt: number, -- degrees the model's long axis is raised from horizontal
	-- The camera backs off until Fill * max(size.Y * HeightFromWidth,
	-- size.Z + size.Y * DepthPadding) studs (size in the model's own axes:
	-- Y the long one) spans half the frame's height (centre to top edge).
	HeightFromWidth: number,
	DepthPadding: number,
	Fill: number,
	Ambient: Color3,
	LightDirection: Vector3,
}

-- Puts a clone of `template` in `viewport`, its local Y (the long axis)
-- across the frame and its local Z towards the top, framed by `view`.
function ViewportPreview.ShowSide(viewport: ViewportFrame, template: Model, view: SideView): Model
	local model = template:Clone()
	local bounds, size = model:GetBoundingBox()
	local pose = CFrame.Angles(0, 0, math.rad(view.Tilt)) * CFrame.fromMatrix(Vector3.zero, Vector3.zAxis, Vector3.xAxis, Vector3.yAxis)
	model:PivotTo(pose * bounds:ToObjectSpace(model:GetPivot()))
	model.Parent = viewport
	task.spawn(RedrawWhenLoaded, model, viewport)
	local camera = Instance.new("Camera")
	camera.FieldOfView = view.FieldOfView
	local height = math.max(size.Y * view.HeightFromWidth, size.Z + size.Y * view.DepthPadding) * view.Fill
	local halfAngle = math.rad(view.FieldOfView / 2)
	camera.CFrame = CFrame.new(0, 0, height / math.tan(halfAngle) + size.X / 2)
	camera.Parent = viewport
	viewport.CurrentCamera = camera
	viewport.Ambient = view.Ambient
	viewport.LightDirection = view.LightDirection
	return model
end

-- Turns `model` about the vertical axis through its bounding-box centre, so it
-- spins in place under the camera FrameCamera set up, until the returned
-- function is called.
function ViewportPreview.Spin(model: Model, degreesPerSecond: number): () -> ()
	local center = CFrame.new(model:GetBoundingBox().Position)
	local pivotFromCenter = center:ToObjectSpace(model:GetPivot())
	local angle = 0
	local connection = RunService.RenderStepped:Connect(function(deltaTime)
		angle = (angle + math.rad(degreesPerSecond) * deltaTime) % (math.pi * 2)
		model:PivotTo(center * CFrame.Angles(0, angle, 0) * pivotFromCenter)
	end)
	return function()
		connection:Disconnect()
	end
end

return ViewportPreview
