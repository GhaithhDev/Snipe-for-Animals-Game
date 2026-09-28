--[[
	HideHUDController

	Tab (or the topbarplus "hideHud" icon) takes the whole HUD away - icons,
	stats, boosts, events. The icon's selected state reads as "HUD hidden", and
	ToggleHUD keeps the two in step whichever side started the toggle.

	What that looks like is HUDSlideController's: each group slides off its
	nearest screen edge and back. This decides *whether* the HUD is up; it owns
	none of the animation, and every reason to hide goes through the same call,
	so there is no second way for the HUD to leave.

	On top of the player's own toggle sit named *holds*, for things that need the
	HUD out of the way whatever the player wants: PopupController takes one while
	a panel is open, and SetForcedHidden(true) is the tutorial's - a hold that
	also locks the icon, so Tab and clicks can't bring the HUD back.

	The HUD is hidden while the player asked for it OR any hold is up, so the two
	sides can't undo each other: releasing a hold restores whatever the player had
	chosen rather than forcing the HUD back on, and a Tab press during a hold is
	remembered for when the hold lifts.
]]

--//Services
local ReplicatedStorage = game.ReplicatedStorage

--//CONSTS
local NOT_SELECTED_ICON = "rbxassetid://99496547504894"
local SELECTED_ICON = "rbxassetid://99496547504894"

-- SetForcedHidden is just this hold plus the icon lock.
local FORCED_HOLD = "Forced"

--//Pacakges
local TopBarPlusIcon: any = require(ReplicatedStorage.Shared.Packages.topbarplus)
local HUDSlideController = require(script.Parent.HUDSlideController)
local UIRef = require(script.Parent.UIRef)
local isHidden = false -- the player's own toggle, not what's on screen (see IsHidden)
local holds: { [string]: true } = {}
local holdCount = 0
local isForced = false
local hud: ScreenGui? = nil
local hideIcon: any = nil
local HideHUDController = {}

-- Only Start needs this now, to read what the HUD was authored as - hiding it is
-- HUDSlideController's, and that resolves the HUD on its own. Kept lazy anyway:
-- Start is the one place here that may yield, so nothing else has to wait on it.
local function GetHud(): ScreenGui
	if not hud then
		hud = UIRef.HUD()
	end
	return hud :: ScreenGui
end

local function applyVisibility()
	HUDSlideController.SetShown(not (isHidden or holdCount > 0))
end

-- Pass nothing to flip, or true/false to set it outright. The icon connects its
-- own isSelected here, so a Tab press arrives as ToggleHUD(true/false).
function HideHUDController.ToggleHUD(hide: boolean?)
	local shouldHide = if hide == nil then not isHidden else hide
	if isForced and not shouldHide then
		return -- held hidden; only SetForcedHidden(false) lets it back
	end
	if shouldHide == isHidden then
		return
	end

	isHidden = shouldHide
	applyVisibility()

	-- Only matters when something other than the icon called this: setState
	-- early-outs when the icon already matches, so the toggled connection in
	-- Start can't loop back into here.
	if hideIcon then
		if isHidden then
			hideIcon:select()
		else
			hideIcon:deselect()
		end
	end
end

-- Holds the HUD hidden for as long as `key` is up, without touching the player's
-- own toggle. Keyed rather than counted so re-asserting the same hold (Open
-- called twice for one panel) doesn't need a matching number of releases.
function HideHUDController.SetHold(key: string, held: boolean)
	if (holds[key] ~= nil) == held then
		return
	end

	if held then
		holds[key] = true
		holdCount += 1
	else
		holds[key] = nil
		holdCount -= 1
	end

	applyVisibility()
end

function HideHUDController.SetForcedHidden(forced: boolean)
	if forced == isForced then
		return
	end
	isForced = forced

	-- lock() drops the icon's click and Tab handling but leaves select/deselect
	-- alone, so ToggleHUD can still keep it in step.
	if hideIcon then
		if forced then
			hideIcon:lock()
		else
			hideIcon:unlock()
		end
	end

	HideHUDController.SetHold(FORCED_HOLD, forced)
end

-- What's on screen, player toggle and holds together - not just the toggle.
function HideHUDController.IsHidden(): boolean
	return isHidden or holdCount > 0
end

function HideHUDController.Start(Controllers)
	-- Whatever the HUD was authored as, unless a hold already took it away before
	-- we got here - reading Enabled then would mistake someone else's hold for
	-- the player having pressed Tab, and make it stick. With no hold up, nothing
	-- has asked for a slide yet, so Enabled is still what Studio set: the icon
	-- that drives ToggleHUD is built further down, so there is no earlier caller.
	if holdCount == 0 then
		isHidden = not GetHud().Enabled
	end
	applyVisibility()

	hideIcon = TopBarPlusIcon.new()
		:setName("hideHud")
		:setCaption("hideHud")
		:bindToggleKey(Enum.KeyCode.Tab)
		:autoDeselect(false)
		:setRight() -- the other three icons stay left-aligned (topbarplus' default)
		:setOrder(0)
		:setImage(SELECTED_ICON, "Selected")
		:setImage(NOT_SELECTED_ICON, "Deselected")
		:setImageScale(.8)

	-- Catch up with anything that ran before Start (see GetHud).
	if isHidden then
		hideIcon:select()
	end
	if isForced then
		hideIcon:lock()
	end

	hideIcon.toggled:Connect(HideHUDController.ToggleHUD)
end

return HideHUDController
