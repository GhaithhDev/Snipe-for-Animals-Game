local GroupService = game:GetService("GroupService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Packages.Net)
local GroupRewardsConfig = require(ReplicatedStorage.Shared.Configs.GroupRewardsConfig)
local UIRef = require(script.Parent.UIRef)


local GroupRewardsController = {}

function GroupRewardsController.Start()
	local mainGui = UIRef.Main()

	local frame = mainGui:WaitForChild("Frames"):WaitForChild("GroupReward")
	local claim = frame:WaitForChild("Claim")
	local claimButton = claim:WaitForChild("ClaimButton")
	local claimLabel = claim:WaitForChild("TextLabel")

	local lastStatus = { InGroup = false, Claimed = false }

	local function RefreshStatus()
		lastStatus = Net:Invoke("GetStatus")
		claimLabel.Text = lastStatus.Claimed and "Claimed!" or "CLAIM!"
	end


	claimButton.Activated:Connect(function()
		if lastStatus.Claimed then return end

		if not lastStatus.InGroup then
			pcall(function()
				GroupService:PromptJoinAsync(GroupRewardsConfig.GroupId)
			end)
		end

		Net:Invoke("ClaimReward")
		RefreshStatus()
	end)
end

return GroupRewardsController
