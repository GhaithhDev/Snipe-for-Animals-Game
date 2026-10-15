--//Configs
local BUTTON_ENABLED_COLOR = Color3.fromRGB(60, 206, 6)
local BUTTON_DISABLED_COLOR = Color3.fromRGB(206, 21, 46)
local STROKE_ENABLED_COLOR = Color3.fromRGB(60, 177, 39)
local STROKE_DISABLED_COLOR = Color3.fromRGB(177, 33, 11)

--//Services
local SoundService = game:GetService("SoundService")

--//Controllers
local SoundController = require(script.Parent.Parent.Sound.SoundController)

local ToggleButton = {}
ToggleButton.__index = ToggleButton

function ToggleButton:ApplyVisuals()
	local main = self.button:FindFirstChild("Main")
	if main then
		-- Raised button: green ON is its Ready look, red OFF its NotReady one.
		main.ReadyColor.Enabled = self.isToggled
		main.NotReadyColor.Enabled = not self.isToggled
		self.button.ReadyShade.Visible = self.isToggled
		self.button.NotReadyShade.Visible = not self.isToggled
		main.TextLabel.Text = self.isToggled and "ON" or "OFF"
		return
	end
	self.button.BackgroundColor3 = self.isToggled and BUTTON_ENABLED_COLOR or BUTTON_DISABLED_COLOR
	self.button.Parent.Stroke.Color = self.isToggled and STROKE_ENABLED_COLOR or STROKE_DISABLED_COLOR
	self.button.TextLabel.Text = self.isToggled and "ON" or "OFF"
end

function ToggleButton:OnToggle()
	SoundController.PlayLocalSound(SoundService.SFX.Click)
	self.isToggled = not self.isToggled
	self:ApplyVisuals()

	if self.onToggle then
		self.onToggle(self.isToggled)
	end
end

function ToggleButton.new(button: TextButton, onToggle: ((boolean) -> ())?, initialState: boolean?)
	local self = {}

	self.button = button
	self.onToggle = onToggle
	self.isToggled = initialState or false
	setmetatable(self, ToggleButton)

	self:ApplyVisuals()

	self.button.Activated:Connect(function()
		self:OnToggle()
	end)
	
	return self
end

return ToggleButton
