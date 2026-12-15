--[[
	HuntRevealHype

	How hard a reveal hits, by rarity (HuntConfig.REVEAL_HYPE). Every rarity
	gets a sting when the name lands; the listed ones (Legendary and up) also
	get a longer zoom, a screen flash in the rarity's colour and a sunburst
	spinning behind the name (the RayBackground UI effect, tinted), and the
	top ones the confetti shower and a cheer.

	Reads from StarterGui.HuntGui:
	  Flash    Frame (hidden, full screen, behind the card)
	  Reveal   AnimalName (TextLabel) - tagged RayBackground while it spins
]]

--//Services
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local Tags = require(ReplicatedStorage.Shared.Configs.Tags)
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
	Rays: boolean,
	Confetti: boolean,
	Sound: string,
	Cheer: string?,
}

local flash: GuiObject
local nameLabel: GuiObject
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

-- The sunburst behind the name, in `color`. RayBackground reads its Ray*
-- attributes when the tag goes on.
local function SpinRays(color: Color3)
	nameLabel:SetAttribute("RayImageColor", color)
	nameLabel:SetAttribute("RaySpread", HuntConfig.REVEAL_RAYS_SPREAD)
	nameLabel:SetAttribute("RayPeriod", HuntConfig.REVEAL_RAYS_PERIOD)
	CollectionService:AddTag(nameLabel, Tags.RayBackground)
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
	nameLabel = revealFrame:WaitForChild("AnimalName") :: GuiObject
	HuntRevealHype.Clear()
end

-- How long the reveal's zoom (and so its spelling) takes for `rarity`.
function HuntRevealHype.ZoomTime(rarity: string?): number
	local hype = For(rarity)
	return if hype then hype.ZoomTime else HuntConfig.REVEAL_ZOOM_TIME
end

-- The name landing: the sting, and everything else `rarity` has coming.
function HuntRevealHype.Play(rarity: string?, color: Color3)
	local hype = For(rarity)
	PlaySounds(hype)
	if not hype then
		return
	end
	HuntRevealHype.Flash(color, hype.Flash)
	if hype.Rays then
		SpinRays(color)
	end
	if hype.Confetti then
		ConfettiController.Play()
	end
end

function HuntRevealHype.Clear()
	CollectionService:RemoveTag(nameLabel, Tags.RayBackground)
	if flashTween then
		flashTween:Cancel()
		flashTween = nil
	end
	flash.Visible = false
end

return HuntRevealHype
