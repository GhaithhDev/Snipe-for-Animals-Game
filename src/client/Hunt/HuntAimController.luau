--!strict
--[[
	HuntAimController

	Aim: the player stands on the shooting line looking down the valley
	(HuntAimRail moves the camera with W/S, HuntAimLook turns it with the
	mouse locked in the middle as a crosshair, the right stick or a drag), the
	Max Range wall standing where their Range runs out (HuntMaxRangeWall), the
	animal under the crosshair outlined and tagged (HuntAimPicker). A click
	(or gamepad R2) on an animal within reach, or a tap on one, picks it as
	the target; one past the wall flashes the wall, shows "Too Far!" with
	the Range it needs, and tells the server (Hunt.TooFar) so it can offer a
	Range pack. With the inventory full (InventoryConfig.MAX_ANIMALS animal
	Tools carried) the same label says so instead of shooting; the server
	refuses that shot anyway. Space, gamepad B or the Leave button steps off
	instead.

	Reads from StarterGui.HuntGui:
	  Aim   Frame; Hint (TextLabel, "Shoot an animal!"), TooFar (TextLabel,
	        hidden), Leave (GuiButton), Zoom (see HuntAimRail), Crosshair
	        (see HuntAimLook)
]]

--//Services
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

--//Configs
local HuntConfig = require(ReplicatedStorage.Shared.Configs.HuntConfig)
local InventoryConfig = require(ReplicatedStorage.Shared.Configs.InventoryConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local GuiScaleUtils = require(ReplicatedStorage.Shared.Packages.GuiScaleUtils)
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)

--//Controllers
local CameraShakeController = require(script.Parent.Parent.Camera.CameraShakeController)
local RangeChoice = require(script.Parent.RangeChoice)
local WildAnimalsController = require(script.Parent.Parent.WildAnimals.WildAnimalsController)

--//Modules
local ShootingLine = require(ReplicatedStorage.Shared.Modules.ShootingLine)
local HuntAimLook = require(script.Parent.HuntAimLook)
local HuntAimPicker = require(script.Parent.HuntAimPicker)
local HuntAimRail = require(script.Parent.HuntAimRail)
local HuntMaxRangeWall = require(script.Parent.HuntMaxRangeWall)
local HuntSounds = require(script.Parent.HuntSounds)

local LEAVE_ACTION = "HuntLeaveAim"
local SHOOT_ACTION = "HuntShootAim"

local localPlayer = Players.LocalPlayer

local HuntAimController = {}

export type Choice = { Kind: "Shoot", WildId: string } | { Kind: "Leave" }

local aimFrame: GuiObject
local tooFarLabel: TextLabel
local leaveButton: GuiButton

local waiting: thread? = nil
local connections: { RBXScriptConnection } = {}
-- Bumped by every refusal shown and by Stop, so a delayed hide can't close a
-- newer one.
local tooFarGeneration = 0

local function Decide(choice: Choice?)
	local thread = waiting
	waiting = nil
	if thread then
		task.spawn(thread, choice)
	end
end

-- Shows `text` in the refusal label (Too Far!, Inventory full!) with its
-- sound and shake, hiding it after TOO_FAR_HOLD_TIME.
local function ShowRefusal(text: string)
	tooFarGeneration += 1
	local generation = tooFarGeneration
	tooFarLabel.Text = text
	tooFarLabel.Visible = true
	HuntSounds.Play(HuntConfig.TOO_FAR_SOUND)
	CameraShakeController.Shake(HuntConfig.TOO_FAR_SHAKE)
	GuiScaleUtils.Pop(tooFarLabel, 0.5, 0.25)
	task.delay(HuntConfig.TOO_FAR_HOLD_TIME, function()
		if tooFarGeneration == generation then
			tooFarLabel.Visible = false
		end
	end)
end

local function TooFar(wildId: string, distance: number)
	HuntMaxRangeWall.Flash()
	-- In reach of their full Range: it's the adjuster's choice holding them back.
	if distance <= HuntConfig.GetMaxDistance(RangeChoice.GetMax()) then
		ShowRefusal(HuntConfig.TOO_FAR_SELECTED_TEXT)
		return
	end
	local needed = NumberFormat.Format(HuntConfig.GetRangeForDistance(distance))
	ShowRefusal((HuntConfig.TOO_FAR_TEXT:gsub("{range}", needed)))
	Net:RemoteEvent(RemoteConfig.Hunt.TooFar.Name):FireServer(wildId)
end

-- Animal Tools carried, in the Backpack or held: one per InventoryAnimals
-- entry, so the same count the server caps.
local function CountAnimals(): number
	local count = 0
	for _, container in { localPlayer:FindFirstChildOfClass("Backpack"), localPlayer.Character } do
		for _, child in if container then container:GetChildren() else {} do
			if child:IsA("Tool") and child:GetAttribute("AnimalId") then
				count += 1
			end
		end
	end
	return count
end

