--[[
	HuntRevealHype

	How hard a reveal hits, by rarity (HuntConfig.REVEAL_HYPE). Every rarity
	gets a sunburst turning behind the animal (Rays: translucent white beams, up
	from the egg on) and, when the name lands, a sting and a sprinkle of
	confetti. The listed ones (Legendary and up) also get a longer zoom and a
	screen flash in the rarity's colour, and the top ones the full confetti
	shower and a cheer.

	Reads from StarterGui.HuntGui:
	  Flash    Frame (hidden, full screen, behind the card)
]]

--//Services
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

--//Configs
local HuntConfig = require(ReplicatedStorage.Shared.Configs.HuntConfig)

--//Packages
local TweenUtils = require(ReplicatedStorage.Shared.Packages.TweenUtils)

--//Controllers
local ConfettiController = require(script.Parent.Parent.Confetti.ConfettiController)

--//Modules
local HuntSounds = require(script.Parent.HuntSounds)


local HuntRevealHype = {}

type Hype = {
	ZoomTime: number,
	Flash: number,
	Confetti: boolean,
	Sound: string,
	Cheer: string?,
}

local flash: GuiObject
local rayAnchor: Attachment?
local flashTween: Tween? = nil

local function For(rarity: string?): Hype?
	return rarity and (HuntConfig.REVEAL_HYPE :: any)[rarity] or nil
end

-- The full-screen flash in `color`, from `from` transparency, fading out.
function HuntRevealHype.Flash(color: Color3, from: number)
	if flashTween then
		flashTween:Cancel()
	end
	flash.BackgroundColor3 = color
	flash.BackgroundTransparency = from
	flash.Visible = true
	local fade = TweenUtils.Play(flash, HuntConfig.REVEAL_FLASH_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, {
		BackgroundTransparency = 1,
	})
	flashTween = fade
	fade.Completed:Once(function(state)
		if state == Enum.PlaybackState.Completed then
			flash.Visible = false
		end
	end)
end

-- The sunburst behind `animal`, turned to the camera every frame until Clear.
-- `growing` keeps it sized to a model that changes size (the climbing egg).
function HuntRevealHype.Rays(animal: Model, growing: boolean?)
	HuntRevealHype.Clear()
	local box, size = animal:GetBoundingBox()
	local radius = size.Magnitude * 0.5
	local anchor = Instance.new("Attachment")
	anchor.Name = "RewardSunburst"
	anchor.Parent = workspace.Terrain
	rayAnchor = anchor

	-- Each tapered beam fades out before its outer edge.
	local count = 14
	local reach = math.max(size.X, size.Y, size.Z) * HuntConfig.REVEAL_RAYS_SPREAD * 1.45
	local fade = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.48),
		NumberSequenceKeypoint.new(0.32, 0.56),
		NumberSequenceKeypoint.new(0.65, 0.83),
		NumberSequenceKeypoint.new(1, 1),
	})
	local spokes = {}
	for i = 1, count do
		local angle = 2 * math.pi * i / count
		local tip = Instance.new("Attachment")
		tip.Parent = anchor
		local beam = Instance.new("Beam")
		beam.Attachment0 = anchor
		beam.Attachment1 = tip
		beam.Width0 = 0
		beam.FaceCamera = true
		beam.Segments = 12
		beam.Color = ColorSequence.new(Color3.new(1, 1, 1))
		beam.Transparency = fade
		beam.LightInfluence = 0
		beam.LightEmission = 0
		beam.Parent = anchor
		local length = reach * (if i % 2 == 0 then 1 else 0.85)
		table.insert(spokes, {tip = tip, beam = beam, offset = Vector3.new(math.cos(angle), math.sin(angle), 0) * length, width = length * 0.22})
	end

	local start = os.clock()
	local lastFactor = 0
	local function update()
		local camera = workspace.CurrentCamera
		if not camera then return end
		local growth = 1
		if growing and animal.Parent then
			local current, bounds = animal:GetBoundingBox()
			box = current
			growth = bounds.Magnitude / math.max(size.Magnitude, .001)
		end
		local eye = camera.CFrame.Position
		local delta = box.Position - eye
		local depth = delta:Dot(camera.CFrame.LookVector)
		if depth <= 0 then return end
		-- Rotate a single camera-facing plane beyond the animal's bounding sphere.
		local factor = 1 + (radius * growth + 0.1) / depth
		local angle = (os.clock() - start) * 2 * math.pi / HuntConfig.REVEAL_RAYS_PERIOD
		anchor.WorldCFrame = CFrame.new(eye + delta * factor) * camera.CFrame.Rotation * CFrame.Angles(0, 0, -angle)
		factor *= growth
		if math.abs(factor - lastFactor) > 0.001 then
			lastFactor = factor
			for _, spoke in spokes do
				spoke.tip.Position = spoke.offset * factor
				spoke.beam.Width1 = spoke.width * factor
			end
		end
	end
	update()
	RunService:BindToRenderStep("HuntRewardRays", Enum.RenderPriority.Camera.Value + 5, update)
