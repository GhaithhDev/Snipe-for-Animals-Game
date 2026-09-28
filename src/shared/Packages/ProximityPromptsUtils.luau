local ProximityPromptsUtils = {}

-- Every prompt in the game is created here so they all share Style = Custom
-- (Roblox draws nothing; the prompt UI is ours). Parent is left to the caller
-- so it is set last, after every property.
function ProximityPromptsUtils.Create(): ProximityPrompt
	local prompt = Instance.new("ProximityPrompt")
	prompt.Style = Enum.ProximityPromptStyle.Custom
	prompt.HoldDuration = 0
	return prompt
end

return ProximityPromptsUtils
