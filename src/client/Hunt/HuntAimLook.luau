--!strict
--[[
	HuntAimLook

	Looking around while aiming, first-person style. On a mouse the cursor
	turns into a crosshair (HuntConfig.AIM_CURSOR_IMAGE) locked in the middle
	of the screen, and moving the mouse turns the camera; the right stick
	turns it on a gamepad, and dragging a finger on touch. The turn is
	bounded (AIM_LOOK_YAW_LIMIT either side of straight down the valley,
	AIM_LOOK_PITCH_UP / _DOWN above and below level) so the camera can face
	either side wall, the sky, the ground or the far areas, but never turn
	back toward the player. A resumed aim (after a refused shot) keeps the
	last angles; a fresh one starts looking down the valley.

	HuntAimRail asks for the turn every frame (Step) and puts it on the rail
	camera. The aim point (what gets shot and hovered) is the screen's middle,
	or the spot a touch taps: a touch that drifts less than AIM_TAP_SLOP
	pixels is a tap, handed to Begin's onTap.

	The camera scripts reset the mouse's lock and icon each frame, so both
	are put back every frame after them while aiming, and given back only if
	they're still ours. A gamepad with no mouse has no cursor to change, so
	the same crosshair shows as an image in the middle of the screen instead.

	Reads from StarterGui.HuntGui:
	  Aim.Crosshair   ImageLabel centred on screen, hidden; shown while aiming
	                  on a gamepad without a mouse (image from AIM_CURSOR_IMAGE)
	and StarterGui.HuntScope, the scope overlay a gun marked Scoped
	(GunsConfig) aims through in place of the crosshair.
]]

--//Services
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

--//Configs
local GunsConfig = require(ReplicatedStorage.Shared.Configs.GunsConfig)
local HuntConfig = require(ReplicatedStorage.Shared.Configs.HuntConfig)

--//Modules
local UIRef = require(script.Parent.Parent.UI.UIRef)

local localPlayer = Players.LocalPlayer

-- The scope overlay, nil until its GUI has arrived; whether it's up; and
-- whether the mouse icon was showing before it.
local scope: ScreenGui? = nil
local scoped = false
local savedCursor = true

local MOUSE_STEP = "HuntAimLookMouse"

local HuntAimLook = {}

type Touch = { Start: Vector2, Moved: number }

-- Degrees: where the view is, and where the input says it should be.
local yaw, pitch = 0, -HuntConfig.AIM_CAMERA_PITCH
local goalYaw, goalPitch = yaw, pitch
local stick = Vector2.zero
local touches: { [InputObject]: Touch } = {}
local connections: { RBXScriptConnection } = {}
local active = false
local crosshair: ImageLabel? = nil

local function Clamp()
	goalYaw = math.clamp(goalYaw, -HuntConfig.AIM_LOOK_YAW_LIMIT, HuntConfig.AIM_LOOK_YAW_LIMIT)
	goalPitch = math.clamp(goalPitch, -HuntConfig.AIM_LOOK_PITCH_DOWN, HuntConfig.AIM_LOOK_PITCH_UP)
end

-- Turns the goal by a screen-space movement of `delta` pixels at
-- `sensitivity` degrees per pixel (right and down turn right and down).
local function Turn(delta: Vector2, sensitivity: number)
	goalYaw -= delta.X * sensitivity
	goalPitch -= delta.Y * sensitivity
	Clamp()
end

-- Locks the mouse in the middle as the crosshair, every frame after the
-- camera scripts have had their say.
local function HoldMouse()
	if not UserInputService.MouseEnabled then
		return
	end
	UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
	if scoped then
		UserInputService.MouseIconEnabled = false
		return
	end
	if UserInputService.MouseIcon ~= HuntConfig.AIM_CURSOR_IMAGE then
		UserInputService.MouseIcon = HuntConfig.AIM_CURSOR_IMAGE
	end
end

local function ReleaseMouse()
	UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	if UserInputService.MouseIcon == HuntConfig.AIM_CURSOR_IMAGE then
		UserInputService.MouseIcon = ""
	end
end

local function OnInputBegan(input: InputObject, gameProcessed: boolean)
	if input.UserInputType == Enum.UserInputType.Touch and not gameProcessed then
		touches[input] = { Start = Vector2.new(input.Position.X, input.Position.Y), Moved = 0 }
	end
end

local function OnInputChanged(input: InputObject)
	if input.KeyCode == Enum.KeyCode.Thumbstick2 then
		local tilt = Vector2.new(input.Position.X, input.Position.Y)
		stick = if tilt.Magnitude > HuntConfig.STICK_DEADZONE then tilt else Vector2.zero
		return
	end
	local touch = touches[input]
	if touch then
		local delta = Vector2.new(input.Delta.X, input.Delta.Y)
		touch.Moved += delta.Magnitude
		Turn(delta, HuntConfig.AIM_LOOK_TOUCH_SENSITIVITY)
	end
end

