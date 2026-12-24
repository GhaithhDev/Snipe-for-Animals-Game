--[[
	RevealEffects

	The gun reveal's camera shake and push, sounds and spark burst
	(WeaponRevealController), cut down from Kill Zombies' JuiceDirector. The
	shake and push ride on top of ScriptedCamera's view: they're added each
	frame after it, never fed back into it. Reset stops both.
]]

local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local SoundController = require(script.Parent.Parent.Sound.SoundController)

local RevealEffects = {}

------------------------------------------------------------------------
-- Screen shake
------------------------------------------------------------------------

-- Shake is "trauma" from 0 to 1: every request adds to it, it drains over
-- time, and the camera moves by trauma squared, so small shakes stay subtle
-- and stacked ones are capped instead of multiplying.
local MAX_TRAUMA = 1
local TRAUMA_DECAY = 2.5 -- per second
local MAX_SHAKE_ANGLE = math.rad(2.5)
local SHAKE_FREQUENCY = 22

local trauma = 0
local cameraBound = false

-- The camera push (Push): studs forward, and when it eases in, holds and
-- eases out.
local push = { Studs = 0, Start = 0, In = 0, Hold = 0, Out = 0 }

local function pushAmount(now: number): number
	local elapsed = now - push.Start
	if push.Studs == 0 or elapsed < 0 then
		return 0
	end
	if elapsed < push.In then
		return push.Studs * TweenService:GetValue(elapsed / push.In, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	end
	elapsed -= push.In + push.Hold
	if elapsed <= 0 then
		return push.Studs
	end
	if elapsed >= push.Out then
		push.Studs = 0
		return 0
	end
	return push.Studs * (1 - TweenService:GetValue(elapsed / push.Out, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut))
end

local function updateCamera(dt: number)
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local forward = pushAmount(os.clock())
	if forward ~= 0 then
		camera.CFrame += camera.CFrame.LookVector * forward
	end

	if trauma <= 0 then
		return
	end
	trauma = math.max(0, trauma - TRAUMA_DECAY * dt)
	local strength = trauma * trauma * MAX_SHAKE_ANGLE
	local t = os.clock() * SHAKE_FREQUENCY
	camera.CFrame *= CFrame.Angles(
		strength * math.noise(t, 1.3),
		strength * math.noise(t, 7.1),
		strength * 0.5 * math.noise(t, 13.7)
	)
end

local function bindCamera()
	if not cameraBound then
		cameraBound = true
		-- Right after the camera scripts, so the offset rides on top of this
		-- frame's camera instead of feeding into the next one.
		RunService:BindToRenderStep("GunRevealShake", Enum.RenderPriority.Camera.Value + 1, updateCamera)
	end
end

function RevealEffects.Shake(amount: number)
	bindCamera()
	trauma = math.min(MAX_TRAUMA, trauma + amount)
end

-- Moves the camera `studs` along where it looks, easing in over inTime,
-- holding for holdTime, then easing back over outTime. A newer push replaces
-- one still running.
function RevealEffects.Push(studs: number, inTime: number, holdTime: number, outTime: number)
	bindCamera()
	push.Studs = studs
	push.Start = os.clock()
	push.In = math.max(inTime, 0.001)
	push.Hold = holdTime
	push.Out = math.max(outTime, 0.001)
end

-- Stops the shake and the push at once.
function RevealEffects.Reset()
	RunService:UnbindFromRenderStep("GunRevealShake")
	cameraBound = false
	trauma = 0
	push.Studs = 0
end

-- Plays a SoundService.SFX sound, `speed` times its own pitch.
function RevealEffects.PlaySound(name: string, speed: number?)
	local sound = SoundController.PlayLocalSound(name)
	if sound and speed then
		sound.PlaybackSpeed *= speed
	end
end

-- `count` sparks of `color` flying out from `position`.
function RevealEffects.Burst(position: Vector3, color: Color3, count: number)
	local anchor = Instance.new("Attachment")
	anchor.WorldPosition = position
	anchor.Parent = Workspace.Terrain

	local emitter = Instance.new("ParticleEmitter")
	emitter.Color = ColorSequence.new(color)
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.6),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Lifetime = NumberRange.new(0.35, 0.6)
	emitter.Speed = NumberRange.new(12, 22)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Drag = 4
	emitter.LightEmission = 0.3
	emitter.Enabled = false
	emitter.Parent = anchor
	emitter:Emit(count)

	task.delay(1, function()
		anchor:Destroy()
	end)
end
return RevealEffects
