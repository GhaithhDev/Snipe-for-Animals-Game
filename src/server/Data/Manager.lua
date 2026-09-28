local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DataConfig = require(ReplicatedStorage.Shared.Configs.DataConfig)

local Manager = {}
Manager.Profiles = {}

function Manager.Get(Player, Key)
	local Profile = Manager.Profiles[Player]
	if not Profile then return nil end
	return Profile.Data[Key]
end

function Manager.GetData(Player)
	local Profile = Manager.Profiles[Player]
	if not Profile then return nil end
	return Profile.Data
end

function Manager.Set(Player, Key, Value)
	local Profile = Manager.Profiles[Player]
	if not Profile then return false end
	Profile.Data[Key] = Value
	Manager.SyncToClient(Player, Key, Value)
	return true
end

function Manager.Add(Player, Key, Amount)
	local Profile = Manager.Profiles[Player]
	if not Profile then return false end
	Profile.Data[Key] = (Profile.Data[Key] or 0) + Amount
	Manager.SyncToClient(Player, Key, Profile.Data[Key])
	return true
end

function Manager.HasInList(Player, Key, Item)
	local Profile = Manager.Profiles[Player]
	if not Profile then return false end
	local List = Profile.Data[Key]
	if not List then return false end
	for _, V in List do
		if V == Item then return true end
	end
	return false
end

function Manager.AddToList(Player, Key, Item)
	local Profile = Manager.Profiles[Player]
	if not Profile then return false end
	if not Profile.Data[Key] then Profile.Data[Key] = {} end
	if Manager.HasInList(Player, Key, Item) then return false end
	table.insert(Profile.Data[Key], Item)
	return true
end

function Manager.Owns(Player, Category, Item)
	local Profile = Manager.Profiles[Player]
	if not Profile then return false end
	local CategoryData = Profile.Data[Category]
	if not CategoryData then return false end
	return CategoryData[Item] == true
end

function Manager.SetOwned(Player, Category, Item, Owned)
	local Profile = Manager.Profiles[Player]
	if not Profile then return false end
	if not Profile.Data[Category] then
		Profile.Data[Category] = {}
	end
	Profile.Data[Category][Item] = Owned
	return true
end

function Manager.SetupLeaderstats(Player)
	if Player:FindFirstChild("leaderstats") then return end
	local Leaderstats = Instance.new("Folder")
	Leaderstats.Name = "leaderstats"
	Leaderstats.Parent = Player

	-- StringValue, not NumberValue: Cash is a BigNumber table, so the player list
	-- shows the formatted string CurrencyService writes here on every cash change.
	local Cash = Instance.new("StringValue")
	Cash.Name = "Cash"
	Cash.Value = "0"
	Cash.Parent = Leaderstats

	-- Also a StringValue, and also written by CurrencyService: the value is a
	-- formatted rate ("12.5K/s"), not a raw number. Created right after Cash
	-- because the player list orders its columns by child creation order.
	--
	-- The name deliberately isn't a profile/progress key: SyncToClient below
	-- mirrors any synced key into a same-named leaderstats child, so calling this
	-- "IncomePerSecond" would have RewardsService's once-a-second push assign a
	-- number to this StringValue and throw every second.
	local CashPerSecond = Instance.new("StringValue")
	CashPerSecond.Name = "Cash/s"
	CashPerSecond.Value = "0/s"
	CashPerSecond.Parent = Leaderstats
end

function Manager.YieldUntilLoadedOrReleased(Player: Player)
	while not Manager.GetData(Player) or not Player or not Player.Parent do
		task.wait()
	end
end

function Manager.SyncToClient(Player, Key, Value)
	if not Player or not Player.Parent then return end
	local PlayerData = Player:FindFirstChild("PlayerData")
	local leaderstats = Player:FindFirstChild("leaderstats")
	if not PlayerData then
		PlayerData = Instance.new("Folder")
		PlayerData.Name = "PlayerData"
		PlayerData.Parent = Player
	end
	if type(Value) == "table" then
		return
	end
	local ValueObj = PlayerData:FindFirstChild(Key)
	if not ValueObj then
		if type(Value) == "number" then
			ValueObj = Instance.new("NumberValue")
		elseif type(Value) == "string" then
			ValueObj = Instance.new("StringValue")
		elseif type(Value) == "boolean" then
			ValueObj = Instance.new("BoolValue")
		else
			return
		end
		ValueObj.Name = Key
		ValueObj.Parent = PlayerData
	end
	ValueObj.Value = Value
	if leaderstats and leaderstats:FindFirstChild(Key) then
		leaderstats:FindFirstChild(Key).Value = Value
	end
end

function Manager.SyncAllToClient(Player)
	local Profile = Manager.Profiles[Player]
	if not Profile then return end
	Manager.SetupLeaderstats(Player)
	for Key, Value in Profile.Data do
		Manager.SyncToClient(Player, Key, Value)
	end

	-- Last, and only here: a client that sees this attribute can read any template
	-- key without waiting. The PlayerData folder appearing is NOT that signal -
	-- SyncToClient parents it before adding a single child (and the folder
	-- replicates independently of the values inside it), which is what had clients
	-- timing out on values that were still in flight.
	Player:SetAttribute(DataConfig.DATA_LOADED_ATTRIBUTE, true)
end

return Manager
