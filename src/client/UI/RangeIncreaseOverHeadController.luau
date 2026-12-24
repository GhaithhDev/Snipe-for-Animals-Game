--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

--//Pacakges
local InstanceUtils = require(ReplicatedStorage.Shared.Packages.InstanceUtils)
local Trove = require(ReplicatedStorage.Shared.Packages.Trove)
local ModelUtils = require(ReplicatedStorage.Shared.Packages.ModelUtils)
local PartUtils = require(ReplicatedStorage.Shared.Packages.PartUtils)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)

--//Configs
local TrainingConfig = require(ReplicatedStorage.Shared.Configs.TrainingConfig)

--//Controllers
local PlayerDataClient = require(script.Parent.Parent.Data.PlayerDataClient)

--//CONSTS
local MOVE_AMOUNT = 6
local ANIMATION_DURATION = 3

--//Cache
-- Resolved on first use, not at module scope: init.client.luau requires every
-- controller synchronously, so a wait out here stalls every controller queued
-- behind this one until the asset replicates.
local rangeIncreaseGuiTemplate: Instance? = nil
local function RangeIncreaseGuiTemplate(): Instance
	if not rangeIncreaseGuiTemplate then
		rangeIncreaseGuiTemplate = InstanceUtils.AwaitPath(ReplicatedStorage, { "Shared", "Assets", "BillBoards", "RangeIncreaseGui" }, "RangeIncreaseOverHead")
	end
	return rangeIncreaseGuiTemplate :: Instance
end
local localPlayer = Players.LocalPlayer

local onTraining: BoolValue
local hidden = false -- SetHidden: no new popups while true

local RangeIncreaseOverHeadController = {}

-- Stops new "+X Range" popups while any key holds them hidden (a minigame
-- is up); ones already floating just finish. Gains made meanwhile aren't
-- replayed afterwards.
local hideKeys: { [string]: true } = {}
function RangeIncreaseOverHeadController.SetHidden(key: string, value: boolean)
    hideKeys[key] = if value then true else nil
    hidden = next(hideKeys) ~= nil
end

local function GetSpawnOriginAndDirection(): (Vector3?, Vector3)
    local character = localPlayer.Character
    if not character or not character.PrimaryPart then
        return nil, Vector3.yAxis
    end
    return ModelUtils.GetModelTop(character), Vector3.new(math.random(-1,1),1,math.random(-1,1)).Unit
end

local active = {}
function RangeIncreaseOverHeadController.ClearTraining()
    for _,part in active do part:Destroy() end
    table.clear(active)
end

