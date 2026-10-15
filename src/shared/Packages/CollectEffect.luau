--!strict
--[[
	CollectEffect

	A "+1 [icon]" collect animation for any HUD counter. Play(count, origin) bursts
	`count` small frames out around `origin` (a world position projected to the
	screen, a screen position, or the screen centre), each hops up with a Back ease,
	then flies along a quadratic bezier - dropping fading ghost copies of the icon as
	a trail - into Target, which pops (a UIScale) and shakes (ShakeTargets jitter
	inside it) every time one lands.

	A counter that should tick up per landing shows `value - effect:InFlightValue()`
	and refreshes on effect.Changed, which fires after the in-flight totals update.
	Every frame carries a value of 1 unless Play is given a Value to split between
	the frames of that burst.

		local effect = CollectEffect.new({
			Target = statFrame,          -- where frames fly to; gets the pop
			Icon = statFrame.Icon,       -- image the frames copy
			AmountLabel = statFrame.Text, -- optional: font/colour/stroke for the "+1"
			ShakeTargets = { statFrame.Icon, statFrame.Text }, -- optional
			Config = { FlyTime = 0.5 },  -- optional overrides of DEFAULTS below
			BurstSound = sound, LandSound = sound, -- optional Sounds
			PlaySound = function(sound) end, -- optional; default clones into SoundService
		})
		effect:Play(5, worldPosition)
		effect:Play(3, worldPosition, { Value = 1200, Text = "+400" }) -- 3 frames worth 400 each

	The shake moves ShakeTargets rather than Target, so anything else that positions
	Target (a slide-in tween, a layout) is never fought.
]]

--//Services
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local FRAME_Z_INDEX = 2 -- flying frames draw over their own trail ghosts (ZIndex 1)

local DEFAULTS = {
	Name = "CollectEffect", -- the ScreenGui's name in PlayerGui
	Text = "+1",
	DisplayOrder = 150,
	MaxFrames = 30, -- frames per Play call; bigger counts are capped here
	SpawnStagger = 0.03, -- seconds between one frame appearing and the next
	-- Every px value below is tuned for a viewport this many px tall and scaled to the real one.
	ReferenceViewportHeight = 1000,
	ScatterRadius = 200, -- px around the origin the frames scatter into
	FrameHeight = 80, -- px height of a "+1 [icon]" frame (width follows the text)
	HopHeight = 50, -- px each frame rises while scaling in
	HopTime = 0.35,
	FlyTime = 0.55,
	FlyTimeVariance = 0.15, -- +/- seconds, per frame, so they don't all land at once
	CurveBend = 160, -- px the bezier's control point is pushed sideways, so paths fan out
	FlyEasingStyle = Enum.EasingStyle.Quad,
	FlyEasingDirection = Enum.EasingDirection.In,
	EndScale = 0.6, -- frames shrink to this by the time they arrive
	TrailInterval = 0.035, -- seconds between trail ghosts
	TrailLifetime = 0.3,
	TrailScale = 0.8, -- ghost size relative to the frame's icon
	PopScale = 1.25, -- Target jumps to this scale then eases back to 1
	PopTime = 0.25,
	ShakePixels = 4, -- max px ShakeTargets jitter from their resting positions
	ShakeTime = 0.15, -- seconds of jitter per landing (re-triggers extend it)
	LandSoundMinInterval = 0.05, -- seconds between Land sounds so many landings don't pile into noise
}

export type Options = {
	Target: GuiObject,
	Icon: ImageLabel,
	AmountLabel: TextLabel?,
	ShakeTargets: { GuiObject }?,
	Config: { [string]: any }?,
	BurstSound: Sound?,
	LandSound: Sound?,
	PlaySound: ((Sound) -> ())?,
}

export type PlayOptions = {
	Value: number?, -- total the burst's frames carry, split evenly (default 1 per frame)
	Text: string?, -- overrides Config.Text for this burst
	BurstSound: boolean?, -- false skips the burst sound for this burst
}

type Particle = {
	value: number,
	frame: Frame,
	scale: UIScale,
	icon: ImageLabel,
	spawnAt: number,
	start: Vector2,
	hopEnd: number,
	flyEnd: number,
	bend: number,
	hopHeight: number,
	lastTrail: number,
}

local CollectEffect = {}
CollectEffect.__index = CollectEffect
CollectEffect.Defaults = DEFAULTS

local random = Random.new()

