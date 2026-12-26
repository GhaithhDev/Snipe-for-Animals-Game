--!strict
--[[
	IntroView

	Drives the loading screen's GUI: the bar, the status line, the tips and the
	Skip button. It knows nothing about what is loading; init.client.luau tells
	it what to show.

	Reads from ReplicatedFirst.IntroScreen (ScreenGui, under CircleTransition's
	DisplayOrder, over everything else):
	  Loading.Picture                ImageLabel over the Backdrop and Title, which
	                                 show until it has downloaded
	  Loading.Progress.Status        TextLabel, what is loading
	  Loading.Progress.Tip           TextLabel
	  Loading.Progress.Bar           has a UIScale, popped at 100%
	  Loading.Progress.Bar.Fill      has a UIGradient named Color
	  Loading.Progress.Bar.Percent   TextLabel
	  Loading.SkipFrame              has a UIScale; Skip is the raised button in it
]]

--//Services
local ContentProvider = game:GetService("ContentProvider")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

--//Configs
local IntroConfig = require(script.Parent:WaitForChild("IntroConfig") :: ModuleScript) :: any

--//Modules
local ClientModules = require(script.Parent:WaitForChild("ClientModules") :: ModuleScript) :: any

local IntroView = {}

local gui: ScreenGui
local picture: ImageLabel
local status: TextLabel
local tip: TextLabel
local fill: Frame
local fillGradient: UIGradient
local percent: TextLabel
local barScale: UIScale
local skipFrame: GuiObject
local skipScale: UIScale
local skipButton: GuiButton
local skipHover: GuiObject

local stepConnection: RBXScriptConnection? = nil
local open = false
local target = 0 -- where the bar is heading, 0 to 1
local displayed = 0 -- where it is drawn
local elapsed = 0
local onSkip: (() -> ())? = nil

-- Walks down from `parent`, waiting for each name; errors past GUI_TIMEOUT.
local function Reach(parent: Instance, path: { string }): any
	local node = parent
	for _, name in path do
		local child = node:WaitForChild(name, IntroConfig.GUI_TIMEOUT)
		if not child then
			error(`{node:GetFullName()}.{name} is missing`)
		end
		node = child
	end
	return node
end

local function FindParts()
	gui = Reach(ReplicatedFirst, { "IntroScreen" })
	picture = Reach(gui, { "Loading", "Picture" })
	local progress = Reach(gui, { "Loading", "Progress" })
	status = Reach(progress, { "Status" })
	tip = Reach(progress, { "Tip" })
	fill = Reach(progress, { "Bar", "Fill" })
	fillGradient = Reach(fill, { "Color" })
	percent = Reach(progress, { "Bar", "Percent" })
	barScale = Reach(progress, { "Bar", "UIScale" })
	skipFrame = Reach(gui, { "Loading", "SkipFrame" })
	skipScale = Reach(skipFrame, { "UIScale" })
	skipButton = Reach(skipFrame, { "Skip" })
	skipHover = Reach(skipButton, { "Hovered", "Frame" })
end

-- A band of light on a flat base, scrolled across the fill in Step.
local function ShineSequence(): ColorSequence
	local base, bright = IntroConfig.BAR.ShineBase, IntroConfig.BAR.ShineBright
	local half = IntroConfig.BAR.ShineWidth / 2
	return ColorSequence.new({
		ColorSequenceKeypoint.new(0, base),
		ColorSequenceKeypoint.new(0.5 - half, base),
		ColorSequenceKeypoint.new(0.5, bright),
		ColorSequenceKeypoint.new(0.5 + half, base),
		ColorSequenceKeypoint.new(1, base),
	})
end

local function Reset()
	Reach(skipButton, { "Main", "TextLabel" }).Text = IntroConfig.TEXT.Skip
	fill.Size = UDim2.fromScale(0, 1)
	fillGradient.Rotation = IntroConfig.BAR.ShineRotation
	fillGradient.Color = ShineSequence()
	picture.ImageTransparency = IntroConfig.PICTURE.WaitingTransparency
	percent.Text = "0%"
	status.Text = ""
	tip.Text = ""
	skipFrame.Visible = false
end

local function Step(dt: number)
	elapsed += dt
	displayed += (target - displayed) * (1 - math.exp(-IntroConfig.BAR.Speed * dt))
	fill.Size = UDim2.fromScale(displayed, 1)
	percent.Text = `{math.floor(displayed * 100 + 0.5)}%`

	-- Off the fill on one side, to off it on the other.
	local sweep = (elapsed % IntroConfig.BAR.ShineSeconds) / IntroConfig.BAR.ShineSeconds
	fillGradient.Offset = Vector2.new(sweep * 2 - 1, 0)
