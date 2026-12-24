--!strict
--[[
	UIShine

	A white glint that sweeps across a UI element: once over a die as it lands
	(die), again and again over a mutation's name (mutation), or wherever the
	caller puts it (gloss, for the gun shop's dice, which run in a wave).

	Every repeating glint moves together off one shared frame loop, which skips
	the ones that aren't on screen and stops when there are none: a backpack
	full of mutated animals costs nothing while it's closed.

	Look: Configs.UIEffects.UIShine.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

--//Configs
local Config = require(ReplicatedStorage.Shared.Configs.UIEffects.UIShine)

local MUTATION_GLOSS_NAME = "MutationShine"
-- The mask's offsets just off either side of the element.
local BEFORE = Vector2.new(-1, 0)
local AFTER = Vector2.new(1, 0)

local Shine = {}

-- Repeating glints: the mask, and whether its element is on screen.
local repeating: { [UIGradient]: () -> boolean } = {}
local loop: RBXScriptConnection? = nil

local function newMask(surface: GuiObject, rotation: number): UIGradient
	local mask = Instance.new("UIGradient")
	mask.Rotation = rotation
	mask.Transparency = Config.Profile
	mask.Offset = BEFORE
	mask.Parent = surface
	return mask
end

local function step()
	local look = Config.Mutation
	local elapsed = os.clock() % (look.SweepTime + look.PauseTime)
	local offset = BEFORE:Lerp(AFTER, math.min(elapsed / look.SweepTime, 1))
	for mask, isShown in repeating do
		if mask.Offset ~= offset and isShown() then
			mask.Offset = offset
		end
	end
end

local function stopRepeating(mask: UIGradient)
	repeating[mask] = nil
	if next(repeating) == nil and loop then
		loop:Disconnect()
		loop = nil
	end
end

local function startRepeating(mask: UIGradient, isShown: () -> boolean)
	repeating[mask] = isShown
	mask.Destroying:Once(function()
		stopRepeating(mask)
	end)
	if not loop then
		loop = RunService.PreRender:Connect(step)
	end
end

-- A glint over a die's `face`, parked out of sight. Returns its mask: moving
-- Offset.X from -1 to 1 sweeps it across.
function Shine.gloss(face: GuiObject, zIndex: number): UIGradient
	local look = Config.Die
	local gloss = Instance.new("Frame")
	gloss.Name = "DiceShine"
	gloss.AnchorPoint = Vector2.new(0.5, 0.5)
	gloss.Position = UDim2.fromScale(0.5, 0.5)
	gloss.Size = UDim2.fromScale(look.Size, look.Size)
	gloss.BorderSizePixel = 0
	gloss.BackgroundColor3 = Color3.new(1, 1, 1)
	gloss.ZIndex = zIndex
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(look.Corner, 0)
	corner.Parent = gloss
	local mask = newMask(gloss, look.Rotation)
	gloss.Parent = face
	return mask
end

-- One pass over a die that just landed.
function Shine.die(face: GuiObject)
	local mask = Shine.gloss(face, 5)
	TweenService:Create(mask, TweenInfo.new(Config.Die.SweepTime, Enum.EasingStyle.Linear), { Offset = AFTER }):Play()
end

-- Turns the repeating glint over `label`'s text on or off, and keeps it on the
-- label's current text. `isShown` says whether the label can be seen.
function Shine.mutation(label: TextLabel, enabled: boolean, isShown: () -> boolean)
	local old = label:FindFirstChild(MUTATION_GLOSS_NAME)
	if not enabled or label.Text == "" then
		if old then
			old:Destroy()
		end
		return
	end
	if old and old:IsA("TextLabel") then
		old.Text = label.Text
		return
	end
	-- Only the letters again, so the label's own gradient and outline stay intact.
	local gloss = label:Clone()
	gloss:ClearAllChildren()
	gloss.Name = MUTATION_GLOSS_NAME
	gloss.Position = UDim2.fromScale(0, 0)
	gloss.Size = UDim2.fromScale(1, 1)
	gloss.AnchorPoint = Vector2.zero
	gloss.TextColor3 = Color3.new(1, 1, 1)
	gloss.ZIndex = label.ZIndex + 1
	local mask = newMask(gloss, Config.Mutation.Rotation)
	gloss.Parent = label
	startRepeating(mask, isShown)
end

return Shine
