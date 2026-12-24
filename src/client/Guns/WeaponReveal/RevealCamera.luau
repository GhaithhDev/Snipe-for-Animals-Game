--!strict
--[[
	RevealCamera

	The gun reveal's camera and the player's movement lock. It frames the
	weapon from a spot on the player's +Z side, looking along world -Z, coming
	in short of a wall in the way, and gives the camera back at the end.
	ScriptedCamera puts the view on the camera; RevealEffects' shake and push
	ride on top.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

--//Configs
local REVEAL = require(ReplicatedStorage.Shared.Configs.GunRevealConfig)

--//Packages
local MovementLock = require(ReplicatedStorage.Shared.Packages.MovementLock)
local ScriptedCamera = require(ReplicatedStorage.Shared.Packages.ScriptedCamera)

--//Modules
local RevealEffects = require(script.Parent.RevealEffects)
local RevealState = require(script.Parent.RevealState)

local HOLD_KEY = "WeaponRevealCamera"

local RevealCamera = {}

-- The camera looks along -Z; things toward it are +Z.
RevealCamera.TOWARD = Vector3.zAxis

local target: CFrame? = nil
-- Where the camera was before the first reveal took it, to ease back to.
local restoreView: CFrame? = nil

-- Something other than a reveal has the camera.
function RevealCamera.IsTakenByOther(): boolean
	return target == nil and Workspace.CurrentCamera.CameraType == Enum.CameraType.Scriptable
end

-- Locks movement and takes the camera, or keeps it if the reveal this one
-- replaces had it. Returns the view now and the view to go back to.
function RevealCamera.Take(): (CFrame, CFrame)
	MovementLock.Lock(HOLD_KEY)
	if not target then
		target = Workspace.CurrentCamera.CFrame
		restoreView = target
		ScriptedCamera.Bind(HOLD_KEY, function()
			return target
		end)
	end
	local view = target :: CFrame
	return view, restoreView or view
end

function RevealCamera.Release()
	RevealEffects.Reset()
	ScriptedCamera.Unbind(HOLD_KEY)
	MovementLock.Unlock(HOLD_KEY)
	restoreView = nil
	target = nil
end

-- Eases from one view to another. Returns false if the session ended.
function RevealCamera.Move(session: number, from: CFrame, to: CFrame, duration: number): boolean
	return RevealState.Animate(session, duration, function(alpha)
		target = from:Lerp(to, RevealState.Eased(alpha, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut))
	end)
end

-- How far from `from` along `direction` before the world gets in the way
-- (characters ignored), up to `distance`.
local function clearDistance(from: Vector3, direction: Vector3, distance: number): number
	local exclude: { Instance } = {}
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(exclude, player.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = exclude
	params.RespectCanCollide = true
	local hit = Workspace:Raycast(from, direction * distance, params)
	return if hit then math.max(hit.Distance - REVEAL.CAMERA_WALL_GAP, 0) else distance
end

-- Where to show the weapon for a player at `origin`, and the view of it.
function RevealCamera.FindShot(origin: Vector3): (Vector3, CFrame)
	local toward = RevealCamera.TOWARD
	local weaponAt = clearDistance(origin, toward, REVEAL.WEAPON_DISTANCE)
	local weaponPosition = origin + toward * weaponAt + Vector3.yAxis * REVEAL.WEAPON_HEIGHT
	local cameraAt = clearDistance(weaponPosition, toward, REVEAL.CAMERA_DISTANCE)
	local cameraPosition = weaponPosition + toward * cameraAt + Vector3.yAxis * REVEAL.CAMERA_HEIGHT
	return weaponPosition, CFrame.lookAt(cameraPosition, cameraPosition - toward)
end

return RevealCamera
