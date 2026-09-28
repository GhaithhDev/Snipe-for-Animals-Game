--[[
	PurchaseLoadingController

	The dim + spinner that covers the gap between a Robux button being pressed
	and Roblox's own purchase prompt appearing. The server fires
	ShowPurchaseLoading alongside MarketplaceService:PromptProductPurchase, and
	the overlay comes down on PromptProductPurchaseFinished.

	That signal is not a guarantee, which is what the defences below are for -
	the overlay is a full-screen Active frame, so an overlay that never hides
	leaves the player staring at a dimmed screen that swallows world clicks for
	the rest of the session. Every known way the pairing can break:

	- The prompt never opens at all, so nothing ever "finishes" - a second
	  prompt requested while one is already open is dropped by the engine, and
	  a product Roblox won't serve (unpublished, off-sale, purchases blocked on
	  the account) closes the flow without the client-side signal.
	- Finished arrives for a *different* ProductId than the one on screen,
	  because two buy buttons were hit inside the prompt's load time.
	- Finished arrives *before* ShowPurchaseLoading does. The prompt call and
	  the remote leave the server together but travel separately, so a prompt
	  that fails instantly can close before the remote lands, and the Show then
	  raises an overlay with nothing left to take it down.
]]

local Players = game:GetService("Players")
local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local SoundService = game:GetService("SoundService")
local RunService = game:GetService("RunService")
local Debris = game:GetService("Debris")

local Net = require(ReplicatedStorage.Shared.Packages.Net)
local SoundController = require(script.Parent.Parent.Sound.SoundController)
local ConfettiController = require(script.Parent.Parent.Confetti.ConfettiController)
local UIRef = require(script.Parent.Parent.UI.UIRef)

local LocalPlayer = Players.LocalPlayer

local PurchaseLoadingController = {}

local BASE_DIM_TRANSPARENCY = 0.5
local PULSE_DIM_TRANSPARENCY = 0.6
local PULSE_PERIOD = 1 -- seconds per half-cycle; matches the spinner's rotation period

local ORBIT_PERIOD = 4 -- seconds per full revolution
local HUE_CYCLES_PER_SECOND = 0.15 -- speed of the RGB wave sweeping around the ring

local TRAIL_INTERVAL = 0.05 -- seconds between comet-trail ghost spawns
local TRAIL_FADE_TIME = 0.4

-- Longest the overlay may stay up without a PromptProductPurchaseFinished.
-- Comfortably past both a slow prompt load and a player reading the prompt
-- before deciding; if it does fire later the confetti still plays, so the only
-- cost of tripping this on a live prompt is losing the dim behind it.
local MAX_VISIBLE_TIME = 20

-- How long a Finished with no overlay up is remembered, so the Show it raced
-- can be recognised as already-finished and skipped. Only has to cover the
-- remote's flight time; short enough that deliberately re-buying the same
-- product still gets its overlay.
local UNMATCHED_FINISH_WINDOW = 2

-- Grace before a tap on the dim takes the overlay down by hand. Long enough
-- not to eat the click that opened the purchase, and it only matters at all if
-- something defeats every check above.
local DISMISSABLE_AFTER = 3

local overlay, spinner, orbitContainer, edgeGlow
local orbitParticles: { Frame } = {}
local edgeBars: { Frame } = {}
local spinTween: Tween?
local dimPulseTween: Tween?
local orbitTween: Tween?
local hueConnection: RBXScriptConnection?
local currentProductId: number?
local shownAt = 0

-- Bumped by every Show and every Hide, so work started by one Show can tell it
-- has been superseded - specifically the watchdog, and the first Show of the
-- session, which yields inside ensureLoaded while Main replicates.
local showGeneration = 0
local watchdogThread: thread?

-- ProductId -> os.clock() of a Finished that arrived with no overlay up.
local unmatchedFinishes: { [number]: number } = {}

local loaded = false
local loading = false

