--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

--//Configs
local WiggleConfig = require(ReplicatedStorage.Shared.Configs.UIEffects.Wiggle)
local Tags = require(ReplicatedStorage.Shared.Configs.Tags)

--//Packages
local TagBinder = require(script.Parent.TagBinder)

-- Pops tagged elements up, tilts them left/right and settles them back on a
-- timer. Scale goes through a UIScale child (created if missing) and rotation
-- through ui.Rotation, so it works on UIListLayout children too. Between pulses
-- nothing is written, and during a pulse the base is re-read whenever someone
-- else moves it, so HoverButton's scale tween composes instead of fighting.
local Wiggle = {}

type State = {
	scale: UIScale,
	baseScale: number,
	baseRotation: number,
	lastWrittenScale: number,
	lastWrittenRotation: number,
	interval: number,
	peakScale: number,
	angle: number,
	wiggles: number,
	scaleUpTime: number,
	wiggleTime: number,
	scaleDownTime: number,
	nextPulseAt: number,
	pulseStartedAt: number?,
}

local active: { [GuiObject]: State } = {}

local function ensureUIScale(ui: GuiObject): UIScale
	local uiScale = ui:FindFirstChildOfClass("UIScale")
	if not uiScale then
		uiScale = Instance.new("UIScale")
		uiScale.Parent = ui
	end
	return uiScale :: UIScale
end

local function setup(ui: GuiObject)
	local function setting(key: string)
		return TagBinder.Setting(ui, "Wiggle", WiggleConfig, key)
	end

	local scale = ensureUIScale(ui)
	local interval = setting("Interval")
	active[ui] = {
		scale = scale,
		baseScale = scale.Scale,
		baseRotation = ui.Rotation,
		lastWrittenScale = scale.Scale,
		lastWrittenRotation = ui.Rotation,
		interval = interval,
		peakScale = setting("Scale"),
		angle = setting("Angle"),
		wiggles = setting("Wiggles"),
		scaleUpTime = setting("ScaleUpTime"),
		wiggleTime = setting("WiggleTime"),
		scaleDownTime = setting("ScaleDownTime"),
		-- random offset so a row of tagged icons doesn't all jump at once
		nextPulseAt = os.clock() + math.random() * interval,
		pulseStartedAt = nil,
	}
end

local function cleanup(ui: GuiObject)
	local state = active[ui]
	active[ui] = nil
	if state and ui.Parent then
		state.scale.Scale = state.baseScale
		ui.Rotation = state.baseRotation
	end
end

-- Read back after writing: both properties are stored as float32, so caching the
-- double we wrote would never compare equal and the base would re-capture every frame.
local function write(ui: GuiObject, state: State, scale: number, rotation: number)
	state.scale.Scale = scale
	state.lastWrittenScale = state.scale.Scale
	ui.Rotation = rotation
	state.lastWrittenRotation = ui.Rotation
end

local function step()
	local now = os.clock()

	for ui, state in active do
		local startedAt = state.pulseStartedAt
		if not startedAt then
			if now < state.nextPulseAt then
				continue
			end
			-- idle frames don't write, so whatever is there now is the base
			startedAt = now
			state.pulseStartedAt = now
			state.baseScale = state.scale.Scale
			state.baseRotation = ui.Rotation
			state.lastWrittenScale = state.baseScale
			state.lastWrittenRotation = state.baseRotation
		end

		-- another controller moved it: follow the new base rather than fighting it
		if state.scale.Scale ~= state.lastWrittenScale then
			state.baseScale = state.scale.Scale
		end
		if ui.Rotation ~= state.lastWrittenRotation then
			state.baseRotation = ui.Rotation
		end

		local elapsed = now - startedAt
		local wiggleEnd = state.scaleUpTime + state.wiggleTime
		local total = wiggleEnd + state.scaleDownTime
		local pop = state.peakScale - 1

		if elapsed < state.scaleUpTime then
			local alpha = TweenService:GetValue(elapsed / state.scaleUpTime, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
			write(ui, state, state.baseScale * (1 + pop * alpha), state.baseRotation)
		elseif elapsed < wiggleEnd then
			local alpha = (elapsed - state.scaleUpTime) / state.wiggleTime
			-- negative first so it tilts left, then right, then back to centre
			local tilt = -math.sin(alpha * math.pi * 2 * state.wiggles) * state.angle
			write(ui, state, state.baseScale * state.peakScale, state.baseRotation + tilt)
		elseif elapsed < total then
			local alpha = TweenService:GetValue((elapsed - wiggleEnd) / state.scaleDownTime, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
			write(ui, state, state.baseScale * (state.peakScale - pop * alpha), state.baseRotation)
		else
			write(ui, state, state.baseScale, state.baseRotation)
			state.pulseStartedAt = nil
			-- Interval is a period, so a sequence longer than it just restarts right away
			state.nextPulseAt = math.max(startedAt + state.interval, now)
		end
	end
end

function Wiggle.Start()
	TagBinder.Bind(Tags.Wiggle, setup, cleanup)
	RunService.Heartbeat:Connect(step)
end

return Wiggle
