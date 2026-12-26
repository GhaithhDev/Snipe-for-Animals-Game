--!strict
--[[
	AssetPreloader

	Finds the pictures, sounds, meshes and effects under a set of instances and
	downloads them, several batches at a time, reporting how many are in.

	Each asset id is fetched once per session, so the count behind the loading
	bar is the real number of assets.
]]

--//Services
local ContentProvider = game:GetService("ContentProvider")

--//Configs
local IntroConfig = require(script.Parent:WaitForChild("IntroConfig") :: ModuleScript) :: any

-- Which properties hold an asset id, by class.
local CONTENT_PROPERTIES: { [string]: { string } } = {
	ImageLabel = { "Image" },
	ImageButton = { "Image" },
	Sound = { "SoundId" },
	MeshPart = { "MeshId", "TextureID" },
	SpecialMesh = { "MeshId", "TextureId" },
	Decal = { "Texture" },
	Texture = { "Texture" },
	ParticleEmitter = { "Texture" },
	Beam = { "Texture" },
	Trail = { "Texture" },
	Animation = { "AnimationId" },
}

local AssetPreloader = {}

local fetched: { [string]: true } = {}

-- Whether the instance holds an asset nobody has fetched yet; marks it fetched.
local function ClaimAsset(instance: Instance): boolean
	local claimed = false
	for _, property in CONTENT_PROPERTIES[instance.ClassName] or {} do
		local content = (instance :: any)[property]
		-- Player and item thumbnails are made on request and change; skip them.
		if content ~= "" and not fetched[content] and not string.find(content, "^rbxthumb") then
			fetched[content] = true
			claimed = true
		end
	end
	return claimed
end

-- Every instance under `roots` with an asset still to download. Yields, a
-- slice of the search per frame, so the screen keeps moving.
function AssetPreloader.Collect(roots: { Instance }): { Instance }
	local assets = {}
	local sliceStart = os.clock()
	for _, root in roots do
		for _, instance in root:GetDescendants() do
			if ClaimAsset(instance) then
				table.insert(assets, instance)
			end
			if os.clock() - sliceStart >= IntroConfig.PRELOAD.ScanBudget then
				task.wait()
				sliceStart = os.clock()
			end
		end
	end
	return assets
end

-- Downloads the assets and yields until all are in, calling onProgress (0 to
-- 1) as each batch lands. A broken asset only fails itself.
function AssetPreloader.Fetch(assets: { Instance }, onProgress: (fraction: number) -> ())
	local total = #assets
	local nextIndex = 1
	local loaded = 0

	local function Work()
		while nextIndex <= total do
			local first = nextIndex
			local last = math.min(first + IntroConfig.PRELOAD.BatchSize - 1, total)
			nextIndex = last + 1
			pcall(ContentProvider.PreloadAsync, ContentProvider, table.move(assets, first, last, 1, {}))
			loaded += last - first + 1
			onProgress(loaded / total)
		end
	end

	for _ = 1, IntroConfig.PRELOAD.Workers do
		task.spawn(Work)
	end
	while loaded < total do
		task.wait()
	end
end

return AssetPreloader
