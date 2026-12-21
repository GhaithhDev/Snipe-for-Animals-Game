-- The range adjuster (RangeAdjustController): the panel where the player
-- picks a shorter shooting range for the session (RangeChoice). Sounds are
-- SoundService.SFX names, times are seconds, scales are UIScale values.

local RangeAdjustConfig = {}

-- The panel pops in (Back out) and shrinks away (Back in), from its UIScale.
RangeAdjustConfig.OPEN_TIME = 0.25
RangeAdjustConfig.CLOSE_TIME = 0.15
RangeAdjustConfig.OPEN_SOUND = "PopupOpen"
RangeAdjustConfig.CLOSE_SOUND = "PopupClose"

-- Dragged within this much of the right end (bar widths), it snaps to max -
-- which then follows the player's Range as it grows.
RangeAdjustConfig.SNAP_TO_MAX = 0.015

-- While held, the knob grows to KNOB_GRAB_SCALE over KNOB_GRAB_TIME.
RangeAdjustConfig.KNOB_GRAB_SCALE = 1.2
RangeAdjustConfig.KNOB_GRAB_TIME = 0.1

-- Dragging into another area ticks, a little higher per area further out,
-- and the area name pops to AREA_POP over AREA_POP_TIME.
RangeAdjustConfig.AREA_SOUND = "UI_Tick"
RangeAdjustConfig.AREA_PITCH_STEP = 0.06
RangeAdjustConfig.AREA_POP = 1.15
RangeAdjustConfig.AREA_POP_TIME = 0.2
RangeAdjustConfig.MAX_SOUND = "Pop_Up_Sound"

-- Amount reads "<chosen> / <full Range>", the second part in this colour.
RangeAdjustConfig.TOTAL_COLOR = "#C8D2E6"

-- Each area tick takes its area's banner gradient turned to this many
-- degrees (90 = runs down the thin tick, not across it).
RangeAdjustConfig.TICK_GRADIENT_ROTATION = 90

-- The gear sits this far (Range icon widths) right of the Range stat's text.
RangeAdjustConfig.GEAR_GAP = 0.08

return RangeAdjustConfig
