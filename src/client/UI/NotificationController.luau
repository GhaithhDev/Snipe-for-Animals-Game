--[[
	NotificationController

	Listens for the server's Notify remote (RemoteConfig.Notifications.Notify,
	fired e.g. by GroupRewardsService) and shows a toast for it. Each toast is
	its own Template clone stamped into Main.Notifications.NotificationsFrame
	(a UIListLayout container), so multiple toasts stack and animate
	independently without needing to queue or interrupt each other.

	NotificationController.Show is the client-side equivalent of the server's
	Notify module, for rejections the client already knows about and never sends
	a remote for (AdminController's missing-target guard).
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

--//Configs
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local GuiFadeUtils = require(ReplicatedStorage.Shared.Packages.GuiFadeUtils)
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local SoundController = require(script.Parent.Parent.Sound.SoundController)
local EternalToast = require(script.Parent.EternalToast)
local UIRef = require(script.Parent.UIRef)


local ENTER_TIME = 0.5
local HOLD_TIME = 3
local EXIT_TIME = 0.3
local SHRUNK_SCALE = 0.6

local MODE_NAMES = { error = "Error", success = "Success", info = "Info", count = "Info" }
-- Modes whose sound differs from their gradient name; the rest play SFX[modeName].
local MODE_SOUNDS = { count = "CountdownBeep" }

local NotiifcationGradientsContainer = nil
local notificationsFrame: Frame
local template: Frame

local NotificationController = {}

local function EnsureUIScale(instance: GuiObject): UIScale
	local uiScale = instance:FindFirstChildOfClass("UIScale")
	if not uiScale then
		uiScale = Instance.new("UIScale")
		uiScale.Parent = instance
	end
	return uiScale
end

local function SetGradient(textLabel: TextLabel, modeName: string)
	NotiifcationGradientsContainer[modeName]:Clone().Parent = textLabel
end

-- Resolved on first use rather than once in Start, because Show is callable
-- from any controller and the bootstrap task.spawns every Start in dictionary
-- order - a caller can reach a toast before this controller's own Start runs.
local function EnsureFrames()
	if notificationsFrame then
		return
	end
	notificationsFrame = UIRef.Await({ "Main", "Notifications", "NotificationsFrame" })
	template = notificationsFrame:WaitForChild("Template") :: Frame
	NotiifcationGradientsContainer = notificationsFrame:WaitForChild("NotificationGradients")
	template.Visible = false
end

local function ShowNotification(mode: string, message: string, data: any)
	EnsureFrames()

	local modeName = MODE_NAMES[mode] or "Info"

	local notif = template:Clone()
	local textLabel = notif:WaitForChild("NotificationText") :: TextLabel
	textLabel.Text = message
	if mode == "eternal" and typeof(data) == "table" then
		EternalToast.Style(textLabel, data)
	else
		SetGradient(textLabel, modeName)
	end

	local fadableProps = GuiFadeUtils.CollectFadableProperties(notif)
	local uiScale = EnsureUIScale(notif)

	uiScale.Scale = SHRUNK_SCALE
	GuiFadeUtils.SnapFadableProperties(fadableProps, 1)
	notif.Visible = true
	notif.Parent = notificationsFrame

	local sound = SoundService.SFX:FindFirstChild(MODE_SOUNDS[mode] or modeName)
	SoundController.PlayLocalSound(sound)

	local enterTween = TweenService:Create(
		uiScale,
		TweenInfo.new(ENTER_TIME, Enum.EasingStyle.Elastic, Enum.EasingDirection.Out),
		{ Scale = 1 }
	)
	enterTween:Play()
	GuiFadeUtils.TweenFadableProperties(fadableProps, function(entry)
		return entry.original
	end, ENTER_TIME)

	task.wait(HOLD_TIME)

	local exitTween = TweenService:Create(
		uiScale,
		TweenInfo.new(EXIT_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
		{ Scale = SHRUNK_SCALE }
	)
	exitTween:Play()
	GuiFadeUtils.TweenFadableProperties(fadableProps, function()
		return 1
	end, EXIT_TIME)

	exitTween.Completed:Wait()
	notif:Destroy()
end

-- Same (kind, message, data) signature as the server's Notify.Send, so it can be
-- handed to Net:Connect directly. Spawned because a toast's hold time is a
-- yield the caller shouldn't wait on.
function NotificationController.Show(mode: string, message: string, data: any)
	task.spawn(ShowNotification, mode, message, data)
end

function NotificationController.Start()
	EnsureFrames()

	Net:Connect(RemoteConfig.Notifications.Notify.Name, NotificationController.Show)
end

return NotificationController
