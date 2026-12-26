# Scripting rules

How we write code in this game. Simplicity and satisfying juice come first.
If a rule gets in the way of doing something well, raise it instead of quietly
working around it.

## 1. Where things live

Rojo syncs scripts from `src/` into Studio. UI, models and effects are built in
Studio and live only in the place file.

| On disk | In Studio | What goes there |
|---|---|---|
| `src/server` | `ServerScriptService.Server` | Services: rolls, rewards, saving, validation |
| `src/client` | `StarterPlayerScripts.Client` | Controllers: UI, camera, effects, input |
| `src/shared/Configs` | `ReplicatedStorage.Shared.Configs` | Every tunable value |
| `src/shared/Packages` | `ReplicatedStorage.Shared.Packages` | Reusable helpers |
| `src/shared/Modules` | `ReplicatedStorage.Shared.Modules` | Game logic both sides use |
| `src/first` | `ReplicatedFirst.Intro` | The loading screen (its GUI is `ReplicatedFirst.IntroScreen`). `IntroConfig` is mapped here too, because this runs before `Shared` arrives |
| not on disk | `ReplicatedStorage.Shared.Assets`, `StarterGui`, `Workspace` | Models, UI, effects, map |

**Edit scripts on disk, never in Studio.** Rojo overwrites script edits made in
Studio, and deletes any script that exists only in Studio under
`ServerScriptService.Server` or `StarterPlayerScripts.Client`.

**Save the place** after changing UI, models or anything else in Studio. Git
does not contain those changes.

## 2. How modules start

`init.server.luau` and `init.client.luau` require every module, call each
`Init`, then each `Start`. You don't register a new module anywhere.

- Modules are required and `Init` runs one at a time, so **never yield at module
  scope or inside `Init`** on the client. One wait there holds up the whole client.
- `Start` runs in its own thread, so waiting there is fine.
- Module names must be unique within the client and within the server. Two with
  the same name overwrite each other in the startup table.

## 3. Before writing something new

Search `src/shared/Packages` and the rest of `src` first. Common ones:

| Need | Use |
|---|---|
| Remotes | `Net` + `Configs/RemoteConfig` |
| Cleaning up connections and instances | `Trove` |
| Reaching PlayerGui | `UI/UIRef` |
| Tweens and easing | `TweenUtils` |
| UI scale, fades, bursts | `GuiScaleUtils`, `GuiFadeUtils`, `GuiBurst` |
| Coloured or escaped rich text | `RichText` |
| Showing numbers and time | `NumberFormat`, `TimeFormat` |
| Rarity colours | `RarityGradient` |
| Particle bursts | `VFXUtils` |
| Model bounds, squash and stretch | `ModelUtils`, `ModelSquash` |
| Cutscene camera, freezing the player | `ScriptedCamera`, `MovementLock` |
| Camera shake, vibration | `CameraShakeController`, `HapticUtils` |
| Popups | `UI/PopupController` |

If a helper you need is a local function in another module, move it to
`Shared/Packages` and use it from both places. Don't copy it.

## 4. Structure

- **Build for the next case.** The next gun, area, animal or effect should plug
  in through config. If each new one needs its own special handling, build the
  shared system instead.
- **Small modules, one job each.** If a module is doing several jobs, split it.
- **Long sequences are a folder, not one long file.** Cutscenes, reveals and
  minigames get:
  - one controller that only runs the phases in order and cleans up at the end
  - one module per phase
  - one module per shared piece (camera, screen, effects)
  - a small state module that says whether this run is still the current one

  Copy `src/client/Guns/WeaponReveal`: `WeaponRevealController` runs
  `RevealCharge`, `RevealBoom`, `RevealShowcase` and `RevealFinale`, and
  `RevealState` holds the session. `src/client/Hunt` is a bigger example.
- A function should read as a short list of calls to well-named helpers.
- **No shortcuts, placeholders or hacks passed off as finished.** If doing it
  properly is bigger than the task, say so.

## 5. Configs

Timings, sizes, sounds, shakes, colours, prices, chances and text go in
`src/shared/Configs`, not in a controller or service.

Give every value a comment saying what it does and in what unit:

```lua
-- Seconds the egg takes to pop up out of the poof and land.
HuntConfig.EGG_POP_TIME = 0.45
```

## 6. Code style

- **Typed Luau.** Type every function signature. Start new files with `--!strict`.
- **Header comment on every module**: what the player sees or what the module
  does, and which GUI or Studio paths it reads.
- **Comments explain why**, not what the line does.
- **Requires go at the top**, in this order. Leave out groups you don't need:

