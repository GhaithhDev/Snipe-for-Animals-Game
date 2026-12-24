--!strict
-- The white glint that sweeps across a UI element (Shared.Packages.UIShine).
return {
	-- The glint's see-through profile across the element: 1 is invisible.
	Profile = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.35, 1),
		NumberSequenceKeypoint.new(0.5, 0.19),
		NumberSequenceKeypoint.new(0.59, 1),
		NumberSequenceKeypoint.new(1, 1),
	}),

	-- On a die's face: its size and corner radius as a share of the die, the
	-- glint's slant in degrees, and the seconds one pass takes.
	Die = { Size = 0.88, Corner = 0.15, Rotation = 22, SweepTime = 0.64 },

	-- On a mutation's name: slant, seconds per pass, seconds between passes.
	Mutation = { Rotation = 12, SweepTime = 0.95, PauseTime = 2.25 },
}
