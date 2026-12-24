--[[
	PressPrompt

	A "press anything" line at the bottom of the screen that waits for one
	press: a key, a click, a tap or a gamepad button (not a stick). It fades
	in, pulses gently (the label's UIScale) while it waits, and hides on the
	press, with a click (Style.Sound). Touch screens get the touch text ("Tap
	anywhere..."). The gun reveal's "continue" is one of these.

	Reads the TextLabel it's given (with a UIScale), authored hidden in Studio,
	e.g. StarterGui.WeaponReveal.Continue.
]]

--//Services
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

--//Controllers
local SoundController = require(script.Parent.Parent.Sound.SoundController)

export type Style = {
	Text: string,
	TouchText: string,
	-- Seconds to fade in.
	FadeTime: number,
	-- Pulses per second, and how much bigger it grows at the top of one (a share of its size).
	PulseSpeed: number,
	PulseSize: number,
	-- SoundService.SFX name played on the press, so it answers with more than the label going.
	Sound: string?,
}

local POINTER_INPUTS = {
	[Enum.UserInputType.Keyboard] = true,
	[Enum.UserInputType.MouseButton1] = true,
	[Enum.UserInputType.MouseButton2] = true,
	[Enum.UserInputType.Touch] = true,
}

local PressPrompt = {}
PressPrompt.__index = PressPrompt

function PressPrompt.new(style: Style)
	local self = setmetatable({}, PressPrompt)
	self.Style = style
	self.Label = nil :: TextLabel?
	self._connections = {} :: { RBXScriptConnection }
	return self
end

-- Whether an input counts as a press.
function PressPrompt.IsPress(input: InputObject): boolean
	if POINTER_INPUTS[input.UserInputType] then
		return true
	end
	return input.UserInputType.Name:find("^Gamepad") ~= nil
		and (input.KeyCode.Name:find("^Button") ~= nil or input.KeyCode.Name:find("^DPad") ~= nil)
end

-- The label to show, once its UI has arrived; hidden until Show.
function PressPrompt:Attach(label: TextLabel)
	self.Label = label
	label.Visible = false
end

-- Shows it and calls onPress on the first press, then hides. Without a label
-- yet it still listens, so the press works even if the UI is late.
function PressPrompt:Show(onPress: () -> ())
	self:Hide()
	local style = self.Style
	local label = self.Label
	if label then
		label.Text = if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then style.TouchText else style.Text
		label.TextTransparency = 1
		label.Visible = true
		TweenService:Create(label, TweenInfo.new(style.FadeTime), { TextTransparency = 0 }):Play()
		local scale = label:FindFirstChildOfClass("UIScale")
		if scale then
			table.insert(self._connections, RunService.RenderStepped:Connect(function()
				local pulse = 0.5 + 0.5 * math.sin(os.clock() * style.PulseSpeed * 2 * math.pi)
				scale.Scale = 1 + style.PulseSize * pulse
			end))
		end
	end
	-- Input the game already handled isn't a press: typing in chat, the touch
	-- thumbstick, a click on a button.
	table.insert(self._connections, UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if not gameProcessed and PressPrompt.IsPress(input) then
			self:Hide()
			if style.Sound then
				SoundController.PlayLocalSound(style.Sound)
			end
			onPress()
		end
	end))
end

function PressPrompt:Hide()
	for _, connection in self._connections do
		connection:Disconnect()
	end
	table.clear(self._connections)
	if self.Label then
		self.Label.Visible = false
	end
end

return PressPrompt
