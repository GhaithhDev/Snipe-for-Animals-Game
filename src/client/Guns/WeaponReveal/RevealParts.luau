--!strict
--[[
	RevealParts

	The gun reveal's effects, cloned from templates built in Studio and given
	their colours and sizes from GunRevealConfig: the dark backdrop, soft glows,
	rings of light and the ring at the player's feet.

	Reads from Shared.Assets.WeaponReveal:
	  Backdrop      Part with a BillboardGui "Gui" holding a Frame "Fill" (with a UIGradient)
	  Glow, Ring    Part with a BillboardGui "Gui" holding an ImageLabel "Image"
	  LandRing      flat neon cylinder
	  Core, ChargeShell, Sunburst, Ray, Trail, LandSparks   (RevealCore, RevealCharge,
	                RevealSunburst, RevealFinale and RevealEffects)
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

--//Configs
local REVEAL = require(ReplicatedStorage.Shared.Configs.GunRevealConfig)

--//Modules
local RevealCamera = require(script.Parent.RevealCamera)

local LOOK = REVEAL.LOOK

local RevealParts = {}

local function templates(): Instance?
	return ReplicatedStorage.Shared.Assets:FindFirstChild("WeaponReveal")
end

-- The templates have reached this client.
function RevealParts.AreReady(): boolean
	return templates() ~= nil
end

-- A copy of the `name` template, unparented.
function RevealParts.Clone(name: string): any
	local folder = templates()
	local template = folder and folder:FindFirstChild(name)
	assert(template, `[RevealParts] Shared.Assets.WeaponReveal has no {name}`)
	return template:Clone()
end

-- A copy of the `name` part, placed at `position`.
function RevealParts.Place(name: string, parent: Instance, position: Vector3): any
	local part = RevealParts.Clone(name)
	part.CFrame = CFrame.new(position)
	part.Parent = parent
	return part
end

-- The showcase's backdrop, see-through until faded in. Returns its Frame.
function RevealParts.Backdrop(parent: Instance, position: Vector3): Frame
	local gui = RevealParts.Place("Backdrop", parent, position).Gui
	gui.Size = UDim2.fromScale(LOOK.BACKDROP_SIZE.X, LOOK.BACKDROP_SIZE.Y)
	gui.Fill.UIGradient.Color = ColorSequence.new(LOOK.BACKDROP_TOP, LOOK.BACKDROP_BOTTOM)
	gui.Fill.BackgroundTransparency = 1
	return gui.Fill
end

-- Sets a glow or ring's BillboardGui to `size` studs across in `color`, moved
-- `offset` studs toward the camera, and hides it. Returns its image, to fade in.
function RevealParts.StyleGlow(gui: any, size: number, color: Color3, offset: number): ImageLabel
	gui.Size = UDim2.fromScale(size, size)
	gui.Brightness = LOOK.BRIGHTNESS
	gui.StudsOffsetWorldSpace = RevealCamera.TOWARD * offset
	gui.Image.ImageColor3 = color
	gui.Image.ImageTransparency = 1
	return gui.Image
end

-- A ring of light that swells from nothing to `size` studs and fades.
function RevealParts.RingPulse(parent: Instance, centre: Vector3, size: number, color: Color3)
	local anchor = RevealParts.Place("Ring", parent, centre + RevealCamera.TOWARD * LOOK.RING_OFFSET)
	local image = RevealParts.StyleGlow(anchor.Gui, size, color, 0)
	image.ImageTransparency = 0
	image.Size = UDim2.fromScale(LOOK.RING_START_SCALE, LOOK.RING_START_SCALE)
	local info = TweenInfo.new(REVEAL.SHOCKWAVE_TIME, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
	TweenService:Create(image, info, { Size = UDim2.fromScale(1, 1), ImageTransparency = 1 }):Play()
	task.delay(REVEAL.SHOCKWAVE_TIME, function()
		anchor:Destroy()
	end)
end

-- The ring that sweeps out along the ground at `feet` as the weapon lands.
function RevealParts.LandRing(parent: Instance, feet: Vector3)
	local disc = RevealParts.Clone("LandRing")
	disc.Color = REVEAL.GLOW_COLOR
	-- A cylinder runs along its X axis; stood up so that's the vertical.
	disc.CFrame = CFrame.new(feet) * CFrame.Angles(0, 0, math.pi / 2)
	disc.Parent = parent
	local info = TweenInfo.new(REVEAL.SHOCKWAVE_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(disc, info, {
		Size = Vector3.new(disc.Size.X, REVEAL.LAND_RING_SIZE, REVEAL.LAND_RING_SIZE),
		Transparency = 1,
	}):Play()
	task.delay(REVEAL.SHOCKWAVE_TIME, function()
		disc:Destroy()
	end)
end

return RevealParts