function RangeIncreaseOverHeadController.ShowShot(dummy: Model, amount: number, interval: number)
    if hidden or amount <= 0 then return end
    local part = PartUtils.createInvisiblePart()
    part.Position = ModelUtils.GetModelTop(dummy) + Vector3.yAxis * .38
    local gui = Instance.new("BillboardGui")
    gui.Name = "TrainingGain"
    gui.Adornee = part
    gui.ClipsDescendants = false
    gui.LightInfluence = 0
    gui.SizeOffset = Vector2.new(0,-.17)
    local height = math.clamp(workspace.CurrentCamera.ViewportSize.Y * .047, 20, 60)
    gui.Size = UDim2.fromOffset(height*5, height)
    gui.Parent = part
    local row = Instance.new("Frame")
    row.BackgroundTransparency = 1
    row.AnchorPoint = Vector2.new(.5,.5)
    row.Position = UDim2.fromScale(.5,.5)
    row.Size = UDim2.fromScale(1,1)
    row.Parent = gui
    local layout = Instance.new("UIListLayout")
    layout.FillDirection = Enum.FillDirection.Horizontal
    layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
    layout.VerticalAlignment = Enum.VerticalAlignment.Center
    layout.SortOrder = Enum.SortOrder.LayoutOrder
    layout.Padding = UDim.new(.02,0)
    layout.Parent = row
    local icon = Instance.new("ImageLabel")
    icon.Image = RangeIncreaseGuiTemplate().ImageLabel.Image
    icon.BackgroundTransparency = 1
    icon.Size = UDim2.fromScale(.19,.95)
    icon.Parent = row
    local label = Instance.new("TextLabel")
    label.LayoutOrder = 1
    label.BackgroundTransparency = 1
    local value = if amount < 1000 then (string.format("%.2f",amount):gsub("0+$",""):gsub("%.$","")) else NumberFormat.Format(amount)
    label.Text = "+"..value
    label.Font = Enum.Font.FredokaOne
    label.TextScaled = true
    label.Size = UDim2.fromScale(math.min(.78,#label.Text*.106),.84)
    label.TextColor3 = Color3.fromRGB(255,61,62)
    label.Parent = row
    local stroke = Instance.new("UIStroke")
    stroke.Thickness = height*.065
    stroke.Parent = label
    local scale = Instance.new("UIScale")
    scale.Scale = .22
    scale.Parent = row
    icon.Rotation = -32
    label.TextColor3 = Color3.fromRGB(255,222,164)
    local function tween(obj,time,props,style)
        TweenService:Create(obj,TweenInfo.new(time,style or Enum.EasingStyle.Quad),props):Play()
    end
    tween(scale,.115,{Scale=1.13},Enum.EasingStyle.Back)
    tween(icon,.16,{Rotation=0},Enum.EasingStyle.Back)
    tween(label,.115,{TextColor3=Color3.fromRGB(255,57,58)})
    task.delay(.115,function()
        if part.Parent then tween(scale,.1,{Scale=1}) end
    end)
    -- A short white glint on the crosshair, separate from the number.
    for i=0,3 do
        local angle = math.rad(45+i*90)
        local x,y = math.cos(angle),math.sin(angle)
        local ray = Instance.new("Frame")
        ray.AnchorPoint = Vector2.new(.5,.5)
        ray.BorderSizePixel = 0
        ray.BackgroundColor3 = Color3.fromRGB(255,247,212)
        ray.Size = UDim2.fromScale(.29,.075)
        ray.Rotation = 45+i*90
        ray.Position = UDim2.fromScale(.5+x*.36,.5+y*.36)
        ray.Parent = icon
        tween(ray,.17,{Position=UDim2.fromScale(.5+x*.86,.5+y*.86),Size=UDim2.fromScale(.06,.035),BackgroundTransparency=1})
    end
    table.insert(active,1,part)
    if #active > 3 then table.remove(active):Destroy() end
    local lifetime = math.clamp(interval+.23,.54,.92)
    tween(gui,lifetime,{SizeOffset=Vector2.new(-.075,1.58)})
    for i=2,#active do
        local prior = active[i].TrainingGain
        tween(prior,.22,{SizeOffset=Vector2.new(-.09,1.76+(i-2)*.97)})
    end
    task.delay(lifetime-.19,function()
        if not part.Parent then return end
        tween(icon,.18,{ImageTransparency=1})
        tween(label,.18,{TextTransparency=1})
        tween(stroke,.18,{Transparency=1})
        tween(scale,.19,{Scale=.84})
        task.wait(.2)
        local index = table.find(active,part)
        if index then table.remove(active,index) end
        part:Destroy()
    end)
end

local function RunRangeIncreaseAnimation(amount: number)
    -- The server batches Range gains. Each training shot already has its own popup.
    if onTraining.Value then return end
    local topPosition, movingDirection = GetSpawnOriginAndDirection()
    if not topPosition then
        return
    end

    local trove = Trove.new()

    local newPart = PartUtils.createInvisiblePart()
    trove:Add(newPart)
    newPart.Position = topPosition

    local newGui = RangeIncreaseGuiTemplate():Clone()
    trove:Add(newGui)
    newGui.RangeIncreaseAmount.Text = `+{NumberFormat.Format(amount)} Range`
    newGui.Adornee = newPart
    newGui.Parent = newPart

    local tweenInfo = TweenInfo.new(ANIMATION_DURATION, Enum.EasingStyle.Linear, Enum.EasingDirection.In)

    --movingAnimation
    TweenService:Create(
        newPart,
        tweenInfo,
        {Position = topPosition + movingDirection * MOVE_AMOUNT * ANIMATION_DURATION}
    ):Play()

    --fadingAnimation
    TweenService:Create(newGui.RangeIncreaseAmount, tweenInfo, {TextTransparency = 1}):Play()
    TweenService:Create(newGui.RangeIncreaseAmount.UIStroke, tweenInfo, {Transparency = 1}):Play()
    TweenService:Create(newGui.ImageLabel, tweenInfo, {ImageTransparency = 1}):Play()

    task.delay(ANIMATION_DURATION, function()
        trove:Destroy()
    end)
end

function RangeIncreaseOverHeadController.Start()
    local rangeValue = PlayerDataClient.Await("Range") :: NumberValue
    onTraining = PlayerDataClient.Await(TrainingConfig.X2Boost.ON_TRAINING_VALUE) :: BoolValue

    -- Seeded before connecting so the initial data sync's value doesn't read as a gain.
    local lastRange = rangeValue.Value

    rangeValue:GetPropertyChangedSignal("Value"):Connect(function()
        local delta = rangeValue.Value - lastRange
        lastRange = rangeValue.Value
        if delta <= 0 or hidden then
            return
        end
        RunRangeIncreaseAnimation(delta)
    end)
end

return RangeIncreaseOverHeadController
