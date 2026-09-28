--!strict
--[[
	UIHighlightController

	Dims the whole screen except one GuiObject and draws a rectangle around it - the 2D
	sibling of ObjectiveIndicatorController's Focus overlay, for tutorial steps that point
	at a button rather than at something in the world.

	The overlay is one runtime ScreenGui holding a transparent Hole frame with a UICorner
	and a black Border UIStroke thick enough to reach every screen corner: a Border stroke
	draws outside its frame, so the frame's inside is a clean rounded hole and everything
	else is dark - one shape, no seams (separate filler frames showed hairlines at
	fractional pixels). A child Box frame sized to the Hole carries the coloured rectangle
	stroke. Strokes are never hit-tested and the frames are not Active, so the overlay is
	visual only.

	Highlight(target) polls the target's on-screen rect every frame and, whenever it
	differs from where the rectangle is heading, starts a new eased move from where the
	rectangle currently is. That one rule covers switching to another element, a window
	resize, a popup bouncing in, a hover scale and scrolling: the rectangle always
	travels, never snaps, and settles exactly when the target does. A target that is not
	rendered (hidden ancestor, disabled gui, scrolled out of its ScrollingFrame) fades the
	overlay out; it comes back when the target does. One highlight at a time, the latest
	request wins. Numbers live in Configs/UIEffects/UIHighlight.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

--//Configs
local HighlightConfig = require(ReplicatedStorage.Shared.Configs.UIEffects.UIHighlight)

--//Packages
local Trove = require(ReplicatedStorage.Shared.Packages.Trove)

local localPlayer = Players.LocalPlayer

local UIHighlightController = {}

export type Options = {
	Padding: number?, -- px between the element and the hole's edge (default: config Padding)
	Color: Color3?, -- rectangle colour (default: config StrokeColor)
}

type Move = {
	from: Rect, -- overlay-gui pixels
	to: Rect,
	startedAt: number,
}

--//Cache
local playerGui: PlayerGui? = nil
local gui: ScreenGui? = nil
local hole: Frame? = nil
local darkStroke: UIStroke? = nil
local outlineStroke: UIStroke? = nil

local target: GuiObject? = nil
local padding: number = HighlightConfig.Padding
local shown = false -- fade direction; flips as soon as it is decided
local fadeTweens: { Tween } = {}
local move: Move? = nil -- the current slide; nil until a first rect is known
local displayed: Rect? = nil -- what is on screen this frame (the next move starts here)
local targetTrove = Trove.new()
local stepConnection: RBXScriptConnection? = nil

local RETARGET_EPSILON = 0.5 -- px; a polled rect this close to the move's end counts as unchanged
local THICKNESS_MARGIN = 4 -- px past the farthest screen corner, so rounding never leaves it uncovered

------------------------------------------------------------------------
-- Helpers
------------------------------------------------------------------------

local function RectsClose(a: Rect, b: Rect): boolean
	return (a.Min - b.Min).Magnitude < RETARGET_EPSILON and (a.Max - b.Max).Magnitude < RETARGET_EPSILON
end

local function LerpRect(a: Rect, b: Rect, t: number): Rect
	return Rect.new(a.Min:Lerp(b.Min, t), a.Max:Lerp(b.Max, t))
end

local function Expand(rect: Rect, px: number): Rect
	local d = Vector2.new(px, px)
	return Rect.new(rect.Min - d, rect.Max + d)
end

-- nil when the two don't overlap
local function Intersect(a: Rect, b: Rect): Rect?
	local min = Vector2.new(math.max(a.Min.X, b.Min.X), math.max(a.Min.Y, b.Min.Y))
	local max = Vector2.new(math.min(a.Max.X, b.Max.X), math.min(a.Max.Y, b.Max.Y))
	if max.X <= min.X or max.Y <= min.Y then
		return nil
	end
	return Rect.new(min, max)
end

-- Places the hole and gives the dark stroke the smallest thickness that still reaches
-- every screen corner from there: with a Round join the dark region is the hole grown by
-- Thickness in every direction, and the Manhattan gap to the farthest edges bounds the
-- Euclidean one to any corner. Kept minimal rather than "huge" because Studio captures
-- occasionally dropped a several-thousand-px stroke for a frame.
local function ApplyRect(rect: Rect)
	local frame, screenGui, stroke = hole, gui, darkStroke
	if not frame or not screenGui or not stroke then
		return
	end
	frame.Position = UDim2.fromOffset(rect.Min.X, rect.Min.Y)
	frame.Size = UDim2.fromOffset(rect.Width, rect.Height)

	-- a gap goes negative when the hole pokes past that edge (the appear pop near an
	-- edge); it then needs nothing, not a discount on the other axis
	local size = screenGui.AbsoluteSize
	local gapX = math.max(0, rect.Min.X, size.X - rect.Max.X)
	local gapY = math.max(0, rect.Min.Y, size.Y - rect.Max.Y)
	local thickness = math.ceil(gapX + gapY) + THICKNESS_MARGIN
	if stroke.Thickness ~= thickness then
		stroke.Thickness = thickness
	end
end

-- The hole rect for `element` in overlay-gui pixels, or nil while it isn't rendered: not
-- under PlayerGui, zero size, a hidden ancestor, a disabled gui, or clipped away by a
-- ScrollingFrame it has scrolled out of. AbsolutePosition/AbsoluteSize already include
-- UIScale (so a hover pop is followed) and compare gui-to-gui without the topbar inset -
-- that only matters for viewport points (see ObjectiveIndicatorController).
local function VisibleRectOf(element: GuiObject): Rect?
	local screenGui, root = gui, playerGui
	if not screenGui or not root or not element:IsDescendantOf(root) then
		return nil
	end
	local size = element.AbsoluteSize
	if size.X <= 0 or size.Y <= 0 then
		return nil
	end

	local origin = screenGui.AbsolutePosition
	local min = element.AbsolutePosition - origin
	local rect = Rect.new(min, min + size)

	local node: Instance? = element
	while node do
		if node:IsA("GuiObject") then
			if not node.Visible then
				return nil
			end
			-- ScrollingFrames and CanvasGroups clip whatever the property says
			if node ~= element and (node.ClipsDescendants or node:IsA("ScrollingFrame") or node:IsA("CanvasGroup")) then
				local clipMin = node.AbsolutePosition - origin
				local clipped = Intersect(rect, Rect.new(clipMin, clipMin + node.AbsoluteSize))
				if not clipped then
					return nil
				end
				rect = clipped
			end
		elseif node:IsA("LayerCollector") then
			-- Billboard / Surface guis live in another pixel space
			if not node:IsA("ScreenGui") or not node.Enabled then
				return nil
			end
			break
		end
		node = node.Parent
	end

	-- padded after clipping so a card sliding out of its list shrinks the hole to nothing
	-- rather than leaving a padding-thick sliver; and the hole is never let off screen
	return Intersect(Expand(rect, padding), Rect.new(Vector2.zero, screenGui.AbsoluteSize))
end

------------------------------------------------------------------------
-- Overlay
------------------------------------------------------------------------

local function StopStepping()
	if stepConnection then
		stepConnection:Disconnect()
		stepConnection = nil
	end
end

-- Fades the overlay in or out. Visible is flipped on before fading in and off only once
-- a fade-out actually finishes (a fade-in started meanwhile keeps it on).
local function SetShown(on: boolean)
	local frame, dark, outline = hole, darkStroke, outlineStroke
	if not frame or not dark or not outline or shown == on then
		return
	end
	shown = on

	for _, tween in fadeTweens do
		tween:Cancel()
	end
	table.clear(fadeTweens)

	if on then
		frame.Visible = true
	end

	local info = TweenInfo.new(HighlightConfig.FadeTime, Enum.EasingStyle.Sine, Enum.EasingDirection.Out)
	local darkTween = TweenService:Create(dark, info, { Transparency = if on then HighlightConfig.DarkTransparency else 1 })
	local outlineTween = TweenService:Create(outline, info, { Transparency = if on then 0 else 1 })
	fadeTweens = { darkTween, outlineTween }
	if not on then
		darkTween.Completed:Connect(function(state)
			if state == Enum.PlaybackState.Completed and not shown then
				frame.Visible = false
			end
		end)
	end
	for _, tween in fadeTweens do
		tween:Play()
	end
end

-- `dt` is the frame's delta; 0 when called outside the render loop.
local function Step(dt: number)
	local frame = hole
	if not frame then
		return
	end
	local now = os.clock()

	local element = target
	if element then
		local rect = VisibleRectOf(element)
		if rect then
			if not frame.Visible then
				-- (re)appearing after a finished fade-out: start larger and shrink onto it
				move = { from = Expand(rect, HighlightConfig.AppearExpand), to = rect, startedAt = now }
				displayed = move.from
			elseif not move or not RectsClose(rect, move.to) then
				-- another element, a resize, a popup bouncing in, a hover pop, a scroll: all
				-- restart the slide from wherever the rectangle is right now. The clock starts
				-- one frame back so a target that moves every frame still gets one frame of
				-- easing per frame (a chase that settles when it does) instead of alpha 0 forever.
				move = { from = displayed or rect, to = rect, startedAt = now - dt }
			end
			SetShown(true)
		else
			-- not rendered right now: fade out but stay armed for when it comes back
			SetShown(false)
		end
	elseif not frame.Visible then
		-- cleared and faded out: nothing left to finish
		StopStepping()
		return
	end

	-- the slide keeps finishing under a fade-out so the rectangle never freezes mid-way
	local current = move
	if not current then
		return
	end
	local alpha = if HighlightConfig.MoveTime > 0 then math.clamp((now - current.startedAt) / HighlightConfig.MoveTime, 0, 1) else 1
	local eased = TweenService:GetValue(alpha, HighlightConfig.MoveEasingStyle, HighlightConfig.MoveEasingDirection)
	local rect = LerpRect(current.from, current.to, eased)
	displayed = rect
	ApplyRect(rect)
end

local function EnsureStepping()
	if not stepConnection then
		stepConnection = RunService.RenderStepped:Connect(Step)
	end
end

------------------------------------------------------------------------
-- Public
------------------------------------------------------------------------

-- Dim everything except `element` and ring it. Calling it again with another element
-- slides the rectangle over to it; with the same element it just re-applies `options`.
function UIHighlightController.Highlight(element: GuiObject, options: Options?)
	if not hole then
		warn("UIHighlightController: Init has not run - Highlight ignored")
		return
	end
	if typeof(element) ~= "Instance" or not element:IsA("GuiObject") then
		warn(`UIHighlightController: Highlight wants a GuiObject, got {typeof(element)}`)
		return
	end

	local opts: Options = options or {}
	padding = opts.Padding or HighlightConfig.Padding
	if outlineStroke then
		outlineStroke.Color = opts.Color or HighlightConfig.StrokeColor
	end

	if element ~= target then
		targetTrove:Clean()
		target = element
		local layer = element:FindFirstAncestorWhichIsA("LayerCollector")
		if layer and not layer:IsA("ScreenGui") then
			warn(`UIHighlightController: {element:GetFullName()} is not in a ScreenGui - it will only show once it is`)
		end
		-- the element leaving the gui tree (destroyed, or moved out of PlayerGui) ends it
		targetTrove:Connect(element.AncestryChanged, function()
			local root = playerGui
			if not root or not element:IsDescendantOf(root) then
				UIHighlightController.Clear()
			end
		end)
	end

	-- place it now rather than a frame later
	Step(0)
	EnsureStepping()
end

function UIHighlightController.Clear()
	target = nil
	targetTrove:Clean()
	SetShown(false) -- the step loop ends itself once the fade-out finishes
end

-- With no argument: is anything highlighted.
function UIHighlightController.IsHighlighting(element: GuiObject?): boolean
	if element then
		return target == element
	end
	return target ~= nil
end

-- Init (synchronous) rather than Start so the overlay exists before any other
-- controller's Start can call Highlight - same reasoning as ObjectiveIndicatorController.
function UIHighlightController.Init()
	local root = localPlayer:WaitForChild("PlayerGui") :: PlayerGui
	playerGui = root

	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "UIHighlight"
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = true
	screenGui.ClipToDeviceSafeArea = false -- the dark reaches a notched phone's edges too
	screenGui.DisplayOrder = HighlightConfig.DisplayOrder
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	-- Hole: transparent, so its inside is the clear window; Active stays false so it
	-- never sinks input. Its stroke is the dark layer.
	local frame = Instance.new("Frame")
	frame.Name = "Hole"
	frame.BackgroundTransparency = 1
	frame.BorderSizePixel = 0
	frame.Size = UDim2.fromOffset(0, 0)
	frame.Visible = false

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, HighlightConfig.CornerRadius)
	corner.Parent = frame

	local dark = Instance.new("UIStroke")
	dark.Name = "Dark"
	dark.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	dark.LineJoinMode = Enum.LineJoinMode.Round
	dark.Color = Color3.new(0, 0, 0)
	dark.Transparency = 1
	dark.Parent = frame

	-- Box: fills the Hole and draws over its stroke, so the rectangle sits on the dark
	-- layer (a second UIStroke on the Hole itself would be ignored).
	local box = Instance.new("Frame")
	box.Name = "Box"
	box.BackgroundTransparency = 1
	box.BorderSizePixel = 0
	box.Size = UDim2.fromScale(1, 1)

	local boxCorner = corner:Clone()
	boxCorner.Parent = box

	local outline = Instance.new("UIStroke")
	outline.Name = "Outline"
	outline.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	outline.Thickness = HighlightConfig.StrokeThickness
	outline.Color = HighlightConfig.StrokeColor
	outline.Transparency = 1
	outline.Parent = box
	box.Parent = frame

	frame.Parent = screenGui
	screenGui.Parent = root

	gui, hole, darkStroke, outlineStroke = screenGui, frame, dark, outline
end

return UIHighlightController
