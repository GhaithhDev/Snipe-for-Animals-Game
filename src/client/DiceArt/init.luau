--!strict
--[[
	DiceArt

	A die in one of its three looks (GunsConfig Die.Style: Normal, Gold or
	Rainbow), for the gun shop's cards and the hunt's luck dice.

	Each look is a 256x256 picture in a StringValue child of this module
	(Normal.txt, Gold.txt and Rainbow.txt on disk: base64 of Zstd-packed RGBA
	pixels), turned into one EditableImage shared by every die. If a value is
	missing or EditableImages aren't allowed, the template's own frames show
	instead.

	Clones Shared.Assets.Dice.<Style>Dice, an ImageLabel holding:
	  Drawn    hidden Frame, the die built from frames
	  Pips     Frame of nine hidden pips, "1" to "9", in reading order
	  Number   TextLabel, for a face past six
]]

--//Services
local AssetService = game:GetService("AssetService")
local EncodingService = game:GetService("EncodingService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SIDE = 256
-- Where the pictures' own pips are, in pixels, and their radius.
local PIP_COLUMNS = { 72, 176 }
local PIP_ROWS = { 64, 121, 178 }
local PIP_RADIUS = 23.5
-- The Pips that show for each face.
local FACES = { { 5 }, { 1, 9 }, { 1, 5, 9 }, { 1, 3, 7, 9 }, { 1, 3, 5, 7, 9 }, { 1, 3, 4, 6, 7, 9 } }

local DiceArt = {}

-- Finished pictures by look and blankness; false where one couldn't be made.
local pictures: { [string]: EditableImage | false } = {}

-- Paints out the pip at (cx, cy), blending down each column from the pixel
-- above it to the pixel below.
local function erasePip(pixels: buffer, cx: number, cy: number)
	for dx = -23, 22 do
		local radius = math.ceil(math.sqrt(PIP_RADIUS ^ 2 - (dx + 0.5) ^ 2))
		local function offset(y: number): number
			return ((cy + y) * SIDE + cx + dx) * 4
		end
		local above, below = offset(-radius - 1), offset(radius)
		for y = -radius, radius - 1 do
			local pixel = offset(y)
			for channel = 0, 2 do
				local from = buffer.readu8(pixels, above + channel)
				local to = buffer.readu8(pixels, below + channel)
				local blended = from + (to - from) * (y + radius + 1) / (2 * radius + 1)
				buffer.writeu8(pixels, pixel + channel, math.round(blended))
			end
		end
	end
end

-- Errors if the picture can't be made.
local function buildPicture(style: string, blank: boolean): EditableImage
	local packed = script:FindFirstChild(style)
	assert(packed and packed:IsA("StringValue"), `DiceArt has no {style} value`)
	local decoded = EncodingService:Base64Decode(buffer.fromstring(packed.Value))
	local pixels = EncodingService:DecompressBuffer(decoded, Enum.CompressionAlgorithm.Zstd)
	if blank then
		for _, cx in PIP_COLUMNS do
			for _, cy in PIP_ROWS do
				erasePip(pixels, cx, cy)
			end
		end
	end
	local size = Vector2.new(SIDE, SIDE)
	local image = AssetService:CreateEditableImage({ Size = size })
	assert(image, "EditableImages aren't available")
	image:WritePixelsBuffer(Vector2.zero, size, pixels)
	return image
end

local function getPicture(style: string, blank: boolean): EditableImage?
	local key = style .. (if blank then "Blank" else "Six")
	if pictures[key] == nil then
		local ok, result = pcall(buildPicture, style, blank)
		if not ok then
			warn(`[DiceArt] drawing the {style} die from frames: {result}`)
		end
		pictures[key] = if ok then result else false
	end
	return pictures[key] or nil
end

-- Fills `parent` with a `style` die: its six, or a blank face for ShowFace.
function DiceArt.Mount(parent: GuiObject, style: string, blank: boolean): ImageLabel
	local dice = ReplicatedStorage.Shared.Assets.Dice
	local die = (dice:FindFirstChild(style .. "Dice") or dice.NormalDice):Clone()
	die.ZIndex = parent.ZIndex
	local picture = getPicture(style, blank)
	if picture then
		die.ImageContent = Content.fromObject(picture)
	else
		die.Drawn.Visible = true
		if not blank then
			DiceArt.ShowFace(die, #FACES)
		end
	end
	die.Parent = parent
	return die
end

-- Shows `value` on a blank die: pips up to six, a number past it.
function DiceArt.ShowFace(die: any, value: number)
	local face = FACES[value]
	die.Number.Text = if face then "" else tostring(value)
	for _, pip in die.Pips:GetChildren() do
		pip.Visible = face ~= nil and table.find(face, tonumber(pip.Name) :: number) ~= nil
	end
end

return DiceArt
