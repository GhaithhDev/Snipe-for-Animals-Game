--[[
	MountSeatController

	Keeps every visible rider sat on their mount's MountPoint as the part it
	hangs off animates. MountService welds the rider to the mount using the
	MountPoint's resting spot, and the mount's animations only play on clients,
	so each client shifts each rider's body by however far the MountPoint has
	moved from that spot.

	The rider's HumanoidRootPart stays where physics puts it - only its root
	joint's offset moves, which carries the rest of the body with it. That is a
	Motor6D's C0 on older rigs, and the HumanoidRootPart-side attachment of the
	root AnimationConstraint on rigs using the avatar joint upgrade.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

--//Configs
local MountConfig = require(ReplicatedStorage.Shared.Configs.MountConfig)

type Seat = {
	mount: Model,
	weld: Weld,
	mountPoint: Attachment,
	rootJoint: Motor6D | Attachment,
	originalOffset: CFrame,
}

local MountSeatController = {}

local seats: { [Model]: Seat } = {}

local function FindRootJoint(character: Model): (Motor6D | Attachment)?
	local rootPart = character:FindFirstChild("HumanoidRootPart")
	if not rootPart then
		return nil
	end
	for _, descendant in character:GetDescendants() do
		if descendant:IsA("Motor6D") and descendant.Part0 == rootPart then
			return descendant
		end
		if descendant:IsA("AnimationConstraint") and descendant.Attachment0 and descendant.Attachment0.Parent == rootPart then
			return descendant.Attachment0
		end
	end
	return nil
end

local function GetJointOffset(joint: Motor6D | Attachment): CFrame
	return if joint:IsA("Motor6D") then joint.C0 else (joint :: Attachment).CFrame
end

local function SetJointOffset(joint: Motor6D | Attachment, offset: CFrame)
	if joint:IsA("Motor6D") then
		joint.C0 = offset
	else
		(joint :: Attachment).CFrame = offset
	end
end

-- A swap to another pet keeps the original offset already recorded, since by
-- then the joint is still carrying the old mount's offset.
local function GetSeat(character: Model, mount: Model): Seat?
	local seat = seats[character]
	if seat and seat.mount == mount and seat.rootJoint.Parent then
		return seat
	end

	local weld = mount:FindFirstChild("MountWeld", true)
	local mountPoint = mount:FindFirstChild(MountConfig.MOUNT_ATTACHMENT_NAME, true)
	if not (weld and weld:IsA("Weld") and weld.Part1 and mountPoint and mountPoint:IsA("Attachment")) then
		return nil
	end

	local rootJoint = if seat and seat.rootJoint.Parent then seat.rootJoint else FindRootJoint(character)
	if not rootJoint then
		return nil
	end

	local newSeat: Seat = {
		mount = mount,
		weld = weld,
		mountPoint = mountPoint,
		rootJoint = rootJoint,
		originalOffset = if seat and seat.rootJoint == rootJoint then seat.originalOffset else GetJointOffset(rootJoint),
	}
	seats[character] = newSeat
	return newSeat
end

-- weld.C0 is the inverse of the resting seat, so this is identity until the
-- mount's animation moves the MountPoint.
local function UpdateSeat(seat: Seat)
	local animalRoot = seat.weld.Part1 :: BasePart
	local mountPointNow = animalRoot.CFrame:ToObjectSpace(seat.mountPoint.WorldCFrame)
	SetJointOffset(seat.rootJoint, seat.weld.C0 * mountPointNow * MountConfig.RIDER_SEAT_OFFSET * seat.originalOffset)
end

local function UpdateSeats()
	local seated: { [Model]: boolean } = {}

	for _, player in Players:GetPlayers() do
		local character = player.Character
		local mount = character and character:FindFirstChild(MountConfig.MOUNT_MODEL_NAME)
		if not (character and mount and mount:IsA("Model")) then
			continue
		end

		local seat = GetSeat(character, mount)
		if seat then
			UpdateSeat(seat)
			seated[character] = true
		end
	end

	for character, seat in seats do
		if not seated[character] then
			if seat.rootJoint.Parent then
				SetJointOffset(seat.rootJoint, seat.originalOffset)
			end
			seats[character] = nil
		end
	end
end

function MountSeatController.Start()
	RunService.PreRender:Connect(UpdateSeats)
end

return MountSeatController
