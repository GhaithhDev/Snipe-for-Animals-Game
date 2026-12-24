--[[
	RevealTint

	Colors a model through one Highlight shared by every effect that tints it.
	Roblox draws only one Highlight per model, the one added last, even while
	that one is disabled, so effects with a Highlight each hide one another.

	The effects are layers, mixed into the one Highlight every time either
	changes:
	  glow   a color the caller sets and clears (the charging silhouette, the
	         gun's gold glow)
	  flash  a color that fades out on its own (the reveal, the landing),
	         drawn over the glow, which shows again as the flash fades
	With neither, the Highlight is disabled.
]]

local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local HIGHLIGHT_NAME = "Tint"

type State = {
	Highlight: Highlight,
	GlowColor: Color3?,
	GlowOpacity: number,
	FlashColor: Color3,
	FlashOpacity: number,
	FlashStart: number,
	-- 0 once the flash has faded.
	FlashDuration: number,
}

local Tint = {}

local states: { [Model]: State } = {}
local fading: { [Model]: true } = {}
local connection: RBXScriptConnection? = nil

local function stateOf(model: Model): State
	local state = states[model]
	if not state then
		state = {
			Highlight = nil :: any,
			GlowColor = nil,
			GlowOpacity = 0,
			FlashColor = Color3.new(1, 1, 1),
			FlashOpacity = 0,
			FlashStart = 0,
			FlashDuration = 0,
		}
		states[model] = state
		model.Destroying:Once(function()
			states[model] = nil
			fading[model] = nil
		end)
	end
	if not state.Highlight or state.Highlight.Parent ~= model then
		local highlight = Instance.new("Highlight")
		highlight.Name = HIGHLIGHT_NAME
		highlight.OutlineTransparency = 1
		highlight.DepthMode = Enum.HighlightDepthMode.Occluded
		highlight.Enabled = false
		highlight.Parent = model
		state.Highlight = highlight
	end
	return state
end

-- Mixes the layers into the Highlight. Returns whether the flash is still
-- fading.
local function render(state: State, now: number): boolean
	local flash = 0
	if state.FlashDuration > 0 then
		local alpha = (now - state.FlashStart) / state.FlashDuration
		if alpha < 1 then
			local faded = TweenService:GetValue(alpha, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
			flash = state.FlashOpacity * (1 - faded)
		else
			state.FlashDuration = 0
		end
	end
	local glow = if state.GlowColor then state.GlowOpacity else 0
	-- The flash over the glow.
	local opacity = flash + glow * (1 - flash)

	local highlight = state.Highlight
	if opacity <= 0.001 then
		highlight.Enabled = false
	else
		highlight.FillColor = if state.GlowColor
			then state.GlowColor:Lerp(state.FlashColor, flash / opacity)
			else state.FlashColor
		highlight.FillTransparency = 1 - opacity
		highlight.Enabled = true
	end
	return state.FlashDuration > 0
end

local function step()
	local now = os.clock()
	for model in fading do
		local state = states[model]
		if not state or not model.Parent or not render(state, now) then
			fading[model] = nil
		end
	end
	if next(fading) == nil and connection then
		connection:Disconnect()
		connection = nil
	end
end

-- Sets the glow layer to `color` at `transparency`, or clears it (no color).
function Tint.SetGlow(model: Model, color: Color3?, transparency: number?)
	if not color then
		local state = states[model]
		if state and state.GlowColor then
			state.GlowColor = nil
			render(state, os.clock())
		end
		return
	end
	if not model.Parent then
		return
	end
	local state = stateOf(model)
	state.GlowColor = color
	state.GlowOpacity = 1 - (transparency or 0)
	render(state, os.clock())
end

-- Flashes `color` over the model, starting at `transparency` (0 by default)
-- and fading out over `duration`.
function Tint.Flash(model: Model, color: Color3, duration: number, transparency: number?)
	if not model.Parent then
		return
	end
	local state = stateOf(model)
	state.FlashColor = color
	state.FlashOpacity = 1 - (transparency or 0)
	state.FlashStart = os.clock()
	state.FlashDuration = math.max(duration, 0.01)
	render(state, state.FlashStart)

	fading[model] = true
	if not connection then
		connection = RunService.Heartbeat:Connect(step)
	end
end

return Tint
