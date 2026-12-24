--!strict
--[[
	RevealCharge

	Phase 1 of the gun reveal. The weapon appears as a dark silhouette, energy
	is sucked into it, and it spins faster and faster to a quickening, rising
	beat while the camera creeps in and shakes harder; then it freezes for a
	beat, so the boom that follows lands harder.

	Reads Shared.Assets.WeaponReveal.ChargeShell: a see-through ball with a
	ParticleEmitter "Streaks" flying inward.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local REVEAL = require(ReplicatedStorage.Shared.Configs.GunRevealConfig)

--//Modules
local RevealCore = require(script.Parent.RevealCore)
local RevealDisplay = require(script.Parent.RevealDisplay)
local RevealEffects = require(script.Parent.RevealEffects)
local RevealParts = require(script.Parent.RevealParts)
local RevealState = require(script.Parent.RevealState)
local RevealTint = require(script.Parent.RevealTint)

local RevealCharge = {}

local function between(from: number, to: number, alpha: number): number
	return from + (to - from) * alpha
end

-- Energy pulled in from all round `centre`.
local function startStreaks(parent: Instance, centre: Vector3): BasePart
	local shell = RevealParts.Place("ChargeShell", parent, centre)
	shell.Size = Vector3.one * REVEAL.CHARGE_RADIUS * 2
	local streaks = shell.Streaks
	streaks.Color = ColorSequence.new(REVEAL.CHARGE_COLOR)
	streaks.Rate = REVEAL.CHARGE_PARTICLE_RATE
	-- Fast enough to reach the weapon as they die.
	streaks.Speed = NumberRange.new(REVEAL.CHARGE_RADIUS / streaks.Lifetime.Max)
	streaks.Enabled = true
	return shell
end

local function stopStreaks(shell: any)
	shell.Streaks.Enabled = false
	task.delay(shell.Streaks.Lifetime.Max, function()
		shell:Destroy()
	end)
end

local function showSilhouette(reveal: RevealState.Reveal)
	local display = reveal.Display
	if display then
		RevealDisplay.Place(display, reveal.WeaponPosition, 0)
		display.Model.Parent = reveal.Folder
		RevealTint.SetGlow(display.Model, REVEAL.SILHOUETTE_COLOR, 0)
	end
end

-- Returns false if the session ended.
function RevealCharge.Play(reveal: RevealState.Reveal, core: RevealCore.Core): boolean
	local display = reveal.Display
	showSilhouette(reveal)
	local shell = startStreaks(reveal.Folder, reveal.WeaponPosition)
	RevealEffects.Push(REVEAL.CHARGE_PUSH, REVEAL.CHARGE_TIME, REVEAL.PEAK_HOLD, REVEAL.CAMERA_OUT_TIME)

	local elapsed, nextBeat = 0, 0
	local charged = RevealState.Animate(reveal.Session, REVEAL.CHARGE_TIME, function(alpha, dt)
		elapsed += dt
		if display then
			display.Spin += math.rad(between(REVEAL.CHARGE_SPIN_START, REVEAL.CHARGE_SPIN_END, alpha * alpha)) * dt
		end
		local grown = RevealState.Eased(math.min(1, alpha / REVEAL.CHARGE_GROW_SHARE), Enum.EasingStyle.Back)
		RevealDisplay.Place(display, reveal.WeaponPosition, grown)
		RevealCore.Charge(core, alpha, elapsed)
		if elapsed >= nextBeat then
			nextBeat = elapsed + between(REVEAL.BEAT_START, REVEAL.BEAT_END, alpha)
			RevealEffects.PlaySound(REVEAL.BEAT_SOUND, 1 + REVEAL.BEAT_PITCH_RISE * alpha)
			RevealEffects.Shake(REVEAL.CHARGE_SHAKE * (REVEAL.CHARGE_SHAKE_START + alpha))
		end
	end)
	if not charged then
		return false
	end
	stopStreaks(shell)
	return RevealState.Animate(reveal.Session, REVEAL.PEAK_HOLD, function()
		RevealDisplay.Place(display, reveal.WeaponPosition, 1)
	end)
end

return RevealCharge
