--!strict
--[[
	TrainingProgressPanel

	While training (and no minigame is open) the player sees how far their
	Range is from the next area: "RANGE: <amount>", "NEXT: <AREA>", and a
	bar filling towards that area's HuntConfig.AREA_RANGE. Past the last area
	it reads ALL AREAS UNLOCKED. The training Leave button shows and hides
	with it. Text, colours and sizing: TrainingConfig.PROGRESS.

	Reads from StarterGui.Main.TrainingProgress (all Studio-built):
	  Header.Amount        TextLabel (RichText)
	  Destination          TextLabel (RichText)
	  Track.Ratio          TextLabel
	  Track.Remaining.Cutoff  UIGradient - its Offset hides the unfilled part
	  Scale                UIScale fitted to the screen
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local AreasConfig = require(ReplicatedStorage.Shared.Configs.AreasConfig)
local HuntConfig = require(ReplicatedStorage.Shared.Configs.HuntConfig)
local TrainingConfig = require(ReplicatedStorage.Shared.Configs.TrainingConfig)

--//Packages
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)

--//Controllers
local MiniGamesController = require(script.Parent.Parent.MiniGames.MiniGamesController)
local PlayerDataClient = require(script.Parent.Parent.Data.PlayerDataClient)
local UIRef = require(script.Parent.Parent.UI.UIRef)

local TrainingProgressPanel = {}

local function Colored(text: string, color: string): string
	return `<font color="{color}">{text}</font>`
end

-- The first area `range` hasn't reached yet, nil past the last one.
local function NextArea(range: number): (string?, number)
	for _, area in AreasConfig.AreaOrder do
		local goal = HuntConfig.AREA_RANGE[area]
		if goal and range < goal then
			return area, goal
		end
	end
	return nil, 0
end

-- Yields for the panel; run in its own thread.
function TrainingProgressPanel.Bind(onTraining: BoolValue, leaveButton: GuiObject)
	local config = TrainingConfig.PROGRESS
	local range = PlayerDataClient.Await("Range") :: NumberValue
	local panel = UIRef.Await({ "Main", "TrainingProgress" }) :: Frame
	local header = panel:WaitForChild("Header"):WaitForChild("Amount") :: TextLabel
	local destination = panel:WaitForChild("Destination") :: TextLabel
	local track = panel:WaitForChild("Track")
	local ratio = track:WaitForChild("Ratio") :: TextLabel
	local cutoff = track:WaitForChild("Remaining"):WaitForChild("Cutoff") :: UIGradient
	local scale = panel:WaitForChild("Scale") :: UIScale
	local screen = panel:FindFirstAncestorWhichIsA("ScreenGui") :: ScreenGui

	local function resize()
		local size = screen.AbsoluteSize
		scale.Scale = math.min(size.X * config.SCREEN_WIDTH / config.DESIGN_SIZE.X, size.Y * config.SCREEN_HEIGHT / config.DESIGN_SIZE.Y)
	end

	local function refresh()
		local visible = onTraining.Value and not MiniGamesController.IsOpen()
		leaveButton.Visible = visible
		panel.Visible = visible
		if not visible then
			return
		end
		local current = math.max(0, range.Value)
		local amount = NumberFormat.Format(current)
		-- Long amounts shrink the header so it stays on one line.
		header.TextSize = math.min(config.HEADER_MAX_TEXT_SIZE, math.floor(config.HEADER_TEXT_WIDTH / (config.HEADER_FIXED_CHARS + #amount)))
		header.Text = config.RANGE_TEXT .. Colored(amount, config.AMOUNT_COLOR)
		local area, goal = NextArea(current)
		if area then
			destination.Text = config.NEXT_TEXT .. Colored(string.upper(AreasConfig.DisplayName(area)), config.AREA_COLOR)
			ratio.Text = `{amount} / {NumberFormat.Format(goal)}`
			cutoff.Offset = Vector2.new(current / goal - 0.5, 0)
		else
			destination.Text = Colored(config.ALL_UNLOCKED_TEXT, config.AREA_COLOR)
			ratio.Text = config.ALL_UNLOCKED_RATIO_TEXT
			cutoff.Offset = Vector2.new(config.FULL_CUTOFF, 0)
		end
	end

	screen:GetPropertyChangedSignal("AbsoluteSize"):Connect(resize)
	onTraining.Changed:Connect(refresh)
	range.Changed:Connect(refresh)
	MiniGamesController.VisibilityChanged:Connect(refresh)
	resize()
	refresh()
end

return TrainingProgressPanel