local function ensureLoaded()
	if loaded then return end

	-- Single-flight. ShowPurchaseLoading is connected before Start pre-warms
	-- this, so a purchase made in the seconds before Main replicates puts a
	-- second caller in here while the first is still waiting. Without the flag
	-- both would append to the particle lists and connect the dismiss handler.
	if loading then
		repeat task.wait() until loaded
		return
	end
	loading = true

	local mainGui = UIRef.Main()
	overlay = mainGui:WaitForChild("PurchaseLoadingOverlay")
	spinner = overlay:WaitForChild("Spinner")
	orbitContainer = overlay:WaitForChild("OrbitContainer")
	edgeGlow = overlay:WaitForChild("EdgeGlow")

	for _, child in orbitContainer:GetChildren() do
		if child:IsA("Frame") then
			table.insert(orbitParticles, child)
		end
	end

	for _, child in edgeGlow:GetChildren() do
		if child:IsA("Frame") then
			table.insert(edgeBars, child)
		end
	end

	overlay.InputBegan:Connect(function(input)
		if
			input.UserInputType ~= Enum.UserInputType.MouseButton1
			and input.UserInputType ~= Enum.UserInputType.Touch
		then
			return
		end
		if not overlay.Visible or os.clock() - shownAt < DISMISSABLE_AFTER then return end
		PurchaseLoadingController.Hide()
	end)

	loaded = true
end

local function cancelWatchdog()
	-- Status-checked rather than cancelled blind: the watchdog nils itself
	-- before hiding, but a Show racing that same frame can still hand us a
	-- thread that has already run, and task.cancel throws on a dead one.
	if watchdogThread and coroutine.status(watchdogThread) == "suspended" then
		task.cancel(watchdogThread)
	end
	watchdogThread = nil
end

local function startWatchdog(generation: number, productId: number)
	cancelWatchdog()
	watchdogThread = task.delay(MAX_VISIBLE_TIME, function()
		watchdogThread = nil
		if showGeneration ~= generation then return end
		warn(
			`PurchaseLoadingController: no PromptProductPurchaseFinished for ProductId {productId} after `
				.. `{MAX_VISIBLE_TIME}s - the prompt most likely never opened. Hiding the overlay rather than `
				.. `leaving the screen dimmed.`
		)
		PurchaseLoadingController.Hide()
	end)
end

local function forgetStaleFinishes()
	local now = os.clock()
	for productId, finishedAt in unmatchedFinishes do
		if now - finishedAt > UNMATCHED_FINISH_WINDOW then
			unmatchedFinishes[productId] = nil
		end
	end
end

