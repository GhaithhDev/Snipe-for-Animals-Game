--!strict
--[[
	EternalToast

	Colours the toast that announces an Eternal ("An Eternal Kraken has spawned
	in Volcano!"): "Eternal" and the animal's name each run through their own
	colours letter by letter, and the area's name takes that area's gradient.
	Wording and colours: HuntConfig.ETERNAL_TOAST.

	A UIGradient covers a whole label, so the area's name gets a label of its
	own beside the sentence, the two sharing the toast's width by how wide
	their text is.

	Reads from StarterGui.Main:
	  AreasGradient.<Area>   UIGradient (the area stays white without one)
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")
local Workspace = game:GetService("Workspace")

--//Configs
local AreasConfig = require(ReplicatedStorage.Shared.Configs.AreasConfig)
local HuntConfig = require(ReplicatedStorage.Shared.Configs.HuntConfig)

--//Packages
local RichText = require(ReplicatedStorage.Shared.Packages.RichText)

--//Modules
local UIRef = require(script.Parent.UIRef)

local EternalToast = {}

-- `text` as rich text, each letter a step further from the first colour to the last.
local function GradientWord(text: string, colors: { Color3 }): string
	local tags = {}
	local steps = math.max(1, (utf8.len(text) or 1) - 1)
	for _, code in utf8.codes(text) do
		local color = colors[1]:Lerp(colors[2], #tags / steps)
		table.insert(tags, RichText.Colored(utf8.char(code), color))
	end
	return table.concat(tags)
end

local function FindAreaGradient(area: string): UIGradient?
	local gradients = UIRef.Await({ "Main", "AreasGradient" })
	local gradient = gradients:FindFirstChild(area)
	return if gradient and gradient:IsA("UIGradient") then gradient else nil
end

-- Styles a fresh toast's `label` from the data Notify sent with it.
function EternalToast.Style(label: TextLabel, data: { [string]: any })
	local animalName, area = tostring(data.AnimalName), tostring(data.Area)
	local toast = HuntConfig.ETERNAL_TOAST
	local width, height, margin = toast.TextWidth, toast.TextHeight, toast.TextMargin
	local areaText = AreasConfig.DisplayName(area) .. toast.End
	local sentence = toast.Before .. GradientWord(toast.Rarity, toast.RarityColors)
		.. " " .. GradientWord(animalName, toast.AnimalColors) .. toast.After

	label.RichText = true
	label.TextScaled = true
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Size = UDim2.fromScale(width, height)
	label.Text = `{sentence} {RichText.Escape(areaText)}`
	local stroke = label:FindFirstChildOfClass("UIStroke")
	if stroke then
		stroke.Color = Color3.new(0, 0, 0)
		stroke.Thickness = math.clamp(Workspace.CurrentCamera.ViewportSize.Y * toast.Stroke, toast.StrokeMin, toast.StrokeMax)
	end

	local gradient = FindAreaGradient(area)
	if not gradient then
		return
	end
	local function measure(text: string): number
		return TextService:GetTextSize(text, 100, label.Font, Vector2.new(10000, 200)).X
	end
	local left = measure(`{toast.Before}{toast.Rarity} {animalName}{toast.After}`)
	local right = measure(areaText)
	local gap = measure("A A") - measure("AA")
	local total = left + gap + right

	local areaLabel = label:Clone()
	areaLabel.Name = "AreaName"
	areaLabel.RichText = false
	areaLabel.Text = areaText
	areaLabel.TextXAlignment = Enum.TextXAlignment.Left
	areaLabel.AnchorPoint = Vector2.new(0, 0.5)
	areaLabel.Position = UDim2.fromScale(margin + width * (left + gap) / total, 0.5)
	areaLabel.Size = UDim2.fromScale(width * right / total, height)
	gradient:Clone().Parent = areaLabel
	areaLabel.Parent = label.Parent

	label.Text = sentence
	label.TextXAlignment = Enum.TextXAlignment.Right
	label.AnchorPoint = Vector2.new(0, 0.5)
	label.Position = UDim2.fromScale(margin, 0.5)
	label.Size = UDim2.fromScale(width * left / total, height)
end

return EternalToast