end

-- Fades the picture in once it's ready to draw, which IsLoaded says and
-- PreloadAsync, done at the download, doesn't. One that fails to load stays
-- hidden, and the Backdrop and Title carry the screen.
local function ShowPicture()
	task.spawn(pcall, ContentProvider.PreloadAsync, ContentProvider, { picture })
	while open and not picture.IsLoaded do
		task.wait()
	end
	if open then
		local info = TweenInfo.new(IntroConfig.PICTURE.FadeTime, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		TweenService:Create(picture, info, { ImageTransparency = 0 }):Play()
	end
end

local function FadeTip(transparency: number)
	local info = TweenInfo.new(IntroConfig.TIPS.FadeTime, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(tip, info, { TextTransparency = transparency }):Play()
	local stroke = tip:FindFirstChildOfClass("UIStroke")
	if stroke then
		TweenService:Create(stroke, info, { Transparency = transparency }):Play()
	end
end

local function RunTips()
	local lines = IntroConfig.TIPS.Lines
	if #lines == 0 then
		return
	end
	local index = math.random(#lines)
	while open do
		tip.Text = lines[index]
		FadeTip(0)
		task.wait(IntroConfig.TIPS.Seconds)
		if not open then
			return
		end
		FadeTip(1)
		task.wait(IntroConfig.TIPS.FadeTime)
		index = index % #lines + 1
	end
end

local function ConnectSkip()
	skipButton.MouseEnter:Connect(function()
		skipHover.Visible = true
		IntroView.PlaySound(IntroConfig.SOUNDS.SkipHover)
	end)
	skipButton.MouseLeave:Connect(function()
		skipHover.Visible = false
	end)
	skipButton.Activated:Connect(IntroView.TriggerSkip)
end

-- Through the game's SoundController once it's up, so the player's SFX setting
-- applies.
function IntroView.PlaySound(name: string)
	local soundController = ClientModules.Controller({ "Sound", "SoundController" })
	if soundController then
		soundController.PlayLocalSound(name)
		return
	end
	local folder = SoundService:FindFirstChild("SFX")
	local sound = folder and folder:FindFirstChild(name)
	if sound and sound:IsA("Sound") then
		SoundService:PlayLocalSound(sound)
	end
end

-- Puts the screen up. skipped is called once, when the player presses Skip.
function IntroView.Show(playerGui: PlayerGui, skipped: () -> ())
	FindParts()
	Reset()
	onSkip = skipped
	ConnectSkip()
	open = true
	gui.Parent = playerGui
	stepConnection = RunService.Heartbeat:Connect(Step)
	task.spawn(ShowPicture)
	task.spawn(RunTips)
end

-- Real progress, 0 to 1. The bar never goes backwards.
function IntroView.SetProgress(fraction: number)
	target = math.max(target, math.clamp(fraction, 0, 1))
end

function IntroView.SetStatus(text: string)
	if status.Text ~= text then
		status.Text = text
	end
end

function IntroView.ShowSkip()
	if skipFrame.Visible then
		return
	end
	skipFrame.Visible = true
	skipScale.Scale = 0
	local info = TweenInfo.new(IntroConfig.SKIP.PopTime, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	TweenService:Create(skipScale, info, { Scale = 1 }):Play()
end

function IntroView.HideSkip()
	onSkip = nil
	skipFrame.Visible = false
end

function IntroView.TriggerSkip()
	local callback = onSkip
	if not callback or not skipFrame.Visible then
		return
	end
	IntroView.PlaySound(IntroConfig.SOUNDS.Skip)
	IntroView.HideSkip()
	callback()
end

-- Waits until the bar has visibly reached the end, or SettleTimeout.
function IntroView.SettleBar()
	target = 1
	local deadline = os.clock() + IntroConfig.BAR.SettleTimeout
	while displayed < IntroConfig.BAR.SettledAt and os.clock() < deadline do
		RunService.Heartbeat:Wait()
	end
	displayed = 1
end

-- The bar swells and springs back.
function IntroView.PopBar()
	local finale = IntroConfig.FINALE
	local grow = TweenService:Create(
		barScale,
		TweenInfo.new(finale.PopTime, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Scale = finale.PopScale }
	)
	grow.Completed:Once(function()
		TweenService:Create(
			barScale,
			TweenInfo.new(finale.SettleTime, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
			{ Scale = 1 }
		):Play()
	end)
	grow:Play()
end

-- Safe to call at any point, even if Show never finished.
function IntroView.Destroy()
	open = false
	onSkip = nil
	if stepConnection then
		stepConnection:Disconnect()
		stepConnection = nil
	end
	if gui then
		gui:Destroy()
	end
end

return IntroView
