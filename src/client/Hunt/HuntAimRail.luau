--!strict
--[[
	HuntAimRail

	The aiming camera. It rides a rail straight down the valley from above
	the player's spot on the shooting line (HuntConfig.AIM_CAMERA_*), turned
	wherever the player looks (HuntAimLook: mouse, right stick or a drag,
	within bounds) and swaying slightly. W / Up / the gamepad's stick or d-pad,
	or holding the on-screen ZoomIn button, slides it forward; S / Down /
	ZoomOut slides it back, and the mouse wheel steps it (AIM_RAIL_WHEEL_STEP;
	the locked crosshair can't reach the buttons, which name W / S) - as far
	as the player's reach goes, less AIM_RAIL_SHORT_OF_WALL, so the Max Range
	wall always stays in view ahead.
	The gauge between the two buttons fills with how far along it is. Aiming
	again after a refused shot resumes where the rail was.

	Reads from StarterGui.HuntGui:
	  Aim.Zoom   ZoomIn, ZoomOut (GuiButtons, held), Bar (Frame) with Fill
	             (Frame, Y scale = how far along)
]]

--//Services
local ContextActionService = game:GetService("ContextActionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

--//Configs
local HuntConfig = require(ReplicatedStorage.Shared.Configs.HuntConfig)

--//Packages
local TweenUtils = require(ReplicatedStorage.Shared.Packages.TweenUtils)

--//Modules
local ShootingLine = require(ReplicatedStorage.Shared.Modules.ShootingLine)
local HuntAimLook = require(script.Parent.HuntAimLook)
local HuntCamera = require(script.Parent.HuntCamera)

local ACTION_NAME = "HuntAimRail"

local HuntAimRail = {}

local zoomIn: GuiButton
local zoomOut: GuiButton
local fill: GuiObject

-- -1 back, 0 still, +1 forward, from each input source.
local keyInput = 0
-- Where the rail was when last driven, studs along it, for a resumed aim.
local lastRail = 0
local stickInput = 0
local buttonInput = 0
-- Studs the mouse wheel has asked for since the last frame.
local wheelInput = 0
local connections: { RBXScriptConnection } = {}

local function OnAction(_, state: Enum.UserInputState, input: InputObject)
	if input.KeyCode == Enum.KeyCode.Thumbstick1 then
		local y = input.Position.Y
		stickInput = if math.abs(y) > HuntConfig.STICK_DEADZONE then y else 0
		return Enum.ContextActionResult.Sink
	end
	local forward = input.KeyCode == Enum.KeyCode.W or input.KeyCode == Enum.KeyCode.Up or input.KeyCode == Enum.KeyCode.DPadUp
	local held = state == Enum.UserInputState.Begin
	if held then
		keyInput = if forward then 1 else -1
	elseif (forward and keyInput > 0) or (not forward and keyInput < 0) then
		keyInput = 0
	end
	return Enum.ContextActionResult.Sink
end

local function HoldButton(button: GuiButton, direction: number)
	table.insert(connections, button.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			buttonInput = direction
		end
	end))
	table.insert(connections, button.InputEnded:Connect(function(input)
		if (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) and buttonInput == direction then
			buttonInput = 0
		end
	end))
end

local function Input(): number
	return math.clamp(keyInput + stickInput + buttonInput, -1, 1)
end

function HuntAimRail.Bind(aimFrame: GuiObject)
	local zoom = aimFrame:WaitForChild("Zoom")
	zoomIn = zoom:WaitForChild("ZoomIn") :: GuiButton
	zoomOut = zoom:WaitForChild("ZoomOut") :: GuiButton
	fill = zoom:WaitForChild("Bar"):WaitForChild("Fill") :: GuiObject
end

-- The camera on the rail, `rail` studs ahead of `origin` down the valley,
-- turned by `look` (HuntAimLook's yaw and pitch off straight down the valley).
local function RailCFrame(line: BasePart, origin: Vector3, rail: number, look: CFrame): CFrame
	local direction = ShootingLine.Direction(line)
	local eye = origin + direction * (rail - HuntConfig.AIM_CAMERA_BACK) + Vector3.yAxis * HuntConfig.AIM_CAMERA_HEIGHT
	return CFrame.lookAt(eye, eye + direction) * look
end

-- Starts the rail above `origin` (the player's spot on the line). The camera
-- can go `maxDistance` (along the line, 0 = GreenFields' start) less the
-- wall gap. Runs until Stop.
-- `resume` starts from where the rail was last time instead of the line.
function HuntAimRail.Begin(line: BasePart, origin: Vector3, maxDistance: number, resume: boolean?)
	HuntAimRail.Stop()
	local railMax = math.max(maxDistance - ShootingLine.Distance(line, origin) - HuntConfig.AIM_RAIL_SHORT_OF_WALL, 0)
	local goal = if resume then math.min(lastRail, railMax) else 0
	local rail = goal
	-- A fresh aim opens behind the entry's circle transition, so it starts
	-- already in place: easing from the cutscene camera (in front of the
	-- player, facing back) would swing round as the circle opens. A resumed
	-- aim eases from wherever the refused shot left the camera.
	local from: CFrame? = if resume then Workspace.CurrentCamera.CFrame else nil

	ContextActionService:BindActionAtPriority(
		ACTION_NAME,
		OnAction,
		false,
		Enum.ContextActionPriority.High.Value,
		Enum.KeyCode.W,
		Enum.KeyCode.S,
		Enum.KeyCode.Up,
		Enum.KeyCode.Down,
		Enum.KeyCode.DPadUp,
		Enum.KeyCode.DPadDown,
		Enum.KeyCode.Thumbstick1
	)
	HoldButton(zoomIn, 1)
	HoldButton(zoomOut, -1)
	table.insert(connections, UserInputService.InputChanged:Connect(function(input, gameProcessed)
		if not gameProcessed and input.UserInputType == Enum.UserInputType.MouseWheel then
			wheelInput += input.Position.Z * HuntConfig.AIM_RAIL_WHEEL_STEP
		end
	end))

	HuntCamera.Drive(function(elapsed, deltaTime)
		goal = math.clamp(goal + Input() * HuntConfig.AIM_RAIL_SPEED * deltaTime + wheelInput, 0, railMax)
		wheelInput = 0
		rail += (goal - rail) * (1 - math.exp(-HuntConfig.AIM_RAIL_SMOOTHING * deltaTime))
		lastRail = rail
		fill.Size = UDim2.fromScale(1, if railMax > 0 then rail / railMax else 0)

		local onRail = RailCFrame(line, origin, rail, HuntAimLook.Step(deltaTime))
		if from then
			local settle = TweenUtils.Ease(elapsed / HuntConfig.AIM_CAMERA_TWEEN_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
			onRail = from:Lerp(onRail, settle)
		end
		return onRail
			* HuntCamera.Sway(
				elapsed,
				HuntConfig.AIM_CAMERA_SWAY_SPEED,
				HuntConfig.AIM_CAMERA_SWAY_DISTANCE,
				HuntConfig.AIM_CAMERA_SWAY_ANGLE
			)
	end)
end

-- Stops reading input; the camera stays where it is until the next Drive.
function HuntAimRail.Stop()
	ContextActionService:UnbindAction(ACTION_NAME)
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	keyInput, stickInput, buttonInput, wheelInput = 0, 0, 0, 0
end

return HuntAimRail