function PurchaseLoadingController.Show(productId: number)
	local finishedAt = unmatchedFinishes[productId]
	unmatchedFinishes[productId] = nil
	if finishedAt and os.clock() - finishedAt <= UNMATCHED_FINISH_WINDOW then
		-- This product's prompt already opened and closed before the remote
		-- announcing it landed. Raising the overlay now would be raising it
		-- over nothing: the only signal that takes it down has been and gone.
		return
	end

	showGeneration += 1
	local generation = showGeneration

	ensureLoaded()
	if generation ~= showGeneration then
		-- A Hide (or a newer Show) ran while the first call of the session was
		-- still waiting on Main to replicate.
		return
	end

	currentProductId = productId
	shownAt = os.clock()
	startWatchdog(generation, productId)

	overlay.Visible = true
	overlay.BackgroundTransparency = BASE_DIM_TRANSPARENCY
	SoundController.PlayLocalSound(SoundService.SFX.Bell)

	spinner.Rotation = 0
	if spinTween then spinTween:Cancel() end
	spinTween = TweenService:Create(
		spinner,
		TweenInfo.new(1, Enum.EasingStyle.Linear, Enum.EasingDirection.In, -1, false),
		{ Rotation = 360 }
	)
	spinTween:Play()

	if dimPulseTween then dimPulseTween:Cancel() end
	local newDimPulseTween = TweenService:Create(
		overlay,
		TweenInfo.new(PULSE_PERIOD, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
		{ BackgroundTransparency = PULSE_DIM_TRANSPARENCY }
	)
	newDimPulseTween:Play()
	dimPulseTween = newDimPulseTween

	orbitContainer.Rotation = 0
	if orbitTween then orbitTween:Cancel() end
	local newOrbitTween = TweenService:Create(
		orbitContainer,
		TweenInfo.new(ORBIT_PERIOD, Enum.EasingStyle.Linear, Enum.EasingDirection.In, -1, false),
		{ Rotation = 360 }
	)
	newOrbitTween:Play()
	orbitTween = newOrbitTween

	if hueConnection then hueConnection:Disconnect() end
	local hueTime = 0
	local trailAccumulator = 0
	hueConnection = RunService.Heartbeat:Connect(function(deltaTime)
		hueTime += deltaTime * HUE_CYCLES_PER_SECOND

		for i, particle in orbitParticles do
			local hue = (hueTime + (i - 1) / #orbitParticles) % 1
			particle.BackgroundColor3 = Color3.fromHSV(hue, 1, 1)
		end

		local edgeColor = Color3.fromHSV(hueTime % 1, 1, 1)
		for _, bar in edgeBars do
			bar.BackgroundColor3 = edgeColor
		end

		trailAccumulator += deltaTime
		if trailAccumulator >= TRAIL_INTERVAL then
			trailAccumulator -= TRAIL_INTERVAL
			for _, particle in orbitParticles do
				local trail = particle:Clone()
				trail.Name = "Trail"
				local relativePosition = particle.AbsolutePosition - overlay.AbsolutePosition + particle.AbsoluteSize / 2
				trail.Position = UDim2.fromOffset(relativePosition.X, relativePosition.Y)
				trail.Parent = overlay

				TweenService:Create(trail, TweenInfo.new(TRAIL_FADE_TIME, Enum.EasingStyle.Linear), {
					BackgroundTransparency = 1,
					Size = UDim2.fromOffset(particle.AbsoluteSize.X * 0.5, particle.AbsoluteSize.Y * 0.5),
				}):Play()
				Debris:AddItem(trail, TRAIL_FADE_TIME)
			end
		end
	end)
end

function PurchaseLoadingController.Hide()
	-- Ahead of the `overlay` check, and unconditional: a Hide that lands while
	-- the session's first Show is still waiting on Main has no overlay to take
	-- down yet, and cancelling that pending Show is the whole point.
	showGeneration += 1
	cancelWatchdog()
	currentProductId = nil
	shownAt = 0

	if not overlay then return end
	overlay.Visible = false
	overlay.BackgroundTransparency = BASE_DIM_TRANSPARENCY
	if spinTween then
		spinTween:Cancel()
		spinTween = nil
	end
	if dimPulseTween then
		dimPulseTween:Cancel()
		dimPulseTween = nil
	end
	if orbitTween then
		orbitTween:Cancel()
		orbitTween = nil
	end
	if hueConnection then
		hueConnection:Disconnect()
		hueConnection = nil
	end
end

function PurchaseLoadingController.Start()
	-- Connected before anything that can yield or throw (ensureLoaded waits on
	-- Main; Net:Connect errors if the remote hasn't replicated inside 10s), so
	-- the path that takes the overlay *down* can never be the one that failed
	-- to register.
	MarketplaceService.PromptProductPurchaseFinished:Connect(function(userId, productId, isPurchased)
		if userId ~= LocalPlayer.UserId then return end

		if currentProductId == nil then
			forgetStaleFinishes()
			unmatchedFinishes[productId] = os.clock()
		end

		-- Deliberately not filtered against currentProductId. Roblox shows one
		-- purchase prompt at a time, so any Finished means no prompt is on
		-- screen and nothing is left to wait for. Filtering here used to strand
		-- the overlay whenever a second buy request overwrote currentProductId
		-- while the first prompt was still open - the engine drops that second
		-- prompt, so its Finished was never coming.
		PurchaseLoadingController.Hide()

		if isPurchased then
			ConfettiController.Play()
		end
	end)

	Net:Connect("ShowPurchaseLoading", function(productId)
		PurchaseLoadingController.Show(productId)
	end)

	ensureLoaded()
end

return PurchaseLoadingController
