--[[
	LeaveRewardService

	The gift offered once per session when a player opens the Roblox escape menu
	and comes back (see LeaveRewardConfig for the rewards and the gates).

	Only the client can see that menu - GuiService.MenuOpened/MenuClosed are
	client-only signals - so the client is what tells us the moment happened.
	It is trusted for exactly that and nothing else: whether the player is
	eligible, what the offer is worth and whether it has already been taken are
	all decided here, and a client that fires Request on a loop gets one offer
	per session like everyone else.

	Two remotes rather than one because the popup has to show the numbers before
	the player commits: Request hands over the resolved offer and burns the
	session's one shot, Claim pays it.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

--//Configs
local DailyRewardsConfig = require(ReplicatedStorage.Shared.Configs.DailyRewardsConfig)
local LeaveRewardConfig = require(ReplicatedStorage.Shared.Configs.LeaveRewardConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)

--//Modules
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)

--//Services
local DataManager = require(ServerScriptService.Server.Data.Manager)
local RewardsService -- injected in Start

local LeaveRewardService = {}

-- All session-scoped: the offer is deliberately once per *server visit*, so
-- nothing here is persisted and rejoining resets it (which MIN_SESSION_SECONDS
-- is what makes unprofitable).
local sessionStartedAt: { [Player]: number } = {}
local offered: { [Player]: boolean } = {}
local claimed: { [Player]: boolean } = {}

-- Whether TutorialCompleted was already true the moment this player's profile
-- loaded. nil means we never got to read it (they left mid-load), which is
-- treated as "don't know" and so never waives the gate. See waivesSessionGate.
local tutorialDoneAtJoin: { [Player]: boolean } = {}

local function getElapsed(player: Player): number
	local startedAt = sessionStartedAt[player]
	return startedAt and Workspace:GetServerTimeNow() - startedAt or 0
end

-- True for a player who arrived mid-tutorial and has since finished it, who is
-- let past MIN_SESSION_SECONDS.
--
-- The gate exists only to make rejoin-farming cost more time than it pays, and
-- this player cannot be a rejoin-farmer: TutorialCompleted is persisted and set
-- exactly once ever (TutorialService), so "not done at join" is only ever true
-- on a profile's very first session. The waiver is therefore once per account
-- for all time, and the anti-farm guarantee is untouched.
--
-- They are also the players it matters most for: someone who just worked
-- through the tutorial has put in real time, has nothing yet, and is at the
-- likeliest moment to walk away - but on a fresh profile the raw session clock
-- says they only just arrived.
local function waivesSessionGate(player: Player): boolean
	-- == false, not `not`: nil means the join-time read never happened, and an
	-- unknown must never waive the gate.
	return tutorialDoneAtJoin[player] == false and DataManager.Get(player, "TutorialCompleted") == true
end

-- The offer as it stands for this player right now. Resolved through the same
-- DailyRewardsConfig.Resolve the daily and playtime cards use, so the numbers
-- the popup shows are the numbers Claim pays a moment later.
local function buildOffer(player: Player)
	local progress = RewardsService.GetProgress(player)

	local offer = { Cash = 0, BoostMinutes = 0, BoostMultiplier = 0 }
	for _, reward in LeaveRewardConfig.Rewards do
		local resolved = DailyRewardsConfig.Resolve(reward, progress)
		if resolved.Type == "Cash" then
			offer.Cash += resolved.Amount or 0
		elseif resolved.Type == "MoneyBoost" then
			offer.BoostMinutes += resolved.DurationMinutes or 0
			offer.BoostMultiplier = resolved.Multiplier or 2
		end
	end
	return offer
end

-- nil is a refusal, and the client shows nothing at all - there is no message
-- to send, since "you haven't played long enough for a leaving present" is not
-- something to tell someone who was already halfway out.
local function onRequest(player: Player)
	if not DataManager.GetData(player) then
		return nil
	end
	if offered[player] then
		return nil
	end
	if LeaveRewardConfig.RequireTutorial and not DataManager.Get(player, "TutorialCompleted") then
		return nil
	end
	if getElapsed(player) < LeaveRewardConfig.MIN_SESSION_SECONDS and not waivesSessionGate(player) then
		return nil
	end

	-- Burned before the reply goes out, so two requests racing in can't both
	-- come back with an offer.
	offered[player] = true
	return buildOffer(player)
end

local function onClaim(player: Player): boolean
	if not DataManager.GetData(player) then
		return false
	end
	if not offered[player] or claimed[player] then
		return false
	end

	for _, reward in LeaveRewardConfig.Rewards do
		if not RewardsService.IsValid(reward) then
			warn(`LeaveRewardService: a {tostring(reward.Type)} reward is invalid - fix LeaveRewardConfig`)
			Notify.Send(player, "error", "That reward isn't available yet!")
			return false
		end
	end

	-- Marked before granting so a yielding grant can't be claimed twice - the
	-- same rule PlaytimeRewardsService.claim follows.
	claimed[player] = true

	local labels = {}
	for _, reward in LeaveRewardConfig.Rewards do
		table.insert(labels, RewardsService.Grant(player, reward))
	end

	Notify.Send(player, "success", `congrats: {table.concat(labels, " + ")}!`)
	Net:RemoteEvent(RemoteConfig.Notifications.Confetti.Name):FireClient(player)
	return true
end

local function setupPlayer(player: Player)
	-- Recorded before the profile loads, so a slow load doesn't cost the player
	-- session time toward the gate.
	sessionStartedAt[player] = Workspace:GetServerTimeNow()
	offered[player] = false
	claimed[player] = false

	-- Has to wait for the profile: the whole point is the value as it was on
	-- arrival, before TutorialService has had any chance to flip it.
	DataManager.YieldUntilLoadedOrReleased(player)
	if not player:IsDescendantOf(Players) then
		return
	end
	tutorialDoneAtJoin[player] = DataManager.Get(player, "TutorialCompleted") == true
end

function LeaveRewardService.Start(Services)
	RewardsService = Services.RewardsService

	for _, player in Players:GetPlayers() do
		task.spawn(setupPlayer, player)
	end
	Players.PlayerAdded:Connect(function(player)
		task.spawn(setupPlayer, player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		sessionStartedAt[player] = nil
		offered[player] = nil
		claimed[player] = nil
		tutorialDoneAtJoin[player] = nil
	end)

	Net:Handle(RemoteConfig.LeaveReward.Request.Name, onRequest)
	Net:Handle(RemoteConfig.LeaveReward.Claim.Name, onClaim)
end

return LeaveRewardService
