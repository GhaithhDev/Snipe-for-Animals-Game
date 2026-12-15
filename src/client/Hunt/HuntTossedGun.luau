--!strict
--[[
	HuntTossedGun

	The gun in the air during the entry toss. The real gun stays welded in
	the hand (GunService's weld, which the server owns) but is hidden on this
	client only (LocalTransparencyModifier), and an inert local copy of the
	same gun flies in its place, trailing Shared.Assets.VFX.
	<HuntEntryConfig.TRAIL>. On the catch the copy goes and the real gun
	shows again, sitting exactly where the copy landed.

	Everything it makes is tracked by HuntState, so a death mid-toss cleans
	it up, and Catch (also called by the hunt's cleanup) always shows the
	real gun again.

	Reads from the character: the held gun (GunsConfig.HELD_MODEL_NAME and its
	GUN_ATTRIBUTE). Reads Shared.Assets.Guns.<gun name>.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

--//Configs
local GunsConfig = require(ReplicatedStorage.Shared.Configs.GunsConfig)
local HuntEntryConfig = require(ReplicatedStorage.Shared.Configs.HuntEntryConfig)

--//Modules
local HuntProps = require(script.Parent.HuntProps)
local HuntState = require(script.Parent.HuntState)

local HuntTossedGun = {}

local heldGun: Model? = nil
local copy: Model? = nil
local trail: BasePart? = nil

-- The gun model welded into `character`'s hand, nil without one.
function HuntTossedGun.FindHeld(character: Model): Model?
	local gun = character:FindFirstChild(GunsConfig.HELD_MODEL_NAME)
	return if gun and gun:IsA("Model") and gun:GetAttribute(GunsConfig.GUN_ATTRIBUTE) then gun else nil
end

local function SetHeldShown(gun: Model, shown: boolean)
	for _, part in gun:GetDescendants() do
		if part:IsA("BasePart") then
			part.LocalTransparencyModifier = if shown then 0 else 1
		end
	end
end

local function BuildCopy(gun: Model): Model?
	local guns = ReplicatedStorage.Shared.Assets:FindFirstChild("Guns")
	local template = guns and guns:FindFirstChild(tostring(gun:GetAttribute(GunsConfig.GUN_ATTRIBUTE)))
	return template and HuntProps.BuildProp(template)
end

-- Takes the gun out of the hand: hides the real one and puts a flying copy
-- where it is. Returns false (changing nothing) if the character has no gun
-- or its model is missing.
function HuntTossedGun.Release(character: Model): boolean
	HuntTossedGun.Catch()
	local gun = HuntTossedGun.FindHeld(character)
	local flying = gun and BuildCopy(gun)
	if not (gun and flying) then
		return false
	end
	heldGun, copy = gun, flying
	flying:PivotTo(gun:GetPivot())
	flying.Parent = Workspace
	HuntState.Track(flying)
	SetHeldShown(gun, false)

	local trailTemplate = HuntProps.GetVFX(HuntEntryConfig.TRAIL)
	if trailTemplate and trailTemplate:IsA("BasePart") then
		local ribbon = trailTemplate:Clone()
		ribbon.CFrame = CFrame.new(gun:GetPivot().Position)
		ribbon.Parent = Workspace
		trail = HuntState.Track(ribbon)
	end
	return true
end

-- Where the real gun is (it follows the hand even while hidden), so the
-- flight can end exactly on it.
function HuntTossedGun.HandCFrame(): CFrame?
	return heldGun and heldGun.Parent and heldGun:GetPivot()
end

-- Moves the flying copy, its trail following unspun.
function HuntTossedGun.Place(cframe: CFrame)
	if copy then
		copy:PivotTo(cframe)
	end
	if trail then
		trail.CFrame = CFrame.new(cframe.Position)
	end
end

-- The catch: the copy is gone and the real gun shows again; the trail stops
-- emitting and its ribbon fades out on its own (it goes with the sequence).
-- Safe to call however far the toss got, so cleanup calls it too.
function HuntTossedGun.Catch()
	if copy then
		copy:Destroy()
		copy = nil
	end
	local ribbon = trail and trail:FindFirstChildOfClass("Trail")
	if ribbon then
		ribbon.Enabled = false
	end
	trail = nil
	if heldGun then
		SetHeldShown(heldGun, true)
		heldGun = nil
	end
end

return HuntTossedGun
