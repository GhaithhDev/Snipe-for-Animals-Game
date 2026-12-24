--!strict
--[[
	HuntShotFX

	The effects round the bullet, seen only by the shooter: the muzzle flare and
	shock ring (Burst), the cone of air it pushes (Wake), the ribbons spiralling
	off it (Spirals), the solid streak behind it (Tracer) and the burst on the
	animal (Burst again, with `hit`). HuntBulletController and
	HuntImpactController place and track them. Built from engine particle
	textures and beams; the sizes and colours were tuned by eye and live here.
]]
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local FX = {}
local gold = Color3.fromRGB(255,157,37)
local cream = Color3.fromRGB(255,248,190)
local ice = Color3.fromRGB(139,227,255)
local white = Color3.new(1,1,1)

local function part(name: string): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = Vector3.one * .1
	p.Anchored = true
	p.CanCollide, p.CanTouch, p.CanQuery, p.CastShadow = false,false,false,false
	p.Transparency = 1
	return p
end

local function fade(obj: Instance, duration: number, goals: {[string]: any}, slow: boolean?)
	TweenService:Create(obj, TweenInfo.new(duration, Enum.EasingStyle.Quad, if slow then Enum.EasingDirection.In else Enum.EasingDirection.Out), goals):Play()
end

-- A hollow cone leaves the projectile silhouette clear in both camera angles.
function FX.Wake(): BasePart
	local host = part("BulletWake")
	local ink = Color3.fromRGB(24,30,56)
	local function streak(a: Vector3, b: Vector3, axis: Vector3, width: number, bend: number, dark: boolean)
		local from, to = Instance.new("Attachment"), Instance.new("Attachment")
		from.CFrame = CFrame.fromMatrix(a, axis, Vector3.zAxis)
		to.CFrame = CFrame.fromMatrix(b, Vector3.zAxis, axis)
		from.Parent, to.Parent = host, host
		local beam = Instance.new("Beam")
		beam.Attachment0, beam.Attachment1 = from, to
		beam.Width0, beam.Width1 = width, 0
		beam.CurveSize0, beam.CurveSize1 = bend, bend*.82
		beam.FaceCamera = true
		beam.Segments = 12
		beam.LightInfluence, beam.LightEmission = 0, if dark then 0 else .62
		beam.Color = if dark then ColorSequence.new(ink) else ColorSequence.new(white,Color3.fromRGB(218,248,255))
		beam.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0,if dark then .48 else .12),
			NumberSequenceKeypoint.new(.32,if dark then .24 else 0),
			NumberSequenceKeypoint.new(.72,if dark then .58 else .34),
			NumberSequenceKeypoint.new(1,1),
		})
		beam.Parent = host
	end
	-- Vary the taper so the white front breaks into longer inked tips.
	for i=1,24 do
		local angle = i*math.pi/12
		local radial = Vector3.new(math.cos(angle),math.sin(angle),0)
		local major = i%2 == 0
		local tip = radial*.16 - Vector3.zAxis*.67
		local length = (if major then 1.95 else 1.35) + .38*math.sin(i*4)
		local tail = radial*(if major then 1.42 else 1.22) + Vector3.zAxis*length
		if major then
			streak(tip-Vector3.zAxis*.12,tail*1.18,radial,.36,1.19,true)
		end
		streak(tip,tail,radial,if major then .42 else .29,1.02,false)
	end
	host.Parent = workspace
	return host
end

-- A continuous leading edge fills the gaps between Trail samples on fast shots.
function FX.Tracer(host: BasePart)
	local function line(offset: number, width: number, dark: boolean)
		local p,q = Instance.new("Attachment"),Instance.new("Attachment")
		p.Position = Vector3.new(0,offset,.48)
		q.Position = Vector3.new(0,offset,7)
		p.Parent,q.Parent = host,host
		local beam = Instance.new("Beam")
		beam.Attachment0,beam.Attachment1 = p,q
		beam.Width0,beam.Width1 = width,.015
		beam.FaceCamera = true
		beam.LightInfluence,beam.LightEmission = 0,if dark then 0 else .55
		beam.Color = ColorSequence.new(if dark then Color3.fromRGB(29,37,62) else white)
		beam.Transparency = NumberSequence.new(if dark then .17 else .02, .87)
		beam.Parent = host
	end
	line(.19,.22,true)
	line(0,.45,false)
