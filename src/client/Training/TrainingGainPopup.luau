--!strict
--[[
	TrainingGainPopup

	The "+12.5" that pops off the dummy on every training shot: it slams in
	with a glint on its crosshair, floats up, and pushes the ones before it
	further up out of the way. Tuned in TrainingConfig.GAIN_POPUP.

	Clones Shared.Assets.BillBoards.TrainingGainGui, a BillboardGui holding Row,
	a Frame with a UIScale and:
	  Icon     ImageLabel with the glint's rays, the Frames "Glint1" to "Glint4"
	  Amount   TextLabel with a UIStroke
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

--//Configs
local TrainingConfig = require(ReplicatedStorage.Shared.Configs.TrainingConfig)

--//Packages
local ModelUtils = require(ReplicatedStorage.Shared.Packages.ModelUtils)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)
local PartUtils = require(ReplicatedStorage.Shared.Packages.PartUtils)

--//Controllers
local RangeIncreaseOverHeadController = require(script.Parent.Parent.UI.RangeIncreaseOverHeadController)

local POPUP = TrainingConfig.GAIN_POPUP

type Popup = { Part: BasePart, Gui: any }

local TrainingGainPopup = {}

-- On screen, newest first.
local active: { Popup } = {}

local function tween(instance: Instance, duration: number, goal: { [string]: any }, style: Enum.EasingStyle?)
	TweenService:Create(instance, TweenInfo.new(duration, style or Enum.EasingStyle.Quad), goal):Play()
end

-- Small gains keep up to two decimals ("+0.25"); NumberFormat shortens the rest.
local function formatAmount(amount: number): string
	if amount >= 1000 then
		return `+{NumberFormat.Format(amount)}`
	end
	local text = string.format("%.2f", amount):gsub("0+$", ""):gsub("%.$", "")
	return `+{text}`
end

local function remove(popup: Popup)
	local index = table.find(active, popup)
	if index then
		table.remove(active, index)
	end
	popup.Part:Destroy()
end

local function create(position: Vector3, amount: number): Popup
	local part = PartUtils.createInvisiblePart()
	part.Position = position
	local gui: any = ReplicatedStorage.Shared.Assets.BillBoards.TrainingGainGui:Clone()
	local height = math.clamp(Workspace.CurrentCamera.ViewportSize.Y * POPUP.Height, POPUP.HeightPixels.Min, POPUP.HeightPixels.Max)
	gui.Size = UDim2.fromOffset(height * POPUP.Aspect, height)
	gui.Adornee = part
	local label = gui.Row.Amount
	label.Text = formatAmount(amount)
	-- As wide as its text, so the crosshair sits right beside it.
	label.Size = UDim2.fromScale(math.min(POPUP.MaxTextWidth, #label.Text * POPUP.LetterWidth), label.Size.Y.Scale)
	label.UIStroke.Thickness = height * POPUP.Outline
	gui.Parent = part
	return { Part = part, Gui = gui }
end

local function popIn(popup: Popup)
	local row = popup.Gui.Row
	local label, icon, scale = row.Amount, row.Icon, row.UIScale
	local restColor = label.TextColor3
	label.TextColor3 = POPUP.HitColor
	icon.Rotation = POPUP.IconTilt
	scale.Scale = POPUP.StartScale
	tween(scale, POPUP.PopTime, { Scale = POPUP.PopScale }, Enum.EasingStyle.Back)
	tween(icon, POPUP.TiltTime, { Rotation = 0 }, Enum.EasingStyle.Back)
	tween(label, POPUP.PopTime, { TextColor3 = restColor })
	task.delay(POPUP.PopTime, function()
		if popup.Part.Parent then
			tween(scale, POPUP.SettleTime, { Scale = 1 })
		end
	end)
end

-- The rays fly outward from where they're placed in Studio.
local function glint(icon: any)
	for _, ray in icon:GetChildren() do
		if ray:IsA("Frame") then
			local angle = math.rad(ray.Rotation)
			tween(ray, POPUP.GlintTime, {
				Position = UDim2.fromScale(0.5 + math.cos(angle) * POPUP.GlintReach, 0.5 + math.sin(angle) * POPUP.GlintReach),
				Size = UDim2.fromScale(POPUP.GlintEndSize.X, POPUP.GlintEndSize.Y),
				BackgroundTransparency = 1,
			})
		end
	end
end

-- The new one floats up over `lifetime`; those before it make room.
local function floatUp(popup: Popup, lifetime: number)
	tween(popup.Gui, lifetime, { SizeOffset = POPUP.FloatTo })
	for index = 2, #active do
		local above = POPUP.PushTo + Vector2.new(0, (index - 2) * POPUP.PushSpacing)
		tween(active[index].Gui, POPUP.PushTime, { SizeOffset = above })
	end
end

local function fadeOut(popup: Popup)
	local row = popup.Gui.Row
	tween(row.Icon, POPUP.FadeTime, { ImageTransparency = 1 })
	tween(row.Amount, POPUP.FadeTime, { TextTransparency = 1 })
	tween(row.Amount.UIStroke, POPUP.FadeTime, { Transparency = 1 })
	tween(row.UIScale, POPUP.FadeTime, { Scale = POPUP.EndScale })
	task.delay(POPUP.FadeTime, remove, popup)
end

-- Pops `amount` off the top of `dummy`; `interval` is the seconds to the next shot.
function TrainingGainPopup.Show(dummy: Model, amount: number, interval: number)
	if amount <= 0 or RangeIncreaseOverHeadController.IsHidden() then
		return
	end
	local popup = create(ModelUtils.GetModelTop(dummy) + Vector3.yAxis * POPUP.Lift, amount)
	table.insert(active, 1, popup)
	if #active > POPUP.MaxShown then
		remove(active[#active])
	end
	popIn(popup)
	glint(popup.Gui.Row.Icon)
	local lifetime = math.clamp(interval + POPUP.Linger, POPUP.Lifetime.Min, POPUP.Lifetime.Max)
	floatUp(popup, lifetime)
	task.delay(lifetime - POPUP.FadeTime, function()
		if popup.Part.Parent then
			fadeOut(popup)
		end
	end)
end

function TrainingGainPopup.Clear()
	for _, popup in active do
		popup.Part:Destroy()
	end
	table.clear(active)
end

return TrainingGainPopup
