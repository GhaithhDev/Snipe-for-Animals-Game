--!strict
--[[
	RevealCore

	The light at the heart of the gun reveal, behind the weapon: it swells and
	throbs through the charge, bursts into a flare and sparks as the weapon is
	revealed, then leaves twinkles hanging round it until the finale.

	Reads Shared.Assets.WeaponReveal.Core: a Part with a BillboardGui "Gui" (a
	glow), a PointLight "Light", and the ParticleEmitters "Sparks" and
	"Twinkles" (both disabled).
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

--//Configs
local REVEAL = require(ReplicatedStorage.Shared.Configs.GunRevealConfig)

--//Modules
local RevealParts = require(script.Parent.RevealParts)

local LOOK = REVEAL.LOOK

export type Core = {
	Part: BasePart,
	Glow: ImageLabel,
	Light: PointLight,
	Sparks: ParticleEmitter,
	Twinkles: ParticleEmitter,
}

local RevealCore = {}

function RevealCore.new(parent: Instance, position: Vector3): Core
	local part = RevealParts.Place("Core", parent, position)
	part.Light.Color = REVEAL.GLOW_COLOR
	part.Light.Range = LOOK.LIGHT_RANGE
	part.Light.Brightness = 0
	part.Sparks.Color = ColorSequence.new(REVEAL.BURST_COLOR)
	part.Twinkles.Color = ColorSequence.new(REVEAL.RAY_COLOR)
	part.Twinkles.Rate = LOOK.TWINKLE_RATE
	return {
		Part = part,
		Glow = RevealParts.StyleGlow(part.Gui, LOOK.CHARGE_GLOW_SIZE, REVEAL.CHARGE_COLOR, LOOK.CORE_OFFSET),
		Light = part.Light,
		Sparks = part.Sparks,
		Twinkles = part.Twinkles,
	}
end

-- Every frame of the charge: `alpha` through it, `elapsed` seconds in.
function RevealCore.Charge(core: Core, alpha: number, elapsed: number)
	local throbSpeed = LOOK.CHARGE_THROB_START + (LOOK.CHARGE_THROB_END - LOOK.CHARGE_THROB_START) * alpha
	local throb = 1 - LOOK.CHARGE_THROB * (1 - math.sin(elapsed * throbSpeed))
	core.Glow.ImageTransparency = 1 - LOOK.CHARGE_GLOW_OPACITY * alpha
	core.Glow.Size = UDim2.fromScale(alpha * throb, alpha * throb)
	core.Light.Brightness = LOOK.LIGHT_BRIGHTNESS * LOOK.LIGHT_CHARGE_SHARE * alpha
end

-- One bright flare, sparks flying, and the twinkles start.
function RevealCore.Burst(core: Core)
	local flare = TweenInfo.new(REVEAL.FADE_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(core.Glow, flare, {
		ImageTransparency = 1,
		Size = UDim2.fromScale(LOOK.FLARE_SCALE, LOOK.FLARE_SCALE),
	}):Play()
	core.Light.Brightness = LOOK.LIGHT_BRIGHTNESS * LOOK.LIGHT_FLARE
	TweenService:Create(core.Light, TweenInfo.new(REVEAL.FADE_TIME), { Brightness = LOOK.LIGHT_BRIGHTNESS }):Play()
	core.Sparks:Emit(REVEAL.BURST_PARTICLES)
	-- Twinkles come from all round the weapon.
	core.Part.Size = Vector3.one * REVEAL.DISPLAY_SIZE
	core.Twinkles.Enabled = true
end

function RevealCore.FadeOut(core: Core)
	core.Twinkles.Enabled = false
	TweenService:Create(core.Light, TweenInfo.new(REVEAL.FADE_TIME), { Brightness = 0 }):Play()
end

return RevealCore
