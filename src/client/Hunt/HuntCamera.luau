--!strict
--[[
	HuntCamera

	Every camera move a hunt makes (port of Throw Food's ThrowCamera):
	  Drive         any shot that runs every frame (the aiming rail builds its
	                own on this)
	  Punch         a quick field-of-view kick (the gunshot, the reveal's last
	                letter)
	  FollowBullet  behind and above the flying bullet, every frame, easing the
	                field of view toward SetFovTarget's (speed feel, slow-mo)
	  FrameOn       eases to a fixed framing of a point and drifts there (the
	                hit, and the egg dropping)
	  FillFrame     holds something growing at a set share of the screen (the
	                egg's climb and hatch)
	  RevealPull    from close on the egg's spot, pull out to the animal, drift
	  Restore       back to following the player's character

	Shots that run on their own every frame go through Drive: bound at the
	Camera render priority, so CameraShakeController's shake (Camera + 1)
	always lands on top of them.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

--//Configs
local HuntConfig = require(ReplicatedStorage.Shared.Configs.HuntConfig)

--//Packages
local TweenUtils = require(ReplicatedStorage.Shared.Packages.TweenUtils)

local HuntCamera = {}

local DRIVE_STEP = "HuntCamera"

export type Shot = (elapsed: number, deltaTime: number) -> CFrame

-- What FillFrame frames, in studs as seen by the camera. The caller changes it
-- as the subject grows.
export type Framed = {
	Center: Vector3,
	Height: number,
	Width: number, -- across the view
	Depth: number, -- along the view
	Push: number, -- how much closer to stand, as a fraction of the distance
}

-- How FillFrame frames it; HuntConfig.EGG_FRAMING explains each value.
export type FramingStyle = {
	Height: number,
	Growth: number,
	Width: number,
	Clearance: number,
	Slope: number,
	FollowRate: number,
	MaxLag: number,
}

local driving = false
-- What the field of view was before the hunt touched it, for Punch to
-- return to and Restore to put back.
local baseFieldOfView: number? = nil
local fovTween: Tween? = nil
-- Degrees off the base field of view FollowBullet eases toward.
local fovTarget = 0

local Ease = TweenUtils.Ease

-- The field of view the hunt started from.
function HuntCamera.BaseFov(): number
	local base = baseFieldOfView or Workspace.CurrentCamera.FieldOfView
	baseFieldOfView = base
	return base
end

-- A slow wander, `elapsed` seconds in: up to `distance` studs and `angle`
-- degrees, about `speed` swings a second. math.noise is 0 at whole numbers,
-- so it starts on the exact framing, and stays within about +-0.5, hence the
-- doubling.
function HuntCamera.Sway(elapsed: number, speed: number, distance: number, angle: number): CFrame
	local t = elapsed * speed
	local reach = distance * 2
	local turn = math.rad(angle) * 2
	return CFrame.new(math.noise(t, 1) * reach, math.noise(t, 2) * reach, 0)
		* CFrame.Angles(math.noise(t, 3) * turn, math.noise(t, 4) * turn, 0)
end

local function CancelPunch()
	if fovTween then
		fovTween:Cancel()
		fovTween = nil
	end
end

-- Points the camera at `shot` every frame until StopDrive or the next Drive.
function HuntCamera.Drive(shot: Shot)
	HuntCamera.StopDrive()
	local camera = Workspace.CurrentCamera
	camera.CameraType = Enum.CameraType.Scriptable
	HuntCamera.BaseFov()
	local startedAt = os.clock()
	driving = true
	RunService:BindToRenderStep(DRIVE_STEP, Enum.RenderPriority.Camera.Value, function(deltaTime)
		camera.CFrame = shot(os.clock() - startedAt, deltaTime)
	end)
end

function HuntCamera.StopDrive()
	if driving then
		driving = false
		RunService:UnbindFromRenderStep(DRIVE_STEP)
	end
end

-- Snaps the field of view in by `amount` degrees and eases it back out.
function HuntCamera.Punch(amount: number)
	local camera = Workspace.CurrentCamera
	local base = HuntCamera.BaseFov()
	CancelPunch()

	local kickIn = TweenService:Create(
		camera,
		TweenInfo.new(HuntConfig.SHOT_FOV_IN_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ FieldOfView = base - amount }
	)
	fovTween = kickIn
	kickIn.Completed:Once(function(state)
		if state ~= Enum.PlaybackState.Completed or fovTween ~= kickIn then
			return
		end
		local easeOut = TweenService:Create(
			camera,
			TweenInfo.new(HuntConfig.SHOT_FOV_OUT_TIME, Enum.EasingStyle.Sine, Enum.EasingDirection.Out),
			{ FieldOfView = base }
		)
		fovTween = easeOut
		easeOut:Play()
	end)
	kickIn:Play()
end

-- What FollowBullet eases the field of view toward: `offset` degrees off the
-- base (wider when positive).
function HuntCamera.SetFovTarget(offset: number)
	fovTarget = offset
end

-- Hold the same three-quarter angle all the way to impact.
function HuntCamera.FollowBullet(position: Vector3, direction: Vector3, deltaTime: number)
	local camera = Workspace.CurrentCamera
	local base = HuntCamera.BaseFov()
	local fovAlpha = 1 - math.exp(-HuntConfig.FOV_SMOOTHING * deltaTime)
	camera.FieldOfView += (base + fovTarget - camera.FieldOfView) * fovAlpha

	local flight = CFrame.lookAlong(position, direction)
	local back = HuntConfig.CHASE_CAMERA_BACK
	local eye = flight:PointToWorldSpace(Vector3.new(back*.59, HuntConfig.CHASE_CAMERA_UP*1.5, back))
	-- Place the bullet at 45.5% across and 55.5% down, even during the FOV punch.
	local aspect = camera.ViewportSize.X / math.max(1,camera.ViewportSize.Y)
	local halfHeight = math.tan(math.rad(camera.FieldOfView)*.5)
	local ray = Vector3.new(-.09*aspect*halfHeight,-.11*halfHeight,-1)
	camera.CFrame = CFrame.lookAt(eye,position) * CFrame.lookAlong(Vector3.zero,ray):Inverse()
end

-- Puts the field of view straight back on the base, the target with it.
function HuntCamera.ResetFov()
	fovTarget = 0
	if baseFieldOfView then
		Workspace.CurrentCamera.FieldOfView = baseFieldOfView
	end
end

-- Where to stand to frame something `size` studs across centred on `center`,
-- seen from `facing` (flat, pointing from the subject toward the camera):
-- `distance` sizes away, `height` of that up.
function HuntCamera.Framing(center: Vector3, size: number, facing: Vector3, distance: number, height: number, minDistance: number?): Vector3
	local away = math.max(size * distance, minDistance or 0)
	return center + facing * away + Vector3.yAxis * away * height
end

-- Eases from wherever the camera is to looking at `getTarget()` from
-- `getEye()` over `time` (both re-read every frame), then keeps drifting there
-- until the next Drive.
function HuntCamera.FrameOn(getEye: () -> Vector3, getTarget: () -> Vector3, time: number)
	local from = Workspace.CurrentCamera.CFrame
	HuntCamera.Drive(function(elapsed)
		local alpha = Ease(elapsed / time, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		local goal = CFrame.lookAt(getEye(), getTarget())
		return from:Lerp(goal, alpha)
			* HuntCamera.Sway(
				elapsed,
				HuntConfig.REVEAL_DRIFT_SPEED,
				HuntConfig.REVEAL_DRIFT_DISTANCE,
				HuntConfig.REVEAL_DRIFT_ANGLE
			)
	end)
end

-- `model`'s size as seen from `facing` (flat, from the model toward the
-- camera), for FillFrame.
function HuntCamera.Measure(model: Model, center: Vector3, facing: Vector3): Framed
	local _, bounds = model:GetBoundingBox()
	local pivot = model:GetPivot()
	local function Across(direction: Vector3): number
		return pivot:VectorToObjectSpace(direction):Abs():Dot(bounds)
	end
	return {
		Center = center,
		Height = bounds.Y,
		Width = Across(facing:Cross(Vector3.yAxis)),
		Depth = Across(facing),
		Push = 0,
	}
end

-- How far away `framed` fills its share of the screen.
local function FillDistance(framed: Framed, startHeight: number, style: FramingStyle): number
	local camera = Workspace.CurrentCamera
	local viewport = camera.ViewportSize
	local aspect = math.max(viewport.X / math.max(viewport.Y, 1), 0.1)
	local screenHeight = 2 * math.tan(math.rad(camera.FieldOfView) / 2) -- studs in view per stud away
	local growth = math.clamp(1 - startHeight / framed.Height, 0, 1)
	local byHeight = framed.Height / ((style.Height + growth * style.Growth) * screenHeight)
	local byWidth = framed.Width / (style.Width * aspect * screenHeight)
	local byDepth = framed.Depth / 2 * style.Clearance
	return math.max(byHeight, byWidth, byDepth) * (1 - framed.Push)
end

-- Eases from wherever the camera is, over `time`, to looking at `framed` from
-- `facing` with it filling its share of the screen. `framed` is re-read every
-- frame and followed as it changes, until the next Drive.
function HuntCamera.FillFrame(framed: Framed, facing: Vector3, style: FramingStyle, time: number)
	local from = Workspace.CurrentCamera.CFrame
	local startHeight = framed.Height
	local distance = FillDistance(framed, startHeight, style)
	HuntCamera.Drive(function(elapsed, deltaTime)
		local goal = FillDistance(framed, startHeight, style)
		local follow = 1 - math.exp(-style.FollowRate * deltaTime)
		distance = math.max(distance + (goal - distance) * follow, goal / style.MaxLag)
		local eye = HuntCamera.Framing(framed.Center, distance, facing, 1, style.Slope)
		local alpha = Ease(elapsed / time, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		return from:Lerp(CFrame.lookAt(eye, framed.Center), alpha)
	end)
end

-- Cuts to close on `fromCenter` (a spot `fromSize` across) on a narrow field
-- of view, then over `zoomTime` pulls out (slow, faster, slow) and widens back
-- to the base to frame `subject` from `facing` (flat, from the subject toward
-- the camera), swung REVEAL_CAMERA_ANGLE to the side. Keeps drifting there
-- until the next Drive. Doesn't yield; returns what skips straight to the
-- end of the pull.
function HuntCamera.RevealPull(fromCenter: Vector3, fromSize: number, subject: Model, facing: Vector3, zoomTime: number): () -> ()
	CancelPunch()
	facing = CFrame.Angles(0, math.rad(HuntConfig.REVEAL_CAMERA_ANGLE), 0):VectorToWorldSpace(facing)
	local camera = Workspace.CurrentCamera
	local base = HuntCamera.BaseFov()

	local boundingBox, size = subject:GetBoundingBox()
	local toTarget = boundingBox.Position
	local toEye = HuntCamera.Framing(
		toTarget,
		math.max(size.X, size.Y, size.Z),
		facing,
		HuntConfig.REVEAL_CAMERA_DISTANCE,
		HuntConfig.REVEAL_CAMERA_HEIGHT,
		HuntConfig.REVEAL_CAMERA_MIN_DISTANCE
	)
	-- Rotate both points around the animal so its screen height stays constant.
	local view = CFrame.lookAt(toEye, toTarget)
	local lift = view.UpVector * (toEye - toTarget).Magnitude * math.tan(math.rad(base / 2)) * 0.16
	toTarget += lift
	toEye += lift
	local fromEye = HuntCamera.Framing(fromCenter, fromSize, facing, HuntConfig.REVEAL_ZOOM_START_DISTANCE, HuntConfig.REVEAL_CAMERA_HEIGHT)

	local zooming = true
	local now = 0 -- seconds into the pull, skips included
	local skipped = 0
	camera.FieldOfView = HuntConfig.REVEAL_ZOOM_START_FOV

	HuntCamera.Drive(function(elapsed)
		now = elapsed + skipped
		local progress = now / zoomTime
		local alpha = Ease(progress, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut)
		-- Only while zooming, so Punch has the field of view to itself after.
		if zooming then
			zooming = progress < 1
			camera.FieldOfView = HuntConfig.REVEAL_ZOOM_START_FOV + (base - HuntConfig.REVEAL_ZOOM_START_FOV) * alpha
		end
		local orbitTime = math.max(0, now - zoomTime)
		local yaw = math.rad(HuntConfig.REVEAL_CAMERA_ANGLE) * (math.cos(orbitTime * math.pi * 2 / 9) - 1)
		local turn = CFrame.Angles(0, yaw, 0)
		local eye = boundingBox.Position + turn:VectorToWorldSpace(toEye - boundingBox.Position)
		local target = boundingBox.Position + turn:VectorToWorldSpace(toTarget - boundingBox.Position)
		return CFrame.lookAt(fromEye:Lerp(eye, alpha), fromCenter:Lerp(target, alpha))
	end)

	return function()
		skipped += math.max(zoomTime - now, 0)
	end
end

function HuntCamera.Restore(humanoid: Humanoid?)
	HuntCamera.StopDrive()
	CancelPunch()
	fovTarget = 0
	local camera = Workspace.CurrentCamera
	if baseFieldOfView then
		camera.FieldOfView = baseFieldOfView
		baseFieldOfView = nil
	end
	camera.CameraType = Enum.CameraType.Custom
	if humanoid then
		camera.CameraSubject = humanoid
	end
end

return HuntCamera
