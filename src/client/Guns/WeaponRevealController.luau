--[[
	WeaponRevealController

	The cutscene after buying a gun (GunRevealConfig), wherever the player is.
	Ported from Kill Zombies. Movement locks and the camera moves to look along
	world -Z at a spot on the player's +Z side, where the weapon will show; it stays still
	(apart from shakes) until the end. Then:

	  1. Charge: the world dims, the weapon appears as a dark silhouette,
	     energy is sucked into it, and it spins faster and faster to a
	     quickening, rising beat while the camera creeps in and shakes harder,
	     then freezes for a beat.
	  2. Reveal: a soft flash (WeaponReveal.Flash), a boom and a camera kick;
	     the weapon punches up into its glowing colours with a shockwave,
	     turning light rays and a beam behind it, over a dark backdrop.
	  3. Showcase: the weapon sways, tilted, in the middle of the screen with
	     WeaponReveal.Banner ("NEW WEAPON!" and its name) at the top. After
	     CONTINUE_DELAY, WeaponReveal.Continue at the bottom asks for any
	     input, and the showcase waits for it.
	  4. Finale: the weapon streaks into the player's hand, a ring bursts at
	     their feet, confetti.

	The server equips the weapon at the purchase, so the real model is already
	in hand: it's hidden on this client until the flying one lands.

	The game's screen steps aside for all of it: the HUD (a HideHUDController
	hold), Main (and a popup's blur), the backpack, the top bar and the core
	UI go, popups are blocked, and black bars slide in, all given back as it
	ends however it ends. The glows, rays, rings and
	sparkles are camera-facing BillboardGuis and particles on VFX textures
	(REVEAL.LOOK), not neon parts.

	Authored in Studio: StarterGui.WeaponReveal, a ScreenGui one above Main
	(disabled; enabled while a reveal plays) holding Banner, a hidden
	CanvasGroup with a UIScale and Title and WeaponName TextLabels; Continue, a
	hidden TextLabel; and Flash, a full-screen white Frame (a copy of
	Main.ClearFlash).

	A new purchase replaces a reveal still playing. It's skipped while something
	else has the screen (a hunt, or anything blocking popups) or the camera; the
	weapon is simply in hand.
]]

--//Services
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local StarterGui = game:GetService("StarterGui")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

--//Configs
local GunsConfig = require(ReplicatedStorage.Shared.Configs.GunsConfig)
local REVEAL = require(ReplicatedStorage.Shared.Configs.GunRevealConfig)

--//Packages
local MovementLock = require(ReplicatedStorage.Shared.Packages.MovementLock)
local ScriptedCamera = require(ReplicatedStorage.Shared.Packages.ScriptedCamera)

--//Controllers
local RevealEffects = require(script.Parent.RevealEffects)
local Tint = require(script.Parent.RevealTint)
local BlackBars = require(script.Parent.Parent.UIEffects.BlackBars)
local ConfettiController = require(script.Parent.Parent.Confetti.ConfettiController)
local InventoryController = require(script.Parent.Parent.Inventory.InventoryController)
local HideHUDController = require(script.Parent.Parent.UI.HideHUDController)
local PopupController = require(script.Parent.Parent.UI.PopupController)
local PressPrompt = require(script.Parent.Parent.UI.PressPrompt)
local UIRef = require(script.Parent.Parent.UI.UIRef)

local localPlayer = Players.LocalPlayer

local LOOK = REVEAL.LOOK
local CAMERA_STEP = "WeaponRevealCamera"
local WEAPON_ID_ATTRIBUTE = GunsConfig.GUN_ATTRIBUTE
-- A weapon lies with its barrel (Handle +Y) across the view and its top up.
local DISPLAY_ROTATION = CFrame.fromMatrix(Vector3.zero, Vector3.zAxis, Vector3.xAxis, Vector3.yAxis)
local UP = Vector3.new(0, 1, 0)
-- The showcase weapon leans this way as it sways.
local SHOW_TILT = CFrame.Angles(0, 0, math.rad(REVEAL.SHOW_TILT))
local POPUP_BLUR = "PopupBlur"
-- The camera looks along -Z; things toward it are +Z.
local TOWARD_CAMERA = Vector3.new(0, 0, 1)

local WeaponRevealController = {}

