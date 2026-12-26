require(script.Data.WaitForDataController)

-- Progress for the loading screen (src/first).
local BootReport = require(script.Preload.BootReport)

local Controllers = {}

local inittedControllers = 0

local controllersToInit = {}

for _, descendant in script:GetDescendants() do
	table.insert(controllersToInit,descendant)
end

for _, descendant in game.ReplicatedStorage.Shared.Modules:GetDescendants() do
	table.insert(controllersToInit,descendant)
end

-- The ModuleScripts among them, so the progress lines below count against what
-- is actually being loaded (this used to be every descendant of the client
-- folder, which both overcounted folders and ignored Shared.Modules).
local allControllers = 0
for _, controller in controllersToInit do
	if controller:IsA("ModuleScript") then
		allControllers += 1
	end
end

-- Init all Controllers - in order (no task.spawn) so every controller is
-- registered in `Controllers` before the Start loop below runs. A module that
-- doesn't return a table is skipped rather than returned on: aborting here used
-- to take every remaining Init *and* the whole Start loop with it (same as
-- init.server.luau).
for _, controller in controllersToInit do
	if not controller:IsA("ModuleScript") then continue end
	BootReport.Breathe()

	local returnval = require(controller)
	if typeof(returnval) ~= "table" then continue end

	Controllers[controller.Name] = returnval
	if returnval["Init"] and typeof(returnval["Init"]) == "function" then
		-- pcall'd like Start below, for the same reason: one controller failing
		-- to Init shouldn't stop all the rest from starting. The Studio error is
		-- raised from its own thread so the stack trace still shows up in red
		-- without unwinding this loop.
		local success, errormsg = pcall(returnval.Init, Controllers)
		if not success then
			local message = "Error initting controller : " .. controller.Name .. " - " .. tostring(errormsg)
			if game:GetService("RunService"):IsStudio() then
				task.spawn(error, message)
			else
				warn(message)
			end
		end
	end

	inittedControllers += 1
	BootReport.Initted(inittedControllers, allControllers)
	print("Init'd controller: "..controller.Name)
	print(tostring(inittedControllers) .. " / "..tostring(allControllers).." Controllers Init'd")

end

print("All Controllers Init'd ✅")

local startedControllers = 0

-- Counted against the controllers that actually have a Start, not every module,
-- so a Start that never returns (one stuck on a WaitForChild) shows up as a
-- count that stops short of the total.
local allStartableControllers = 0
for _, controller in Controllers do
	if controller["Start"] and typeof(controller["Start"]) == "function" then
		allStartableControllers += 1
	end
end

-- Settled = its Start returned or errored. The loading screen waits for all of
-- them, with a timeout of its own for a Start that never returns.
local settledControllers = 0
BootReport.Settled(settledControllers, allStartableControllers)

for controllerName , controller in Controllers do
	if controller["Start"] and typeof(controller["Start"]) == "function" then
		task.spawn(function()
			local success , errormsg = pcall(function()
				controller.Start(Controllers)
				startedControllers += 1
				print(tostring(startedControllers) .. " / "..tostring(allStartableControllers).." Controllers Started")
			end)
			settledControllers += 1
			BootReport.Settled(settledControllers, allStartableControllers)
			if not success then

				if game:GetService("RunService"):IsStudio() then
					error("Error starting controller : " .. controllerName .. " - " .. errormsg)
				else
					warn("Error starting controller : " .. controllerName .. " - " .. errormsg)
				end

			end
		end)
	end
end

print("All Controllers Init'd and Started ✅")

return Controllers