local function Bezier(p0: Vector2, p1: Vector2, p2: Vector2, alpha: number): Vector2
	local inverse = 1 - alpha
	return p0 * (inverse * inverse) + p1 * (2 * inverse * alpha) + p2 * (alpha * alpha)
end

local function DefaultPlaySound(sound: Sound)
	local clone = sound:Clone()
	clone.Parent = SoundService
	clone:Play()
	clone.Ended:Once(function()
		clone:Destroy()
	end)
end

function CollectEffect.new(options: Options)
	local config = table.clone(DEFAULTS)
	for key, value in options.Config or {} do
		config[key] = value
	end

	local target = options.Target
	local targetScale = target:FindFirstChildOfClass("UIScale")
	if not targetScale then
		targetScale = Instance.new("UIScale")
		targetScale.Parent = target
	end

	-- Own ScreenGui so the frames draw over the whole HUD and, with IgnoreGuiInset,
	-- viewport coordinates (WorldToViewportPoint) line up with absolute gui pixels.
	local gui = Instance.new("ScreenGui")
	gui.Name = config.Name
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = config.DisplayOrder
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	local changed = Instance.new("BindableEvent")
	local landed = Instance.new("BindableEvent")

	local shakeTargets = options.ShakeTargets or {}
	local basePositions = {}
	for index, object in shakeTargets do
		basePositions[index] = object.Position
	end

	local self = setmetatable({
		Changed = changed.Event,
		Landed = landed.Event,
		_config = config,
		_target = target,
		_targetScale = targetScale,
		_icon = options.Icon,
		_amountLabel = options.AmountLabel,
		_shakeTargets = shakeTargets,
		_basePositions = basePositions,
		_burstSound = options.BurstSound,
		_landSound = options.LandSound,
		_playSound = options.PlaySound or DefaultPlaySound,
		_gui = gui,
		_changed = changed,
		_landed = landed,
		_particles = {} :: { Particle },
		_inFlight = 0,
		_inFlightValue = 0,
		_shakeUntil = 0,
		_shaking = false,
		_popTween = nil :: Tween?,
		_lastLandSound = 0,
		_stepConnection = nil :: RBXScriptConnection?,
	}, CollectEffect)
	return self
end

function CollectEffect:_PlaySound(sound: Sound?)
	if sound then
		self._playSound(sound)
	end
end

-- Config px are tuned for ReferenceViewportHeight; this converts them to real px so
-- the effect is the same share of the screen on a phone as on desktop.
function CollectEffect:_PixelScale(): number
	local height = self._gui.AbsoluteSize.Y
	if height <= 0 then
		return 1
	end
	return height / self._config.ReferenceViewportHeight
end

function CollectEffect:_ToGuiPosition(absolute: Vector2): UDim2
	local origin = self._gui.AbsolutePosition
	return UDim2.fromOffset(absolute.X - origin.X, absolute.Y - origin.Y)
end

function CollectEffect:_TargetPosition(): Vector2
	return self._target.AbsolutePosition + self._target.AbsoluteSize / 2
end

function CollectEffect:_OriginFor(origin: (Vector3 | Vector2)?): Vector2
	local camera = workspace.CurrentCamera
	local viewport = if camera then camera.ViewportSize else Vector2.new(1, 1)
	if typeof(origin) == "Vector2" then
		return origin
	elseif typeof(origin) == "Vector3" and camera then
		local point, onScreen = camera:WorldToViewportPoint(origin)
		if onScreen then
			return Vector2.new(point.X, point.Y)
		end
	end
	return viewport / 2
end

