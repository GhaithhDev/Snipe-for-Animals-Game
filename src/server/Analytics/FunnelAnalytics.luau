--[[
	FunnelAnalytics

	Logs the game's Creator Hub funnels (Analytics > Funnels). Every call is
	pcall'd so an analytics failure can never break the gameplay it reports on.
	Both funnels are one-time (no funnel session id), so Roblox counts each step
	once per user and re-logging a step is harmless.

	- Onboarding: TutorialService logs step 1 on reaching the tutorial, then one
	  step per TutorialConfig.Sections entry.
	- EggStolenByArea: ZoneTrackerService logs the area of every egg secured
	  across the border, one step per EggsConfig.AreaOrder entry.
]]

--//Services
local AnalyticsService = game:GetService("AnalyticsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local EggsConfig = require(ReplicatedStorage.Shared.Configs.EggsConfig)

local EGG_STOLEN_FUNNEL = "EggStolenByArea"

local FunnelAnalytics = {}

function FunnelAnalytics.LogOnboardingStep(player: Player, step: number, stepName: string)
	local ok, err = pcall(AnalyticsService.LogOnboardingFunnelStepEvent, AnalyticsService, player, step, stepName)
	if not ok then
		warn(`FunnelAnalytics: onboarding step {step} ({stepName}) failed to log - {err}`)
	end
end

function FunnelAnalytics.LogEggStolen(player: Player, area: string?)
	local step = area and table.find(EggsConfig.AreaOrder, area)
	if not step then
		return
	end
	local ok, err =
		pcall(AnalyticsService.LogFunnelStepEvent, AnalyticsService, player, EGG_STOLEN_FUNNEL, nil, step, area)
	if not ok then
		warn(`FunnelAnalytics: {EGG_STOLEN_FUNNEL} step {step} ({area}) failed to log - {err}`)
	end
end

return FunnelAnalytics
