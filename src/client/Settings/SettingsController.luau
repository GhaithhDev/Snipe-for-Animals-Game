--//Services

--//Cache
local settingsFrame

--//Controllers
local SoundController = require(script.Parent.Parent.Sound.SoundController)
local HidePetsController = require(script.Parent.Parent.Animals.HidePetsController)

--//Classes
local SettingSlider = require(script.Parent.SettingSlider)
local ToggleButton = require(script.Parent.ToggleButton)
local UIRef = require(script.Parent.Parent.UI.UIRef)

--//Configs
local DEFAULT_SFX_VOLUME = 1

local SettingsController = {}


function SettingsController.Start(controllers)
	settingsFrame = UIRef.Await({ "Main", "Frames", "Settings" })

	SoundController.SetVolume(DEFAULT_SFX_VOLUME)

	SettingSlider.new(
		settingsFrame:WaitForChild("Content"):WaitForChild("SFX"),
		0,
		2,
		DEFAULT_SFX_VOLUME,
		function(progress)
			SoundController.SetVolume(progress)
		end,
		true
	)

	ToggleButton.new(
		settingsFrame.Content:WaitForChild("HiderPlayerPets"):WaitForChild("ToggleFrame"):WaitForChild("Toggle"),
		function(enabled)
			HidePetsController.SetHideOwnPets(enabled)
		end,
		false
	)

	ToggleButton.new(
		settingsFrame.Content:WaitForChild("HideOthersPets"):WaitForChild("ToggleFrame"):WaitForChild("Toggle"),
		function(enabled)
			HidePetsController.SetHideOthersPets(enabled)
		end,
		false
	)
end

return SettingsController
