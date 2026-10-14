
--//Services
local TweenService = game:GetService("TweenService")
local SoundService = game:GetService("SoundService")

--//Configs
local RemoteConfig = require(game:GetService("ReplicatedStorage").Shared.Configs.RemoteConfig)
local FlashScreenConfig = require(game:GetService("ReplicatedStorage").Shared.Configs.UIEffects.FlashScreen)

--//Packages
local Net = require(game:GetService("ReplicatedStorage").Shared.Packages.Net)
local SoundController = require(script.Parent.Parent.Sound.SoundController)
local UIRef = require(script.Parent.Parent.UI.UIRef)

--//Cache
local mainGui = nil
local FlashScreenController = {}

local function Flash(mode: string, overrideFadeTime: number?)
    local settings = FlashScreenConfig.Modes[mode]
    if not settings then
        warn(`FlashScreen: unknown mode "{mode}"`)
        return
    end

    local frame = Instance.new("Frame")
    frame.BackgroundColor3 = settings.Color
    frame.BorderSizePixel = 0
    frame.Size = UDim2.new(1, 0, 1, 0)
    frame.ZIndex = 1000
    frame.Parent = mainGui

    for _, soundName in settings.Sounds do
        SoundController.PlayLocalSound(SoundService.SFX:FindFirstChild(soundName))
    end
    task.wait(settings.HoldDuration)

    local fadeTime = overrideFadeTime or settings.FadeDuration
    local fadeTween = TweenService:Create(frame, TweenInfo.new(fadeTime), { BackgroundTransparency = 1 })
    fadeTween.Completed:Once(function()
        frame:Destroy()
    end)
    fadeTween:Play()
end

-- Yields for the mode's hold duration.
FlashScreenController.Flash = Flash

function FlashScreenController.Start()
    mainGui = UIRef.Main()

    Net:Connect(RemoteConfig.UIEffects.FlashScreen.Name, Flash)
end

return FlashScreenController