end

-- The side camera sees the forward jet in profile. Shorter petals flare
-- around the barrel, then thin out while the bullet pulls away.
local function muzzleFlare(host: BasePart, duration: number)
	local origin = Instance.new("Attachment")
	origin.Position = Vector3.new(0,0,-.04)
	origin.Parent = host
	local function jet(offset: Vector3, width: number, life: number, tip: Color3)
		local endpoint = Instance.new("Attachment")
		endpoint.Position = offset*.68
		endpoint.Parent = host
		local beam = Instance.new("Beam")
		beam.Attachment0,beam.Attachment1 = origin,endpoint
		beam.FaceCamera = true
		beam.LightInfluence,beam.LightEmission = 0,.22
		beam.Segments = 6
		beam.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0,white),
			ColorSequenceKeypoint.new(.32,gold),
			ColorSequenceKeypoint.new(1,tip),
		})
		beam.Width0,beam.Width1 = width,0
		beam.Transparency = NumberSequence.new(.02,.42)
		beam.Parent = host
		fade(endpoint,duration,{Position=offset})
		fade(beam,duration*life,{Width0=0},true)
	end
	local rng = Random.new()
	for i=1,10 do
		local angle = i*math.pi/5 + .17
		local radial = Vector3.new(math.cos(angle),math.sin(angle),0)
		local long = i%2 == 0
		local reach = if long then 2.55 else 1.55
		local forward = if long then rng:NextNumber(.45,1) else rng:NextNumber(1.55,2.25)
		jet(radial*reach-Vector3.zAxis*forward,if long then .65 else .44,
			rng:NextNumber(.88,1),Color3.fromRGB(255,100,12))
	end
	jet(Vector3.new(0,0,-4.25),1.42,.96,gold)
	jet(Vector3.new(0,0,-3.2),.68,1,cream)
end

-- Use the same texture set as the game's reveal and impact effects.
local function pulse(host: BasePart, radius: number, color: Color3, duration: number, hit: boolean)
	local function emit(texture: string, scale: number, opacity: number, count: number)
		local p = Instance.new("ParticleEmitter")
		p.Name = texture
		p.Enabled = false
		p.Texture = "rbxasset://textures/particles/" .. texture .. "_main.dds"
		p.LightInfluence, p.LightEmission = 0, .72
		p.Color = ColorSequence.new(color:Lerp(white,.48),color)
		p.Lifetime = NumberRange.new(duration)
		p.Rotation = NumberRange.new(0,360)
		p.RotSpeed = NumberRange.new(-90/duration,90/duration)
		p.Speed = if count > 1 then NumberRange.new(radius*.7/duration,radius*1.55/duration) else NumberRange.new(0)
		p.SpreadAngle = Vector2.new(180,180)
		p.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0,radius*scale*.32),
			NumberSequenceKeypoint.new(.4,radius*scale*.83),
			NumberSequenceKeypoint.new(1,radius*scale),
		})
		p.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0,1-opacity),
			NumberSequenceKeypoint.new(.5,1-opacity*.8),
			NumberSequenceKeypoint.new(1,1),
		})
		p.Parent = host
		p:Emit(count)
	end
	emit("forcefield_glow",1.65,if hit then .36 else .6,1)
	emit("explosion01_shockwave",2.95,.62,1)
	emit("sparkles",.46,.92,if hit then 14 else 10)
end

local function ribbon(host: BasePart, offset: Vector3, width: number, life: number, color: Color3): Trail
	local top, bottom = Instance.new("Attachment"), Instance.new("Attachment")
	top.Position = offset + Vector3.yAxis*width*.5
	bottom.Position = offset - Vector3.yAxis*width*.5
	top.Parent, bottom.Parent = host,host
	local t = Instance.new("Trail")
	t.Attachment0,t.Attachment1 = top,bottom
	t.FaceCamera = true
	t.Lifetime,t.MinLength,t.MaxLength = life,.025,5.5
	t.WidthScale = NumberSequence.new(1,0)
	t.Color = ColorSequence.new(white,color)
	t.Transparency = NumberSequence.new(.13,1)
	t.LightInfluence,t.LightEmission = 0,.64
	t.Parent = host
	return t
