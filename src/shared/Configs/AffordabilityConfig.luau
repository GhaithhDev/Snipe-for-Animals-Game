--[[
	AffordabilityConfig

	The "you can now afford X" cue: an info toast when a player's Cash first
	reaches the cost of the next thing a feature can sell them, plus the
	Shared/Assets/BillBoards/NoticeGui "!" over that feature's sign while it's
	affordable. Server half is AffordabilityService (edge-triggering + the
	toast), client half is AffordNoticeController (the "!").

	The two halves meet on one Player attribute per feature key,
	AttributeName(key): its value is the id of the affordable target (a trail/aura
	id, a level number as a string) or nil when nothing is affordable. An id
	rather than a boolean so the client can re-pop the mark when the target
	moves on after a purchase without the attribute ever going nil in between.

	Keys in use: "TrainingUpgrade", "BaseUpgrade" (TrainingService /
	PlotUpgradeService), "Gun" (GunService), "Trail", "Aura"
	(TrailsAndAurasService).
]]

local AffordabilityConfig = {}

AffordabilityConfig.ATTRIBUTE_PREFIX = "Affordable"

function AffordabilityConfig.AttributeName(key: string): string
	return AffordabilityConfig.ATTRIBUTE_PREFIX .. key
end

-- "!" billboard (AffordNoticeController). Side length in studs - BillboardGui
-- Size.Scale is plain studs regardless of the adornee, so each anchor family
-- gets its own size:
-- the Hub shop signs' Anchor is ~18x8 studs, the plot upgrade signs' ~5x3.
AffordabilityConfig.NOTICE_SIZE_SHOP = 6
AffordabilityConfig.NOTICE_SIZE_PLOT_SIGN = 3.5
-- The billboard is this many times bigger than the mark in it, so the pop's
-- overshoot isn't cut off at its edges.
AffordabilityConfig.NOTICE_CANVAS_SCALE = 1.55

-- Clearance in studs between the top of the anchor (or of its title billboard)
-- and the mark's bottom edge.
AffordabilityConfig.NOTICE_GAP = 0.5

-- Seconds a shop sign's title billboard may take to stream in before the "!"
-- goes straight above the sign instead.
AffordabilityConfig.NOTICE_TITLE_TIMEOUT = 10

-- Seconds the "!" takes to pop in (0 -> full size, Back easing) whenever a
-- new target becomes affordable.
AffordabilityConfig.NOTICE_POP_TIME = 0.25

return AffordabilityConfig