```lua
--!strict
--[[
	EggCounterController

	The egg count at the top of the screen. It pops each time the player wins
	an egg.

	Reads from StarterGui.HUD:
	  EggCounter.Amount   TextLabel
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local HuntConfig = require(ReplicatedStorage.Shared.Configs.HuntConfig)

--//Packages
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)

--//Controllers
local PlayerDataClient = require(script.Parent.Parent.Data.PlayerDataClient)

--//Modules
local UIRef = require(script.Parent.UIRef)

local EggCounterController = {}
```

## 7. Server and client

**The server decides, the client presents.** The server works out rolls,
rewards, prices and distances. The client only plays the result.

**Never trust a remote's arguments.** Check each of these on the server:

- type, including `NaN` and oversized strings
- range: is the value allowed?
- ownership: is it theirs?
- distance: are they standing where they need to be?
- rate: how often can they call it?

```lua
local function OnSell(player: Player, animalId: unknown)
	if typeof(animalId) ~= "string" or #animalId > 64 then
		return
	end
	-- then ownership, distance and rate, before anything is paid out
end
```

Declare every remote in `RemoteConfig`, with a comment giving its direction and
arguments.

## 8. Yields and cleanup

- **Recheck state after every yield.** After a `task.wait`, a tween, a
  `WaitForChild` or a remote call, the player may have died or left, or the
  sequence may have ended. Check, then stop cleanly.

```lua
task.wait(HuntConfig.EGG_POP_TIME)
if not HuntState.Is("Playing") then
	return
end
```

- **Everything a sequence creates is destroyed with it.** Use `Trove` or the
  sequence's own `Track` (see `HuntState`).
- **Disconnect every connection you make per use**, and clear per-player tables
  when the player leaves.
- **Put back what you change**: camera, movement, HUD, blur, mouse. That
  includes when the player dies or something errors.
- **Don't scan `GetDescendants` every frame.** Look things up once and keep them.

## 9. UI, models and streaming

- **Build UI, models and effects in Studio, and clone them.** This includes
  small pieces made while playing: cards, list rows, popups, dice, floating
  numbers, particles. Don't build them with `Instance.new`.
  - Put the template in `Shared.Assets`, or hidden inside its ScreenGui with a
    name ending in `Template`.
  - The look (colours, fonts, strokes, gradients, textures) stays on the
    template. The script fills in text, icon, size and position.
  - Colours that depend on data, such as rarity, and all timings go in a config.
  - List the template's path in the module's header comment.
  - Save the place and tell the team. The script breaks for anyone whose place
    doesn't have the template.

  Examples to copy:

  | Piece | Script | Template |
  |---|---|---|
  | Floating number | `Training/TrainingGainPopup` | `Shared.Assets.BillBoards.TrainingGainGui` |
  | Reward cards | `UI/ClaimShowcaseController` | `Shared.Assets.ClaimShowcase` |
  | Dice | `DiceArt` | `Shared.Assets.Dice` |
  | On-screen sequence | `Hunt/HuntDice` | `StarterGui.HuntGui.LuckSequence` |
  | Cutscene effects | `Guns/WeaponReveal/RevealParts` | `Shared.Assets.WeaponReveal` |

- **Reach UI through `UIRef.Await` or `UIRef.OnReady`**, not `WaitForChild`
  chains. PlayerGui arrives in pieces.
- **StreamingEnabled is on.** The client may not have distant parts. Send it the
  data it needs, or call `RequestStreamAroundAsync` first.
- Check UI at phone size, and make sure touch and gamepad work.

## 10. Before you say it's done

1. Compare a changed script in Studio with the file on disk. Rojo sometimes
   stops syncing partway through.
2. Playtest it, including dying or leaving partway through.
3. Check the output for new errors and warnings.
4. Remove debug prints and test values.
5. Say what you tested and what you didn't.
6. If you changed anything in Studio, save the place and tell the team.

## Known exceptions

Some existing code breaks these rules, so don't copy it as a pattern:

- `HuntStance`, `TrainingPose` and `HuntShotFX` keep tuned numbers in the module
  instead of a config.
- `HuntShotFX`, `HuntRevealHype`, `FuseRevealController`, `ConfettiController`
  and some of `UIEffects` build effects or UI in code.
- `AnimalsService`, `PopupController` and `TutorialController` are over 500 lines
  each and do several jobs. Split them when you next make a big change there.
- `Packages/Satchel` is a third-party backpack. Its own parts (VR buttons,
  gamepad hints) are built in code; our slots and cards are cloned from
  `StarterGui.BackpackGui`.
