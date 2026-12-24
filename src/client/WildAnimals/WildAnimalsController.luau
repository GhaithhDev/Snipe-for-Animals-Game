--!strict
--[[
	WildAnimalsController

	Draws this player's own wild animals - the ones only they can shoot
	(WildAnimalsService rolls them) - and the Eternal everyone shares, crossing the valley from gate to gate.
	Asks the server for the roster once (Hunt.Roster) and adds each replacement
	as it's sent (Hunt.Spawned). Hunt.Claimed takes the Eternal away when
	someone else shoots it.

	Where an animal is comes from WildCrossing and the server's clock, never
	from what was drawn last frame, so the one on screen is where the server
	measures a shot. Each gets its body when it sets off and loses it when it
	arrives. Only crossings near the camera (HuntConfig.WILD_ACTIVE_DISTANCE)
	get one at all, so the far areas cost nothing.

	The hunt reads them through here: which animal a part belongs to, where
	each one is, Freeze (stop the target in its tracks for the shot), Remove
	(it's been shot - the hunt plays its fall and takes the model), KeepClear
	(fade out the ones that would walk through a close-up) and FocusShot
	(during a shot only the target is on screen: the others are taken out of
	the Workspace, effects and all, and no new ones are drawn until it ends).

	The models live in a client-made Workspace.<HuntConfig.WILD_FOLDER_NAME>
	folder.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

--//Configs
local HuntConfig = require(ReplicatedStorage.Shared.Configs.HuntConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)

--//Modules
local WildCrossing = require(ReplicatedStorage.Shared.Modules.WildCrossing)
local WildAnimalModel = require(script.Parent.WildAnimalModel)

local WildAnimalsController = {}

type Candidate = { Wild: HuntConfig.WildAnimal, Distance: number }
type Animal = { Wild: HuntConfig.WildAnimal, Body: WildAnimalModel.Body, Frozen: boolean }

local animals: { [string]: Animal } = {}
local byModel: { [Model]: string } = {}
-- On the roster but not drawn: not set off yet, or too far away.
local waiting: { [string]: HuntConfig.WildAnimal } = {}
local folder: Folder
-- The animal being shot (FocusShot): every other one is hidden meanwhile.
local shotTarget: string? = nil
-- The spot being kept clear for a close-up (KeepClear), nil for none.
local clearCenter: Vector3? = nil
-- The furthest the camera has been from that spot: how far around it is clear.
local clearDistance = 0

-- The last Eternal someone else shot, so a roster asked for before that
-- doesn't bring it back.
local lastClaimed: string? = nil

local function Add(wild: HuntConfig.WildAnimal)
	if wild.Id ~= lastClaimed and not animals[wild.Id] then
		waiting[wild.Id] = wild
	end
end

local function DistanceFrom(wild: HuntConfig.WildAnimal, cameraPosition: Vector3): number
	return (wild.Home - cameraPosition).Magnitude
end

-- Grows the space kept clear to reach the camera. It never shrinks during one
-- close-up, so the animals around it don't come and go as the camera moves in
-- and out.
local function GrowClearSpace(cameraPosition: Vector3)
	if clearCenter then
		clearDistance = math.max(clearDistance, (cameraPosition - clearCenter).Magnitude)
	end
end

-- How a body standing at `ground` sits with the close-up: whether it's in the
-- space kept clear, and whether it's blocking - in that space on the camera's
-- side of the spot, where it could cover it.
local function GetClearance(body: WildAnimalModel.Body, ground: Vector3, cameraPosition: Vector3): (boolean, boolean)
	local center = clearCenter
	if not center then
		return false, false
	end
	local offset = (ground - center) * Vector3.new(1, 0, 1)
	local gap = offset.Magnitude - body.Reach - clearDistance
	return gap < HuntConfig.WILD_CLEAR_MARGIN, gap < 0 and offset:Dot(cameraPosition - center) > 0
end

-- Gives a waiting animal its body, already faded out if it would appear in
-- the way of a close-up.
local function Draw(wild: HuntConfig.WildAnimal, cameraPosition: Vector3, now: number)
	local body = WildAnimalModel.Build(wild.AnimalName, nil)
	if not body then
		return
	end
	local ground = WildCrossing.Sample(wild, now)
	if GetClearance(body, ground, cameraPosition) then
		WildAnimalModel.SetFade(body, 1)
	end
	body.Model.Name = wild.AnimalName
	body.Model.Parent = folder
	animals[wild.Id] = { Wild = wild, Body = body, Frozen = false }
	byModel[body.Model] = wild.Id
end

local function Erase(id: string, animal: Animal)
	animals[id] = nil
	byModel[animal.Body.Model] = nil
	animal.Body.Model:Destroy()
end

-- Draws the waiting animals that are crossing near the camera, nearest first
-- and WILD_BUILDS_PER_FRAME at most; the rest get their turn next frame.
local function DrawNearest(cameraPosition: Vector3, now: number)
	local ready: { Candidate } = {}
	for id, wild in waiting do
		if now >= wild.EndsAt then
			waiting[id] = nil
		elseif not shotTarget and now >= wild.StartsAt then
			local distance = DistanceFrom(wild, cameraPosition)
			if distance <= HuntConfig.WILD_ACTIVE_DISTANCE then
				table.insert(ready, { Wild = wild, Distance = distance })
			end
		end
	end
	table.sort(ready, function(a: Candidate, b: Candidate)
		return a.Distance < b.Distance
	end)
	for index = 1, math.min(#ready, HuntConfig.WILD_BUILDS_PER_FRAME) do
		local wild = ready[index].Wild
		waiting[wild.Id] = nil
		Draw(wild, cameraPosition, now)
	end
end

-- Moves `body`'s fade one frame toward gone if it's in the space kept clear,
-- back if not. One that's blocking goes at once: the camera can pull back past
-- it (a skipped reveal jumps there) faster than it could fade.
local function StepFade(body: WildAnimalModel.Body, ground: Vector3, cameraPosition: Vector3, deltaTime: number)
	local inSpace, blocking = GetClearance(body, ground, cameraPosition)
	if blocking then
		WildAnimalModel.SetFade(body, 1)
		return
	end
	local step = deltaTime / HuntConfig.WILD_CLEAR_FADE
	WildAnimalModel.SetFade(body, math.clamp(body.Fade + (if inSpace then step else -step), 0, 1))
end

local function Update(deltaTime: number)
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local cameraPosition = camera.CFrame.Position
	local now = Workspace:GetServerTimeNow()
	GrowClearSpace(cameraPosition)
	DrawNearest(cameraPosition, now)
	local releaseDistance = HuntConfig.WILD_ACTIVE_DISTANCE + HuntConfig.WILD_ACTIVE_MARGIN
	for id, animal in animals do
		local wild, body = animal.Wild, animal.Body
		if animal.Frozen then
			continue
		elseif now >= wild.EndsAt then
			Erase(id, animal)
		elseif DistanceFrom(wild, cameraPosition) > releaseDistance then
			Erase(id, animal)
			waiting[id] = wild
		elseif shotTarget and id ~= shotTarget then
			continue
		else
			local ground, facing, jumping = WildCrossing.Sample(wild, now)
			WildAnimalModel.Place(body, ground, facing)
			if not body.Model.Parent then body.Model.Parent = folder end
			WildAnimalModel.SetWalking(body, not jumping)
			StepFade(body, ground, cameraPosition, deltaTime)
		end
	end
end

-- Hide whole models, including mutation effects. The shot keeps its model
-- after Remove hands it to the impact sequence. Queue new arrivals until reset.
function WildAnimalsController.FocusShot(target: string?)
	if shotTarget == target then return end
	shotTarget = target
	if not target then
		Update(0)
		return
	end
	for id, animal in animals do
		local body = animal.Body
		if id == target then
			WildAnimalModel.SetFade(body, 0)
		else
			WildAnimalModel.SetWalking(body, false)
			body.Model.Parent = nil
		end
	end
end

local function LoadRoster()
	for try = 1, HuntConfig.ROSTER_TRIES do
		local ok, roster = pcall(Net.Invoke, Net, RemoteConfig.Hunt.Roster.Name)
		if ok and typeof(roster) == "table" then
			for _, wild in roster :: { HuntConfig.WildAnimal } do
				Add(wild)
			end
			return
		end
		warn(`[WildAnimalsController] couldn't load the wild animals (try {try}): {roster}`)
		task.wait(HuntConfig.ROSTER_RETRY_DELAY)
	end
end

-- The wild animal whose model `instance` is part of, nil for anything else.
function WildAnimalsController.FromInstance(instance: Instance?): string?
	local model = instance and instance:FindFirstAncestorOfClass("Model")
	while model do
		local id = byModel[model]
		if id then
			return id
		end
		model = model:FindFirstAncestorOfClass("Model")
	end
	return nil
end

function WildAnimalsController.Get(id: string): (HuntConfig.WildAnimal?, Model?)
	local animal = animals[id]
	if not animal then
		return nil, nil
	end
	return animal.Wild, animal.Body.Model
end

-- Every wild animal model on screen, keyed by its id.
function WildAnimalsController.All(): { [string]: Model }
	local list = {}
	for id, animal in animals do
		if not shotTarget or id == shotTarget then
			list[id] = animal.Body.Model
		end
	end
	return list
end

-- The folder the models are in, for raycasts that should only hit them.
function WildAnimalsController.Folder(): Folder
	return folder
end

-- Stops `id` where it stands (standing still) until it's removed or thawed.
function WildAnimalsController.Freeze(id: string, frozen: boolean)
	local animal = animals[id]
	if animal then
		animal.Frozen = frozen
		WildAnimalModel.SetWalking(animal.Body, not frozen)
	end
end

-- Keeps the space around `center`, out to the camera, clear for a close-up:
-- the animals in it fade out, still crossing, and fade back in as they leave
-- it. Nil brings them all back.
function WildAnimalsController.KeepClear(center: Vector3?)
	clearCenter = center
	clearDistance = 0
end

-- Takes `id` off the list and hands its model over (the hunt plays its fall
-- and destroys it). Nil if there's no such animal.
function WildAnimalsController.Remove(id: string): Model?
	local animal = animals[id]
	if not animal then
		return nil
	end
	animals[id] = nil
	byModel[animal.Body.Model] = nil
	WildAnimalModel.SetWalking(animal.Body, false)
	return animal.Body.Model
end

function WildAnimalsController.Start()
	folder = Instance.new("Folder")
	folder.Name = HuntConfig.WILD_FOLDER_NAME
	folder.Parent = Workspace

	Net:Connect(RemoteConfig.Hunt.Spawned.Name, function(wild: HuntConfig.WildAnimal)
		Add(wild)
	end)
	Net:Connect(RemoteConfig.Hunt.Claimed.Name, function(id: string)
		lastClaimed = id
		waiting[id] = nil
		local animal = animals[id]
		if animal then
			Erase(id, animal)
		end
	end)
	task.spawn(LoadRoster)
	RunService.Heartbeat:Connect(Update)
end

return WildAnimalsController
