--!strict
--[[
	LoadTracker

	Runs the stages in IntroConfig.STAGES and answers how far along they are.
	They run at once. Tick must be called every frame while anything reads the
	tracker, so polled stages and timeouts move on.

	A stage that hits its Timeout counts as done: slow content shouldn't keep a
	player out of the game. Its work carries on in the background.

	Reads LocalPlayer's DataLoaded attribute (DataConfig) and the boot
	attributes the client bootstrap reports (IntroConfig.ATTRIBUTES).
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local IntroConfig = require(script.Parent:WaitForChild("IntroConfig") :: ModuleScript) :: any

--//Modules
local AssetPreloader = require(script.Parent:WaitForChild("AssetPreloader") :: ModuleScript) :: any

type Stage = {
	Key: string,
	Text: string,
	Weight: number,
	Timeout: number,
	Essential: boolean,
	Fraction: number,
	Done: boolean,
}

local LocalPlayer = Players.LocalPlayer

local LoadTracker = {}

local stages: { Stage } = {}
local byKey: { [string]: Stage } = {}
local startedAt = 0
local gameLoadedAt: number? = nil

local function Finish(stage: Stage)
	stage.Fraction = 1
	stage.Done = true
end

local function SetFraction(stage: Stage, fraction: number)
	if not stage.Done then
		stage.Fraction = math.clamp(fraction, 0, 1)
	end
end

local function WaitFor(stage: Stage)
	while not stage.Done do
		task.wait()
	end
end

local function FindPath(path: { string }): Instance?
	local node: Instance? = game:GetService(path[1] :: any)
	for index = 2, #path do
		node = node and node:FindFirstChild(path[index])
	end
	return node
end

local function RequiredGuis(): { Instance }
	local playerGui = LocalPlayer:FindFirstChildOfClass("PlayerGui")
	local found = {}
	for _, name in IntroConfig.REQUIRED_GUIS do
		local gui = playerGui and playerGui:FindFirstChild(name)
		if gui then
			table.insert(found, gui)
		end
	end
	return found
end

------------------------------------------------------------------------
-- Stages that do work of their own
------------------------------------------------------------------------

-- Streams in the ground around the character before the player sees it.
local function LoadMap(stage: Stage)
	local character = LocalPlayer.Character or LocalPlayer.CharacterAdded:Wait()
	local root = character:WaitForChild("HumanoidRootPart", stage.Timeout) :: BasePart?
	SetFraction(stage, IntroConfig.MAP_CHARACTER_SHARE)
	if root then
		local ok, problem = pcall(function()
			LocalPlayer:RequestStreamAroundAsync(root.Position, stage.Timeout)
		end)
		if not ok then
			warn(`[Intro] streaming around the spawn failed: {problem}`)
		end
	end
	Finish(stage)
end

local function Download(stage: Stage, roots: { Instance })
	AssetPreloader.Fetch(AssetPreloader.Collect(roots), function(fraction: number)
		SetFraction(stage, fraction)
	end)
	Finish(stage)
end

-- The menus' own pictures first, so they win on a slow connection.
local function LoadContent()
	WaitFor(byKey.UI)
	Download(byKey.Images, RequiredGuis())

	local roots = {}
	for _, path in IntroConfig.PRELOAD.Roots do
		local root = FindPath(path)
		if root then
			table.insert(roots, root)
		end
	end
	Download(byKey.Assets, roots)
end

------------------------------------------------------------------------
-- Stages that are watched
------------------------------------------------------------------------

local function PollData(stage: Stage)
	local shared = ReplicatedStorage:FindFirstChild("Shared")
	local configs = shared and shared:FindFirstChild("Configs")
	local dataConfig = configs and configs:FindFirstChild("DataConfig")
	if dataConfig and LocalPlayer:GetAttribute((require :: any)(dataConfig).DATA_LOADED_ATTRIBUTE) == true then
		Finish(stage)
	end
end

local function PollControllers(stage: Stage)
	if LocalPlayer:GetAttribute(IntroConfig.ATTRIBUTES.BootDone) == true then
		Finish(stage)
	else
		SetFraction(stage, LocalPlayer:GetAttribute(IntroConfig.ATTRIBUTES.BootProgress) or 0)
	end
end

local function PollUI(stage: Stage)
	local present, needed = #RequiredGuis(), #IntroConfig.REQUIRED_GUIS
	if present >= needed then
		Finish(stage)
	else
		SetFraction(stage, present / needed)
	end
end

local POLLS: { [string]: (stage: Stage) -> () } = {
	Data = PollData,
	Controllers = PollControllers,
	UI = PollUI,
}

-- Runs once, when the game has replicated or the Game stage timed out.
local function OnGameLoaded()
	if gameLoadedAt then
		return
	end
	gameLoadedAt = os.clock()
	Finish(byKey.Game)
	task.spawn(LoadMap, byKey.Map)
	task.spawn(LoadContent)
end

local function CheckTimeout(stage: Stage)
	local since = if stage.Key == "Game" then startedAt else gameLoadedAt
	if stage.Done or not since or os.clock() - since < stage.Timeout then
		return
	end
	warn(`[Intro] "{stage.Key}" timed out after {stage.Timeout}s; carrying on without it.`)
	Finish(stage)
	if stage.Key == "Game" then
		OnGameLoaded()
	end
end

------------------------------------------------------------------------
-- The tracker
------------------------------------------------------------------------

function LoadTracker.Start()
	startedAt = os.clock()
	for _, definition in IntroConfig.STAGES do
		local stage = table.clone(definition)
		stage.Fraction = 0
		stage.Done = false
		table.insert(stages, stage)
		byKey[stage.Key] = stage
	end
	task.spawn(function()
		if not game:IsLoaded() then
			game.Loaded:Wait()
		end
		OnGameLoaded()
	end)
end

function LoadTracker.Tick()
	for _, stage in stages do
		local poll = POLLS[stage.Key]
		if poll and not stage.Done then
			poll(stage)
		end
		CheckTimeout(stage)
	end
end

-- How full the bar should be, 0 to 1.
function LoadTracker.Overall(): number
	local filled, total = 0, 0
	for _, stage in stages do
		filled += stage.Weight * stage.Fraction
		total += stage.Weight
	end
	return if total > 0 then filled / total else 1
end

-- What the player is waiting for: the first stage still going.
function LoadTracker.Status(): string
	for _, stage in stages do
		if not stage.Done then
			return stage.Text
		end
	end
	return IntroConfig.TEXT.Ready
end

function LoadTracker.EssentialsReady(): boolean
	for _, stage in stages do
		if stage.Essential and not stage.Done then
			return false
		end
	end
	return true
end

function LoadTracker.AllDone(): boolean
	for _, stage in stages do
		if not stage.Done then
			return false
		end
	end
	return true
end

return LoadTracker
