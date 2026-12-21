--[[
	GiftController

	The two gift modals. ConfirmGift is the sender's - GiftPromptController
	raises it when they finish holding the Gift prompt on someone. AcceptGift is
	the receiver's, and counts down the same ACCEPT_WINDOW GiftingService
	enforces, so the prompt disappears at the moment the offer stops being
	honoured rather than sitting there dead.

	Only the target travels in the send payload: the server reads what's being
	gifted off the sender's equipped Tool itself, so the Tool here is for the
	label and nothing else.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

--//Configs
local GiftConfig = require(ReplicatedStorage.Shared.Configs.GiftConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)

--//Controllers
local SoundController = require(script.Parent.Parent.Sound.SoundController)
local UIRef = require(script.Parent.Parent.UI.UIRef)

local PopupController = nil

local confirmGiftFrame = nil
local acceptGiftFrame = nil

-- Who ConfirmGift is currently asking about, cleared the moment it's sent or
-- dismissed so a second Yes can't re-fire the same offer.
local pendingGift = nil

-- Bumped by everything that ends an accept prompt. The countdown checks it each
-- tick and stands down when it stops matching, so a timer left over from an
-- earlier offer can't close the prompt belonging to a newer one.
local acceptSessionId = 0

local GiftController = {}

local function CloseAcceptPrompt()
	acceptSessionId += 1
	if acceptGiftFrame then
		PopupController.Close(acceptGiftFrame)
	end
end

local function RunAcceptCountdown(sessionId: number)
	local secondsLeft = GiftConfig.ACCEPT_WINDOW

	-- Directly under Header on the flat frame, inside Header.Main on the raised one.
	local secondsLabel = acceptGiftFrame.Header:FindFirstChild("SecondsLeft", true)
	while secondsLeft > 0 and acceptSessionId == sessionId do
		if secondsLabel then
			secondsLabel.Text = `[{secondsLeft}s]`
		end
		task.wait(1)
		secondsLeft -= 1
	end

	if acceptSessionId == sessionId then
		CloseAcceptPrompt()
	end
end

local function OnGiftReceived(sendingPlayer: Player, itemName: string)
	-- Panels are blocked (mid-hunt): the prompt can't show and the server's
	-- ACCEPT_WINDOW would lapse unseen, so decline now and the sender hears.
	if PopupController.IsBlocked() then
		Net:RemoteEvent(RemoteConfig.Gifting.DeclineGiftRequest.Name):FireServer()
		return
	end
	acceptGiftFrame.TextLabel.Text = `@{sendingPlayer.DisplayName} is sending you {itemName}`
	PopupController.Open(acceptGiftFrame)
	SoundController.PlayLocalSound(SoundService.SFX.Info)

	acceptSessionId += 1
	task.spawn(RunAcceptCountdown, acceptSessionId)
end

function GiftController.OnGiftPrompted(tool: Tool, targetPlayer: Player)
	if not confirmGiftFrame then
		return -- Start hasn't resolved the UI yet
	end

	pendingGift = { TargetPlayer = targetPlayer }
	confirmGiftFrame.ItemName.Text = tool.Name
	confirmGiftFrame.PlayerName.Text = targetPlayer.DisplayName
	PopupController.Open(confirmGiftFrame)
end

local function WireConfirmFrame()
	confirmGiftFrame.YesFrame.Yes.Activated:Connect(function()
		SoundController.PlayLocalSound(SoundService.SFX.Click)
		if not pendingGift then
			return
		end

		Net:RemoteEvent(RemoteConfig.Gifting.SendGiftRequest.Name):FireServer(pendingGift)
		pendingGift = nil
		PopupController.Close(confirmGiftFrame)
	end)

	confirmGiftFrame.NOFrame.No.Activated:Connect(function()
		SoundController.PlayLocalSound(SoundService.SFX.Click)
		pendingGift = nil
		PopupController.Close(confirmGiftFrame)
	end)
end

local function WireAcceptFrame()
	acceptGiftFrame.YesFrame.Yes.Activated:Connect(function()
		SoundController.PlayLocalSound(SoundService.SFX.Click)
		CloseAcceptPrompt()
		Net:RemoteEvent(RemoteConfig.Gifting.AcceptGiftRequest.Name):FireServer()
	end)

	acceptGiftFrame.NOFrame.No.Activated:Connect(function()
		SoundController.PlayLocalSound(SoundService.SFX.Click)
		CloseAcceptPrompt()
		Net:RemoteEvent(RemoteConfig.Gifting.DeclineGiftRequest.Name):FireServer()
	end)
end

function GiftController.Start(Controllers)
	PopupController = Controllers.PopupController

	local frames = UIRef.Await({ "Main", "Frames" })
	confirmGiftFrame = frames:WaitForChild("ConfirmGift")
	acceptGiftFrame = frames:WaitForChild("AcceptGift")

	-- Neither frame carries a ToggleButton or CloseButton ObjectValue: they're
	-- opened and closed entirely from here, and these register them so their
	-- resting positions are on record, which is what Open and Close tween against.
	PopupController.Register(confirmGiftFrame, nil, nil, true, nil)
	PopupController.Register(acceptGiftFrame, nil, nil, true, nil)

	WireConfirmFrame()
	WireAcceptFrame()

	Net:Connect(RemoteConfig.Gifting.OnGiftReceived.Name, OnGiftReceived)
	Net:Connect(RemoteConfig.Gifting.OnGiftCancelled.Name, CloseAcceptPrompt)
end

return GiftController