local session = 0
local cameraTarget: CFrame? = nil
-- Where the camera was before the first reveal took it, to ease back to.
local restoreView: CFrame? = nil
local banner: CanvasGroup? = nil
local revealGui: ScreenGui? = nil
local continuePrompt = PressPrompt.new({
	Text = REVEAL.CONTINUE_TEXT,
	TouchText = REVEAL.CONTINUE_TEXT_TOUCH,
	FadeTime = REVEAL.CONTINUE_FADE_TIME,
	PulseSpeed = REVEAL.CONTINUE_PULSE_SPEED,
	PulseSize = REVEAL.CONTINUE_PULSE_SIZE,
	Sound = REVEAL.CONTINUE_SOUND,
})
local flash: Frame? = nil
-- Where Main.WeaponReveal was placed in Studio (it's moved below the bars).
local bannerHome: UDim2? = nil
-- What the screen hold took away, to give back (nil while nothing is held).
local screenHeld: { CoreGui: { Enum.CoreGuiType }, Main: ScreenGui?, Blur: BlurEffect?, Modal: boolean }? = nil

local function eased(alpha: number, style: Enum.EasingStyle, direction: Enum.EasingDirection?): number
	return TweenService:GetValue(alpha, style, direction or Enum.EasingDirection.Out)
end

-- Calls step(alpha, dt) every frame for `duration`, alpha 0 to 1. Returns
-- false early if a newer reveal took over.
local function animate(mySession: number, duration: number, step: (number, number) -> ()): boolean
	local start = os.clock()
	local last = start
	while true do
		if session ~= mySession then
			return false
		end
		local now = os.clock()
		local alpha = if duration > 0 then math.min(1, (now - start) / duration) else 1
		step(alpha, now - last)
		last = now
		if alpha >= 1 then
			return true
		end
		RunService.RenderStepped:Wait()
	end
end

local function effectPart(shape: Enum.PartType, color: Color3, transparency: number): BasePart
	local part = Instance.new("Part")
	part.Shape = shape
	part.Material = Enum.Material.Neon
	part.Color = color
	part.Transparency = transparency
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	return part
end

-- A flat disc that sweeps out to `size` across `normal` and fades away (the
-- landing ring at the feet, seen from above).
local function shockwave(parent: Instance, centre: Vector3, normal: Vector3, size: number, color: Color3, duration: number)
	local disc = effectPart(Enum.PartType.Cylinder, color, 0.15)
	-- A cylinder runs along its X axis; turned so that's the normal.
	disc.CFrame = CFrame.lookAt(centre, centre + normal) * CFrame.Angles(0, math.pi / 2, 0)
	disc.Size = Vector3.new(0.15, 1, 1)
	disc.Parent = parent
	local info = TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(disc, info, { Size = Vector3.new(0.15, size, size), Transparency = 1 }):Play()
	task.delay(duration, function()
		disc:Destroy()
	end)
end

-- An anchor in the world for billboards and emitters.
local function anchorAt(parent: Instance, position: Vector3): BasePart
	local part = Instance.new("Part")
	part.Name = "RevealAnchor"
	part.Size = Vector3.one * 0.1
	part.Transparency = 1
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.CFrame = CFrame.new(position)
	part.Parent = parent
	return part
end

-- The showcase's backdrop: a camera-facing billboard of a dark gradient at
-- `position`, LOOK.BACKDROP_SIZE studs, starting see-through. Returns its
-- Frame, for fading.
local function makeBackdrop(parent: Instance, position: Vector3): Frame
	local gui = Instance.new("BillboardGui")
	gui.Name = "ShowcaseBackdrop"
	gui.Size = UDim2.fromScale(LOOK.BACKDROP_SIZE.X, LOOK.BACKDROP_SIZE.Y)
	gui.LightInfluence = 0
	gui.Parent = anchorAt(parent, position)
	local frame = Instance.new("Frame")
	frame.BorderSizePixel = 0
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundColor3 = Color3.new(1, 1, 1)
	frame.BackgroundTransparency = 1
	frame.Parent = gui
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = 90
	gradient.Color = ColorSequence.new(LOOK.BACKDROP_TOP, LOOK.BACKDROP_BOTTOM)
	gradient.Parent = frame
	return frame
end

-- A camera-facing glowing image `size` studs across, drawn behind what's in
-- front of it (ZOffset pushes it toward or away from the camera).
local function glowImage(anchor: BasePart, image: string, size: number, color: Color3, zOffset: number): (BillboardGui, ImageLabel)
	local gui = Instance.new("BillboardGui")
	gui.Name = "RevealGlow"
	gui.Size = UDim2.fromScale(size, size)
	gui.LightInfluence = 0
	gui.Brightness = LOOK.BRIGHTNESS
	gui.AlwaysOnTop = false
	gui.ResetOnSpawn = false
	gui.StudsOffsetWorldSpace = Vector3.new(0, 0, 0)
	gui.Adornee = anchor
	local label = Instance.new("ImageLabel")
	label.BackgroundTransparency = 1
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.fromScale(0.5, 0.5)
	label.Size = UDim2.fromScale(1, 1)
	label.Image = image
	label.ImageColor3 = color
	label.ImageTransparency = 1
	label.Parent = gui
	gui.Parent = anchor
	-- BillboardGui has no ZOffset in studs; the anchor's own place does it.
	if zOffset ~= 0 then
		gui.StudsOffsetWorldSpace = TOWARD_CAMERA * zOffset
	end
	return gui, label
end

-- A ring image that swells from nothing to `size` studs and fades.
local function ringPulse(parent: Instance, centre: Vector3, size: number, color: Color3, duration: number)
	local anchor = anchorAt(parent, centre + TOWARD_CAMERA * 0.5)
	local gui, label = glowImage(anchor, LOOK.RING_IMAGE, size, color, 0)
	label.ImageTransparency = 0
	label.Size = UDim2.fromScale(0.05, 0.05)
	local info = TweenInfo.new(duration, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
	TweenService:Create(label, info, { Size = UDim2.fromScale(1, 1), ImageTransparency = 1 }):Play()
	task.delay(duration, function()
		gui:Destroy()
		anchor:Destroy()
	end)
end

-- A particle emitter on `anchor` with the look's common settings.
local function emitter(anchor: BasePart, texture: string, color: Color3): ParticleEmitter
	local particles = Instance.new("ParticleEmitter")
	particles.Texture = texture
	particles.Color = ColorSequence.new(color)
	particles.LightEmission = 1
	particles.LightInfluence = 0
	particles.Enabled = false
	particles.Parent = anchor
	return particles
end

------------------------------------------------------------------------
-- Movement, camera and the weapon in hand
------------------------------------------------------------------------

local function lockMovement(_humanoid: Humanoid)
	MovementLock.Lock(CAMERA_STEP)
end

local function unlockMovement()
	MovementLock.Unlock(CAMERA_STEP)
end

-- The reveal writes cameraTarget; ScriptedCamera puts it on the camera.
local function takeCamera()
	local camera = Workspace.CurrentCamera
	cameraTarget = camera.CFrame
	restoreView = camera.CFrame
	ScriptedCamera.Bind(CAMERA_STEP, function()
		return cameraTarget
	end)
end

local function releaseCamera()
	RevealEffects.Reset()
	ScriptedCamera.Unbind(CAMERA_STEP)
	restoreView = nil
	cameraTarget = nil
end

-- How far from `from` along `direction` before the world gets in the way
-- (characters ignored), up to `distance`.
local function clearDistance(from: Vector3, direction: Vector3, distance: number, character: Model): number
	local exclude = {}
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(exclude, player.Character)
		end
	end
	table.insert(exclude, character)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = exclude
	params.RespectCanCollide = true
	local hit = Workspace:Raycast(from, direction * distance, params)
	return if hit then math.max(hit.Distance - REVEAL.CAMERA_WALL_GAP, 0) else distance
end

-- Takes the game's screen away for the reveal: the HUD, Main, the backpack,
-- the top bar and the core UI, with black bars in their place.
local function holdScreen()
	if screenHeld then
		return
	end
	local held = { CoreGui = {}, Main = nil :: ScreenGui?, Blur = nil :: BlurEffect?, Modal = false }
	screenHeld = held
	for _, coreGuiType in REVEAL.HIDDEN_CORE_GUI do
		if StarterGui:GetCoreGuiEnabled(coreGuiType) then
			StarterGui:SetCoreGuiEnabled(coreGuiType, false)
			table.insert(held.CoreGui, coreGuiType)
		end
	end
	-- Main goes (a popup's blur with it); the reveal's own layer, which holds
	-- the banner, the prompt and the flash, takes its place.
	local playerGui = localPlayer:FindFirstChildOfClass("PlayerGui")
	local main = playerGui and playerGui:FindFirstChild("Main")
	if main and main:IsA("ScreenGui") and main.Enabled then
		held.Main = main
		main.Enabled = false
	end
	if revealGui then
		revealGui.Enabled = true
	end
	local blur = Lighting:FindFirstChild(POPUP_BLUR)
	if blur and blur:IsA("BlurEffect") and blur.Enabled then
		held.Blur = blur
		blur.Enabled = false
	end
	PopupController.SetBlocked(CAMERA_STEP, true)
	InventoryController.SetBackpackHold(CAMERA_STEP, true)
	HideHUDController.SetHold(CAMERA_STEP, true)
	-- The touch joystick and jump button.
	held.Modal = UserInputService.ModalEnabled
	UserInputService.ModalEnabled = true
	BlackBars.Show()
end

local function releaseScreen()
	local held = screenHeld
	if not held then
		return
	end
	screenHeld = nil
	for _, coreGuiType in held.CoreGui do
		StarterGui:SetCoreGuiEnabled(coreGuiType, true)
	end
	if revealGui then
		revealGui.Enabled = false
	end
	if held.Main then
		held.Main.Enabled = true
	end
	if held.Blur then
		held.Blur.Enabled = true
	end
	InventoryController.SetBackpackHold(CAMERA_STEP, false)
	PopupController.SetBlocked(CAMERA_STEP, false)
	HideHUDController.SetHold(CAMERA_STEP, false)
	UserInputService.ModalEnabled = held.Modal == true
	BlackBars.Hide()
end

-- The parts of the weapon in hand.
local function heldParts(character: Model, weaponId: string): { BasePart }
	local parts = {}
	for _, child in character:GetChildren() do
		if child:IsA("Model") and child:GetAttribute(WEAPON_ID_ATTRIBUTE) == weaponId then
			for _, part in child:GetDescendants() do
				if part:IsA("BasePart") then
					table.insert(parts, part)
				end
			end
		end
	end
	return parts
end

-- Hides (or shows again) this client's view of `parts`.
local function setHidden(parts: { BasePart }, hidden: boolean)
	for _, part in parts do
		part.LocalTransparencyModifier = if hidden then 1 else 0
	end
end

local function flashScreen()
	local frame = flash
	if not frame then
		return
	end
	frame.BackgroundTransparency = REVEAL.FLASH_TRANSPARENCY
	frame.Visible = true
	local fade = TweenService:Create(frame, TweenInfo.new(REVEAL.FLASH_FADE, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		BackgroundTransparency = 1,
	})
	fade.Completed:Once(function(state)
		if state == Enum.PlaybackState.Completed then
			frame.Visible = false
		end
	end)
	fade:Play()
end

------------------------------------------------------------------------
-- The banner and the continue prompt
------------------------------------------------------------------------

local function showBanner(mySession: number, weaponId: string)
	local current = banner
	if not current then
		return
	end
	local title = current:FindFirstChild("Title") :: TextLabel?
	local name = current:FindFirstChild("WeaponName") :: TextLabel?
	if title then
		title.Text = REVEAL.BANNER_TITLE
	end
	if name then
		name.Text = weaponId
	end
	current.GroupTransparency = 0
	-- Below the top black bar, which draws over Main.
	if not bannerHome then
		bannerHome = current.Position
	end
	local home = bannerHome :: UDim2
	local playerGui = localPlayer:FindFirstChildOfClass("PlayerGui")
	local bars = playerGui and playerGui:FindFirstChild("BlackBars")
	local topBar = bars and bars:FindFirstChild("Top")
	local barBottom = if topBar and topBar:IsA("GuiObject") then topBar.Size.Y.Scale else 0
	current.Position = UDim2.new(home.X.Scale, home.X.Offset, math.max(home.Y.Scale, barBottom + REVEAL.BANNER_BAR_GAP), home.Y.Offset)
	current.Visible = true
	local scale = current:FindFirstChildOfClass("UIScale")
	if scale then
		scale.Scale = REVEAL.BANNER_SLAM_SCALE
		TweenService:Create(scale, TweenInfo.new(REVEAL.BANNER_SLAM_TIME, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
			Scale = 1,
		}):Play()
	end
	task.delay(REVEAL.BANNER_SLAM_TIME * 0.5, function()
		if session == mySession then
			RevealEffects.Shake(REVEAL.BANNER_SHAKE)
		end
	end)
end

local function hideBanner(instant: boolean)
	local current = banner
	if not current or not current.Visible then
		return
	end
	if instant then
		current.Visible = false
		return
	end
	local fade = TweenService:Create(current, TweenInfo.new(REVEAL.BANNER_FADE_TIME), { GroupTransparency = 1 })
	fade.Completed:Once(function(state)
		if state == Enum.PlaybackState.Completed then
			current.Visible = false
		end
	end)
	fade:Play()
end

------------------------------------------------------------------------
-- The weapon on show
------------------------------------------------------------------------

-- A copy of the weapon to show, `size` studs along its longest side.
local function displayCopy(weaponId: string, size: number): Model?
	local config = GunsConfig.Guns[weaponId]
	local template = config and ReplicatedStorage.Shared.Assets.Guns:FindFirstChild(weaponId)
	if not template then
		return nil
	end
	local model = template:Clone() :: Model
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.CastShadow = false
		end
	end
	local _, extents = model:GetBoundingBox()
	local longest = math.max(extents.X, extents.Y, extents.Z)
	if longest > 0 then
		model:ScaleTo(model:GetScale() * size / longest)
	end
	return model
end

-- Energy pulled in from all round `centre` while the weapon charges.
local function chargeEmitter(parent: Instance, centre: Vector3): (BasePart, ParticleEmitter)
	local shell = Instance.new("Part")
	shell.Shape = Enum.PartType.Ball
	shell.Size = Vector3.one * REVEAL.CHARGE_RADIUS * 2
	shell.CFrame = CFrame.new(centre)
	shell.Transparency = 1
	shell.Anchored = true
	shell.CanCollide = false
	shell.CanQuery = false
	shell.CanTouch = false
	shell.Parent = parent
	local lifetime = 0.5
	local streaks = Instance.new("ParticleEmitter")
	streaks.Texture = LOOK.CHARGE_TEXTURE
	streaks.Shape = Enum.ParticleEmitterShape.Sphere
	streaks.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
	streaks.ShapeInOut = Enum.ParticleEmitterShapeInOut.Inward
	streaks.Orientation = Enum.ParticleOrientation.VelocityParallel
	streaks.Color = ColorSequence.new(REVEAL.CHARGE_COLOR)
	streaks.LightEmission = 1
	streaks.LightInfluence = 0
	streaks.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 0.08) })
	streaks.Squash = NumberSequence.new(LOOK.CHARGE_STRETCH)
	streaks.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.25, 0), NumberSequenceKeypoint.new(1, 0.1) })
	streaks.Lifetime = NumberRange.new(lifetime)
	streaks.Speed = NumberRange.new(REVEAL.CHARGE_RADIUS / lifetime)
	streaks.Rate = REVEAL.CHARGE_PARTICLE_RATE
	streaks.LockedToPart = true
	streaks.Parent = shell
	return shell, streaks
