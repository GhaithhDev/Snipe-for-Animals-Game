--!strict
--[[
	CloverArt

	Draws the clovers beside the hunt's luck total (HuntDice), in the total's
	colours. The picture is HuntDice's LuckClovers StringValue (LuckClovers.txt
	on disk): base64 of a Zstd-packed 336x112 RGBA sheet, the Normal, Gold and
	Rainbow clovers side by side. It's drawn with rows of gradients instead if
	EditableImages aren't allowed, and left out if the value is missing.

	The rows are clones of StarterGui.HuntGui.LuckSequence.CloverRowTemplate (a
	Frame with a UIGradient).
]]

--//Services
local AssetService = game:GetService("AssetService")
local EncodingService = game:GetService("EncodingService")

local SIDE = 112
local SHEET_SIZE = Vector2.new(SIDE * 3, SIDE)
-- The gradient version: this many rows, each in two halves of this many stops
-- (a UIGradient takes at most 20).
local ROWS = 56
local STOPS = 19

local CloverArt = {}

local pixels: buffer? = nil
local sheet: EditableImage? = nil
local loaded = false

type Band = { Color: ColorSequence, Transparency: NumberSequence }
local bandsByTier: { [number]: { Band } } = {}

local function unpackSheet(): buffer?
	local packed = script.Parent:FindFirstChild("LuckClovers")
	if not packed then
		warn("[HuntDice] no LuckClovers value; the luck total shows without its clovers")
		return nil
	end
	local ok, result = pcall(function()
		local decoded = EncodingService:Base64Decode(buffer.fromstring(packed.Value))
		return EncodingService:DecompressBuffer(decoded, Enum.CompressionAlgorithm.Zstd)
	end)
	if not ok then
		warn(`[HuntDice] the clover art didn't unpack: {result}`)
		return nil
	end
	return result
end

local function load()
	if loaded then
		return
	end
	loaded = true
	local art = unpackSheet()
	if not art then
		return
	end
	pixels = art
	pcall(function()
		local image = AssetService:CreateEditableImage({ Size = SHEET_SIZE })
		if image then
			image:WritePixelsBuffer(Vector2.zero, SHEET_SIZE, art)
			sheet = image
		end
	end)
end

-- One half row of `tier`'s clover, as a gradient.
local function readBand(art: buffer, tier: number, row: number, half: number): Band
	local colors, alphas = {}, {}
	for stop = 0, STOPS - 1 do
		local along = stop / (STOPS - 1)
		local x = tier * SIDE + half * SIDE / 2 + math.round(along * (SIDE / 2 - 1))
		local pixel = ((2 * row + 1) * SHEET_SIZE.X + x) * 4
		local color = Color3.fromRGB(buffer.readu8(art, pixel), buffer.readu8(art, pixel + 1), buffer.readu8(art, pixel + 2))
		table.insert(colors, ColorSequenceKeypoint.new(along, color))
		table.insert(alphas, NumberSequenceKeypoint.new(along, 1 - buffer.readu8(art, pixel + 3) / 255))
	end
	return { Color = ColorSequence.new(colors), Transparency = NumberSequence.new(alphas) }
end

local function getBands(art: buffer, tier: number): { Band }
	local bands = bandsByTier[tier]
	if not bands then
		bands = {}
		for row = 0, ROWS - 1 do
			for half = 0, 1 do
				table.insert(bands, readBand(art, tier, row, half))
			end
		end
		bandsByTier[tier] = bands
	end
	return bands
end

local function paintRows(icon: ImageLabel, rowTemplate: any, art: buffer, tier: number)
	for index, band in getBands(art, tier) do
		local row: any = icon:FindFirstChild(tostring(index))
		if not row then
			row = rowTemplate:Clone()
			row.Name = tostring(index)
			row.Position = UDim2.fromScale(0.25 + ((index - 1) % 2) * 0.5, (math.floor((index - 1) / 2) + 0.5) / ROWS)
			row.Visible = true
			row.Parent = icon
		end
		row.UIGradient.Color = band.Color
		row.UIGradient.Transparency = band.Transparency
	end
end

-- Draws `tier`'s clover (0 Normal, 1 Gold, 2 Rainbow) on `icon`.
function CloverArt.Paint(icon: ImageLabel, rowTemplate: Instance, tier: number)
	load()
	if sheet then
		icon.ImageContent = Content.fromObject(sheet)
		icon.ImageRectSize = Vector2.new(SIDE, SIDE)
		icon.ImageRectOffset = Vector2.new(SIDE * tier, 0)
	elseif pixels then
		paintRows(icon, rowTemplate, pixels, tier)
	end
end

return CloverArt