end

local function PlaySounds(hype: Hype?)
	HuntSounds.Play(if hype then hype.Sound else HuntConfig.REVEAL_SOUND)
	local cheer = hype and hype.Cheer
	if cheer then
		task.delay(HuntConfig.CHEER_DELAY, HuntSounds.Play, cheer)
	end
end

function HuntRevealHype.Bind(gui: ScreenGui, revealFrame: GuiObject)
	flash = gui:WaitForChild("Flash") :: GuiObject
	HuntRevealHype.Clear()
end

-- How long the reveal's zoom (and so its spelling) takes for `rarity`.
function HuntRevealHype.ZoomTime(rarity: string?): number
	local hype = For(rarity)
	return if hype then hype.ZoomTime else HuntConfig.REVEAL_ZOOM_TIME
end

-- The name landing: the sting, and everything else `rarity` has coming.
function HuntRevealHype.Play(rarity: string?, color: Color3, animal: Model?)
	local hype = For(rarity)
	PlaySounds(hype)
	if hype then HuntRevealHype.Flash(color, hype.Flash) end
	if hype and hype.Confetti then
		ConfettiController.Play()
	elseif animal then
		local gui = flash.Parent
		if not gui then return end
		local layer = Instance.new("Frame")
		layer.Name = "RewardConfetti"
		layer.BackgroundTransparency = 1
		layer.Size = UDim2.fromScale(1, .81)
		layer.Position = UDim2.fromScale(0,.088)
		layer.ClipsDescendants = true
		layer.ZIndex = 0
		layer.Parent = gui
		Debris:AddItem(layer, 2.2)
		for i=1,36 do
			local piece = Instance.new("Frame")
			piece.BorderSizePixel = 0
			piece.BackgroundColor3 = if i%3==0 then color else Color3.fromRGB(255,190+i%4*16,75)
			piece.Size = UDim2.fromOffset(6+i%5,4+i%4)
			local x = (i*.618)%1
			piece.Position = UDim2.fromScale(x,-.04-(i%6)*.065)
			piece.Parent = layer
			TweenUtils.Play(piece,1.4+(i%7)*.12,Enum.EasingStyle.Linear,Enum.EasingDirection.Out,{
				Position=UDim2.fromScale(x+.09*math.sin(i),1.1), Rotation=360+i*11, BackgroundTransparency=.6})
		end
	end
end

function HuntRevealHype.Clear()
	RunService:UnbindFromRenderStep("HuntRewardRays")
	local particles = flash.Parent and flash.Parent:FindFirstChild("RewardConfetti")
	if particles then particles:Destroy() end
	if rayAnchor then
		rayAnchor:Destroy()
		rayAnchor = nil
	end
	if flashTween then
		flashTween:Cancel()
		flashTween = nil
	end
	flash.Visible = false
end

return HuntRevealHype
