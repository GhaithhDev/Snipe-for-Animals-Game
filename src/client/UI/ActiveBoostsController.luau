--[[
	ActiveBoostsController

	Shows whichever timed boosts are currently active as icons in the shared
	HUD.ActiveEvents strip (ActiveIconsBar), next to running events - driven
	entirely by src/shared/Configs/ActiveBoostsConfig.luau. An icon
	(Assets.BoostsIcon.<Id>) is added when a boost's remaining-seconds source
	goes above 0 and removed when it hits 0, for every configured entry
	regardless of scope; DisplayName (plus the multiplier, if any) is the hover
	tooltip. Adding a future boost is a config entry plus its icon, no edits here.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local ActiveBoostsConfig = require(ReplicatedStorage.Shared.Configs.ActiveBoostsConfig)
local ActiveIconsBar = require(script.Parent.ActiveIconsBar)
local PlayerDataClient = require(script.Parent.Parent.Data.PlayerDataClient)

-- Boosts sit after events (LayoutOrder 0) in the shared strip, in config order.
local BOOST_LAYOUT_ORDER_START = 1

local ActiveBoostsController = {}

local boostIcons: Instance? = nil

-- MultiplierValueName is read the same way as ValueName per Scope.
local function readMultiplier(entry: ActiveBoostsConfig.BoostEntry): number?
	if not entry.MultiplierValueName then return nil end
	if entry.Scope == "Server" then
		return Workspace:GetAttribute(entry.MultiplierValueName)
	end
	return PlayerDataClient.Get(entry.MultiplierValueName)
end

-- remainingSeconds is turned into a server-time EndsAt so the strip's own
-- tick counts down smoothly between the source's updates.
local function updateIcon(entry: ActiveBoostsConfig.BoostEntry, layoutOrder: number, remainingSeconds: number)
	local key = `Boost:{entry.Id}`
	if remainingSeconds <= 0 then
		ActiveIconsBar.Remove(key)
		return
	end

	local multiplier = readMultiplier(entry)
	ActiveIconsBar.Set(key, {
		Icon = boostIcons and boostIcons:FindFirstChild(entry.Id),
		HoverText = if multiplier then `{entry.DisplayName} x{multiplier}` else entry.DisplayName,
		EndsAt = Workspace:GetServerTimeNow() + remainingSeconds,
		LayoutOrder = layoutOrder,
	})
end

local function wirePlayerScope(entry: ActiveBoostsConfig.BoostEntry, layoutOrder: number)
	-- Observe rather than a 5s wait that silently dropped the row: these values are
	-- synced by their own services well after the profile loads, so on a slow join
	-- the boost simply never appeared in the HUD for the rest of the session.
	PlayerDataClient.Observe(entry.ValueName, function(value: any)
		updateIcon(entry, layoutOrder, value or 0)
	end)

	-- A x3 handing back to a x2 should retitle the tooltip straight away.
	if entry.MultiplierValueName then
		PlayerDataClient.Observe(entry.MultiplierValueName, function()
			updateIcon(entry, layoutOrder, PlayerDataClient.Get(entry.ValueName) or 0)
		end)
	end
end

local function wireServerScope(entry: ActiveBoostsConfig.BoostEntry, layoutOrder: number)
	local function refresh()
		updateIcon(entry, layoutOrder, Workspace:GetAttribute(entry.ValueName) or 0)
	end

	refresh()
	Workspace:GetAttributeChangedSignal(entry.ValueName):Connect(refresh)

	-- A tier upgrade should update the tooltip immediately, not wait for the
	-- next countdown tick.
	if entry.MultiplierValueName then
		Workspace:GetAttributeChangedSignal(entry.MultiplierValueName):Connect(refresh)
	end
end

function ActiveBoostsController.Start()
	boostIcons = ReplicatedStorage.Shared.Assets:WaitForChild("BoostsIcon")

	for index, entry in ActiveBoostsConfig do
		local layoutOrder = BOOST_LAYOUT_ORDER_START + index
		if entry.Scope == "Player" then
			wirePlayerScope(entry, layoutOrder)
		elseif entry.Scope == "Server" then
			wireServerScope(entry, layoutOrder)
		end
	end
end

return ActiveBoostsController