function CollectEffect:_BuildFrame(pixelScale: number, label: string): (Frame, UIScale, ImageLabel)
	local config = self._config
	local height = config.FrameHeight * pixelScale

	local frame = Instance.new("Frame")
	frame.Name = "Collect"
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.AutomaticSize = Enum.AutomaticSize.X
	frame.Size = UDim2.fromOffset(0, height)
	frame.BackgroundTransparency = 1
	frame.BorderSizePixel = 0
	frame.ZIndex = FRAME_Z_INDEX
	frame.Visible = false

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, math.floor(height * 0.1))
	layout.Parent = frame

	local text = Instance.new("TextLabel")
	text.Name = "Amount"
	text.LayoutOrder = 1
	text.AutomaticSize = Enum.AutomaticSize.X
	text.Size = UDim2.fromOffset(0, height)
	text.BackgroundTransparency = 1
	text.TextSize = height * 0.7
	text.Text = label
	text.ZIndex = FRAME_Z_INDEX
	local styleLabel = self._amountLabel
	if styleLabel then
		text.FontFace = styleLabel.FontFace
		text.TextColor3 = styleLabel.TextColor3
		local stroke = styleLabel:FindFirstChildOfClass("UIStroke")
		if stroke then
			stroke:Clone().Parent = text
		end
	else
		text.Font = Enum.Font.GothamBold
		text.TextColor3 = Color3.new(1, 1, 1)
	end
	text.Parent = frame

	local source = self._icon
	local icon = Instance.new("ImageLabel")
	icon.Name = "Icon"
	icon.LayoutOrder = 2
	icon.Size = UDim2.fromOffset(height, height)
	icon.BackgroundTransparency = 1
	icon.Image = source.Image
	icon.ImageColor3 = source.ImageColor3
	icon.Rotation = source.Rotation
	icon.ScaleType = Enum.ScaleType.Fit
	icon.ZIndex = FRAME_Z_INDEX
	icon.Parent = frame

	local uiScale = Instance.new("UIScale")
	uiScale.Scale = 0
	uiScale.Parent = frame

	frame.Parent = self._gui
	return frame, uiScale, icon
end

-- A fading, shrinking copy of the icon left where the frame currently is.
function CollectEffect:_DropTrailGhost(particle: Particle)
	local config = self._config
	local icon = particle.icon
	local size = icon.AbsoluteSize * config.TrailScale
	local ghost = Instance.new("ImageLabel")
	ghost.Name = "Trail"
	ghost.AnchorPoint = Vector2.new(0.5, 0.5)
	ghost.Position = self:_ToGuiPosition(icon.AbsolutePosition + icon.AbsoluteSize / 2)
	ghost.Size = UDim2.fromOffset(size.X, size.Y)
	ghost.BackgroundTransparency = 1
	ghost.Image = icon.Image
	ghost.ImageColor3 = icon.ImageColor3
	ghost.Rotation = icon.Rotation
	ghost.ScaleType = Enum.ScaleType.Fit
	ghost.ZIndex = FRAME_Z_INDEX - 1
	ghost.Parent = self._gui

	local lifetime = config.TrailLifetime
	TweenService:Create(ghost, TweenInfo.new(lifetime, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		ImageTransparency = 1,
		Size = UDim2.fromOffset(0, 0),
	}):Play()
	Debris:AddItem(ghost, lifetime + 0.05)
end

