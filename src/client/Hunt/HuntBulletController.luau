--!strict
--[[
	HuntBulletController

	The bullet cam: the bullet flies straight from the gun's muzzle to the
	animal, spinning about its flight and trailing Shared.Assets.VFX.
	<BULLET_TRAIL>, the camera chasing just behind it, looking past it at the
	target. Along the way:

	  HuntDice          the gun's luck dice tumble and land on the roll
	  HuntAreaBanner    names each area it crosses into
	  HuntFlightWind    a wind loop rising and falling with the speed feel
	  HuntSpeedLines    on long shots, speed lines and a wider field of view
	                    through the middle of the flight

	The last SLOWMO_TIME before it hits plays in slow motion with the camera
	zooming in. The target's surroundings are streamed in while it flies.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

--//Configs
local HuntConfig = require(ReplicatedStorage.Shared.Configs.HuntConfig)

--//Modules
local HuntAreaBanner = require(script.Parent.HuntAreaBanner)
local HuntCamera = require(script.Parent.HuntCamera)
local HuntDice = require(script.Parent.HuntDice)
local HuntFlightWind = require(script.Parent.HuntFlightWind)
local HuntProps = require(script.Parent.HuntProps)
local HuntSpeedLines = require(script.Parent.HuntSpeedLines)
local HuntState = require(script.Parent.HuntState)
local HuntWorld = require(script.Parent.HuntWorld)

local localPlayer = Players.LocalPlayer

local HuntBulletController = {}

type Flight = {
	Bullet: Model?,
	Trail: BasePart?,
	Line: BasePart,
	Start: Vector3,
	Target: Vector3,
	Direction: Vector3,
	Time: number,
	SpeedFeel: number, -- 0 to 1, how much speed feel this shot gets at its peak
}

local function Launch(start: Vector3, direction: Vector3): (Model?, BasePart?)
	local bullet = HuntProps.BuildBullet()
	if bullet then
		bullet:PivotTo(CFrame.lookAt(start, start + direction))
		bullet.Parent = Workspace
		HuntState.Track(bullet)
	end
	local trail = HuntProps.BuildTrail()
	if trail then
		trail.CFrame = CFrame.new(start)
		trail.Parent = Workspace
		HuntState.Track(trail)
	end
	return bullet, trail
end

-- How much speed feel a shot this long gets at its peak, 0 to 1.
local function SpeedFeelStrength(length: number): number
	local span = HuntConfig.SPEED_FEEL_FULL - HuntConfig.SPEED_FEEL_FROM
	return math.clamp((length - HuntConfig.SPEED_FEEL_FROM) / span, 0, 1)
end

local function MoveBullet(flight: Flight, position: Vector3, elapsed: number)
	if flight.Bullet then
		local spin = CFrame.Angles(0, 0, math.rad(HuntConfig.BULLET_SPIN) * elapsed)
		flight.Bullet:PivotTo(CFrame.lookAt(position, position + flight.Direction) * spin)
	end
	if flight.Trail then
		flight.Trail.CFrame = CFrame.new(position)
	end
end

-- Everything that follows the bullet without moving it.
local function Present(flight: Flight, position: Vector3, progress: number, slowing: boolean, deltaTime: number)
	local speedFeel = flight.SpeedFeel * math.sin(math.pi * progress)
	local zoom = if slowing then HuntConfig.SLOWMO_FOV_ZOOM else 0
	HuntSpeedLines.Update(speedFeel)
	HuntFlightWind.Update(speedFeel)
	HuntCamera.SetFovTarget(HuntConfig.SPEED_FOV_WIDEN * speedFeel - zoom)
	HuntCamera.FollowBullet(position, flight.Direction, flight.Target, deltaTime)
	HuntAreaBanner.Enter(HuntWorld.AreaAt(flight.Line, position))
	HuntDice.Update(progress)
end

local function Fly(flight: Flight)
	-- Flight time the slow motion covers; it plays out over SLOWMO_TIME.
	local slowMoWindow = HuntConfig.SLOWMO_TIME * HuntConfig.SLOWMO_SCALE
	local elapsed = 0
	HuntFlightWind.Begin()
	while elapsed < flight.Time and HuntState.Is("Playing") do
		local deltaTime = RunService.RenderStepped:Wait()
		local slowing = flight.Time - elapsed <= slowMoWindow
		local timeScale = if slowing then HuntConfig.SLOWMO_SCALE else 1
		elapsed = math.min(elapsed + deltaTime * timeScale, flight.Time)
		local progress = elapsed / flight.Time
		local position = flight.Start:Lerp(flight.Target, progress)
		MoveBullet(flight, position, elapsed)
		Present(flight, position, progress, slowing, deltaTime)
	end
	HuntFlightWind.Stop()
	HuntSpeedLines.Hide()
end

-- Fires the bullet from `start` into `target` (the animal's middle). Yields
-- until it hits; returns whether the hunt is still on.
function HuntBulletController.Play(line: BasePart, result: HuntConfig.Result, start: Vector3, target: Vector3): boolean
	-- The aiming rail drives the camera every frame; the chase takes over from
	-- wherever it left it.
	HuntCamera.StopDrive()
	task.spawn(pcall, localPlayer.RequestStreamAroundAsync, localPlayer, target)
	local offset = target - start
	local direction = if offset.Magnitude > 1e-3 then offset.Unit else line.CFrame.LookVector
	local bullet, trail = Launch(start, direction)
	HuntDice.Show(result)
	Fly({
		Bullet = bullet,
		Trail = trail,
		Line = line,
		Start = start,
		Target = target,
		Direction = direction,
		Time = HuntConfig.GetBulletTime(offset.Magnitude),
		SpeedFeel = SpeedFeelStrength(offset.Magnitude),
	})
	if not HuntState.Is("Playing") then
		return false
	end
	HuntDice.LandAll()
	if bullet then
		bullet:Destroy()
	end
	local ribbon = trail and trail:FindFirstChildOfClass("Trail")
	if ribbon then
		ribbon.Enabled = false
	end
	return true
end

return HuntBulletController
