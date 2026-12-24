--!strict
--[[
	HuntShotController

	The shot: the wild animal is chosen, so it stops in its tracks, the player
	turns to it and fires - the gun's shoot animation (its GunsConfig
	animation set) and a muzzle flash (HeldGunController.Fire), a field-of-view kick,
	a shake, a vibration and the bang - while the server rolls the result
	(Hunt.Shoot). The bullet leaves HuntConfig.SHOT_DELAY after the click.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local HuntConfig = require(ReplicatedStorage.Shared.Configs.HuntConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local HapticUtils = require(ReplicatedStorage.Shared.Packages.HapticUtils)
local Net = require(ReplicatedStorage.Shared.Packages.Net)

--//Controllers
local CameraShakeController = require(script.Parent.Parent.Camera.CameraShakeController)
local HeldGunController = require(script.Parent.Parent.Guns.HeldGunController)

--//Modules
local HuntCamera = require(script.Parent.HuntCamera)
local HuntSounds = require(script.Parent.HuntSounds)
local HuntStance = require(script.Parent.HuntStance)
local RangeChoice = require(script.Parent.RangeChoice)

local HuntShotController = {}

-- Sends the shot without waiting on it; the returned function yields for
-- the answer (nil if the server refused).
local function RequestResult(wildId: string): () -> HuntConfig.Result?
	local result: HuntConfig.Result? = nil
	local answered = false
	task.spawn(function()
		local ok, value = pcall(Net.Invoke, Net, RemoteConfig.Hunt.Shoot.Name, wildId, RangeChoice.GetSelected())
		result = if ok then value else nil
		answered = true
	end)
	return function()
		while not answered do
			task.wait()
		end
		return result
	end
end

-- Turns the anchored character to face `target`, flat.
local function Face(root: BasePart, target: Vector3)
	local position = root.Position
	local flat = Vector3.new(target.X, position.Y, target.Z)
	if (flat - position).Magnitude > 0.1 then
		root.CFrame = CFrame.lookAt(position, flat)
	end
end

local function Bang()
	HuntCamera.Punch(HuntConfig.SHOT_FOV_PUNCH)
	CameraShakeController.Shake(HuntConfig.SHOT_SHAKE)
	HapticUtils.Play(HuntConfig.SHOT_HAPTIC)
	HuntSounds.Play(HuntConfig.SHOT_SOUND)
end

-- Fires at `target` (the animal's middle). Returns the server's result and
-- where the bullet leaves from, once it has; nil if the server refused.
function HuntShotController.Play(character: Model, root: BasePart, wildId: string, target: Vector3): (HuntConfig.Result?, Vector3)
	local awaitResult = RequestResult(wildId)
	Face(root, target)
	HuntStance.Fire(target)
	local muzzle = HeldGunController.Fire(character)
	Bang()
	task.wait(HuntConfig.SHOT_DELAY)
	local start = if muzzle then muzzle.WorldPosition else root.Position
	return awaitResult(), start
end

return HuntShotController