end

-- Two ribbons either side of `host`, one cold and one warm; turning it winds them.
function FX.Spirals(host: BasePart, launchTime: number): {Trail}
	return {
		ribbon(host,Vector3.new(.51,0,.52),.135,launchTime*.48,ice),
		ribbon(host,Vector3.new(-.51,0,.52),.135,launchTime*.48,gold),
	}
end

-- A flash, a ring and flying sparks at `pose`, `radius` studs across: the muzzle
-- (lasting `launchTime`) or, with `hit`, the animal.
function FX.Burst(pose: CFrame, radius: number, tint: Color3, hit: boolean, launchTime: number?): BasePart
	local host = part(if hit then "AnimalImpact" else "MuzzleShock")
	host.CFrame = pose
	local duration = if hit then .42 else (launchTime or .46)
	local light = Instance.new("PointLight")
	light.Color = tint:Lerp(white,.36)
	light.Range,light.Brightness = math.min(14,radius*5),if hit then 4 else 7
	light.Parent = host
	fade(light,if hit then .19 else duration*.9,{Brightness=0},not hit)

	local hoop = Instance.new("BillboardGui")
	hoop.Size = UDim2.fromScale(radius*.42,radius*.42)
	hoop.LightInfluence = 0
	hoop.Parent = host
	local circle = Instance.new("Frame")
	circle.Size = UDim2.fromScale(1,1)
	circle.BackgroundTransparency = 1
	circle.Parent = hoop
	Instance.new("UICorner",circle).CornerRadius = UDim.new(.5,0)
	local edge = Instance.new("UIStroke")
	edge.Thickness = 4
	edge.Color = if hit then tint:Lerp(white,.45) else cream
	edge.Parent = circle
	fade(hoop,duration,{Size=UDim2.fromScale(radius*2.25,radius*2.25)})
	fade(edge,duration,{Transparency=1,Thickness=1},not hit)

	local rng = Random.new()
	local count = if hit then 16 else 20
	for i=1,count do
		local a = (i+rng:NextNumber(-.22,.22))*2*math.pi/count
		local radial = pose.RightVector*math.cos(a)+pose.UpVector*math.sin(a)
		local dir = (radial + pose.LookVector*(if hit then rng:NextNumber(-.5,.15) else rng:NextNumber(-.32,1.35))).Unit
		local length = radius*rng:NextNumber(.75,1.45)
		local width = radius*(if i%2==0 then .052 else .028)
		local spark = part("Spark")
		spark.Shape = Enum.PartType.Ball
		spark.Material = Enum.Material.Neon
		spark.Color = if i%3==0 then white elseif hit then tint else Color3.fromRGB(255,104,14)
		spark.Transparency = .06
		spark.Size = Vector3.new(width,width,length*.46)
		spark.CFrame = CFrame.lookAlong(pose.Position+dir*length*.26,dir)
		spark.Parent = host
		if i%2 == 0 then
			ribbon(spark,Vector3.zero,width*1.25,duration*.48,tint)
		end
		fade(spark,duration*rng:NextNumber(if hit then .62 else .9,1),{
			CFrame=spark.CFrame+dir*length*.86, Size=Vector3.one*.015, Transparency=1,
		},not hit)
	end
	if not hit then
		muzzleFlare(host,duration)
		local core = part("Flash")
		core.Shape = Enum.PartType.Ball
		core.Color,core.Material,core.Transparency = cream,Enum.Material.Neon,.08
		core.Size = Vector3.new(.95,.95,2.1)
		core.CFrame = pose*CFrame.new(0,0,-.5)
		core.Parent = host
		fade(core,duration,{Size=Vector3.one*.05,Transparency=1},true)
	end
	host.Parent = workspace
	Debris:AddItem(host,duration+.06)
	pulse(host,radius,tint,duration,hit)
	return host
end

return FX
