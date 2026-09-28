--[[
	TreadmillController

	Owner-only, single-plot cosmetic setup: when the local player's own plot
	is (re)assigned, clones UpgradeSign/UpgradeTreadmillSign/Treadmills.<level>
	at this plot's BaseItemsSpawnCFrames markers, purely client-side - these
	Instances only ever exist in the local player's own Instance tree, never
	replicated or visible to anyone else. Wires the UpgradeTreadmillSign's
	button (its SurfaceGui lives on the sign's Anchor part) to fire the
	upgrade remote, hangs the "you can afford this" "!" off that same Anchor
	through AffordNoticeController, and swaps the treadmill model (with
	pop-out/pop-in juice) whenever PlayerData.TreadmillLevel changes.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

--//Configs
local AffordabilityConfig = require(ReplicatedStorage.Shared.Configs.AffordabilityConfig)
local PlotConfig = require(ReplicatedStorage.Shared.Configs.PlotConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local TreadmillConfig = require(ReplicatedStorage.Shared.Configs.TreadmillConfig)

--//Packages
local ModelUtils = require(ReplicatedStorage.Shared.Packages.ModelUtils)
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)

--//Controllers
local AffordNoticeController = require(script.Parent.Parent.UI.AffordNoticeController)
local PlayerDataClient = require(script.Parent.Parent.Data.PlayerDataClient)

local BaseModels = ReplicatedStorage.Shared.Assets.BaseModels

local localPlayer = Players.LocalPlayer

local TreadmillController = {}

local setupContainer: Folder? = nil -- holds this session's cloned models; recreated on every (re)assignment
local treadmillModel: Model? = nil
local treadmillRestCFrame: CFrame? = nil -- the TreadmillCFrame marker's CFrame, cached once per assignment
local upgradeSignGui: { Price: TextLabel, Counter: TextLabel } | nil = nil
local ownedPlotFolder: Instance? = nil -- the plot setupContainer currently belongs to, if any

local function ClearSetup()
	if setupContainer then
		setupContainer:Destroy()
		setupContainer = nil
	end
	treadmillModel = nil
	treadmillRestCFrame = nil
	upgradeSignGui = nil
	ownedPlotFolder = nil
end

local function RefreshSignText(level: number)
	if not upgradeSignGui then
		return
	end
	if level >= TreadmillConfig.MAX_LEVEL then
		upgradeSignGui.Price.Text = "MAX"
		upgradeSignGui.Counter.Text = `{level} (MAX)`
		return
	end
	local nextLevel = level + 1
	upgradeSignGui.Price.Text = `${NumberFormat.Format(TreadmillConfig.Levels[nextLevel].UpgradeCost)}`
	upgradeSignGui.Counter.Text = `{level} > {nextLevel}`
end

-- "Pop old one out, then swap to new one": the outgoing model grows 30%
-- with a white Highlight (Quad-out, via ModelUtils.TweenScale), gets
-- destroyed, then the new level's model clones in from slightly below its
-- rest CFrame and settles into place with an Elastic-out landing (via
-- ModelUtils.TweenPivot) - same easing vocabulary GrowingEggsService uses
-- for its placement pop.
local function SwapTreadmillModel(restCFrame: CFrame, level: number)
	local newTemplate = BaseModels.Treadmills:FindFirstChild(tostring(level))
	if not newTemplate then
		return
	end

	local outgoing = treadmillModel
	treadmillModel = nil

	local function placeNew()
		local model = newTemplate:Clone()
		model.Parent = setupContainer
		model:PivotTo(restCFrame - Vector3.new(0, TreadmillConfig.MODEL_POP_OUT_HEIGHT, 0))

		ModelUtils.TweenPivot(
			model,
			restCFrame,
			TreadmillConfig.MODEL_POP_IN_TIME,
			Enum.EasingStyle.Elastic,
			Enum.EasingDirection.Out
		)

		treadmillModel = model
	end

	if outgoing then
		local highlight = Instance.new("Highlight")
		highlight.FillColor = Color3.new(1, 1, 1)
		highlight.OutlineColor = Color3.new(1, 1, 1)
		highlight.FillTransparency = TreadmillConfig.MODEL_POP_HIGHLIGHT_FILL_TRANSPARENCY
		highlight.OutlineTransparency = TreadmillConfig.MODEL_POP_HIGHLIGHT_OUTLINE_TRANSPARENCY
		highlight.Parent = outgoing

		ModelUtils.TweenScale(
			outgoing,
			outgoing:GetScale() * TreadmillConfig.MODEL_POP_SCALE_MULTIPLIER,
			TreadmillConfig.MODEL_POP_OUT_TIME,
			Enum.EasingStyle.Quad,
			Enum.EasingDirection.Out,
			function()
				outgoing:Destroy()
				placeNew()
			end
		)
	else
		placeNew()
	end
end

local function SpawnTreadmillSetup(plotFolder: Instance)
	ClearSetup()

	local plotNumber = plotFolder.Name:match("%d+")
	local markers = plotNumber
		and Workspace:WaitForChild("Functional"):WaitForChild("BaseItemsSpawnCFrames"):FindFirstChild(plotNumber)
	if not markers then
		warn(`TreadmillController: no BaseItemsSpawnCFrames markers found for plot '{plotFolder.Name}'`)
		return
	end

	local container = Instance.new("Folder")
	container.Name = "ClientTreadmillSetup"
	container.Parent = plotFolder
	setupContainer = container

	-- UpgradeTreadmillSign: spawn + wire its button.
	local treadmillSign = BaseModels.UpgradeTreadmillSign:Clone()
	treadmillSign:PivotTo((markers:WaitForChild("UpgradeTreadmillSignCFrame") :: BasePart).CFrame)
	treadmillSign.Parent = container

	local signAnchor = treadmillSign.Anchor :: BasePart
	local frame = signAnchor.UpgradeTreadmillGui.Frame
	local upgradeButton = frame.UpgradeButton :: TextButton
	upgradeSignGui = {
		Price = upgradeButton.UpgradePrice :: TextLabel,
		Counter = frame.Frame.UpgradeCounter :: TextLabel,
	}
	upgradeButton.Activated:Connect(function()
		Net:RemoteEvent(RemoteConfig.Treadmill.RequestUpgrade.Name):FireServer()
	end)
	-- Goes away with the sign (it's parented under the Anchor), so ClearSetup
	-- needs nothing extra.
	AffordNoticeController.Attach(signAnchor, { "TreadmillUpgrade" }, AffordabilityConfig.NOTICE_SIZE_PLOT_SIGN)

	-- Treadmill model, initial placement (no pop animation on first spawn).
	treadmillRestCFrame = (markers:WaitForChild("TreadmillCFrame") :: BasePart).CFrame

	local level = localPlayer.PlayerData.TreadmillLevel.Value
	local template = BaseModels.Treadmills:FindFirstChild(tostring(level))
	if template then
		local model = template:Clone()
		model:PivotTo(treadmillRestCFrame)
		model.Parent = container
		treadmillModel = model
	end

	RefreshSignText(level)
end

-- The local player's treadmill model as currently spawned (nil while none is placed or
-- mid level-swap) - exposed so TutorialController can point at it.
function TreadmillController.GetTreadmillModel(): Model?
	return treadmillModel
end

local function SetupPlot(plotFolder: Instance)
	local isOwner = plotFolder:GetAttribute(PlotConfig.OWNER_ATTRIBUTE) == localPlayer.UserId
	if not isOwner then
		-- Start() calls this for every plot, not just the one we own - only
		-- tear down if this plot is the one our setup actually belongs to,
		-- otherwise every other player's unowned plot would wipe it out.
		if ownedPlotFolder == plotFolder then
			ClearSetup()
		end
		return
	end
	ownedPlotFolder = plotFolder
	SpawnTreadmillSetup(plotFolder)
end

function TreadmillController.Start()
	local treadmillLevelValue = PlayerDataClient.Await("TreadmillLevel") :: NumberValue

	treadmillLevelValue:GetPropertyChangedSignal("Value"):Connect(function()
		local level = treadmillLevelValue.Value
		RefreshSignText(level)
		if treadmillModel and treadmillRestCFrame then
			SwapTreadmillModel(treadmillRestCFrame, level)
		end
	end)

	local plotsFolder = Workspace:WaitForChild("Functional"):WaitForChild("Spawns"):WaitForChild("Plots")

	local function ListenToPlot(plotFolder: Instance)
		local function Refresh()
			SetupPlot(plotFolder)
		end
		Refresh()
		plotFolder:GetAttributeChangedSignal(PlotConfig.OWNER_ATTRIBUTE):Connect(Refresh)
	end

	for _, plotFolder in plotsFolder:GetChildren() do
		ListenToPlot(plotFolder)
	end
	plotsFolder.ChildAdded:Connect(ListenToPlot)
end

return TreadmillController
