--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

--//Configs
local IconRainConfig = require(ReplicatedStorage.Shared.Configs.UIEffects.IconRain)
local Tags = require(ReplicatedStorage.Shared.Configs.Tags)

--//Packages
local TagBinder = require(script.Parent.TagBinder)

-- Rains icons down behind a tagged element's contents. The container is a
-- CanvasGroup for the same reason RayBackground's is: ClipsDescendants doesn't
-- clip rotated descendants, and every icon here spins.
local IconRain = {}

local START_Y = -0.15
local END_Y = 1.15

type State = {
	container: CanvasGroup,
	images: { string },
	interval: number,
	fallTimeMin: number,
	fallTimeMax: number,
	size: number,
	sizeJitter: number,
	spin: number,
	transparency: number,
	prewarm: number,
	nextSpawnAt: number,
	shown: boolean,
}

local active: { [GuiObject]: State } = {}

local function bottomSiblingZIndex(ui: GuiObject): number
	local bottom = ui.ZIndex
	for _, child in ui:GetChildren() do
		if child:IsA("GuiObject") then
			bottom = math.min(bottom, child.ZIndex)
		end
	end
	return bottom
end

-- Visible all the way up to an enabled ScreenGui, so a closed panel doesn't keep
-- spawning icons nobody can see.
local function isShown(ui: GuiObject): boolean
	local current: Instance? = ui
	while current do
		if current:IsA("GuiObject") and not current.Visible then
			return false
		elseif current:IsA("LayerCollector") then
			return current.Enabled
		end
		current = current.Parent
	end
	return false
end

-- progress > 0 starts the icon part-way down, for the prewarm.
local function spawnIcon(state: State, progress: number)
	local fallTime = state.fallTimeMin + math.random() * (state.fallTimeMax - state.fallTimeMin)
	local remaining = fallTime * (1 - progress)
	local startY = START_Y + (END_Y - START_Y) * progress
	local scale = state.size * (1 + (math.random() * 2 - 1) * state.sizeJitter)
	local x = math.random()
	local rotation = math.random() * 360
	local spin = state.spin * (if math.random() < 0.5 then -1 else 1)

	local icon = Instance.new("ImageLabel")
	icon.Name = "Icon"
	icon.BackgroundTransparency = 1
	icon.Image = state.images[math.random(#state.images)]
	icon.ImageTransparency = state.transparency
	icon.ScaleType = Enum.ScaleType.Fit
	icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.SizeConstraint = Enum.SizeConstraint.RelativeYY
	icon.Size = UDim2.fromScale(scale, scale)
	icon.Position = UDim2.fromScale(x, startY)
	icon.Rotation = rotation
	icon.Parent = state.container

	local tween = TweenService:Create(icon, TweenInfo.new(remaining, Enum.EasingStyle.Linear), {
		Position = UDim2.fromScale(x, END_Y),
		Rotation = rotation + spin * (1 - progress),
	})
	tween.Completed:Once(function()
		icon:Destroy()
	end)
	tween:Play()
end

local function setup(ui: GuiObject)
	local function setting(key: string)
		return TagBinder.Setting(ui, "IconRain", IconRainConfig, key)
	end

	local presetName = ui:GetAttribute("IconRainPreset")
	local images = IconRainConfig.Presets[presetName]
	if not images or #images == 0 then
		warn(`IconRain: {ui:GetFullName()} has IconRainPreset={tostring(presetName)}, which isn't a preset in IconRainConfig`)
		return
	end

	local stale = ui:FindFirstChild("IconRainContainer")
	if stale then
		stale:Destroy()
	end

	local container = Instance.new("CanvasGroup")
	container.Name = "IconRainContainer"
	container.BackgroundTransparency = 1
	container.BorderSizePixel = 0
	container.Size = UDim2.fromScale(1, 1)
	container.Active = false
	container.ZIndex = bottomSiblingZIndex(ui) - 1
	TagBinder.CloneCorner(ui, container)
	container.Parent = ui

	local state: State = {
		container = container,
		images = images,
		interval = setting("Interval"),
		fallTimeMin = setting("FallTimeMin"),
		fallTimeMax = setting("FallTimeMax"),
		size = setting("Size"),
		sizeJitter = setting("SizeJitter"),
		spin = setting("Spin"),
		transparency = setting("Transparency"),
		prewarm = setting("Prewarm"),
		nextSpawnAt = os.clock(),
		shown = false,
	}
	active[ui] = state
end

local function cleanup(ui: GuiObject)
	local state = active[ui]
	active[ui] = nil
	if state then
		state.container:Destroy()
	end
end

local function step()
	local now = os.clock()
	for ui, state in active do
		local shown = isShown(ui)
		-- Panels sit closed most of the time, so the rain is topped up with icons
		-- already mid-fall each time one opens rather than starting from empty.
		if shown and not state.shown then
			for _ = 1, state.prewarm do
				spawnIcon(state, math.random())
			end
		end
		state.shown = shown

		if shown and now >= state.nextSpawnAt then
			state.nextSpawnAt = now + state.interval
			spawnIcon(state, 0)
		end
	end
end

function IconRain.Start()
	TagBinder.Bind(Tags.IconRain, setup, cleanup)
	RunService.Heartbeat:Connect(step)
end

return IconRain