-- A click or tap at viewport point `point`: shoot what's there if it's in
-- reach, "Too Far!" if it isn't, nothing if nothing's there. `pickRadius`
-- widens the aim assist (a tap); the crosshair's own is the default.
local function OnClick(line: BasePart, maxDistance: number, point: Vector2, pickRadius: number?)
	local wildId = HuntAimPicker.Pick(point, pickRadius)
	if not wildId then
		return
	end
	local _, model = WildAnimalsController.Get(wildId)
	if not model then
		return
	end
	local distance = ShootingLine.Distance(line, model:GetPivot().Position)
	if distance > maxDistance then
		TooFar(wildId, distance)
		return
	end
	if CountAnimals() >= InventoryConfig.MAX_ANIMALS then
		ShowRefusal(HuntConfig.INVENTORY_FULL_TEXT)
		return
	end
	Decide({ Kind = "Shoot", WildId = wildId })
end

local function ListenForInput(line: BasePart, maxDistance: number, resume: boolean?)
	-- Touch: a tap shoots where it lands, a drag looks around (HuntAimLook).
	HuntAimLook.Begin(resume, function(point)
		OnClick(line, maxDistance, point, HuntConfig.AIM_TAP_PICK_RADIUS)
	end)
	table.insert(connections, UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if not gameProcessed and input.UserInputType == Enum.UserInputType.MouseButton1 then
			OnClick(line, maxDistance, HuntAimLook.AimPoint())
		end
	end))
	ContextActionService:BindActionAtPriority(SHOOT_ACTION, function(_, state)
		if state == Enum.UserInputState.Begin then
			OnClick(line, maxDistance, HuntAimLook.AimPoint())
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.ContextActionPriority.High.Value, Enum.KeyCode.ButtonR2)
	table.insert(connections, leaveButton.Activated:Connect(function()
		Decide({ Kind = "Leave" })
	end))
	ContextActionService:BindActionAtPriority(LEAVE_ACTION, function(_, state)
		if state == Enum.UserInputState.Begin then
			Decide({ Kind = "Leave" })
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.ContextActionPriority.High.Value, Enum.KeyCode.Space, Enum.KeyCode.ButtonB)
end

-- The hint breathes for as long as the aim frame shows.
local function BindHintPulse(frame: GuiObject)
	local scale = GuiScaleUtils.Ensure(frame:WaitForChild("Hint") :: TextLabel)
	local pulse = TweenService:Create(
		scale,
		TweenInfo.new(HuntConfig.HINT_PULSE_TIME, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
		{ Scale = HuntConfig.HINT_PULSE_SCALE }
	)
	local function sync()
		pulse:Cancel()
		scale.Scale = 1
		if frame.Visible then
			pulse:Play()
		end
	end
	frame:GetPropertyChangedSignal("Visible"):Connect(sync)
	sync()
end

function HuntAimController.Bind(gui: ScreenGui)
	aimFrame = gui:WaitForChild("Aim") :: GuiObject
	tooFarLabel = aimFrame:WaitForChild("TooFar") :: TextLabel
	leaveButton = aimFrame:WaitForChild("Leave") :: GuiButton
	HuntAimRail.Bind(aimFrame)
	HuntAimLook.Bind(aimFrame)
	aimFrame.Visible = false
	BindHintPulse(aimFrame)
	tooFarLabel.Visible = false
end

-- Aims from `origin` (the player's spot on `line`) until they pick a target
-- or leave; `resume` (after a refused shot) keeps the camera where it was
-- along the valley. Yields; returns nil if Stop ended it first.
function HuntAimController.Play(line: BasePart, origin: Vector3, resume: boolean?): Choice?
	local range = RangeChoice.Get()
	local maxDistance = HuntConfig.GetMaxDistance(range)
	aimFrame.Visible = true
	HuntMaxRangeWall.Show(line, maxDistance)
	HuntAimRail.Begin(line, origin, maxDistance, resume)
	HuntAimPicker.Begin(HuntAimLook.AimPoint, line, maxDistance)
	ListenForInput(line, maxDistance, resume)

	Decide(nil)
	waiting = coroutine.running()
	local choice = coroutine.yield()
	HuntAimController.StopInput()
	return choice
end

-- The server refused the shot just picked: says so, as Too Far! does.
function HuntAimController.ShowRefused()
	ShowRefusal(HuntConfig.SHOT_REFUSED_TEXT)
end

-- Stops listening and following the cursor; the camera and the wall stay
-- (the shot starts from this view).
function HuntAimController.StopInput()
	HuntAimRail.Stop()
	HuntAimLook.Stop()
	HuntAimPicker.Stop()
	ContextActionService:UnbindAction(LEAVE_ACTION)
	ContextActionService:UnbindAction(SHOOT_ACTION)
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
end

-- Ends aiming altogether, any wait with it.
function HuntAimController.Stop()
	HuntAimController.StopInput()
	Decide(nil)
	HuntMaxRangeWall.Hide()
	tooFarGeneration += 1
	if aimFrame then
		aimFrame.Visible = false
		tooFarLabel.Visible = false
	end
end

return HuntAimController