end

-- The sunburst behind the weapon, in layers (LOOK.SUNBURST): soft glow
-- images and fans of rays turning opposite ways. Rays are drawn as frames
-- (thin bars fading to their tips, in a CanvasGroup) rather than images: a
-- ray texture made for additive particles shows its black square in a
-- BillboardGui. Hidden until the reveal fades them in.
type SunLayer = { Gui: BillboardGui, Item: GuiObject, Spin: number, Transparency: number, Size: number }
type Spoke = { Tip: Attachment, Beam: Beam, Offset: Vector3, Width: number }
type Sunburst = { Anchor: BasePart, Layers: { SunLayer }, Spokes: { Spoke }, Opacity: NumberValue }

local function makeSunburst(parent: Instance, centre: Vector3): Sunburst
	local anchor = anchorAt(parent, centre)
	local layers = {}
	local spokes = {}
	local opacity = Instance.new("NumberValue")
	opacity.Name = "RayOpacity"
	opacity.Parent = anchor
	local origin = Instance.new("Attachment")
	origin.Parent = anchor
	for _, layer in LOOK.SUNBURST do
		if layer.Kind == "Rays" then
			for i = 1, layer.Count do
				local angle = 2 * math.pi * i / layer.Count
				local length = layer.Size * 0.5 * (if i % 2 == 0 then 1 else layer.ShortShare)
				local tip = Instance.new("Attachment")
				tip.Parent = anchor
				local beam = Instance.new("Beam")
				beam.Name = "RevealRay"
				beam.Attachment0 = origin
				beam.Attachment1 = tip
				beam.FaceCamera = true
				beam.Segments = 12
				beam.LightInfluence = 0
				beam.LightEmission = 0
				beam.Color = ColorSequence.new(layer.Color)
				beam.Width0 = 0
				beam.Width1 = 0
				beam.Transparency = NumberSequence.new(1)
				beam.Parent = anchor
				table.insert(spokes, {
					Tip = tip, Beam = beam,
					Offset = Vector3.new(math.cos(angle), math.sin(angle), 0) * length,
					Width = length * layer.Width,
				})
			end
		else
			local gui, label = glowImage(anchor, layer.Image, layer.Size, layer.Color, layer.Offset)
			table.insert(layers, { Gui = gui, Item = label, Spin = layer.Spin, Transparency = layer.Transparency, Size = layer.Size })
		end
	end
	-- Share one fade across the fan, only updating during the entrance and exit.
	opacity.Changed:Connect(function(value)
		local fade = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1 - value * 0.44),
			NumberSequenceKeypoint.new(0.24, 1 - value * 0.5),
			NumberSequenceKeypoint.new(0.52, 1 - value * 0.29),
			NumberSequenceKeypoint.new(0.8, 1 - value * 0.075),
			NumberSequenceKeypoint.new(1, 1),
		})
		for _, spoke in spokes do
			spoke.Beam.Transparency = fade
		end
	end)
	return { Anchor = anchor, Layers = layers, Spokes = spokes, Opacity = opacity }
