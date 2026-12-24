--[[
	DiceArt

	Draws a die in one of its three looks (GunsConfig Die.Style: Normal, Gold or
	Rainbow), for the gun shop's cards and the hunt's luck dice. `mount` gives the
	die showing its six, or a blank face for the caller to put pips on;
	`mountShop` a die showing any face up to six.

	Each look is a 256x256 picture in a StringValue child of this module
	(Normal.txt, Gold.txt and Rainbow.txt on disk: base64 of Zstd-packed RGBA
	pixels), turned into one EditableImage shared by every die. If a value is
	missing or EditableImages aren't allowed, the die is built from frames.
]]

local codec = game:GetService("EncodingService")
local assets = game:GetService("AssetService")
local tiers = {Normal="Normal", Gold="Gold", Rainbow="Rainbow"}
local cache = {}
local Art = {}

-- `tier`'s picture, with the pips painted out when `blank`. Errors if it can't.
local function build(tier: string, blank: boolean)
	local packed = script:FindFirstChild(tier)
	assert(packed, `DiceArt has no {tier} value`)
	local pixels = codec:DecompressBuffer(codec:Base64Decode(buffer.fromstring(packed.Value)), Enum.CompressionAlgorithm.Zstd)
	if blank then
		-- Reconstruct the background through the pip circles for other rolls.
		for _,cx in {72,176} do
			for _,cy in {64,121,178} do
				for dx=-23,22 do
					local radius = math.ceil(math.sqrt(23.5^2-(dx+.5)^2))
					local function offset(y) return ((cy+y)*256+cx+dx)*4 end
					local a,b = offset(-radius-1),offset(radius)
					for y=-radius,radius-1 do
						local p = offset(y)
						for channel=0,2 do
							local lo,hi = buffer.readu8(pixels,a+channel),buffer.readu8(pixels,b+channel)
							buffer.writeu8(pixels,p+channel,math.round(lo+(hi-lo)*(y+radius+1)/(2*radius+1)))
						end
					end
				end
			end
		end
	end
	local size=Vector2.new(256,256)
	local image=assets:CreateEditableImage({Size=size})
	if image then image:WritePixelsBuffer(Vector2.zero,size,pixels) end
	return image
end

local function rounded(parent,x,y,w,h,color)
	local f=Instance.new("Frame")
	f.BorderSizePixel=0
	f.Position=UDim2.fromScale(x,y)
	f.Size=UDim2.fromScale(w,h)
	f.BackgroundColor3=color
	f.ZIndex=parent.ZIndex
	Instance.new("UICorner",f).CornerRadius=UDim.new(.16,0)
	f.Parent=parent
	return f
end

-- Fills `parent` with the `name` die: its six, or a blank face when `rolling`.
function Art.mount(parent: GuiObject, name: string, rolling: boolean): ImageLabel
	local tier=tiers[name] or "Normal"
	local icon=Instance.new("ImageLabel")
	icon.Name=tier.."Dice"
	icon.Size=UDim2.fromScale(1,1)
	icon.BackgroundTransparency=1
	icon.ZIndex=parent.ZIndex
	icon.Parent=parent
	local key=tier..(rolling and "Blank" or "Six")
	if cache[key]==nil then
		local ok,img=pcall(build,tier,rolling)
		if not ok then warn(`[DiceArt] drawing the {tier} die from frames: {img}`) end
		cache[key]=ok and img or false
	end
	if cache[key] then
		icon.ImageContent=Content.fromObject(cache[key])
	else
		-- Restricted devices can still render the same layout with UI primitives.
		local black=Color3.new()
		rounded(icon,.023,.023,.954,.954,black)
		rounded(icon,.0625,.0625,.875,.875,if tier=="Gold" then Color3.fromRGB(255,137,0) elseif tier=="Rainbow" then Color3.fromRGB(107,0,218) else Color3.fromRGB(168,197,229))
		local face=rounded(icon,.0625,.0625,.844,.824,if tier=="Gold" then Color3.fromRGB(255,223,0) else Color3.new(1,1,1))
		if tier=="Rainbow" then
			local grad=Instance.new("UIGradient",face)
			local stops={}
			for i=0,6 do table.insert(stops,ColorSequenceKeypoint.new(i/6,Color3.fromHSV((.95+i*.14)%1,.95,1))) end
			grad.Color=ColorSequence.new(stops)
			grad.Rotation=45
		end
		if not rolling then
			for _,x in {72,176} do for _,y in {64,121,178} do
				rounded(icon,(x-22)/256,(y-22)/256,44/256,44/256,black).UICorner.CornerRadius=UDim.new(1,0)
			end end
		end
	end
	return icon
end
local patterns = {{5},{1,9},{1,5,9},{1,3,7,9},{1,3,5,7,9}}
-- Fills `parent` with a `style` die showing `cap` (1 to 6).
function Art.mountShop(parent: GuiObject, style: string, cap: number): ImageLabel
	local icon = Art.mount(parent,style,cap < 6)
	if cap < 6 then
		for _,index in patterns[cap] do
			local j = index - 1
			local pip = rounded(icon,(50+j%3*52)/256,(42+math.floor(j/3)*57)/256,44/256,44/256,Color3.new())
			pip.UICorner.CornerRadius = UDim.new(1,0)
			pip.ZIndex = icon.ZIndex
		end
	end
	return icon
end
return Art
