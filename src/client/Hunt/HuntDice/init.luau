--[[
	HuntDice

	The luck dice over the launch shot: "Luck x1" swells in the middle of the
	screen and docks at the top, one die per die the gun rolls tumbles in below
	it, they land one after another on the server's roll, and each result flies
	up into the total. The total's colours follow the best die counted so far.
	Update runs it all off the seconds since Show; nothing here decides a roll.

	The dice are drawn by DiceArt. The clovers beside the total are the image in
	this module's LuckClovers StringValue (LuckClovers.txt on disk: base64 of a
	Zstd-packed 336x112 RGBA sheet), drawn with gradients instead if
	EditableImages aren't allowed, and left out if the value is missing.

	Builds its UI in StarterGui.HuntGui, over the hidden Luck frame.
]]

local Shared = game.ReplicatedStorage.Shared
local Guns = require(Shared.Configs.GunsConfig)
local Config = require(Shared.Configs.HuntConfig)
local Format = require(Shared.Packages.NumberFormat)
local Sounds = require(script.Parent.HuntSounds)
local Tween = game:GetService("TweenService")
local DiceArt = require(script.Parent.Parent.DiceArt)
local Shine = require(Shared.Packages.UIShine)
local Dice = {}
local root, shade, title, label
local dice, leaves = {}, {}
local shown = 1 -- Neutral luck before any dice land.
local green = Color3.fromRGB(143,255,82)
local dark = Color3.fromRGB(21,17,29)
local applied = 0
local rollTier, aspect = 0, 3
local tiers = {NormalDice=0, GoldDice=1, RainbowDice=2}
local rgb = Color3.fromRGB
local function palette(...)
	local points = {}
	local colors = {...}
	for i,c in colors do
		points[i] = ColorSequenceKeypoint.new((i-1)/(#colors-1),c)
	end
	return ColorSequence.new(points)
end
local colors = {
	[0] = palette(rgb(235,255,154),rgb(143,255,76),rgb(38,225,103)),
	[1] = palette(rgb(255,252,181),rgb(255,223,54),rgb(255,147,28)),
	[2] = palette(rgb(255,94,125),rgb(255,161,62),rgb(255,244,78),rgb(104,255,112),rgb(62,244,255),rgb(127,156,255),rgb(206,121,255),rgb(255,108,210)),
}
local function styleText(b,tier)
	b.TextColor3 = Color3.new(1,1,1)
	local gradient = b:FindFirstChildOfClass("UIGradient") or Instance.new("UIGradient",b)
	gradient.Color = colors[tier]
	gradient.Rotation = if tier == 2 then 0 else 90
end
local function caption(value)
	label.Text = value
	local bounds = game:GetService("TextService"):GetTextSize(value,100,Enum.Font.FredokaOne,Vector2.new(5000,500))
	aspect = bounds.X / math.max(1,bounds.Y)
	for i,icon in leaves do
		icon.Size = UDim2.fromScale(1.17/aspect,1.17)
		icon.Position = UDim2.fromScale(if i==1 then -.73/aspect else 1+.73/aspect,.5)
	end
end
local function resizeTitle(size)
	local view = root.AbsoluteSize
	local height = math.min(view.Y*.073*size,view.X*.94/(aspect+2.8))
	title.Size = UDim2.fromOffset(height*aspect,height)
end
local function animate(obj,time,props,style)
	local t = Tween:Create(obj,TweenInfo.new(time,style or Enum.EasingStyle.Quad),props)
	t:Play()
	return t
end
local function box(parent,class,x,y,w,h,z)
	local b = Instance.new(class)
	b.AnchorPoint = Vector2.new(.5,.5)
	b.BackgroundTransparency = 1
	b.Position = UDim2.fromScale(x,y)
	b.Size = UDim2.fromScale(w,h)
	b.ZIndex = z
	b.Parent = parent
	return b
end
local function round(b,r)
	Instance.new("UICorner",b).CornerRadius = UDim.new(r,0)
end
local function outline(b,width)
	local s = Instance.new("UIStroke")
	s.Color = dark
	s.Thickness = width
	s.Parent = b
end
local function text(parent,x,y,w,h,z)
	local b = box(parent,"TextLabel",x,y,w,h,z)
	b.Font = Enum.Font.FredokaOne
	b.TextScaled = true
	b.Text = ""
	b.TextColor3 = green
	outline(b,math.clamp(root.AbsoluteSize.Y*.005,2,6))
	return b
end
-- One transparent sprite sheet, ordered green, gold, rainbow.
local side = 112
local sheetSize = Vector2.new(side*3,side)
local sheet, pixels
local function loadClovers()
	if pixels then return end
	local packed = script:FindFirstChild("LuckClovers")
	if not packed then
		warn("[HuntDice] no LuckClovers value; the luck total shows without its clovers")
		return
	end
	local codec = game:GetService("EncodingService")
	local decoded, art = pcall(function()
		return codec:DecompressBuffer(codec:Base64Decode(buffer.fromstring(packed.Value)),Enum.CompressionAlgorithm.Zstd)
	end)
	if not decoded then
		warn(`[HuntDice] the clover art didn't unpack: {art}`)
		return
	end
	pixels = art
	local ok, image = pcall(function()
		local img = game:GetService("AssetService"):CreateEditableImage({Size=sheetSize})
		if img then img:WritePixelsBuffer(Vector2.zero,sheetSize,pixels) end
		return img
	end)
	if ok then sheet = image end
end

-- Sample the same artwork into UI gradients if Mesh / Image APIs are disabled.
local rows = {}
local function paintRows(icon,tier)
	local bands = rows[tier]
	if not bands then
		bands = {}
		for y=0,55 do
			for half=0,1 do
				local colors, alpha = {}, {}
				for i=0,18 do
					local x = tier*side + half*56 + math.round(i*55/18)
					local p = ((2*y+1)*sheetSize.X+x)*4
					local c = Color3.fromRGB(buffer.readu8(pixels,p),buffer.readu8(pixels,p+1),buffer.readu8(pixels,p+2))
					table.insert(colors,ColorSequenceKeypoint.new(i/18,c))
					table.insert(alpha,NumberSequenceKeypoint.new(i/18,1-buffer.readu8(pixels,p+3)/255))
				end
				table.insert(bands,{ColorSequence.new(colors),NumberSequence.new(alpha)})
			end
		end
		rows[tier] = bands
	end
	for i,band in bands do
		local row = icon:FindFirstChild(tostring(i))
		if not row then
			row = box(icon,"Frame",.25+((i-1)%2)*.5,(math.floor((i-1)/2)+.5)/56,.5,1/56,2)
			row.Name = tostring(i)
			row.BorderSizePixel = 0
			row.BackgroundColor3 = Color3.new(1,1,1)
			row.BackgroundTransparency = 0
			Instance.new("UIGradient",row)
		end
		row.UIGradient.Color = band[1]
		row.UIGradient.Transparency = band[2]
	end
end
local function display(n)
	shown = n
	caption("Luck x"..Format.Format(n))
	local tier = rollTier
	styleText(label,tier)
	for _,icon in leaves do
		if sheet then
			icon.ImageRectOffset = Vector2.new(side*tier,0)
		elseif pixels then
			paintRows(icon,tier)
		end
	end
end
local function sparks(x,y,color)
	for i=1,14 do
		local a = i*math.pi/7
		local p = box(root,"Frame",x,y,.005,.009,5)
		p.BackgroundTransparency = 0
		p.BackgroundColor3 = if i%2==0 then color else Color3.new(1,1,1)
		p.Rotation = 45
		animate(p,.42,{Position=UDim2.fromScale(x+.08*math.cos(a),y+.135*math.sin(a)),Rotation=225,BackgroundTransparency=1,Size=UDim2.new()})
		game:GetService("Debris"):AddItem(p,.44)
	end
end
function Dice.Bind(gui: ScreenGui)
	gui:WaitForChild("Luck").Visible = false
	if root then root:Destroy() end
	root = box(gui,"Frame",.5,.5,1,1,6)
	root.Name = "LuckSequence"
	root.Visible = false
end
function Dice.Hide()
	if root then root.Visible=false root:ClearAllChildren() end
	title = nil
	table.clear(dice)
	table.clear(leaves)
end
local patterns = {{5},{1,9},{1,5,9},{1,3,7,9},{1,3,5,7,9},{1,3,4,6,7,9}}
local function face(d,n)
	d.number.Text = if patterns[n] then "" else tostring(n)
	for i,p in d.pips do p.Visible = patterns[n] ~= nil and table.find(patterns[n],i) ~= nil end
end
-- Lays out the total and one hidden die per entry of `result.DiceNames`.
function Dice.Show(result: Config.Result)
	Dice.Hide()
	root.Visible = true
	shade = box(root,"Frame",.5,.5,1,1,1)
	shade.BackgroundColor3 = Color3.fromRGB(9,6,21)
	animate(shade,.2,{BackgroundTransparency=.47})
	title = box(root,"Frame",.5,.45,.25,.073,4)
	label = text(title,.5,.5,1,1,3)
	loadClovers()
	for _,x in {.09,.91} do
		local icon = box(title,"ImageLabel",x,.5,.16,.83,2)
		icon.Name = if x < .5 then "LeftClover" else "RightClover"
		Instance.new("UIAspectRatioConstraint",icon)
		icon.Rotation = if x < .5 then -22 else 22
		if sheet then
			icon.ImageContent = Content.fromObject(sheet)
			icon.ImageRectSize = Vector2.new(side,side)
		end
		table.insert(leaves,icon)
	end
	rollTier, applied = 0, 0
	for i,name in result.DiceNames do
		local cfg = Guns.Dice[name]
		local b = box(root,"Frame",.5,.6,.16,.12,2)
		Instance.new("UIAspectRatioConstraint",b)
		b.Visible = false
		local art = DiceArt.mount(b,cfg.Style,true)
		local tier = tiers[art.Name] or 0
		local d = {frame=b,config=cfg,result=result.Dice[i] or cfg.Faces[1],pips={},number=text(b,.484,.473,.76,.62,4),nextTick=0}
		d.number.TextColor3 = Color3.new(1,1,1)
		for j=0,8 do
			local pip = box(b,"Frame",(72+j%3*52)/256,(64+math.floor(j/3)*57)/256,44/256,44/256,3)
			pip.BackgroundTransparency=0
			pip.BackgroundColor3=Color3.new()
			round(pip,1)
			table.insert(d.pips,pip)
		end
		d.tier = tier
		table.insert(dice,d)
	end
	display(1)
	resizeTitle(0)
end
local function smooth(a)
	a=math.clamp(a,0,1)
	return a*a*(3-2*a)
end
-- Call every frame of the launch with the seconds since Show.
function Dice.Update(t: number)
	local dock = smooth((t-.38)/.35)
	local size = (1.95-.95*dock)*smooth(t/.16)
	resizeTitle(size)
	title.Position = UDim2.fromScale(.5,.45-.285*dock)
	local total=1
	local tickSound=false
	local gap = math.min(.16,.84/math.max(1,#dice),.15*root.AbsoluteSize.Y/math.max(1,root.AbsoluteSize.X))
	for i,d in dice do
		total*=d.result
		local x=.5+(i-(#dice+1)/2)*gap
		local land=1.34+.33*(i-1)/math.max(1,#dice-1)
		local roll=math.clamp((t-.64)/(land-.64),0,1)
		local b=d.frame
		b.Visible = t>.64 and t<2.88
		b.Position=UDim2.fromScale(x,.6-.19*math.sin(roll*math.pi)^4)
		local spin = 1-(1-roll)^2
		b.Rotation=(if i%2==0 then 1 else -1)*360*spin
		local squash = .5+.5*math.abs(math.cos(roll*math.pi*3))
		local h=.12*smooth((t-.64)/.18)*(1-smooth((t-2.63)/.25))
		b.Size=UDim2.fromScale(gap*.87*squash,h*squash)
		if t>=land and not d.landed then
			d.landed=true
			face(d,d.result)
			Shine.die(b)
			sparks(x,.6,d.config.Color)
			Sounds.Play(Config.DICE_LAND_SOUND,Sounds.PitchAt(Config.DICE_LAND_PITCH,(i-1)/math.max(1,#dice-1)))
			d.tag=text(root,x,.47,gap,.08,3)
			d.tag.Text="x"..d.result
			styleText(d.tag,d.tier)
		elseif not d.landed and t>.64 and t>d.nextTick then
			d.nextTick=t+Config.DICE_FLICK_INTERVAL
			face(d,d.config.Faces[math.random(#d.config.Faces)])
			tickSound=true
		end
		if d.tag then
			local hit = 1.86 + .64*(i-1)/math.max(1,#dice-1)
			local fly = smooth((t-hit+.29)/.29)
			local lift = smooth((t-land)/.16)
			d.tag.Position=UDim2.fromScale(x+(.5-x)*fly,(.49-.08*lift)*(1-fly)+.165*fly)
			d.tag.Visible=t<hit
			if t>=hit and applied<i then
				applied=i
				rollTier=math.max(rollTier,d.tier)
				display(total)
				resizeTitle(size)
				sparks(.5,.165,d.config.Color)
				local scale=title:FindFirstChildOfClass("UIScale") or Instance.new("UIScale",title)
				scale.Scale=1.25
				animate(scale,.24,{Scale=1},Enum.EasingStyle.Back)
				if i==#dice then animate(shade,.38,{BackgroundTransparency=1}) end
			end
		end
	end
	if tickSound then Sounds.Play(Config.DICE_FLICK_SOUND) end
end
-- The luck counted up so far.
function Dice.Luck(): number return shown end
-- Slides the total away once the egg takes over.
function Dice.Dismiss()
	local old=title
	if not old then return end
	animate(old,.18,{Position=UDim2.fromScale(.5,-.15)})
	task.delay(.19,function() if old==title then Dice.Hide() end end)
end
return Dice
