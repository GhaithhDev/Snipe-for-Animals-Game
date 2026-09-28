--[[
	SecretSpawnNotificationController

	Listens for the server's SecretEggSpawned remote (fired by AreaEggsService
	at the start of each morning for every Secret egg a nest reset rolled, and
	for the Eternal egg EternalEggService placed) and, for every player, stamps
	a clone of Main.Notifications.NotificationsFrame.<Rarity>SpawnTemplate
	(SecretSpawnTemplate / EternalSpawnTemplate) into the shared toast stack
	and posts a system chat message naming the egg and area.

	Each spawn gets its own clone, so several Secrets landing at once (a night
	reset re-rolls every nest together) stack alongside the generic toasts and
	animate independently instead of queueing.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TextChatService = game:GetService("TextChatService")
local TweenService = game:GetService("TweenService")

--//Configs
local EggsConfig = require(ReplicatedStorage.Shared.Configs.EggsConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local GuiFadeUtils = require(ReplicatedStorage.Shared.Packages.GuiFadeUtils)
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local SoundController = require(script.Parent.Parent.Sound.SoundController)
local UIRef = require(script.Parent.UIRef)


local ENTER_TIME = 0.5
local HOLD_TIME = 4
local EXIT_TIME = 0.3
local SHRUNK_SCALE = 0.6

-- The template has two labels named "Text" ("A" and "Egg spawned in"), so the
-- one that takes the egg name is picked by its slot in the UIListLayout.
local SPAWNED_IN_LAYOUT_ORDER = 3

local SecretSpawnNotificationController = {}

local notificationsFrame: Frame
-- [rarity] = its <Rarity>SpawnTemplate, for every rarity that has one.
local templates: { [string]: Frame } = {}
local areasGradientFolder: Folder
local generalChannel: TextChannel

-- AreasGradient's children don't all spell their area the way
-- EggsConfig.AreaOrder does ("Green Fields" / "Wetlands"), so compare with
-- case and spaces stripped from both sides.
local function NormalizeName(name: string): string
	return string.lower((string.gsub(name, "%s", "")))
end

local function FindAreaGradient(areaName: string): UIGradient?
	local wanted = NormalizeName(areaName)
	for _, gradient in areasGradientFolder:GetChildren() do
		if gradient:IsA("UIGradient") and NormalizeName(gradient.Name) == wanted then
			return gradient
		end
	end
	return nil
end

local function ApplyAreaGradient(areaNameLabel: TextLabel, areaName: string)
	for _, child in areaNameLabel:GetChildren() do
		if child:IsA("UIGradient") then
			child:Destroy()
		end
	end

	local gradient = FindAreaGradient(areaName)
	if gradient then
		gradient:Clone().Parent = areaNameLabel
	end
end

local function FindSpawnedInLabel(notif: Frame): TextLabel?
	for _, child in notif:GetChildren() do
		if child:IsA("TextLabel") and child.LayoutOrder == SPAWNED_IN_LAYOUT_ORDER then
			return child
		end
	end
	return nil
end

local function EnsureUIScale(instance: GuiObject): UIScale
	local uiScale = instance:FindFirstChildOfClass("UIScale")
	if not uiScale then
		uiScale = Instance.new("UIScale")
		uiScale.Parent = instance
	end
	return uiScale
end

local function ShowToast(template: Frame, eggName: string, areaName: string)
	local notif = template:Clone()

	local spawnedInLabel = FindSpawnedInLabel(notif)
	if spawnedInLabel then
		spawnedInLabel.Text = `{eggName} spawned in`
	end

	local areaNameLabel = notif:WaitForChild("AreaName") :: TextLabel
	areaNameLabel.Text = areaName
	ApplyAreaGradient(areaNameLabel, areaName)

	local fadableProps = GuiFadeUtils.CollectFadableProperties(notif)
	local uiScale = EnsureUIScale(notif)

	uiScale.Scale = SHRUNK_SCALE
	GuiFadeUtils.SnapFadableProperties(fadableProps, 1)
	notif.Visible = true
	notif.Parent = notificationsFrame

	SoundController.PlayLocalSound(SoundService.SFX:FindFirstChild("Secret/Eternal Spawning"))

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

-- Chat has no gradients, so the area name takes the gradient's first keypoint.
local function ColorTag(text: string, color: Color3): string
	return `<font color="#{color:ToHex()}">{text}</font>`
end

local function OnSecretEggSpawned(eggName: string, areaName: string)
	local rarity = EggsConfig.GetEggRarity(eggName) or "Secret"
	local gradient = FindAreaGradient(areaName)
	local areaText = gradient and ColorTag(areaName, gradient.Color.Keypoints[1].Value) or areaName
	local rarityColor = EggsConfig.RARITY_HIGHLIGHT_COLORS[rarity]
	local rarityText = if rarityColor then ColorTag(rarity, rarityColor) else rarity
	local article = if string.find(rarity, "^[AEIOUaeiou]") then "An" else "A"
	generalChannel:DisplaySystemMessage(`{article} {rarityText} {eggName} spawned in {areaText}!`)

	local template = templates[rarity] or templates.Secret
	if template then
		task.spawn(ShowToast, template, eggName, areaName)
	end
end

function SecretSpawnNotificationController.Start()
	local mainGui = UIRef.Main()
	notificationsFrame = mainGui:WaitForChild("Notifications"):WaitForChild("NotificationsFrame") :: Frame
	for rarity in EggsConfig.RARITY_HIGHLIGHT_COLORS do
		local template = notificationsFrame:WaitForChild(`{rarity}SpawnTemplate`, 10)
		if template and template:IsA("Frame") then
			template.Visible = false
			templates[rarity] = template
		else
			warn(`SecretSpawnNotificationController: no {rarity}SpawnTemplate in NotificationsFrame`)
		end
	end
	areasGradientFolder = mainGui:WaitForChild("AreasGradient") :: Folder
	generalChannel = TextChatService:WaitForChild("TextChannels"):WaitForChild("RBXGeneral") :: TextChannel

	Net:Connect(RemoteConfig.Notifications.SecretEggSpawned.Name, OnSecretEggSpawned)
end

return SecretSpawnNotificationController
