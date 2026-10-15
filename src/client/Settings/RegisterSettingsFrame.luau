--//Services
local ReplicatedStorage = game.ReplicatedStorage

--//CONSTS
local NOT_SELECTED_ICON = "rbxassetid://119590912997690"
local SELECTED_ICON = "rbxassetid://119590912997690"

--//Pacakges
local TopBarPlusIcon: any = require(ReplicatedStorage.Shared.Packages.topbarplus)
local UIRef = require(script.Parent.Parent.UI.UIRef)

local settingsFrame
local PopupController = nil
local RegisterSettingsFrame = {}

function RegisterSettingsFrame.Start(Controllers)
    settingsFrame = UIRef.Await({ "Main", "Frames", "Settings" })
    -- The raised header keeps X inside its Main; the flat one held it directly.
    local header = settingsFrame:WaitForChild("Header")
    while not (header:FindFirstChild("Main") or header:FindFirstChild("X")) do
        header.ChildAdded:Wait()
    end
    local closeButton = (header:FindFirstChild("Main") or header):WaitForChild("X")

    PopupController = Controllers.PopupController

	local settingsIcon: any = TopBarPlusIcon.new()
		:setName("Settings")
		:setCaption("Settings")
		:bindToggleKey(Enum.KeyCode.Tab)
		:autoDeselect(false)
		:setOrder(0)
        :setImage(SELECTED_ICON, "Selected")
	    :setImage(NOT_SELECTED_ICON, "Deselected")
        :setImageScale(.8)
        
    PopupController.Register(settingsFrame, closeButton, nil,true, settingsIcon.toggled)
end

return RegisterSettingsFrame
