--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

--//Pacakges 
local Trove = require(ReplicatedStorage.Shared.Packages.Trove)
local InstanceUtils = require(ReplicatedStorage.Shared.Packages.InstanceUtils)
local ModelUtils = require(ReplicatedStorage.Shared.Packages.ModelUtils)
local PartUtils = require(ReplicatedStorage.Shared.Packages.PartUtils)

--//CONSTS
local MOVE_AMOUNT = 6

--//Cache
-- Resolved on first use, not at module scope: init.client.luau requires every
-- controller synchronously, so a wait out here stalls every controller queued
-- behind this one until the asset replicates.
local sleepingGuiTemplate: Instance? = nil
local function SleepingGuiTemplate(): Instance
	if not sleepingGuiTemplate then
		sleepingGuiTemplate = InstanceUtils.AwaitPath(ReplicatedStorage, { "Shared", "Assets", "BillBoards", "SleepingGui" }, "SleepingOverHead")
	end
	return sleepingGuiTemplate :: Instance
end
local activeGuards = {}

local SleepingOverHeadController = {}

local function RunSleepingGuiAnimaitonForGuard(guard: Model)
    local trove = Trove.new()

    local topPosition = ModelUtils.GetModelTop(guard)
    local newPart = PartUtils.createInvisiblePart()
    trove:Add(newPart)
    newPart.Position = topPosition

    local newGui = SleepingGuiTemplate():Clone()
    trove:Add(newGui)
    newGui.Adornee = newPart
    newGui.Parent = newPart

    --movingAnimation
    local movingDirection = Vector3.new(math.random(-1,1),1,math.random(-1,1)).Unit
    TweenService:Create(
        newPart,
        TweenInfo.new(3, Enum.EasingStyle.Linear, Enum.EasingDirection.In),
        {Position = topPosition + movingDirection * MOVE_AMOUNT * 3}
    ):Play()

    --fadingAnimation
    TweenService:Create(
        newGui.SleepingIcon,
        TweenInfo.new(3, Enum.EasingStyle.Linear, Enum.EasingDirection.In),
        {ImageTransparency = 1}
    ):Play()

    task.delay(3, function()
        trove:Destroy()
    end)
end

local function RunSleepingGuiAnimatinsForGuards()
    while task.wait(1) do
        for _, guard in ipairs(activeGuards) do
           local isRendered = guard:FindFirstChild("HumanoidRootPart") and guard.PrimaryPart
           if not isRendered then
                continue
           end
           local isSleeping = guard:GetAttribute("Mode") == "Idle"
           if not isSleeping then
                continue
           end
           RunSleepingGuiAnimaitonForGuard(guard)
        end
    end

end

local function SetupEggGuard(guard: Model)
    table.insert(activeGuards,guard)
end

local function SetupEggGuardsFolder(folder: Folder)
    for _, child in ipairs(folder:GetChildren()) do
       SetupEggGuard(child)
    end
    folder.ChildAdded:Connect(SetupEggGuard)
end

local function GetEggGuardsFolder()
    InstanceUtils.ObserveChild(workspace.Functional.Spawns, "EggGuards", function(folder)
        SetupEggGuardsFolder(folder)
    end)
end

function SleepingOverHeadController.Start()
    
    GetEggGuardsFolder()
    task.spawn(RunSleepingGuiAnimatinsForGuards)
end

return SleepingOverHeadController