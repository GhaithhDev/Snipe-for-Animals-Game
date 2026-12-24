--!strict
--[[
	TrainingProgressPanel

	While training (and no minigame is open) the player sees their Range,
	which kicks each time it goes up. Once it's GOAL_FROM of the way to the
	next area, that area's name and a bar filling towards its
	HuntConfig.AREA_RANGE show too, until it unlocks. The training Leave
	button shows and hides with the panel. Text, colours and sizing:
	TrainingConfig.PROGRESS.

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
	local track = panel:WaitForChild("Track") :: Frame
	local ratio = track:WaitForChild("Ratio") :: TextLabel
	local cutoff = track:WaitForChild("Remaining"):WaitForChild("Cutoff") :: UIGradient
	local scale = panel:WaitForChild("Scale") :: UIScale
	local screen = panel:FindFirstAncestorWhichIsA("ScreenGui") :: ScreenGui

	local function resize()
		local size = screen.AbsoluteSize
		scale.Scale = math.min(size.X * config.SCREEN_WIDTH / config.DESIGN_SIZE.X, size.Y * config.SCREEN_HEIGHT / config.DESIGN_SIZE.Y)
	end

	-- Keep the resting width in the list so the icon and title stay still during a kick.
	local slot = header:Clone()
	slot.Name = "ValueSlot"
	slot.LayoutOrder = 2
	slot:ClearAllChildren()
	slot.TextTransparency = 1
	slot.TextStrokeTransparency = 1
	slot.ClipsDescendants = false
	slot.Parent = header.Parent

	local value = header:Clone()
	value.Name = "Value"
	value.AutomaticSize = Enum.AutomaticSize.None
	value.Size = UDim2.fromScale(1, 1)
	value.AnchorPoint = Vector2.new(0.5, 0.5)
	local center = UDim2.fromScale(0.5, 0.5)
	value.Position = center
	value.TextColor3 = Color3.fromHex(config.AMOUNT_COLOR)
	value.Parent = slot
	local pop = Instance.new("UIScale")
	pop.Parent = value

	local motion: RBXScriptConnection? = nil
	local direction = 1
	local function resetMotion()
		if motion then
			motion:Disconnect()
			motion = nil
		end
		value.Position = center
		value.Rotation = 0
		pop.Scale = 1
	end

	local function kick()
		resetMotion()
		direction = -direction
		local elapsed = 0
		motion = game:GetService("RunService").PreRender:Connect(function(dt)
			elapsed += dt
			local t = elapsed / 0.26
			if t >= 1 then
				resetMotion()
				return
			end
			local decay = (1 - t)^2
			local shake = direction * math.sin(5 * math.pi * t) * decay
			value.Position = center + UDim2.fromOffset(4 * shake, -6 * math.sin(3 * math.pi * t) * decay)
			value.Rotation = 5 * shake
			pop.Scale = 1 + 0.19 * math.sin(2 * math.pi * t) * decay
		end)
	end

	local previous = range.Value
	local wasVisible = false
	local function refresh()
		local visible = onTraining.Value and not MiniGamesController.IsOpen()
		local current = math.max(0, range.Value)
		local increased = wasVisible and current > previous
		previous = current
		wasVisible = visible
		leaveButton.Visible = visible
		panel.Visible = visible
		if not visible then
			resetMotion()
			return
		end
		local amount = NumberFormat.Format(current)
		local titleSize = math.min(config.HEADER_MAX_TEXT_SIZE, math.floor(config.HEADER_TEXT_WIDTH / (config.HEADER_FIXED_CHARS + #amount * config.AMOUNT_TEXT_SCALE)))
		header.TextSize = titleSize
		header.Text = string.gsub(config.RANGE_TEXT, "%s+$", "")
		slot.TextSize = math.round(titleSize * config.AMOUNT_TEXT_SCALE)
		slot.Text = amount
		value.TextSize = slot.TextSize
		value.Text = amount
		if increased then
			kick()
		end
		local area, goal = NextArea(current)
		local showGoal = area ~= nil and current / goal >= config.GOAL_FROM
		destination.Visible = showGoal
		track.Visible = showGoal
		if area and showGoal then
			destination.Text = config.NEXT_TEXT .. Colored(string.upper(AreasConfig.DisplayName(area)), config.AREA_COLOR)
			ratio.Text = `{amount} / {NumberFormat.Format(goal)}`
			cutoff.Offset = Vector2.new(current / goal - 0.5, 0)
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
