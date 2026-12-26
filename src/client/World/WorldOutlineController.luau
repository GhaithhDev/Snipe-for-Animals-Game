--!strict
--[[
	WorldOutlineController

	The black outline round animals, eggs, training dummies and guns. Any model
	in Workspace with a WorldOutline attribute naming a style in
	WorldOutlineConfig gets a Highlight of that name, unless it already has a
	Highlight of its own.

	Only models in Workspace get one: Roblox draws a limited number of
	Highlights at a time, so the templates in Shared.Assets carry just the
	attribute, and a model loses its outline when it leaves.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

--//Configs
local WorldOutlineConfig = require(ReplicatedStorage.Shared.Configs.WorldOutlineConfig)

local WorldOutlineController = {}

local STYLE_ATTRIBUTE = "WorldOutline"

-- The style `model` asks for: its name and look, nil without a known one.
local function GetStyle(model: Instance): (string?, WorldOutlineConfig.Style?)
	local name = model:GetAttribute(STYLE_ATTRIBUTE)
	if typeof(name) ~= "string" then
		return nil, nil
	end
	return name, WorldOutlineConfig.STYLES[name]
end

local function Attach(model: Instance)
	-- It may have left again before a deferred DescendantAdded got here.
	if not (model:IsA("Model") and model:IsDescendantOf(Workspace)) then
		return
	end
	local name, style = GetStyle(model)
	if not (name and style) or model:FindFirstChildOfClass("Highlight") then
		return
	end
	local outline = Instance.new("Highlight")
	outline.Name = name
	outline.Adornee = model
	outline.FillTransparency = 1
	outline.DepthMode = Enum.HighlightDepthMode.Occluded
	outline.OutlineColor = style.Color
	outline.OutlineTransparency = style.Transparency
	outline.Parent = model
end

local function Detach(model: Instance)
	if not model:IsA("Model") then
		return
	end
	local name, style = GetStyle(model)
	local outline = if name and style then model:FindFirstChild(name) else nil
	if not (outline and outline:IsA("Highlight")) then
		return
	end
	-- Deferred: the model is still in Workspace here, and may only be moving
	-- to another parent inside it.
	task.defer(function()
		if outline.Parent == model and not model:IsDescendantOf(Workspace) then
			outline:Destroy()
		end
	end)
end

function WorldOutlineController.Start()
	Workspace.DescendantAdded:Connect(Attach)
	Workspace.DescendantRemoving:Connect(Detach)
	for _, descendant in Workspace:GetDescendants() do
		Attach(descendant)
	end
end

return WorldOutlineController
