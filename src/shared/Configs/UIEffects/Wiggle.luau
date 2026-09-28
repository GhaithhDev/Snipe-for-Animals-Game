-- Tag a GuiObject "Wiggle" to make it pop up, wobble left/right and settle back
-- on a timer (see client UIEffects/Wiggle). Each field can be overridden per
-- element with an attribute of the same name prefixed "Wiggle", e.g. WiggleAngle = 15.
return {
    Interval = 1, -- seconds between pulse starts
    Scale = 1.15, -- peak UIScale multiplier while popped
    Angle = 10, -- degrees each way the element tilts
    Wiggles = 1, -- left-right swings per pulse
    ScaleUpTime = 0.15, -- seconds to pop up
    WiggleTime = 0.3, -- seconds spent tilting left/right at peak scale
    ScaleDownTime = 0.15, -- seconds to settle back
}
