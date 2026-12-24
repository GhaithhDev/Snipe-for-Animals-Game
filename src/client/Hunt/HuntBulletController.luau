--!strict
--[[
	HuntBulletController

	The bullet cam, in two shots. First the launch, LAUNCH_TIME seconds seen from
	the side: the bullet creeps out of the muzzle flash (HuntShotFX) while the
	gun's luck dice tumble and land on the roll (HuntDice). Then the chase: it
	flies straight to the animal, spinning about its flight and trailing
	Shared.Assets.VFX.<BULLET_TRAIL>, the camera holding a three-quarter angle
	on it. Along the way:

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
local HuntShotFX = require(script.Parent.HuntShotFX)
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
	Wave: BasePart,
	Spirals: {Trail},
	Time: number,
	SpeedFeel: number, -- 0 to 1, how much speed feel this shot gets at its peak
}

local LAUNCH_TIME = HuntConfig.LAUNCH_TIME
local TRAIL_TIME = HuntConfig.LAUNCH_TRAIL_TIME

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
		local ribbon = trail:FindFirstChildOfClass("Trail")
		if ribbon then
			ribbon.FaceCamera = true
			ribbon.Lifetime = LAUNCH_TIME
			ribbon.MinLength = .03
			ribbon.MaxLength = 46
			ribbon.WidthScale = NumberSequence.new(2.35,0)
			ribbon.Color = ColorSequence.new(Color3.new(1,1,1),Color3.fromRGB(175,223,255))
		end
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
	flight.Wave.CFrame = CFrame.lookAt(position,position+flight.Direction)*CFrame.Angles(0,0,elapsed*5)
	if flight.Bullet then
		local spin = CFrame.Angles(0, 0, math.rad(HuntConfig.BULLET_SPIN) * elapsed)
		flight.Bullet:PivotTo(CFrame.lookAt(position, position + flight.Direction) * spin)
	end
	if flight.Trail then
		flight.Trail.CFrame = CFrame.lookAlong(position,flight.Direction)
	end
end

-- Everything that follows the bullet without moving it.
local function Present(flight: Flight, position: Vector3, progress: number, slowing: boolean, deltaTime: number)
	local speedFeel = flight.SpeedFeel * math.sin(math.pi * progress)
	local zoom = if slowing then HuntConfig.SLOWMO_FOV_ZOOM else 0
	HuntSpeedLines.Update(speedFeel)
	HuntFlightWind.Update(speedFeel)
	HuntCamera.SetFovTarget(HuntConfig.SPEED_FOV_WIDEN * speedFeel - zoom)
	HuntCamera.FollowBullet(position, flight.Direction, deltaTime)
	HuntAreaBanner.Enter(HuntWorld.AreaAt(flight.Line, position))
end

local function Fly(flight: Flight)
	-- Flight time the slow motion covers; it plays out over SLOWMO_TIME.
	local slowMoWindow = HuntConfig.SLOWMO_TIME * HuntConfig.SLOWMO_SCALE
	local elapsed = 0
	HuntFlightWind.Begin()
	local ribbon = flight.Trail and flight.Trail:FindFirstChildOfClass("Trail")
	local stretched = false
	if flight.Trail then HuntShotFX.Tracer(flight.Trail) end
	while elapsed < flight.Time and HuntState.Is("Playing") do
		local deltaTime = RunService.RenderStepped:Wait()
		local slowing = flight.Time - elapsed <= slowMoWindow
		if slowing and not stretched then
			stretched = true
			if ribbon then ribbon.Lifetime = TRAIL_TIME / HuntConfig.SLOWMO_SCALE end
			for _,strand in flight.Spirals do strand.Lifetime = .24 / HuntConfig.SLOWMO_SCALE end
		end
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
	local wave = HuntState.Track(HuntShotFX.Wake())
	wave.CFrame = CFrame.lookAlong(start,direction)
	local spirals = HuntShotFX.Spirals(wave,LAUNCH_TIME)
	HuntState.Track(HuntShotFX.Burst(CFrame.lookAlong(start,direction),3.2,Color3.fromRGB(255,157,37),false,LAUNCH_TIME))
	local ribbon = trail and trail:FindFirstChildOfClass("Trail")
	local side = CFrame.lookAt(start,start+direction).RightVector
	local distance = math.min(offset.Magnitude*.18,6)
	local shown=false
	local launchEnd=start+direction*distance
	local ok=HuntState.Animate("Playing",LAUNCH_TIME,function(alpha,t)
		local u=math.min(t/.77,1)
		local position=start+direction*distance*(.84*(1-(1-u)^2)+.16*alpha)
		local pose=CFrame.lookAt(position,position+direction)
		if bullet then bullet:PivotTo(pose*CFrame.Angles(0,0,t*3)) end
		if trail then trail.CFrame=CFrame.new(position) end
		wave.CFrame=pose*CFrame.Angles(0,0,t*1.3)
		-- Keep the muzzle in the left third while the bullet drifts ahead.
		local camera=Workspace.CurrentCamera
		local gap=(position-start).Magnitude
		local focus=position-direction*((1-u)*1.65+gap*.34)
		local viewport=camera.ViewportSize
		local aspect=math.max(.45,viewport.X/math.max(1,viewport.Y))
		local halfWidth=math.max(.15,math.tan(math.rad(camera.FieldOfView*.5))*aspect)
		local back=math.max(7.6-2.5*u,(gap*.66+1.2)/halfWidth)
		local eye=focus+side*back+Vector3.yAxis*.46
		camera.CFrame=CFrame.lookAt(eye,focus)
		if t>=.62 then
			if not shown then HuntDice.Show(result) shown=true end
			HuntDice.Update(t-.62)
		end
	end)
	if not ok then return false end
	for _,strand in spirals do strand.Lifetime = .24 end
	if ribbon then ribbon.Lifetime = TRAIL_TIME end
	Fly({
		Wave = wave,
		Spirals = spirals,
		Bullet = bullet,
		Trail = trail,
		Line = line,
		Start = launchEnd,
		Target = target,
		Direction = direction,
		Time = HuntConfig.GetBulletTime(offset.Magnitude),
		SpeedFeel = SpeedFeelStrength(offset.Magnitude),
	})
	if not HuntState.Is("Playing") then
		return false
	end
	wave:Destroy()
	if trail then
		for _,child in trail:GetChildren() do
			if child:IsA("Beam") then child:Destroy() end
		end
	end
	if bullet then
		bullet:Destroy()
	end
	if ribbon then
		ribbon.Enabled = false
		ribbon.Lifetime = TRAIL_TIME
	end
	return true
end

return HuntBulletController
