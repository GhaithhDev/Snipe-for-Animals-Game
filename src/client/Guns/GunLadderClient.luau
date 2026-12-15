--!strict
--[[
	GunLadderClient

	This client's view of the gun ladder (GunService), ported from Kill
	Zombies' WeaponLadderClient: which guns the player owns (Guns.Owned),
	which one is in hand (the EquippedGun attribute), and the next one on
	sale - only the next gun up the ladder can be bought. The shop and the
	"you can afford it" popup buy through it, so a purchase from either plays
	the same moment: a flash, confetti and a sting (GunShopConfig.BOUGHT).
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

--//Configs
local GunShopConfig = require(ReplicatedStorage.Shared.Configs.GunShopConfig)
local GunsConfig = require(ReplicatedStorage.Shared.Configs.GunsConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local Signal = require(ReplicatedStorage.Shared.Packages.Signal)

--//Controllers
local ConfettiController = require(script.Parent.Parent.Confetti.ConfettiController)
local SoundController = require(script.Parent.Parent.Sound.SoundController)
local FlashScreen = require(script.Parent.Parent.UIEffects.FlashScreen)

local localPlayer = Players.LocalPlayer

local EQUIPPED_ATTRIBUTE = GunsConfig.EQUIPPED_ATTRIBUTE

local GunLadderClient = {}

-- Fires whenever what's owned or in hand changes.
GunLadderClient.Changed = Signal.new()

local owned: { [string]: boolean } = { [GunsConfig.STARTER_GUN] = true }
local buying = false

function GunLadderClient.Owns(gunName: string): boolean
	return owned[gunName] == true
end

function GunLadderClient.GetEquipped(): string
	return (GunsConfig.Resolve(localPlayer:GetAttribute(EQUIPPED_ATTRIBUTE)))
end

-- The next gun on sale (one past the best owned), nil once all are owned.
function GunLadderClient.GetNext(): string?
	local best = 0
	for gunName in owned do
		local gun = GunsConfig.Guns[gunName]
		if gun then
			best = math.max(best, gun.Order)
		end
	end
	return GunsConfig.Ordered[best + 1]
end

function GunLadderClient.IsBuying(): boolean
	return buying
end

local function Celebrate()
	local bought = GunShopConfig.BOUGHT
	task.spawn(FlashScreen.Flash, bought.FLASH)
	if bought.CONFETTI then
		ConfettiController.Play()
	end
	SoundController.PlayLocalSound(SoundService.SFX:FindFirstChild(bought.SOUND) :: Sound?)
end

-- Buys `gunName` (the server checks it's next and affordable). Returns
-- whether it was bought.
function GunLadderClient.Buy(gunName: string): boolean
	if buying then
		return false
	end
	buying = true
	GunLadderClient.Changed:Fire()
	-- Always lets go of `buying`, even if the server's handler errored.
	local invoked, ok = pcall(Net.Invoke, Net, RemoteConfig.Guns.Buy.Name, gunName)
	buying = false
	if not invoked then
		warn(`GunLadderClient: buying {gunName} failed: {ok}`)
	elseif ok == true then
		owned[gunName] = true
		Celebrate()
	end
	GunLadderClient.Changed:Fire()
	return invoked and ok == true
end

function GunLadderClient.Equip(gunName: string)
	if owned[gunName] then
		task.spawn(pcall, Net.Invoke, Net, RemoteConfig.Guns.Equip.Name, gunName)
	end
end

function GunLadderClient.Start()
	Net:Connect(RemoteConfig.Guns.Owned.Name, function(list: unknown)
		if typeof(list) ~= "table" then
			return
		end
		owned = { [GunsConfig.STARTER_GUN] = true }
		for _, gunName in list :: { any } do
			if typeof(gunName) == "string" then
				owned[gunName] = true
			end
		end
		GunLadderClient.Changed:Fire()
	end)
	localPlayer:GetAttributeChangedSignal(EQUIPPED_ATTRIBUTE):Connect(function()
		GunLadderClient.Changed:Fire()
	end)
end

return GunLadderClient