local function OnInputEnded(input: InputObject, onTap: (Vector2) -> ())
	local touch = touches[input]
	if not touch then
		return
	end
	touches[input] = nil
	if touch.Moved <= HuntConfig.AIM_TAP_SLOP then
		-- Touch positions leave out the top bar inset that viewport points include.
		onTap(touch.Start + GuiService:GetGuiInset())
	end
end

-- The image crosshair stands in for the mouse icon on a gamepad-only setup.
local function ShowCrosshair(shown: boolean)
	if crosshair then
		crosshair.Visible = shown and not scoped and UserInputService.GamepadEnabled and not UserInputService.MouseEnabled
	end
end

-- Shows the scope overlay while aiming with a scoped gun, the mouse icon
-- hidden under it, and puts the icon back after.
local function UpdateScope()
	local overlay = scope
	if not overlay then
		ShowCrosshair(active)
		return
	end
	local _, gun = GunsConfig.Resolve(localPlayer:GetAttribute(GunsConfig.EQUIPPED_ATTRIBUTE))
	local enabled = active and gun.Scoped == true
	if enabled and not scoped then
		savedCursor = UserInputService.MouseIconEnabled
	elseif scoped and not enabled then
		UserInputService.MouseIconEnabled = savedCursor
	end
	scoped = enabled
	overlay.Enabled = enabled
	ShowCrosshair(active)
end

-- Finds the scope overlay, and the on-screen crosshair for gamepads (warns if
-- the place lacks it: aiming still works, just without a visible aim point on
-- a gamepad).
function HuntAimLook.Bind(aimFrame: GuiObject)
	UIRef.OnReady({ "HuntScope" }, function(resolved)
		scope = resolved :: ScreenGui
		UpdateScope()
	end)
	local found = aimFrame:FindFirstChild("Crosshair")
	if found and found:IsA("ImageLabel") then
		found.Image = HuntConfig.AIM_CURSOR_IMAGE
		found.Visible = false
		crosshair = found
	else
		warn("[HuntAimLook] no HuntGui.Aim.Crosshair ImageLabel; gamepads aim without one")
	end
end

-- Starts reading look input until Stop. `resume` keeps the angles from the
-- last aim; otherwise it looks straight down the valley, pitched down.
-- `onTap` gets the viewport point of each touch tap.
function HuntAimLook.Begin(resume: boolean?, onTap: (Vector2) -> ())
	HuntAimLook.Stop()
	if not resume then
		goalYaw, goalPitch = 0, -HuntConfig.AIM_CAMERA_PITCH
		yaw, pitch = goalYaw, goalPitch
	end
	active = true
	-- Drops the movement made since the mouse was last locked, so the view
	-- doesn't jump on the first frame.
	UserInputService:GetMouseDelta()
	table.insert(connections, UserInputService.InputBegan:Connect(OnInputBegan))
	table.insert(connections, UserInputService.InputChanged:Connect(OnInputChanged))
	table.insert(connections, UserInputService.InputEnded:Connect(function(input)
		OnInputEnded(input, onTap)
	end))
	table.insert(connections, localPlayer:GetAttributeChangedSignal(GunsConfig.EQUIPPED_ATTRIBUTE):Connect(UpdateScope))
	UpdateScope()
	HoldMouse()
	RunService:BindToRenderStep(MOUSE_STEP, Enum.RenderPriority.Camera.Value + 2, HoldMouse)
end

-- This frame's turn, as a rotation for the rail camera (yaw about the
-- vertical, then pitch). Reads the mouse and stick; while not aiming it
-- holds still.
function HuntAimLook.Step(deltaTime: number): CFrame
	if active then
		if UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter then
			Turn(UserInputService:GetMouseDelta(), HuntConfig.AIM_LOOK_MOUSE_SENSITIVITY)
		end
		if stick ~= Vector2.zero then
			-- Stick up looks up, unlike the mouse's screen-down.
			Turn(Vector2.new(stick.X, -stick.Y) * HuntConfig.AIM_LOOK_STICK_SPEED * deltaTime, 1)
		end
	end
	local alpha = 1 - math.exp(-HuntConfig.AIM_LOOK_SMOOTHING * deltaTime)
	yaw += (goalYaw - yaw) * alpha
	pitch += (goalPitch - pitch) * alpha
	return CFrame.Angles(0, math.rad(yaw), 0) * CFrame.Angles(math.rad(pitch), 0, 0)
end

-- The viewport point that gets aimed at: the middle of the screen, where the
-- crosshair is.
function HuntAimLook.AimPoint(): Vector2
	return Workspace.CurrentCamera.ViewportSize / 2
end

-- Stops reading input and gives the mouse back; the angles are kept for a
-- resumed aim.
function HuntAimLook.Stop()
	if active then
		RunService:UnbindFromRenderStep(MOUSE_STEP)
		ReleaseMouse()
	end
	active = false
	UpdateScope()
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	table.clear(touches)
	stick = Vector2.zero
	goalYaw, goalPitch = yaw, pitch
end

return HuntAimLook
