--!strict
--[[
	HuntController

	The client half of a hunt - everything the player sees, start to finish,
	played locally. Other players only see the shoot animation, which
	replicates on its own because it plays on the shooter's own character.

	This starts the sequence when the player steps onto the shooting line
	(Workspace.Functional.ShootingLine), runs its phases in order and cleans
	up after it. Each phase is its own controller in this folder:

	  Entry    HuntEntryController    the gun-toss cutscene: flicked up,
	                                  spinning with a trail, caught again
	  Aim      HuntAimController      locked on the line looking down the
	                                  valley, W/S riding the camera along it;
	                                  clicking an animal in reach picks it,
	                                  Leave steps off
	  Shoot    HuntShotController     the animal freezes, the player turns and
	                                  fires while the server rolls the result
	  Bullet   HuntBulletController   the bullet cam: dice, area banners,
	                                  speed lines, slow motion before the hit
	  Impact   HuntImpactController   the hit, the animal keels over and
	                                  poofs, its egg pops out and lands
	  Egg      HuntEggController      the size climb ("[1 in N]", BIG, LARGE)
	                                  and the hatch
	  Reveal   HuntRevealController   the animal is standing there; the camera
	                                  pulls out while its name spells out,
	                                  then the card fills in; a press sends
	                                  Hunt.Finish behind a circle transition
	                                  (HOME_TRANSITION), and the server takes
	                                  the player home holding the animal

	What they share: HuntState (the phase, instances to clean up), HuntPlayer
	(holding the character still), HuntCamera (every camera move), HuntProps
	(bullet, egg and animal models), HuntWorld (areas and ground), HuntInput
	(the next press) and HuntSounds.

	The GUI is StarterGui.HuntGui (ResetOnSpawn off, so the one copy lasts the
	session); each phase reads its own part of it. The shot through the impact
	is letterboxed (BlackBars), and so is the entry cutscene. Circle
	transitions hide the cuts into the cutscene, from it into aiming
	(STANCE_TRANSITION both times) and out of the stance (LEAVE_TRANSITION).

	The sequence runs guarded: an error in any phase is logged and cleans up
	like a death does (Finish sent if the animal was already won), so a bug
	or a broken GUI never leaves the player frozen in place.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

--//Configs
local HuntConfig = require(ReplicatedStorage.Shared.Configs.HuntConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)

--//Controllers
local PopupController = require(script.Parent.Parent.UI.PopupController)
local InventoryController = require(script.Parent.Parent.Inventory.InventoryController)
local HidePetsController = require(script.Parent.Parent.Animals.HidePetsController)
local HideHUDController = require(script.Parent.Parent.UI.HideHUDController)
local UIRef = require(script.Parent.Parent.UI.UIRef)
local BlackBars = require(script.Parent.Parent.UIEffects.BlackBars)
local CircleTransition = require(script.Parent.Parent.UIEffects.CircleTransition)
local WildAnimalsController = require(script.Parent.Parent.WildAnimals.WildAnimalsController)
local HuntAimController = require(script.Parent.HuntAimController)
local HuntBulletController = require(script.Parent.HuntBulletController)
local HuntEggController = require(script.Parent.HuntEggController)
local HuntEntryController = require(script.Parent.HuntEntryController)
local HuntImpactController = require(script.Parent.HuntImpactController)
local HuntRevealController = require(script.Parent.HuntRevealController)
local HuntShotController = require(script.Parent.HuntShotController)

--//Modules
local ShootingLine = require(ReplicatedStorage.Shared.Modules.ShootingLine)
local HuntAreaBanner = require(script.Parent.HuntAreaBanner)
local HuntCamera = require(script.Parent.HuntCamera)
local HuntDice = require(script.Parent.HuntDice)
local HuntInput = require(script.Parent.HuntInput)
local HuntPlayer = require(script.Parent.HuntPlayer)
local HuntStance = require(script.Parent.HuntStance)
local HuntSpeedLines = require(script.Parent.HuntSpeedLines)
local HuntState = require(script.Parent.HuntState)

local localPlayer = Players.LocalPlayer

local HUD_HOLD = "Hunt"

local HuntController = {}

-- Set once the player steps off the line, so standing on it after leaving
-- aim (or spawning on it) doesn't start another hunt straight away.
local leftLineSinceHunt = true
-- The wild animal picked for the shot, frozen until the shot resolves.
local frozenId: string? = nil

-- Tells the server the hunt is over without waiting for its answer (a
-- death or an error: nothing to open the screen on).
local function SendFinish()
	task.spawn(pcall, Net.Invoke, Net, RemoteConfig.Hunt.Finish.Name)
end

-- Sends Finish and waits until the server has moved the character off the
-- line (or said it couldn't), HOME_TRANSITION.MaxWait at most, so the
-- circle opens on the base instead of on the line a moment before the snap.
local function AwaitHome()
	local phase = HuntState.Phase
	local deadline = os.clock() + HuntConfig.HOME_TRANSITION.MaxWait
	local answer: boolean? = nil
	task.spawn(function()
		local ok, moved = pcall(Net.Invoke, Net, RemoteConfig.Hunt.Finish.Name)
		answer = ok and moved == true
	end)
	-- A death meanwhile has cleaned up already: stop waiting so the circle opens.
	while os.clock() < deadline and HuntState.Phase == phase do
		local line = ShootingLine.Get()
		local _, _, root = HuntPlayer.GetRig()
		local offLine = not (line and root and ShootingLine.IsOn(line, root.Position))
		if answer == false or (answer and offLine) then
			return
		end
		task.wait()
	end
end

local function Unfreeze()
	if frozenId then
		WildAnimalsController.Freeze(frozenId, false)
		frozenId = nil
	end
end

local function Cleanup()
	HuntInput.Stop()
	HuntEntryController.Stop()
	HuntAimController.Stop()
	HuntEggController.Hide()
	HuntRevealController.Hide()
	HuntAreaBanner.Hide()
	HuntDice.Hide()
	HuntSpeedLines.Hide()
	-- The holds lift first: if anything below throws on a half-destroyed rig,
	-- the player still gets their popups, HUD and backpack back.
	PopupController.SetBlocked(HUD_HOLD, false)
	HidePetsController.SetHunting(false)
	InventoryController.SetBackpackHold("Hunt", false)
	HideHUDController.SetHold(HUD_HOLD, false)
	BlackBars.Hide()
	Unfreeze()
	WildAnimalsController.KeepClear(nil)
	WildAnimalsController.FocusShot(nil)
	HuntState.DestroyTracked()

	local _, humanoid, root = HuntPlayer.GetRig()
	HuntCamera.Restore(humanoid)
	HuntStance.Stop()
	HuntPlayer.Unlock(root)
	HuntState.Phase = "Idle"
end

-- Covers the screen with `transition`, runs `whileCovered` (unless a death
-- cleaned up meanwhile), and clears it.
local function BehindTransition(transition: { Time: number, Hold: number }, whileCovered: () -> ())
	local phase = HuntState.Phase
	CircleTransition.Play(transition.Time, transition.Hold)
	if HuntState.Phase == phase then
		whileCovered()
	end
end

local function Leave()
	BehindTransition(HuntConfig.LEAVE_TRANSITION, function()
		local line = ShootingLine.Get()
		local character, _, root = HuntPlayer.GetRig()
		if line and character and root and ShootingLine.IsOn(line, root.Position) then
			-- Back off the line, behind it (against the valley direction), far
			-- enough that the line check doesn't start another hunt.
			-- Local +Z is world -LookVector, so the side away from the valley is
			-- +Z when the valley runs along LookVector, -Z otherwise.
			local localRoot = line.CFrame:PointToObjectSpace(root.Position)
			local side = if line.CFrame.LookVector:Dot(ShootingLine.Direction(line)) >= 0 then 1 else -1
			local goal = line.CFrame:PointToWorldSpace(Vector3.new(localRoot.X, localRoot.Y, side * (line.Size.Z / 2 + HuntConfig.LEAVE_PUSH)))
			character:PivotTo(character:GetPivot() + Vector3.new(goal.X - root.Position.X, 0, goal.Z - root.Position.Z))
			root.AssemblyLinearVelocity = Vector3.zero
		end
		Cleanup()
	end)
end

local function GoHome()
	local phase = HuntState.Phase
	local release = CircleTransition.Cover(HuntConfig.HOME_TRANSITION.Time)
	-- Guarded so the circle always opens again, even if this breaks.
	local ok, err = pcall(function()
		if HuntState.Phase ~= phase then
			return
		end
		AwaitHome()
		-- A death while waiting has cleaned up already.
		if HuntState.Phase == phase then
			Cleanup()
		end
	end)
	task.delay(HuntConfig.HOME_TRANSITION.Hold, release)
	if not ok then
		error(err, 0)
	end
end

-- Shoot through the hatch, then the reveal. A phase that finds the sequence
-- already cleaned up (the character died) just returns.
local function PlayHunt(line: BasePart, character: Model, root: BasePart, wildId: string)
	local _, model = WildAnimalsController.Get(wildId)
	if not model then
		HuntState.Phase = "Aiming"
		return
	end
	frozenId = wildId
	WildAnimalsController.Freeze(wildId, true)
	WildAnimalsController.FocusShot(wildId)
	BlackBars.Show()
	local target = model:GetBoundingBox().Position

	local result, start = HuntShotController.Play(character, root, wildId, target)
	if not HuntState.Is("Shooting") then
		return
	elseif not result then
		-- Refused (out of reach by the server's count, or too soon): back to aiming.
		BlackBars.Hide()
		Unfreeze()
		WildAnimalsController.FocusShot(nil)
		HuntStance.Relax()
		HuntState.Phase = "Aiming"
		HuntAimController.ShowRefused()
		return
	end

	HuntState.Phase = "Playing"
	HuntAimController.Stop()
	frozenId = nil
	-- Ours from here, so it goes with the sequence even if the flight is cut short.
	local animal = WildAnimalsController.Remove(wildId)
	if animal then
		HuntState.Track(animal)
	end
	if not HuntBulletController.Play(line, result, start, target) then
		return
	end
	-- The egg lands in the middle of a lane: nothing walks through it or the
	-- reveal (Cleanup brings the others back).
	WildAnimalsController.KeepClear(target)
	local landing = animal and HuntImpactController.Play(result, animal, (target - start).Unit)
	BlackBars.Hide()
	HuntDice.Dismiss()
	if not landing then
		if HuntState.Is("Playing") then
			-- The animal is already won, so the server still hands it over.
			GoHome()
		end
		return
	end

	local hatched = HuntEggController.Play(result, landing)
	if not hatched then
		return
	end
	if HuntRevealController.Play(result, landing, hatched) then
		GoHome()
	end
end

-- Aims until a shot lands or the player leaves; a refused shot aims again.
local function RunSequence(line: BasePart, character: Model, root: BasePart)
	local resume = false
	while HuntState.Is("Aiming") do
		local choice = HuntAimController.Play(line, root.Position, resume)
		resume = true
		if not HuntState.Is("Aiming") or not choice then
			return
		elseif choice.Kind == "Leave" then
			Leave()
			return
		end
		HuntState.Phase = "Shooting"
		PlayHunt(line, character, root, choice.WildId)
	end
end

-- Behind a circle transition, locks the player into the stance and plays
-- the gun-toss cutscene (letterboxed); behind a second one, starts aiming.
-- Each snap happens while the circle has the screen covered.
local function StartBehindTransition(line: BasePart, character: Model, humanoid: Humanoid, root: BasePart, entryPoint: Vector3)
	HidePetsController.SetHunting(true)
	InventoryController.SetBackpackHold("Hunt", true)
	HideHUDController.SetHold(HUD_HOLD, true)
	PopupController.Dismiss()
	CircleTransition.Play(HuntConfig.STANCE_TRANSITION.Time, HuntConfig.STANCE_TRANSITION.Hold)
	if not HuntState.Is("Entering") then
		return
	end
	HuntPlayer.Lock(line, character, humanoid, root, entryPoint)
	BlackBars.Show()
	if not HuntEntryController.Play(character, root, function()
		HuntStance.Begin(character, root, humanoid)
	end) then
		return
	end

	CircleTransition.Play(HuntConfig.STANCE_TRANSITION.Time, HuntConfig.STANCE_TRANSITION.Hold)
	if not HuntState.Is("Entering") then
		return
	end
	BlackBars.Hide()
	HuntState.Phase = "Aiming"
	RunSequence(line, character, root)
end

-- The whole sequence, with any error in it cleaned up the way a death is.
local function RunGuarded(line: BasePart, character: Model, humanoid: Humanoid, root: BasePart, entryPoint: Vector3)
	local ok, err = xpcall(StartBehindTransition, debug.traceback, line, character, humanoid, root, entryPoint)
	if ok then
		return
	end
	warn(`[HuntController] the hunt broke, cleaning up: {err}`)
	-- Shooting too: the server may have accepted the shot already, and a
	-- Finish with no hunt pending does nothing.
	if HuntState.Is("Shooting") or HuntState.Is("Playing") or HuntState.Is("Reveal") then
		SendFinish()
	end
	if not HuntState.Is("Idle") then
		Cleanup()
	end
end

local function EnterStance(line: BasePart)
	local character, humanoid, root = HuntPlayer.GetRig()
	if not (character and humanoid and root) then
		return
	end
	-- Claimed now, so the line check doesn't start a second one meanwhile.
	HuntState.Phase = "Entering"
	PopupController.SetBlocked(HUD_HOLD, true)
	leftLineSinceHunt = false
	task.spawn(RunGuarded, line, character, humanoid, root, root.Position)
end

local function Update()
	if not HuntState.Is("Idle") then
		return
	end
	local line = ShootingLine.Get()
	local _, humanoid, root = HuntPlayer.GetRig()
	if not (line and humanoid and root) then
		return
	end

	if not ShootingLine.IsOn(line, root.Position) then
		leftLineSinceHunt = true
	elseif leftLineSinceHunt and not humanoid.Sit then
		EnterStance(line)
	end
end

-- A death mid-hunt: once shot, the animal is already won (the server saved
-- it on Shoot), so the Finish still goes out; the server hands its Tool
-- over on CharacterRemoving either way.
local function OnCharacterRemoving()
	local phase = HuntState.Phase
	if phase == "Idle" then
		return
	end
	if phase == "Playing" or phase == "Reveal" then
		SendFinish()
	end
	Cleanup()
end

-- Whether a hunt is on screen, from stepping onto the line to dismissing the
-- reveal - for anything that shouldn't interrupt it.
function HuntController.IsHunting(): boolean
	return not HuntState.Is("Idle")
end

function HuntController.Start()
	local gui = UIRef.Await({ "HuntGui" }) :: ScreenGui
	HuntAimController.Bind(gui)
	HuntEggController.Bind(gui)
	HuntRevealController.Bind(gui)
	HuntAreaBanner.Bind(gui)
	HuntDice.Bind(gui)
	HuntSpeedLines.Bind(gui)

	localPlayer.CharacterRemoving:Connect(OnCharacterRemoving)
	RunService.Heartbeat:Connect(Update)
end

return HuntController
