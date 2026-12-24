--!strict
--[[
	RevealSunburst

	The sunburst behind the weapon while it's on show, built from the layers in
	GunRevealConfig.LOOK.SUNBURST: soft glows and a fan of rays, turning. Rays
	are beams rather than an image: a ray texture made for additive particles
	shows its black square in a BillboardGui.

	Reads from Shared.Assets.WeaponReveal: Sunburst (a Part with an Attachment
	"Origin" and a NumberValue "RayOpacity"), Ray (a Beam) and Glow.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

--//Configs
local REVEAL = require(ReplicatedStorage.Shared.Configs.GunRevealConfig)

--//Modules
local RevealParts = require(script.Parent.RevealParts)

local LOOK = REVEAL.LOOK

type Glow = { Gui: BillboardGui, Image: ImageLabel, Spin: number, Transparency: number, Size: number }
type Ray = { Tip: Attachment, Beam: Beam, Offset: Vector3, Width: number }
export type Sunburst = { Anchor: BasePart, Glows: { Glow }, Rays: { Ray }, Opacity: NumberValue }

local RevealSunburst = {}

local function addGlow(anchor: BasePart, layer: any): Glow
	local part = RevealParts.Clone("Glow")
	local gui = part.Gui
	gui.Parent = anchor
	part:Destroy()
	local image = RevealParts.StyleGlow(gui, layer.Size, layer.Color, layer.Offset)
	return { Gui = gui, Image = image, Spin = layer.Spin, Transparency = layer.Transparency, Size = layer.Size }
end

local function addRay(anchor: BasePart, origin: Attachment, layer: any, index: number): Ray
	local angle = 2 * math.pi * index / layer.Count
	local length = layer.Size * 0.5 * (if index % 2 == 0 then 1 else layer.ShortShare)
	local tip = origin:Clone()
	tip.Name = "Tip"
	tip.Parent = anchor
	local beam = RevealParts.Clone("Ray")
	beam.Attachment0 = origin
	beam.Attachment1 = tip
	beam.Color = ColorSequence.new(layer.Color)
	beam.Parent = anchor
	return {
		Tip = tip,
		Beam = beam,
		Offset = Vector3.new(math.cos(angle), math.sin(angle), 0) * length,
		Width = length * layer.Width,
	}
end

-- A ray's fade from the middle to its tip, `opacity` (0 to 1) of the way in.
local function rayFade(opacity: number): NumberSequence
	local points = {}
	for index, stop in LOOK.RAY_OPACITY do
		points[index] = NumberSequenceKeypoint.new(stop.At, 1 - opacity * stop.Opacity)
	end
	return NumberSequence.new(points)
end

-- Hidden until Fade.
function RevealSunburst.new(parent: Instance, position: Vector3): Sunburst
	local anchor = RevealParts.Place("Sunburst", parent, position)
	local glows, rays = {}, {}
	for _, layer in LOOK.SUNBURST do
		if layer.Kind == "Rays" then
			for index = 1, layer.Count do
				table.insert(rays, addRay(anchor, anchor.Origin, layer, index))
			end
		else
			table.insert(glows, addGlow(anchor, layer))
		end
	end
	-- One fade shared across the fan, only updated while it changes.
	anchor.RayOpacity.Changed:Connect(function(opacity)
		local fade = rayFade(opacity)
		for _, ray in rays do
			ray.Beam.Transparency = fade
		end
	end)
	return { Anchor = anchor, Glows = glows, Rays = rays, Opacity = anchor.RayOpacity }
end

-- At `grow` of its size, turned `angle` degrees.
function RevealSunburst.Place(sunburst: Sunburst, grow: number, angle: number)
	local anchor = sunburst.Anchor
	anchor.CFrame = CFrame.new(anchor.Position) * CFrame.Angles(0, 0, math.rad(angle))
	for _, ray in sunburst.Rays do
		ray.Tip.Position = ray.Offset * grow
		ray.Beam.Width1 = ray.Width * grow
	end
	for _, glow in sunburst.Glows do
		glow.Gui.Size = UDim2.fromScale(glow.Size * grow, glow.Size * grow)
		glow.Image.Rotation = angle * glow.Spin
	end
end

function RevealSunburst.Fade(sunburst: Sunburst, visible: boolean, duration: number)
	local info = TweenInfo.new(duration)
	TweenService:Create(sunburst.Opacity, info, { Value = if visible then 1 else 0 }):Play()
	for _, glow in sunburst.Glows do
		TweenService:Create(glow.Image, info, { ImageTransparency = if visible then glow.Transparency else 1 }):Play()
	end
end

return RevealSunburst
