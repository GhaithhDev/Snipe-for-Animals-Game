--!strict
--[[
	TrainingCamera

	While training, the camera sits over the player's shoulder looking past
	them at the dummy down the range, pulled further back and higher for
	bigger dummies (higher levels, up to TrainingConfig.CAMERA.LEVEL_CAP) and
	shifted sideways less on narrow (portrait) screens. Stop hands the camera
	back exactly as it was. Tunables: TrainingConfig.CAMERA.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

--//Configs
local TrainingConfig = require(ReplicatedStorage.Shared.Configs.TrainingConfig)

--//Controllers
local PlayerDataClient = require(script.Parent.Parent.Data.PlayerDataClient)

local TrainingCamera = {}

local BIND_NAME = "TrainingShoulderView"

local release: (() -> ())? = nil

-- The shoulder view for the dummy resting at `rest`.
local function ViewFor(camera: Camera, rest: CFrame): CFrame
	local config = TrainingConfig.CAMERA
	local size = camera.ViewportSize
	local aspect = size.X / math.max(1, size.Y)
	local level = PlayerDataClient.Get("TrainingLevel") or 1
	local extra = math.clamp(level - 1, 0, config.LEVEL_CAP - 1)
	local forward, side = rest.LookVector, rest.RightVector
	local depth = config.DEPTH + extra * config.DEPTH_PER_LEVEL
	local sideScale = math.clamp(aspect / config.WIDE_ASPECT, config.SIDE_SCALE_MIN, config.SIDE_SCALE_MAX)
	local offset = sideScale * (config.SIDE + extra * config.SIDE_PER_LEVEL)
	local eye = rest.Position + forward * depth + side * offset + Vector3.yAxis * (config.HEIGHT + extra * config.HEIGHT_PER_LEVEL)
	-- Aim between the dummy's rest spot and where it runs to.
	local angle = math.atan2(offset, depth) * (1 - config.AIM_AT_RUN_END)
		+ math.atan2(offset, depth - TrainingConfig.DUMMY_RUN.Distance + config.RUN_END_INSET) * config.AIM_AT_RUN_END
	local view = -forward * math.cos(angle) - side * math.sin(angle)
	local tilt = config.TILT_DOWN - extra * config.TILT_DOWN_PER_LEVEL
	return CFrame.lookAt(eye, eye + view - Vector3.yAxis * tilt)
end

function TrainingCamera.Begin(getRest: () -> CFrame?)
	TrainingCamera.Stop()
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local previousType, previousFov = camera.CameraType, camera.FieldOfView
	local previousFrame, previousFocus = camera.CFrame, camera.Focus
	local bound = false
	RunService:BindToRenderStep(BIND_NAME, Enum.RenderPriority.Camera.Value + 5, function()
		local rest = getRest()
		if not rest then
			return
		end
		camera.CameraType = Enum.CameraType.Scriptable
		camera.FieldOfView = TrainingConfig.CAMERA.FIELD_OF_VIEW
		camera.CFrame = ViewFor(camera, rest)
		camera.Focus = CFrame.new(rest.Position)
		bound = true
	end)
	release = function()
		RunService:UnbindFromRenderStep(BIND_NAME)
		-- Only restore if nothing else took the camera over meanwhile.
		if bound and camera == Workspace.CurrentCamera and camera.CameraType == Enum.CameraType.Scriptable then
			camera.FieldOfView = previousFov
			camera.CFrame = previousFrame
			camera.Focus = previousFocus
			camera.CameraType = previousType
		end
	end
end

function TrainingCamera.Stop()
	local stop = release
	release = nil
	if stop then
		stop()
	end
end

return TrainingCamera
