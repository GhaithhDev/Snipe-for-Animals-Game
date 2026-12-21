--[[
	AffordNoticeController

	The "!" half of the "you can now afford X" cue (AffordabilityConfig has the
	overview): a Shared/Assets/BillBoards/NoticeGui clone floating above a
	sign, shown while any of its feature keys' Affordable* Player attributes
	(published by the server's AffordabilityService) is set, and popped in
	again whenever one of them changes to a new target.

	Attach(anchor, keys, side, title?) is the reusable piece - TrainingController
	and PlotUpgradeController call it on their client-cloned plot signs, Start()
	calls it on the Hub's Gun Shop and Aura & Trail Shop signs, stacked above
	each shop's title billboard (Workspace.Map.Hub.<shop>.<shop>.BillboardGui,
	whose NoticeTitleSize attribute is its size in studs). BillboardGui
	Size.Scale is plain studs whatever it's adorned to, so each caller passes the side length that suits its anchor, and the mark
	is lifted by the anchor's world-space half-height (its axis-aligned extent,
	not Size.Y - the plot signs are rotated) plus a gap plus half the mark.

	Lifetime rides on the billboard instance: it's parented under the anchor,
	so it goes away with the sign clone (ClearSetup) or with the anchor
	streaming out, and the Trove attached to it drops the attribute listeners
	at the same time. The Hub anchors are re-attached whenever they stream
	back in.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

--//Configs
local AffordabilityConfig = require(ReplicatedStorage.Shared.Configs.AffordabilityConfig)

--//Packages
local InstanceUtils = require(ReplicatedStorage.Shared.Packages.InstanceUtils)
local Trove = require(ReplicatedStorage.Shared.Packages.Trove)

--//Cache
-- Resolved on first use, not at module scope: init.client.luau requires every
-- controller synchronously, so a wait out here stalls every controller queued
-- behind this one until the asset replicates.
local noticeTemplate: Instance? = nil
local function NoticeTemplate(): Instance
	if not noticeTemplate then
		noticeTemplate = InstanceUtils.AwaitPath(ReplicatedStorage, { "Shared", "Assets", "BillBoards", "NoticeGui" }, "AffordNotice")
	end
	return noticeTemplate :: Instance
end

local localPlayer = Players.LocalPlayer

local AffordNoticeController = {}

-- Half of the part's axis-aligned extent along world Y - what "the top of
-- the anchor" means once the part is rotated.
local function GetWorldHalfHeight(part: BasePart): number
	local cframe, size = part.CFrame, part.Size
	return (
		math.abs(cframe.RightVector.Y) * size.X
		+ math.abs(cframe.UpVector.Y) * size.Y
		+ math.abs(cframe.LookVector.Y) * size.Z
	) / 2
end

-- Clones the "!" onto `anchor` and keeps it in step with the given keys'
-- Affordable* attributes until the billboard is destroyed. With `title`, a
-- billboard already on the anchor, the "!" sits above that instead. Does
-- nothing if the anchor already has one. Returns a SetSuppressed(hidden)
-- function that keeps the "!" down while true (nil if nothing was attached).
function AffordNoticeController.Attach(anchor: BasePart, keys: { string }, side: number, title: BillboardGui?): ((hidden: boolean) -> ())?
	local template = NoticeTemplate()
	-- Checked after the template, which can yield while it replicates.
	if anchor:FindFirstChild(template.Name) then
		return nil
	end
	local notice = template:Clone()
	local canvas = side * AffordabilityConfig.NOTICE_CANVAS_SCALE
	notice.Size = UDim2.fromScale(canvas, canvas) -- Scale = studs
	-- The template's authored StudsOffset was for whatever it was last adorned
	-- to; the placement is recomputed from this anchor's own bounds.
	notice.StudsOffset = Vector3.zero
	-- SizeOffset is 0 so the anchor point is the billboard's centre: top of the
	-- part, plus the gap, plus half the mark to lift its bottom edge up to there.
	notice.StudsOffsetWorldSpace = Vector3.new(0, GetWorldHalfHeight(anchor) + AffordabilityConfig.NOTICE_GAP + side / 2, 0)
	notice.Adornee = anchor
	notice.Enabled = false

	-- UIScale in place *before* parenting: the Notice image is tagged Wiggle,
	-- and parenting is what binds it, so Wiggle's ensureUIScale finds this one
	-- and shares it (its "follow the base" logic composes with the pop tween)
	-- instead of adding a second UIScale for the two to fight over.
	local image = notice:FindFirstChildWhichIsA("GuiObject") or notice
	local popScale = image:FindFirstChildOfClass("UIScale")
	if not popScale then
		popScale = Instance.new("UIScale")
		popScale.Parent = image
	end

	notice.Parent = anchor

	local trove = Trove.new()
	trove:AttachToInstance(notice)

	if title then
		-- Stack both billboards in camera space so tilting the view keeps the
		-- gap: the "!" shares the title's placement and sits NOTICE_GAP studs
		-- above its top edge. The title's size in studs is its NoticeTitleSize
		-- attribute (Studio), or its Size.Scale without one.
		local function AlignWithTitle()
			notice.Adornee = title.Adornee or anchor
			notice.StudsOffset = title.StudsOffset
			notice.StudsOffsetWorldSpace = title.StudsOffsetWorldSpace
			notice.ExtentsOffset = title.ExtentsOffset
			notice.ExtentsOffsetWorldSpace = title.ExtentsOffsetWorldSpace
			local titleSize = title:GetAttribute("NoticeTitleSize") or Vector2.new(title.Size.X.Scale, title.Size.Y.Scale)
			local gap = AffordabilityConfig.NOTICE_GAP
			notice.SizeOffset = Vector2.new(
				title.SizeOffset.X * titleSize.X / canvas,
				(title.SizeOffset.Y + 0.5) * titleSize.Y / canvas + (side / 2 + gap) / canvas
			)
		end
		AlignWithTitle()
		trove:Connect(title:GetPropertyChangedSignal("Adornee"), AlignWithTitle)
	end

	local function Pop()
		popScale.Scale = 0
		TweenService:Create(
			popScale,
			TweenInfo.new(AffordabilityConfig.NOTICE_POP_TIME, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
			{ Scale = 1 }
		):Play()
	end

	-- Set by the anchor's owner (SetSuppressed) to keep the "!" down while
	-- its sign is hidden, whatever the keys say.
	local suppressed = false
	local function RefreshVisible()
		if suppressed then
			notice.Enabled = false
			return
		end
		for _, key in keys do
			if localPlayer:GetAttribute(AffordabilityConfig.AttributeName(key)) ~= nil then
				notice.Enabled = true
				return
			end
		end
		notice.Enabled = false
	end

	for _, key in keys do
		local attributeName = AffordabilityConfig.AttributeName(key)
		trove:Connect(localPlayer:GetAttributeChangedSignal(attributeName), function()
			RefreshVisible()
			-- A new target for this key (first affordable, or moved on after a
			-- purchase) - not a key going nil while another keeps the mark up.
			if localPlayer:GetAttribute(attributeName) ~= nil then
				Pop()
			end
		end)
	end

	RefreshVisible()
	if notice.Enabled then
		Pop()
	end
	return function(hidden: boolean)
		suppressed = hidden
		RefreshVisible()
	end
end

-- Workspace.Map.Hub.<shop folder>.<shop model>.Anchor: Map/Hub/the shop
-- folder are Folders (always replicated), the inner Model and its Anchor
-- stream - so each level below the folder is observed persistently and a
-- streamed-back Anchor gets a fresh billboard. A streamed-out Anchor is
-- destroyed client-side together with the billboard under it.
local function WatchShop(hub: Instance, shopName: string, keys: { string })
	InstanceUtils.ObserveChild(hub, shopName, function(folder)
		InstanceUtils.ObserveChildPersistent(folder, shopName, function(model)
			InstanceUtils.ObserveChildPersistent(model, "Anchor", function(anchor)
				if not anchor:IsA("BasePart") then
					return
				end
				-- Spawned: the title can stream in after the Anchor, and waiting
				-- for it here would hold up the next shop's watch.
				task.spawn(function()
					local title = model:WaitForChild("BillboardGui", AffordabilityConfig.NOTICE_TITLE_TIMEOUT)
					if anchor.Parent == model then
						local billboard = if title and title:IsA("BillboardGui") then title else nil
						AffordNoticeController.Attach(anchor, keys, AffordabilityConfig.NOTICE_SIZE_SHOP, billboard)
					end
				end)
			end)
		end)
	end)
end

function AffordNoticeController.Start()
	local hub = workspace:WaitForChild("Map"):WaitForChild("Hub")
	WatchShop(hub, "Gun Shop", { "Gun" })
	WatchShop(hub, "Aura & Trail Shop", { "Trail", "Aura" })
end

return AffordNoticeController