function CollectEffect:_PopAndShake()
	local config = self._config
	if self._popTween then
		self._popTween:Cancel()
	end
	self._targetScale.Scale = config.PopScale
	local tween = TweenService:Create(
		self._targetScale,
		TweenInfo.new(config.PopTime, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		{ Scale = 1 }
	)
	self._popTween = tween
	tween:Play()

	self._shakeUntil = os.clock() + config.ShakeTime
end

function CollectEffect:_StepShake(now: number)
	if now < self._shakeUntil then
		self._shaking = true
		local pixels = self._config.ShakePixels * self:_PixelScale()
		local offset = UDim2.fromOffset(random:NextNumber(-pixels, pixels), random:NextNumber(-pixels, pixels))
		for index, object in self._shakeTargets do
			object.Position = self._basePositions[index] + offset
		end
	elseif self._shaking then
		self._shaking = false
		for index, object in self._shakeTargets do
			object.Position = self._basePositions[index]
		end
	end
end

function CollectEffect:_Land(particle: Particle)
	particle.frame:Destroy()
	self._inFlight = math.max(self._inFlight - 1, 0)
	self._inFlightValue = math.max(self._inFlightValue - particle.value, 0)
	self._changed:Fire()
	self._landed:Fire()
	self:_PopAndShake()

	local now = os.clock()
	if now - self._lastLandSound >= self._config.LandSoundMinInterval then
		self._lastLandSound = now
		self:_PlaySound(self._landSound)
	end
end

function CollectEffect:_StepParticle(particle: Particle, now: number): boolean
	local config = self._config
	if now < particle.spawnAt then
		return true
	end
	local frame = particle.frame
	frame.Visible = true

	if now < particle.hopEnd then
		local alpha = (now - particle.spawnAt) / config.HopTime
		particle.scale.Scale = TweenService:GetValue(alpha, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
		local rise = -particle.hopHeight * math.sin(math.pi * alpha)
		frame.Position = self:_ToGuiPosition(particle.start + Vector2.new(0, rise))
		return true
	end

	local flyTime = particle.flyEnd - particle.hopEnd
	local alpha = math.clamp((now - particle.hopEnd) / flyTime, 0, 1)
	local eased = TweenService:GetValue(alpha, config.FlyEasingStyle, config.FlyEasingDirection)

	-- control point: the midpoint pushed sideways, so each frame takes its own arc
	local target = self:_TargetPosition()
	local delta = target - particle.start
	local perpendicular = if delta.Magnitude > 0 then Vector2.new(-delta.Y, delta.X).Unit else Vector2.new(0, -1)
	local control = (particle.start + target) / 2 + perpendicular * particle.bend

	frame.Position = self:_ToGuiPosition(Bezier(particle.start, control, target, eased))
	particle.scale.Scale = 1 + (config.EndScale - 1) * eased

	if now - particle.lastTrail >= config.TrailInterval then
		particle.lastTrail = now
		self:_DropTrailGhost(particle)
	end

	if alpha >= 1 then
		self:_Land(particle)
		return false
	end
	return true
end

function CollectEffect:_Step()
	local now = os.clock()
	local particles = self._particles
	for index = #particles, 1, -1 do
		if not self:_StepParticle(particles[index], now) then
			table.remove(particles, index)
		end
	end
	self:_StepShake(now)

	if #particles == 0 and now >= self._shakeUntil and not self._shaking and self._stepConnection then
		self._stepConnection:Disconnect()
		self._stepConnection = nil
	end
end

-- How many frames are still on their way to Target.
function CollectEffect:InFlight(): number
	return self._inFlight
end

-- The total value the frames still on their way are carrying.
function CollectEffect:InFlightValue(): number
	return self._inFlightValue
end

-- Burst `count` frames out around `origin` and fly them into Target. origin is a
-- world position (projected to the screen), a screen position, or nil for the
-- screen centre. Fires Changed once the in-flight totals include them.
function CollectEffect:Play(count: number, origin: (Vector3 | Vector2)?, options: PlayOptions?)
	local config = self._config
	local frames = math.min(math.floor(count), config.MaxFrames)
	if frames <= 0 then
		return
	end

	local total = if options and options.Value then options.Value else frames
	local share = total / frames
	local label = if options and options.Text then options.Text else config.Text

	local start = self:_OriginFor(origin)
	local now = os.clock()
	local pixelScale = self:_PixelScale()
	for index = 1, frames do
		local frame, uiScale, icon = self:_BuildFrame(pixelScale, label)
		local angle = random:NextNumber(0, math.pi * 2)
		local radius = math.sqrt(random:NextNumber(0, 1)) * config.ScatterRadius * pixelScale -- sqrt: even fill, not centre-heavy
		local spawnAt = now + (index - 1) * config.SpawnStagger
		local hopEnd = spawnAt + config.HopTime
		local variance = config.FlyTimeVariance
		local flyTime = math.max(config.FlyTime + random:NextNumber(-variance, variance), 0.05)

		table.insert(self._particles, {
			-- the last frame takes the remainder, so the shares always sum to exactly `total`
			value = if index == frames then total - share * (frames - 1) else share,
			frame = frame,
			scale = uiScale,
			icon = icon,
			spawnAt = spawnAt,
			start = start + Vector2.new(math.cos(angle), math.sin(angle)) * radius,
			hopEnd = hopEnd,
			flyEnd = hopEnd + flyTime,
			bend = random:NextNumber(-1, 1) * config.CurveBend * pixelScale,
			hopHeight = config.HopHeight * pixelScale,
			lastTrail = hopEnd,
		})
	end

	self._inFlight += frames
	self._inFlightValue += total
	self._changed:Fire()
	if not (options and options.BurstSound == false) then
		self:_PlaySound(self._burstSound)
	end
	if not self._stepConnection then
		self._stepConnection = RunService.RenderStepped:Connect(function()
			self:_Step()
		end)
	end
end

function CollectEffect:Destroy()
	if self._stepConnection then
		self._stepConnection:Disconnect()
		self._stepConnection = nil
	end
	for index, object in self._shakeTargets do
		object.Position = self._basePositions[index]
	end
	self._gui:Destroy()
	self._changed:Destroy()
	self._landed:Destroy()
end

return CollectEffect
