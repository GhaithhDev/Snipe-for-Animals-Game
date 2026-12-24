--!strict
--[[
	ScriptedCamera

	Lets a cutscene drive the camera (the gun reveal): Bind
	puts the camera in Scriptable and, every frame at the camera's own render
	priority, sets it to whatever the cutscene's getter returns, so a shake or
	push bound after it still lands on top. Unbind hands it back to the player (Custom). Each cutscene binds under its own step
	name.
]]

--//Services
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local ScriptedCamera = {}

local bound: { [string]: true } = {}

-- Drives the camera with `getTarget` (nil leaves it where it is) under the
-- render step `stepName`.
function ScriptedCamera.Bind(stepName: string, getTarget: () -> CFrame?)
	Workspace.CurrentCamera.CameraType = Enum.CameraType.Scriptable
	RunService:UnbindFromRenderStep(stepName)
	RunService:BindToRenderStep(stepName, Enum.RenderPriority.Camera.Value, function()
		local target = getTarget()
		if target then
			Workspace.CurrentCamera.CFrame = target
		end
	end)
	bound[stepName] = true
end

-- Stops driving the camera under `stepName`, and gives it back to the player
-- once no other cutscene is driving it.
function ScriptedCamera.Unbind(stepName: string)
	RunService:UnbindFromRenderStep(stepName)
	if bound[stepName] then
		bound[stepName] = nil
		if next(bound) == nil then
			Workspace.CurrentCamera.CameraType = Enum.CameraType.Custom
		end
	end
end

-- Whether any cutscene is driving the camera.
function ScriptedCamera.IsHeld(): boolean
	return next(bound) ~= nil
end

return ScriptedCamera
