-- Recurring "night" event: players get pulled out of the Animals zone, a
-- barrier seals the border, every wild nest is cleared and respawned, and
-- growing eggs everywhere get a temporary speed boost - see NestResetService.
return {
	RESET_INTERVAL = 5 * 60, -- seconds between the start of each night event

	-- rise + hold + fall == 10s total event (confirmed timing).
	BARRIER_RISE_TIME = 2,
	BARRIER_HOLD_TIME = 6,
	BARRIER_FALL_TIME = 2,

	TELEPORT_BUFFER = 15, -- studs pushed past the border into the Bases zone

	-- Seconds-before-night marks that get a "count" warning toast, descending.
	-- Sent to every player, not just those in the Animals zone.
	WARNING_MARKS = { 20, 15, 10, 9, 8, 7, 6, 5, 4, 3, 2, 1 },

	-- x8 over the 10s night = +70s of growth: a boost, not an instant finish
	-- (x30 added 290s, more than every egg's whole GrowTime).
	NIGHT_GROWTH_MULTIPLIER = 8,
}