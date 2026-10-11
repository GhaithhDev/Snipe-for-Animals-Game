--[[
	OfflineEarningsController

	Shows Main.Frames.OfflineEarnings on join when the player's pets earned
	while they were away (OfflineEarningsService works out the amount). Waits
	for the tutorial to be finished and for any other open panel to close first.

	Closing with the X claims as well - there's nothing to gain by leaving
	earnings behind, so the popup never asks the player to choose.
]]

--//Services
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)
local TimeFormat = require(ReplicatedStorage.Shared.Packages.TimeFormat)

--//Modules
local PlayerDataClient = require(script.Parent.Parent.Data.PlayerDataClient)
local UIRef = require(script.Parent.UIRef)

local HOVER_BUTTON_TAG = "HoverButton"
local OPEN_RETRY_INTERVAL = 0.5

local OfflineEarningsController = {}

local frame: Frame
local cashLabel: TextLabel?
local awayTimeLabel: TextLabel?
local popupController

local checked = false
local pending = false
local claiming = false

local function anotherPopupIsOpen(): boolean
	for otherFrame in popupController.restingPositions do
		if otherFrame ~= frame and otherFrame.Visible then
			return true
		end
	end
	return false
end

local function claim()
	if not pending or claiming then
		return
	end
	claiming = true
	local ok, result = pcall(Net.Invoke, Net, RemoteConfig.OfflineEarnings.Claim.Name)
	claiming = false
	if not ok then
		warn(`OfflineEarningsController: claiming failed: {result}`)
		return
	end
	pending = false
end

local function showIfEarned()
	if checked then
		return
	end
	checked = true

	local ok, status = pcall(Net.Invoke, Net, RemoteConfig.OfflineEarnings.GetStatus.Name)
	if not ok then
		warn(`OfflineEarningsController: requesting the status failed: {status}`)
		return
	end
	if not status then
		return
	end

	if cashLabel then
		cashLabel.Text = `+{NumberFormat.Format(status.Cash)} Cash`
	end
	if awayTimeLabel then
		awayTimeLabel.Text = `Away for {TimeFormat.FormatDuration(status.Seconds)}`
	end
	pending = true

	while anotherPopupIsOpen() do
		task.wait(OPEN_RETRY_INTERVAL)
	end
	popupController.Open(frame)
end

function OfflineEarningsController.Start(Controllers)
	popupController = Controllers.PopupController
	frame = UIRef.Await({ "Main", "Frames", "OfflineEarnings" }) :: Frame

	local rewards = frame:WaitForChild("Rewards")
	local cashRow = rewards:WaitForChild("Cash")
	cashLabel = cashRow:FindFirstChild("Label") :: TextLabel?
	awayTimeLabel = frame:FindFirstChild("AwayTime") :: TextLabel?

	local button = frame:WaitForChild("ClaimButton")
	if button:IsA("GuiButton") then
		if not CollectionService:HasTag(button, HOVER_BUTTON_TAG) then
			CollectionService:AddTag(button, HOVER_BUTTON_TAG)
		end
		button.Activated:Connect(function()
			popupController.Close(frame)
		end)
	end

	-- Every way the popup closes - CLAIM, the X - ends up here.
	frame:GetPropertyChangedSignal("Visible"):Connect(function()
		if not frame.Visible then
			claim()
		end
	end)

	-- Earnings carry over until claimed, so a player still in the tutorial
	-- gets them as soon as it's done.
	PlayerDataClient.Observe("TutorialCompleted", function(completed)
		if completed == true then
			task.spawn(showIfEarned)
		end
	end)
end

return OfflineEarningsController
