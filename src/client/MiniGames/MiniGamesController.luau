--[[
	MiniGamesController

	The Mini Games button (HUD.MiniGames) and the panels it leads to, all built
	in Studio:

	  HUD.MiniGames           - shown only while PlayerData.OnTraining is true
	  Main.Frames.MiniGames   - the three cards; opened and closed by
	                            PopupController through the frame's own
	                            ToggleButton / CloseButton ObjectValues
	  Main.Frames.FlappyBird  - the game (FlappyBirdGame); its card's Play button
	                            and the GameOver card's Back button move between
	                            the two panels here

	Stepping off the training dummy closes whichever panel is open. While
	either panel is up, the training behind it is muted (the
	TrainingConfig.SOUND_GROUP SoundGroup) and its overlays are hidden; other
	training UI asks IsOpen / listens to VisibilityChanged to step aside.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

--//Configs
local TrainingConfig = require(ReplicatedStorage.Shared.Configs.TrainingConfig)

--//Packages
local Signal = require(ReplicatedStorage.Shared.Packages.Signal)

--//Controllers
local PlayerDataClient = require(script.Parent.Parent.Data.PlayerDataClient)
local PopupController = require(script.Parent.Parent.UI.PopupController)
local SoundController = require(script.Parent.Parent.Sound.SoundController)
local UIRef = require(script.Parent.Parent.UI.UIRef)
local ObjectiveIndicatorController = require(script.Parent.Parent.UI.ObjectiveIndicatorController)
local RangeIncreaseOverHeadController = require(script.Parent.Parent.UI.RangeIncreaseOverHeadController)
local RangeCollect = require(script.Parent.Parent.UIEffects.RangeCollect)

local MiniGamesController = {}

local menu: Frame
local flappy: Frame
local button: GuiButton? = nil
local onTraining = false

local changed = Signal.new()
-- Fires (open: boolean) whenever the menu or the game shows or hides.
MiniGamesController.VisibilityChanged = changed

-- Muting the training sounds and hiding the gameplay overlays is keyed by
-- this, so it can't clash with anything else muting or hiding them.
local MUTE_KEY = "MiniGames"

-- True while the minigame menu or a game is on screen.
function MiniGamesController.IsOpen(): boolean
	return (menu ~= nil and menu.Visible) or (flappy ~= nil and flappy.Visible)
end

-- While a minigame is up the training behind it goes quiet and its
-- overlays (objective arrow, Range popups and collect bursts) stay down.
local function refreshVisibility()
	local open = MiniGamesController.IsOpen()
	SoundController.SetGroupMuted(TrainingConfig.SOUND_GROUP, MUTE_KEY, open)
	ObjectiveIndicatorController.SetHidden(MUTE_KEY, open)
	RangeIncreaseOverHeadController.SetHidden(MUTE_KEY, open)
	RangeCollect.SetHidden(MUTE_KEY, open)
	changed:Fire(open)
end

local function showFlappyBird()
	SoundController.PlayLocalSound(SoundService.SFX.Click)
	PopupController.Close(menu)
	PopupController.Open(flappy)
end

local function showMenu()
	SoundController.PlayLocalSound(SoundService.SFX.Click)
	PopupController.Close(flappy)
	PopupController.Open(menu)
end

local function onTrainingChanged(value: boolean)
	onTraining = value
	if button then
		button.Visible = value
	end
	if not value then
		PopupController.Close(menu)
		PopupController.Close(flappy)
	end
end

function MiniGamesController.Start()
	menu = UIRef.Await({ "Main", "Frames", "MiniGames" }) :: Frame
	flappy = UIRef.Await({ "Main", "Frames", "FlappyBird" }) :: Frame

	menu:GetPropertyChangedSignal("Visible"):Connect(refreshVisibility)
	flappy:GetPropertyChangedSignal("Visible"):Connect(refreshVisibility)
	refreshVisibility()

	local playButton = menu:WaitForChild("Body"):WaitForChild("Cards"):WaitForChild("FlappyBird"):WaitForChild("Play")
	local backButton = flappy:WaitForChild("Playfield"):WaitForChild("GameOver"):WaitForChild("Back")
	;(playButton :: GuiButton).Activated:Connect(showFlappyBird)
	;(backButton :: GuiButton).Activated:Connect(showMenu)

	UIRef.OnReady({ "HUD", "MiniGames" }, function(found)
		button = found :: GuiButton
		;(button :: GuiButton).Visible = onTraining
	end)

	PlayerDataClient.Observe(TrainingConfig.X2Boost.ON_TRAINING_VALUE, function(value)
		onTrainingChanged(value == true)
	end)
end

return MiniGamesController
