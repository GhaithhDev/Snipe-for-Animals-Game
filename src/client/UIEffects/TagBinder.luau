--//Services
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")

-- Shared plumbing for tag-driven GUI effects: runs setup for every tagged
-- GuiObject now and in the future, cleanup when the tag is removed or the
-- instance leaves the DataModel. Only rendered GUIs count - PlayerGui
-- descendants and world GUIs (BillboardGui/SurfaceGui contents under
-- workspace) - since GetTagged also returns the StarterGui templates and the
-- tagged ReplicatedStorage assets that world GUIs are cloned from; a clone
-- carries the tag with it, so it binds the moment it's parented into the world.
local TagBinder = {}

-- Resolved on first use, not at module scope: init.client.luau requires every
-- controller synchronously, so a wait out here holds up every controller behind it.
local cachedPlayerGui: Instance? = nil
local function PlayerGui(): Instance
	if not cachedPlayerGui then
		cachedPlayerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	end
	return cachedPlayerGui :: Instance
end

local function isRendered(instance: Instance): boolean
	return instance:IsDescendantOf(PlayerGui()) or instance:IsDescendantOf(workspace)
end

function TagBinder.Bind(tag: string, setup: (GuiObject) -> (), cleanup: (GuiObject) -> ())
	local active: { [GuiObject]: boolean } = {}

	local function add(instance: Instance)
		if not instance:IsA("GuiObject") or active[instance] or not isRendered(instance) then
			return
		end
		active[instance] = true
		setup(instance)
	end

	local function remove(instance: Instance)
		if not active[instance] then
			return
		end
		active[instance] = nil
		cleanup(instance :: GuiObject)
	end

	for _, instance in CollectionService:GetTagged(tag) do
		add(instance)
	end
	CollectionService:GetInstanceAddedSignal(tag):Connect(add)
	CollectionService:GetInstanceRemovedSignal(tag):Connect(remove)
end

-- Reads `prefix .. key` as an attribute on the element, falling back to the config default.
function TagBinder.Setting(ui: GuiObject, prefix: string, config: { [string]: any }, key: string): any
	local override = ui:GetAttribute(prefix .. key)
	if override ~= nil then
		return override
	end
	return config[key]
end

-- Copies the element's UICorner onto an overlay so the effect respects rounded corners.
function TagBinder.CloneCorner(ui: GuiObject, overlay: GuiObject)
	local corner = ui:FindFirstChildOfClass("UICorner")
	if corner then
		corner:Clone().Parent = overlay
	end
end

return TagBinder
