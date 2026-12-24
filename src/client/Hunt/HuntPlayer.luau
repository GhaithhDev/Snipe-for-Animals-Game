--!strict
--[[
	HuntPlayer

	The local character during a hunt: centered on the
	shooting line, facing down the valley, held there with its controls off
	and its root anchored, then let go when the hunt ends.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Modules
local ShootingLine = require(ReplicatedStorage.Shared.Modules.ShootingLine)
local IdlePause = require(script.Parent.Parent.Animation.IdlePause)

local localPlayer = Players.LocalPlayer

local HuntPlayer = {}

-- The local character's parts, or nil while it's missing or dead.
function HuntPlayer.GetRig(): (Model?, Humanoid?, BasePart?)
	local character = localPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not (character and humanoid and root) or humanoid.Health <= 0 then
		return nil
	end
	return character, humanoid, root
end

local function SetControlsEnabled(enabled: boolean)
	local playerScripts = localPlayer:FindFirstChild("PlayerScripts")
	local playerModule = playerScripts and playerScripts:FindFirstChild("PlayerModule")
	if not playerModule then
		return
	end
	pcall(function()
		local controls = (require :: any)(playerModule):GetControls()
		if enabled then
			controls:Enable()
		else
			controls:Disable()
		end
	end)
end

-- Stands the character where they stepped on along the line (clamped to it),
-- at the line's center depth, facing down the valley,
-- empty-handed (an animal Tool would hide the gun), controls off and root
-- anchored - disabled controls alone don't hold it still.
-- The point on the line's centre depth closest to `entryPoint`, measured in
-- the line's own space so a rotated line still works.
function HuntPlayer.StancePoint(line: BasePart, entryPoint: Vector3): Vector3
	local localPoint = line.CFrame:PointToObjectSpace(entryPoint)
	local halfWidth = line.Size.X / 2
	return line.CFrame:PointToWorldSpace(Vector3.new(math.clamp(localPoint.X, -halfWidth, halfWidth), 0, 0))
end

-- Gives the avatar its idle animation back; nil while it isn't paused.
local resumeIdle: (() -> ())? = nil

function HuntPlayer.Lock(line: BasePart, character: Model, humanoid: Humanoid, root: BasePart, entryPoint: Vector3)
	SetControlsEnabled(false)
	humanoid:UnequipTools()
	if resumeIdle then
		resumeIdle()
	end
	resumeIdle = IdlePause.Pause(character)
	local direction = ShootingLine.Direction(line)
	local height = humanoid.HipHeight + root.Size.Y / 2
	if humanoid.RigType == Enum.HumanoidRigType.R6 then
		local leg = character:FindFirstChild("Left Leg")
		if leg and leg:IsA("BasePart") then height += leg.Size.Y end
	end
	local position = HuntPlayer.StancePoint(line, entryPoint) + Vector3.yAxis * (line.Size.Y / 2 + height)
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
	character:PivotTo(CFrame.lookAt(position, position + direction) * root.CFrame:ToObjectSpace(character:GetPivot()))
	root.Anchored = true
end

function HuntPlayer.Unlock(root: BasePart?)
	if resumeIdle then
		resumeIdle()
		resumeIdle = nil
	end
	if root then
		root.Anchored = false
	end
	SetControlsEnabled(true)
end

return HuntPlayer
