--!strict
--[[
	ClientModules

	Lets the loading screen borrow the game's own modules (its circle
	transition, its sounds, its haptics) once the client has booted.

	Nothing is required before the BootDone attribute: a module required while
	Shared is still replicating errors, Roblox remembers that error, and the
	client's own require of it would then fail too.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local IntroConfig = require(script.Parent:WaitForChild("IntroConfig") :: ModuleScript) :: any

local LocalPlayer = Players.LocalPlayer

local ClientModules = {}

local function Find(root: Instance?, path: { string }): any
	if LocalPlayer:GetAttribute(IntroConfig.ATTRIBUTES.BootDone) ~= true then
		return nil
	end
	local node = root
	for _, name in path do
		node = node and node:FindFirstChild(name)
	end
	if not node then
		return nil
	end
	local ok, result = pcall(require :: any, node)
	return if ok then result else nil
end

-- A module under StarterPlayerScripts.Client, or nil before the client is up.
function ClientModules.Controller(path: { string }): any
	local playerScripts = LocalPlayer:FindFirstChild("PlayerScripts")
	return Find(playerScripts and playerScripts:FindFirstChild("Client"), path)
end

-- A module under ReplicatedStorage.Shared, or nil before the client is up.
function ClientModules.Shared(path: { string }): any
	return Find(ReplicatedStorage:FindFirstChild("Shared"), path)
end

return ClientModules
