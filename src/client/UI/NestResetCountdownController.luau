--[[
	NestResetCountdownController

	Bottom-right mockup HUD for the recurring nest-reset "night" event (see
	NestResetService). Built entirely at runtime - no Studio-authored frame
	exists for this yet, matching the placeholder/mockup framing of the
	feature itself. Reads NestResetState (ReplicatedStorage.NestResetState),
	the same "server-created Configuration + attributes, client polls" shape
	ReplicatedTween uses for ReplicatedTweens.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

--//Packages
local TimeFormat = require(ReplicatedStorage.Shared.Packages.TimeFormat)

--//Controllers
local UIRef = require(script.Parent.UIRef)

local REFRESH_INTERVAL = 1

local NestResetCountdownController = {}

local function UpdateBarrierTime(secondsLeft: number)
	local barrier = workspace.Functional:FindFirstChild("NightBarrier")
	if not barrier then return end 
	barrier:WaitForChild("SurfaceGui"):WaitForChild("Frame"):WaitForChild("Timer").Text = `{secondsLeft} Sec`
end

function NestResetCountdownController.Start()
	local nightMorningFrame = UIRef.Await({ "HUD", "Night/Morning" })
	local label = nightMorningFrame:WaitForChild("TextLabel")

	local resetState = ReplicatedStorage:WaitForChild("NestResetState")

	task.spawn(function()
		while true do
			local now = Workspace:GetServerTimeNow()
			local eventEndsAt = resetState:GetAttribute("EventEndsAt") or 0

			if eventEndsAt > now then
				local secondsLeft = math.ceil(eventEndsAt - now)
				label.Text = ` in {TimeFormat.FormatDuration(secondsLeft)}`
				nightMorningFrame:WaitForChild("Morning").Visible = true
				nightMorningFrame:WaitForChild("Night").Visible = false
				UpdateBarrierTime(secondsLeft)
			else
				local nextResetAt = resetState:GetAttribute("NextResetAt") or now
				label.Text = ` in {TimeFormat.FormatDuration(math.ceil(nextResetAt - now))}`
				nightMorningFrame:WaitForChild("Morning").Visible = false
				nightMorningFrame:WaitForChild("Night").Visible = true
			end

			task.wait(REFRESH_INTERVAL)
		end
	end)
end

return NestResetCountdownController
