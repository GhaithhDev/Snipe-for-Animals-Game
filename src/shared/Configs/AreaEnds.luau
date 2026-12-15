--[[
	AreaEnds

	Where each area ends along the shooting line, read off the map: one part per
	area in Workspace.Functional.AreaEndAt, named after it and sitting on its
	far edge. A marker's distance is its position projected onto the shooting
	line, less AreasConfig.LINE_START_OFFSET, so 0 is still where GreenFields
	begins. Move a marker and that area's end (and the next one's start) moves
	with it - nothing in a config needs changing.

	The client can't measure them itself: the place streams, and the far
	markers are thousands of studs from spawn. So the server measures them
	when AreasConfig first loads (before any player joins) and publishes the
	list as an attribute on this ModuleScript, which reaches the client with
	ReplicatedStorage, before its scripts run.

	The server has the whole map from the start, so it looks once and never
	waits: this runs while AreasConfig is being required, and a wait there
	would stall every script behind it. While the map is unfinished (no
	shooting line, a marker missing or out of order) it warns, naming what's
	missing, and places those ends FallbackLength apart instead, so the game
	still runs.
]]

--//Services
local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local AreaEnds = {}

export type Line = {
	AreaOrder: { string },
	StartOffset: number, -- studs from the line part's centre to distance 0
	LineName: string, -- the shooting line part, under Workspace.Functional
	MarkersName: string, -- folder under Workspace.Functional
	FallbackLength: number, -- studs per area used where the map can't be measured
}

local ATTRIBUTE = "AreaEnds"

-- The client warns once if the server's list still hasn't arrived after this
-- many seconds (it should already be there).
local CLIENT_WARN_AFTER = 5

-- The line part's facing, flattened: the direction the line runs (down the valley).
function AreaEnds.LineDirection(linePart: BasePart): Vector3
	local look = linePart.CFrame.LookVector * Vector3.new(1, 0, 1)
	return if look.Magnitude > 0.01 then look.Unit else Vector3.new(0, 0, -1)
end

local function MarkerDistance(marker: BasePart, linePart: BasePart, line: Line): number
	return (marker.Position - linePart.Position):Dot(AreaEnds.LineDirection(linePart)) - line.StartOffset
end

-- Server: each area's end in AreaOrder, from its marker. Where the map can't
-- say (see the header), that end is FallbackLength past the one before, and
-- one warning lists every problem.
local function Measure(line: Line): { number }
	local functional = Workspace:FindFirstChild("Functional")
	local found = functional and functional:FindFirstChild(line.LineName)
	local linePart = if found and found:IsA("BasePart") then found else nil
	local markers = functional and functional:FindFirstChild(line.MarkersName)

	local problems = {}
	if not linePart then
		table.insert(problems, `no Workspace.Functional.{line.LineName} part`)
	end
	if not markers then
		table.insert(problems, `no Workspace.Functional.{line.MarkersName} folder`)
	end

	local ends = {}
	for index, area in line.AreaOrder do
		local previous = ends[index - 1] or 0
		local marker = markers and markers:FindFirstChild(area)
		local distance: number? = nil
		if linePart and marker and marker:IsA("BasePart") then
			distance = MarkerDistance(marker, linePart, line)
		elseif linePart and markers then
			table.insert(problems, `no {line.MarkersName}.{area} part`)
		end
		if distance and distance <= previous then
			table.insert(problems, `{line.MarkersName}.{area} isn't past the end of the area before it`)
			distance = nil
		end
		ends[index] = distance or previous + line.FallbackLength
	end

	if #problems > 0 then
		warn(`[AreaEnds] the map isn't finished ({table.concat(problems, "; ")}); those areas use {line.FallbackLength}-stud placeholder lengths`)
	end
	return ends
end

-- Client: the list the server published, waiting for it if it hasn't
-- replicated yet.
local function AwaitPublished(): { number }
	local startedAt = os.clock()
	local warned = false
	while script:GetAttribute(ATTRIBUTE) == nil do
		if not warned and os.clock() - startedAt > CLIENT_WARN_AFTER then
			warned = true
			warn(`[AreaEnds] still waiting for the server's area ends ({script:GetFullName()}.{ATTRIBUTE})`)
		end
		task.wait()
	end
	return HttpService:JSONDecode(script:GetAttribute(ATTRIBUTE))
end

-- Each area's end, studs along the line, in line.AreaOrder. Only a running
-- client waits for the server's list; the server and Studio's Edit mode (the
-- command bar, plugins - where IsServer is false) have the whole map and
-- measure it.
function AreaEnds.Load(line: Line): { number }
	local running = RunService:IsRunning()
	if running and RunService:IsClient() then
		return AwaitPublished()
	end
	local ends = Measure(line)
	-- Only while running: published from Edit, the list would be saved into
	-- the place file.
	if running then
		script:SetAttribute(ATTRIBUTE, HttpService:JSONEncode(ends))
	end
	return ends
end

return AreaEnds
