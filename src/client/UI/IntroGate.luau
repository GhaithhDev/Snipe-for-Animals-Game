--!strict
--[[
	IntroGate

	Whether the player is still behind the loading screen (src/first). Anything
	that plays by itself on join can wait on WhenFinished, so the player is
	there to see it. A panel that opens by itself waits for IsSettled, so the game
	is seen before it's covered.

	Reads the IntroFinished attribute the loading screen sets on LocalPlayer.
	Without a loading screen it's never set, and nothing is held back.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local IntroConfig = require(ReplicatedStorage.Shared.Configs.IntroConfig)

local LocalPlayer = Players.LocalPlayer
local FINISHED = IntroConfig.ATTRIBUTES.Finished

local finishedAt: number? = nil -- os.clock() when the screen went, if it was up

local IntroGate = {}

function IntroGate.IsActive(): boolean
	return LocalPlayer:GetAttribute(FINISHED) == false
end

-- Runs the callback once the loading screen is gone, or right away if it is.
function IntroGate.WhenFinished(callback: () -> ())
	if not IntroGate.IsActive() then
		task.spawn(callback)
		return
	end
	local connection: RBXScriptConnection
	connection = LocalPlayer:GetAttributeChangedSignal(FINISHED):Connect(function()
		if not IntroGate.IsActive() then
			connection:Disconnect()
			callback()
		end
	end)
end

-- True once the player has had FINALE.PopupDelay seconds of the game.
function IntroGate.IsSettled(): boolean
	if IntroGate.IsActive() then
		return false
	end
	return finishedAt == nil or os.clock() - finishedAt >= IntroConfig.FINALE.PopupDelay
end

if IntroGate.IsActive() then
	IntroGate.WhenFinished(function()
		finishedAt = os.clock()
	end)
end

return IntroGate
