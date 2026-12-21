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
	A fresh aim glides all the way out on its own once the entry wipe opens
	(AIM_AUTO_ADVANCE) - pressing back or the wheel takes over. The buttons'
	keycaps show pressed for any input (AIM_KEYCAP), and the gauge between
	them fills, with a Marker riding its top, with how far along it is.
	Aiming again after a refused shot resumes where the rail was.

	Reads from StarterGui.HuntGui:
	  Aim.Zoom   ZoomIn, ZoomOut (GuiButtons, held, each with a Keycap frame
	             holding its Main face), Bar (Frame) with Fill (Frame, Y
	             scale = how far along) and Marker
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
local HuntSounds = require(script.Parent.HuntSounds)

local ACTION_NAME = "HuntAimRail"

local HuntAimRail = {}

local zoomIn: GuiButton
local zoomOut: GuiButton
local fill: GuiObject
local marker: GuiObject

-- -1 back, 0 still, +1 forward, from each input source.
local keyInput = 0
-- Where the rail was when last driven, studs along it, for a resumed aim.
local lastRail = 0
local autoAdvance = false
local showingAdvance = false
local stickInput = 0
local buttonInput = 0
-- Studs the mouse wheel has asked for since the last frame.
local wheelInput = 0
local connections: { RBXScriptConnection } = {}

-- The keycap moves inside its button (a hit area that stays still), so it
-- shows the key pressed by any input - W, the stick, a tap, the auto-advance.
local hovered: { [GuiButton]: boolean } = {}
local looks: { [GuiButton]: string } = {}
local function ShowKey(button: GuiButton, direction: number, reset: boolean?)
	local pressed = not reset
		and ((autoAdvance and showingAdvance and direction == 1) or keyInput == direction or buttonInput == direction or stickInput * direction > 0)
	local over = not reset and hovered[button]
	local lookName = if pressed then "Down" elseif over then "Over" else "Up"
	if looks[button] == lookName then
		return
	end
	looks[button] = lookName
	local cap = button:FindFirstChild("Keycap")
	local face = cap and cap:FindFirstChild("Main")
	if not (cap and cap:IsA("GuiObject") and face and face:IsA("GuiObject")) then
		return
	end
	local keycap = HuntConfig.AIM_KEYCAP
	local look = if pressed then keycap.Down elseif over then keycap.Over else keycap.Up
	local time = if pressed then keycap.PRESS_TIME else keycap.RELEASE_TIME
	TweenUtils.Play(cap, time, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, {
		Size = UDim2.fromScale(look.Size, look.Size),
		Position = UDim2.fromScale(0.5, look.Y),
	})
	TweenUtils.Play(face, time, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, {
		Size = UDim2.fromScale(1, look.FaceHeight),
		BackgroundColor3 = look.Color,
	})
end

local function RefreshKeys()
	ShowKey(zoomIn, 1)
	ShowKey(zoomOut, -1)
end

local function OnAction(_, state: Enum.UserInputState, input: InputObject)
	if input.KeyCode == Enum.KeyCode.Thumbstick1 then
		local y = input.Position.Y
		stickInput = if math.abs(y) > HuntConfig.STICK_DEADZONE then y else 0
		RefreshKeys()
		return Enum.ContextActionResult.Sink
	end
	local forward = input.KeyCode == Enum.KeyCode.W or input.KeyCode == Enum.KeyCode.Up or input.KeyCode == Enum.KeyCode.DPadUp
	local held = state == Enum.UserInputState.Begin
	if held then
		keyInput = if forward then 1 else -1
	elseif (forward and keyInput > 0) or (not forward and keyInput < 0) then
		keyInput = 0
	end
	RefreshKeys()
	return Enum.ContextActionResult.Sink
end

local function HoldButton(button: GuiButton, direction: number)
	table.insert(connections, button.MouseEnter:Connect(function()
		hovered[button] = UserInputService:GetLastInputType() ~= Enum.UserInputType.Touch
		if hovered[button] then
			HuntSounds.Play(HuntConfig.AIM_KEYCAP.HOVER_SOUND)
		end
		RefreshKeys()
	end))
	table.insert(connections, button.MouseLeave:Connect(function()
		hovered[button] = nil
		RefreshKeys()
	end))
	table.insert(connections, button.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			buttonInput = direction
			RefreshKeys()
		end
	end))
	table.insert(connections, button.InputEnded:Connect(function(input)
		if (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) and buttonInput == direction then
			buttonInput = 0
			RefreshKeys()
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
	marker = zoom:WaitForChild("Bar"):WaitForChild("Marker") :: GuiObject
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
	autoAdvance = not resume and railMax > 0
	local transition = HuntConfig.STANCE_TRANSITION
	local revealTime = transition.Hold + transition.Time
	local advance = HuntConfig.AIM_AUTO_ADVANCE
	local travelTime = math.clamp(railMax / (HuntConfig.AIM_RAIL_SPEED * advance.TRAVEL_SPEEDUP), advance.MIN_TIME, advance.MAX_TIME)
	fill.Size = UDim2.fromScale(1, if railMax > 0 then rail / railMax else 0)
	marker.Position = UDim2.fromScale(.5, 1 - fill.Size.Y.Scale)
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
	table.insert(connections, UserInputService.WindowFocusReleased:Connect(function()
		keyInput, stickInput, buttonInput = 0, 0, 0
		table.clear(hovered)
		RefreshKeys()
	end))
	HoldButton(zoomIn, 1)
	HoldButton(zoomOut, -1)
	table.insert(connections, UserInputService.InputChanged:Connect(function(input, gameProcessed)
		if not gameProcessed and input.UserInputType == Enum.UserInputType.MouseWheel then
			wheelInput += input.Position.Z * HuntConfig.AIM_RAIL_WHEEL_STEP
		end
	end))

	HuntCamera.Drive(function(elapsed, deltaTime)
		local direction = Input()
		if autoAdvance and (direction < 0 or wheelInput ~= 0) then
			autoAdvance = false
			RefreshKeys()
		end
		if autoAdvance then
			-- Wait for the entry wipe so the starting position is visible.
			local alpha = math.clamp((elapsed - revealTime) / travelTime, 0, 1)
			if alpha > 0 and not showingAdvance then
				showingAdvance = true
				RefreshKeys()
			end
			rail = railMax * alpha * alpha * (3 - 2 * alpha)
			goal = rail
			if alpha >= 1 then
				autoAdvance = false
				RefreshKeys()
			end
		else
			goal = math.clamp(goal + direction * HuntConfig.AIM_RAIL_SPEED * deltaTime + wheelInput, 0, railMax)
			rail += (goal - rail) * (1 - math.exp(-HuntConfig.AIM_RAIL_SMOOTHING * deltaTime))
		end
		wheelInput = 0
		lastRail = rail
		local fraction = if railMax > 0 then rail / railMax else 0
		fill.Size = UDim2.fromScale(1, fraction)
		marker.Position = UDim2.fromScale(.5, 1 - fraction)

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
	autoAdvance, showingAdvance = false, false
	ContextActionService:UnbindAction(ACTION_NAME)
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	table.clear(hovered)
	if zoomIn and zoomOut then
		ShowKey(zoomIn, 1, true)
		ShowKey(zoomOut, -1, true)
	end
	keyInput, stickInput, buttonInput, wheelInput = 0, 0, 0, 0
end

return HuntAimRail