end

local function placeSunburst(sunburst: Sunburst, grow: number, angle: number)
	local anchor = sunburst.Anchor
	anchor.CFrame = CFrame.new(anchor.Position) * CFrame.Angles(0, 0, math.rad(angle))
	for _, spoke in sunburst.Spokes do
		spoke.Tip.Position = spoke.Offset * grow
		spoke.Beam.Width1 = spoke.Width * grow
	end
	for _, layer in sunburst.Layers do
		layer.Gui.Size = UDim2.fromScale(layer.Size * grow, layer.Size * grow)
		layer.Item.Rotation = angle * layer.Spin
	end
end

local function fadeSunburst(sunburst: Sunburst, visible: boolean, time: number)
	local info = TweenInfo.new(time)
	TweenService:Create(sunburst.Opacity, info, { Value = if visible then 1 else 0 }):Play()
	for _, layer in sunburst.Layers do
		TweenService:Create(layer.Item, info, { ImageTransparency = if visible then layer.Transparency else 1 }):Play()
	end
end

------------------------------------------------------------------------
-- The cutscene
------------------------------------------------------------------------

-- Plays the reveal of `weaponId`.
function WeaponRevealController.Play(weaponId: string)
	-- Blocked by something other than a reveal of our own.
	if not screenHeld and PopupController.IsBlocked() then
		return
	end
	local character = localPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local camera = Workspace.CurrentCamera
	-- Another cutscene has the camera.
	if not character or not humanoid or humanoid.Health <= 0 or not root or (camera.CameraType == Enum.CameraType.Scriptable and not cameraTarget) then
		return
	end
	-- Only once it's sure to play: a reveal it replaces leaves the cleaning up to it.
	session += 1
	local mySession = session

	local folder = Instance.new("Folder")
	folder.Name = "WeaponReveal"
	folder.Parent = Workspace
	local dim = Instance.new("ColorCorrectionEffect")
	dim.Name = "WeaponRevealDim"
	dim.Parent = Lighting
	local display = displayCopy(weaponId, REVEAL.DISPLAY_SIZE)
	local hidingHeld = true
	local died = false
	local continued = false

	-- Hidden every frame, since the camera scripts put the character's
	-- transparency back; the parts are only looked up again when the server
	-- swaps the model in hand.
	local held = heldParts(character, weaponId)
	local swapConnection = character.ChildAdded:Connect(function()
		held = heldParts(character, weaponId)
	end)
	local heldConnection = RunService.Heartbeat:Connect(function()
		if hidingHeld then
			setHidden(held, true)
		end
	end)
	local diedConnection = humanoid.Died:Connect(function()
		died = true
		session += 1
	end)

	local function finish()
		if display then display:Destroy() end
		heldConnection:Disconnect()
		swapConnection:Disconnect()
		diedConnection:Disconnect()
		setHidden(held, false)
		folder:Destroy()
		dim:Destroy()
		-- A newer reveal owns the camera, movement and screens now.
		if session == mySession or died then
			releaseCamera()
			unlockMovement()
			releaseScreen()
			hideBanner(died)
			continuePrompt:Hide()
		end
	end

	local function run()
		lockMovement(humanoid)
		holdScreen()
		if not cameraTarget then
			takeCamera()
		end
		local fromView = cameraTarget :: CFrame
		local startView = restoreView or fromView
		local origin = root.Position

		-- The weapon on the player's +Z side (short of a wall), the camera
		-- further along +Z looking back down -Z at it.
		local weaponAt = clearDistance(origin, TOWARD_CAMERA, REVEAL.WEAPON_DISTANCE, character)
		local weaponPosition = origin + TOWARD_CAMERA * weaponAt + UP * REVEAL.WEAPON_HEIGHT
		local cameraAt = clearDistance(weaponPosition, TOWARD_CAMERA, REVEAL.CAMERA_DISTANCE, character)
		local cameraPosition = weaponPosition + TOWARD_CAMERA * cameraAt + UP * REVEAL.CAMERA_HEIGHT
		local view = CFrame.lookAt(cameraPosition, cameraPosition - TOWARD_CAMERA)

		-- A dark backdrop behind it all, fading in with the dim.
		local backdrop = makeBackdrop(folder, weaponPosition - TOWARD_CAMERA * LOOK.BACKDROP_BEHIND)
		TweenService:Create(backdrop, TweenInfo.new(REVEAL.DIM_TIME), { BackgroundTransparency = LOOK.BACKDROP_TRANSPARENCY }):Play()

		-- The weapon, placed each frame: spinning, at a scale of its full size.
		local spin = 0
		local fullScale = 1
		local boxOffset = CFrame.identity
		local orientation = DISPLAY_ROTATION
		if display then
			local box, bounds = display:GetBoundingBox()
			-- A model built along X instead of Z is turned, so every weapon shows
			-- its long side to the camera.
			if bounds.X > bounds.Z then
				orientation *= CFrame.Angles(0, math.pi / 2, 0)
			end
			boxOffset = box:ToObjectSpace(display:GetPivot())
			fullScale = display:GetScale()
		end
		local function place(position: Vector3, scale: number)
			if not display then
				return
			end
			local clamped = math.max(scale, 0.01)
			display:ScaleTo(fullScale * clamped)
			-- The box offset shrinks with the model.
			local offset = boxOffset.Rotation + boxOffset.Position * clamped
			display:PivotTo(CFrame.new(position) * SHOW_TILT * CFrame.Angles(0, spin, 0) * orientation * offset)
		end

		-- The camera moves to its spot, while the world dims.
		TweenService:Create(dim, TweenInfo.new(REVEAL.DIM_TIME), {
			Brightness = REVEAL.DIM_BRIGHTNESS,
			Saturation = REVEAL.DIM_SATURATION,
		}):Play()
		if not animate(mySession, REVEAL.CAMERA_IN_TIME, function(alpha)
			cameraTarget = fromView:Lerp(view, eased(alpha, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut))
		end) then
			return
		end
		cameraTarget = view

		-- 1. Charge: a dark silhouette, spinning ever faster as energy pours in.
		if display then
			place(weaponPosition, 0.01)
			display.Parent = folder
			Tint.SetGlow(display, REVEAL.SILHOUETTE_COLOR, 0)
		end
		local shell, chargeParticles = chargeEmitter(folder, weaponPosition)
		-- A core of light swelling behind the silhouette as it charges.
		local coreAnchor = anchorAt(folder, weaponPosition)
		local _, coreGlow = glowImage(coreAnchor, LOOK.GLOW_IMAGE, LOOK.CHARGE_GLOW_SIZE, REVEAL.CHARGE_COLOR, -1)
		local light = Instance.new("PointLight")
		light.Color = REVEAL.GLOW_COLOR
		light.Range = LOOK.LIGHT_RANGE
		light.Brightness = 0
		light.Shadows = false
		light.Parent = coreAnchor
		RevealEffects.Push(REVEAL.CHARGE_PUSH, REVEAL.CHARGE_TIME, REVEAL.PEAK_HOLD, REVEAL.CAMERA_OUT_TIME)
		local nextBeat = 0
		local elapsed = 0
		if not animate(mySession, REVEAL.CHARGE_TIME, function(alpha, dt)
			elapsed += dt
			local speed = REVEAL.CHARGE_SPIN_START + (REVEAL.CHARGE_SPIN_END - REVEAL.CHARGE_SPIN_START) * alpha * alpha
			spin += math.rad(speed) * dt
			place(weaponPosition, eased(math.min(1, alpha * 4), Enum.EasingStyle.Back))
			local throb = 0.85 + 0.15 * math.sin(elapsed * (10 + 30 * alpha))
			coreGlow.ImageTransparency = 1 - 0.85 * alpha
			coreGlow.Size = UDim2.fromScale(alpha * throb, alpha * throb)
			light.Brightness = LOOK.LIGHT_BRIGHTNESS * 0.5 * alpha
			if elapsed >= nextBeat then
				nextBeat = elapsed + REVEAL.BEAT_START + (REVEAL.BEAT_END - REVEAL.BEAT_START) * alpha
				RevealEffects.PlaySound(REVEAL.BEAT_SOUND, 1 + REVEAL.BEAT_PITCH_RISE * alpha)
				RevealEffects.Shake(REVEAL.CHARGE_SHAKE * (0.3 + alpha))
			end
		end) then
			return
		end
		chargeParticles.Enabled = false
		task.delay(0.6, function()
			shell:Destroy()
		end)
		-- A beat of stillness at the peak, so the boom lands harder.
		if not animate(mySession, REVEAL.PEAK_HOLD, function()
			place(weaponPosition, 1)
		end) then
			return
		end

		-- 2. Reveal: flash, boom, colour, the camera kicked back.
		flashScreen()
		RevealEffects.Push(REVEAL.KICK_PUSH, REVEAL.KICK_TIME, 0, REVEAL.KICK_RECOVER)
		RevealEffects.PlaySound(REVEAL.REVEAL_SOUND)
		RevealEffects.PlaySound(REVEAL.REVEAL_STING)
		RevealEffects.Shake(REVEAL.REVEAL_SHAKE)
		dim.Brightness = REVEAL.FLASH_BRIGHTNESS
		dim.Saturation = 0
		-- Settles to a softer dim than the charge's, so the weapon and its glow
		-- stand out against the world while it's on show.
		TweenService:Create(dim, TweenInfo.new(REVEAL.FADE_TIME), {
			Brightness = REVEAL.SHOW_BRIGHTNESS,
			Saturation = REVEAL.SHOW_SATURATION,
		}):Play()
		if display then
			Tint.SetGlow(display, REVEAL.GLOW_COLOR, REVEAL.GLOW_TRANSPARENCY)
			Tint.Flash(display, Color3.new(1, 1, 1), REVEAL.FADE_TIME)
		end
		-- The core bursts: one bright flare, rings swelling out, sparks flying.
		TweenService:Create(coreGlow, TweenInfo.new(REVEAL.FADE_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			ImageTransparency = 1,
			Size = UDim2.fromScale(LOOK.FLARE_SCALE, LOOK.FLARE_SCALE),
		}):Play()
		light.Brightness = LOOK.LIGHT_BRIGHTNESS * 2
		TweenService:Create(light, TweenInfo.new(REVEAL.FADE_TIME), { Brightness = LOOK.LIGHT_BRIGHTNESS }):Play()
		ringPulse(folder, weaponPosition, REVEAL.SHOCKWAVE_SIZE, REVEAL.GLOW_COLOR, REVEAL.SHOCKWAVE_TIME)
		task.delay(LOOK.SECOND_RING_DELAY, function()
			if session == mySession and folder.Parent then
				ringPulse(folder, weaponPosition, REVEAL.SHOCKWAVE_SIZE * 0.6, Color3.new(1, 1, 1), REVEAL.SHOCKWAVE_TIME)
			end
		end)
		local sparks = emitter(coreAnchor, LOOK.SPARK_TEXTURE, REVEAL.BURST_COLOR)
		sparks.Orientation = Enum.ParticleOrientation.VelocityParallel
		sparks.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0) })
		sparks.Squash = NumberSequence.new(LOOK.CHARGE_STRETCH)
		sparks.Lifetime = NumberRange.new(0.4, 0.8)
		sparks.Speed = NumberRange.new(20, 40)
		sparks.Drag = 5
		sparks.SpreadAngle = Vector2.new(180, 180)
		sparks:Emit(REVEAL.BURST_PARTICLES)
		-- Twinkles hanging round the weapon for the showcase.
		local twinkles = emitter(coreAnchor, LOOK.TWINKLE_TEXTURE, REVEAL.RAY_COLOR)
		twinkles.Shape = Enum.ParticleEmitterShape.Sphere
		twinkles.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.5, 0.45), NumberSequenceKeypoint.new(1, 0) })
		twinkles.Lifetime = NumberRange.new(0.6, 1.1)
		twinkles.Speed = NumberRange.new(0.5, 1.5)
		twinkles.Rotation = NumberRange.new(0, 360)
		twinkles.RotSpeed = NumberRange.new(-90, 90)
		twinkles.Rate = LOOK.TWINKLE_RATE
		coreAnchor.Size = Vector3.one * REVEAL.DISPLAY_SIZE
		twinkles.Enabled = true
		local sunburst = makeSunburst(folder, weaponPosition - TOWARD_CAMERA * LOOK.SUNBURST_BEHIND)
		fadeSunburst(sunburst, true, LOOK.SUNBURST_FADE_IN)

		-- 3. Showcase: the banner, then waiting on the player.
		showBanner(mySession, weaponId)
		task.delay(REVEAL.CONTINUE_DELAY, function()
			if session ~= mySession then
				return
			end
			continuePrompt:Show(function()
				continued = true
			end)
		end)
		local shown = 0
		local rayAngle = 0
		while not continued and character.Parent and localPlayer.Character == character do
			if session ~= mySession then
				return
			end
			local dt = RunService.RenderStepped:Wait()
			shown += dt
			spin = math.rad(REVEAL.SHOW_SWAY) * math.sin(shown * math.rad(REVEAL.SHOW_SWAY_SPEED))
			rayAngle += math.rad(REVEAL.RAY_SPIN_SPEED) * dt
			local bob = math.sin(os.clock() * 3) * 0.2
			-- Punched up big by the reveal, snapping back to size.
			local popped = math.min(1, shown / REVEAL.POP_TIME)
			local scale = REVEAL.POP_SCALE + (1 - REVEAL.POP_SCALE) * eased(popped, Enum.EasingStyle.Back)
			place(weaponPosition + UP * bob, scale)
			local grow = eased(math.min(1, shown / LOOK.SUNBURST_GROW_TIME), Enum.EasingStyle.Back)
			local breathe = 1 + LOOK.SUNBURST_BREATHE * math.sin(shown * 2)
			placeSunburst(sunburst, grow * breathe, math.deg(rayAngle))
		end

		-- 4. Finale: it streaks into the hand, where the real one appears.
		hideBanner(false)
		continuePrompt:Hide()
		fadeSunburst(sunburst, false, REVEAL.FADE_TIME * 0.6)
		twinkles.Enabled = false
		TweenService:Create(light, TweenInfo.new(REVEAL.FADE_TIME), { Brightness = 0 }):Play()
		TweenService:Create(backdrop, TweenInfo.new(REVEAL.FLY_TIME), { BackgroundTransparency = 1 }):Play()
		-- The world comes back to colour as the weapon flies home.
		TweenService:Create(dim, TweenInfo.new(REVEAL.FADE_TIME), { Brightness = 0, Saturation = 0 }):Play()
		local trailPart = display and display.PrimaryPart
		if trailPart then
			local a0 = Instance.new("Attachment")
			a0.Position = Vector3.new(0, trailPart.Size.Y / 2, 0)
			a0.Parent = trailPart
			local a1 = Instance.new("Attachment")
			a1.Position = Vector3.new(0, -trailPart.Size.Y / 2, 0)
			a1.Parent = trailPart
			local trail = Instance.new("Trail")
			trail.Attachment0 = a0
			trail.Attachment1 = a1
			trail.Color = ColorSequence.new(REVEAL.GLOW_COLOR)
			trail.LightEmission = 1
			trail.Lifetime = REVEAL.TRAIL_LIFETIME
			trail.Transparency = NumberSequence.new(0.2, 1)
			trail.MinLength = 0
			trail.Parent = trailPart
		end
		local hand = character:FindFirstChild("RightHand") :: BasePart?
		if not animate(mySession, REVEAL.FLY_TIME, function(alpha, dt)
			spin += math.rad(REVEAL.CHARGE_SPIN_END) * dt
			local target = if hand and hand.Parent then hand.Position else root.Position
			local t = eased(alpha, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			place(weaponPosition:Lerp(target, t), 1 - 0.75 * t)
		end) then
			return
		end
		if display then
			display:Destroy()
		end
		hidingHeld = false
		setHidden(held, false)
		local landAt = if hand then hand.Position else root.Position
		RevealEffects.Burst(landAt, REVEAL.BURST_COLOR, REVEAL.LAND_PARTICLES)
		local feet = root.Position - UP * (root.Size.Y / 2 + humanoid.HipHeight)
		-- In the Workspace: the folder goes before the ring has spread.
		shockwave(Workspace, feet, UP, REVEAL.LAND_RING_SIZE, REVEAL.GLOW_COLOR, REVEAL.SHOCKWAVE_TIME)
		if REVEAL.CONFETTI then
			ConfettiController.Play()
		end
		RevealEffects.PlaySound(REVEAL.LAND_SOUND)
		RevealEffects.Shake(REVEAL.LAND_SHAKE)
		Tint.Flash(character, REVEAL.LAND_FLASH_COLOR, REVEAL.LAND_FLASH_TIME)

		-- The camera eases back to where it was.
		animate(mySession, REVEAL.CAMERA_OUT_TIME, function(alpha)
			cameraTarget = view:Lerp(startView, eased(alpha, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut))
		end)
	end
	local ok, message = xpcall(run, debug.traceback)
	if not ok then
		warn(message)
		died = true
		session += 1
	end
	finish()
end

function WeaponRevealController.Start()
	UIRef.OnReady({ "WeaponReveal" }, function(resolved)
		revealGui = resolved :: ScreenGui
	end)
	UIRef.OnReady({ "WeaponReveal", "Banner" }, function(resolved)
		banner = resolved :: CanvasGroup
		banner.Visible = false
	end)
	UIRef.OnReady({ "WeaponReveal", "Continue" }, function(resolved)
		continuePrompt:Attach(resolved :: TextLabel)
	end)
	UIRef.OnReady({ "WeaponReveal", "Flash" }, function(resolved)
		flash = resolved :: Frame
	end)
end

return WeaponRevealController
