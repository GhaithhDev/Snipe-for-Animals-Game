# Hunt loop: Studio status

Everything the hunt code reads is now built in the place (2026-12-04). This
page lists where each piece came from and what's still a placeholder. The
place must be **saved** for any of it to stick.

## World (`Workspace.Functional`)

| Path | Status |
|---|---|
| `ShootingLine` | Built. Its LookVector points down the valley. |
| `AreaFloors.<Area>` | Renamed from `SpawnEggFloors`. |
| `Map.Areas.<Area>.AnimalEntrances.West<n>` / `East<n>` (under `Workspace`, not `Functional`) | Built. One gate pair per lane, each with its ground spot in an `Exit` attribute. Wild animals cross between them (`HuntConfig.CROSSING`). |
| `AreaEndAt` | Already there. |
| `OpenFrames.GunShop` | Built at the gun stall. |
| `BaseItemsSpawnCFrames.<n>.TrainingCFrame`, `UpgradeTrainingSignCFrame` | Renamed from the treadmill markers. |
| Old egg folders (`EggsAreas`, `EggGuardsSpawnPositions`, `Spawns.Eggs`, `Map.Areas.EggGuards`) | Removed (empty or invisible, nothing reads them). |

## Assets (`ReplicatedStorage.Shared.Assets`)

| Path | Status |
|---|---|
| `MutationModels.<Animals/Eggs>.<Gold/Diamond/Rainbow>` | Built. A recoloured copy of every animal and egg, each with a `Mutation` attribute; Rainbow ones are tagged and have `RainbowValue` on the parts that cycle. |
| `Tutorial.GuideArrow` | Built (from Throw Food). `TutorialBeam` is no longer used. |
| `Hunt.Bullet`, `Hunt.MaxRangeWall`, `Hunt.HoverTag` | Built. |
| `Guns.<gun>` | The fifteen guns in `GunsConfig.Guns`, Firefly to Event Horizon. They replaced the ten Kill Zombies weapons; `GunsConfig.LegacyNames` maps the old names for existing saves. |
| `BaseModels.TrainingDummies.1` … `7` | New dummy models built in Studio (wood, bronze, silver, gold, emerald, diamond, cosmic). Replaces `Treadmills`. |
| `BaseModels.UpgradeTrainingSign` | Renamed from `UpgradeTreadmillSign` (its gui is `UpgradeTrainingGui`). |
| `VFX.FoodImpact`, `VFX.AnimalReveal`, `VFX.RevealGlow` | From Throw Food, as they are. |
| `VFX.BulletTrail` | Throw Food's `FoodTrail`, recoloured warm and shortened. |
| `VFX.AnimalHit` | Throw Food's `AxeHit`, sparks tinted per hit. |
| `VFX.MuzzleFlash` | Cut down from `AxeHit`: a small warm flash and a few sparks. |
| `VFX.EggPulse` | Ring, stars and glints that burst round the egg at each new size tier, tinted to the tier. |
| `BillBoards.RangeIncreaseGui` | Renamed from `SpeedIncreaseGui` (label `RangeIncreaseAmount`). |

## UI (`StarterGui`)

- **`HuntGui`**: Throw Food's `ThrowGui`, restructured. The timing bar and
  attract screens are gone; `Aim` (hint, Too Far label wide enough for the
  inventory-full and missed messages, Leave, W/S zoom gauge), `Luck` with its
  dice row, `Egg` and the `Reveal` card's Rarity and Size labels are new.
- **`Tutorial`**: the tutorial banner, in its own ScreenGui (was
  `Main.Frames.Tutorial`).
- **`Main.Frames.OfflineEarnings.BoostButton`**: the x5 claim. Every reward card in
  `DailyRewards` and `PlaytimeRewards` has a `ClaimedOverlay`.
- **`BlackBars`**, **`CircleTransition`**: from Throw Food.
- **`Main.Frames.GunShop`**: Kill Zombies' `WeaponShop`, cards renamed to
  `GunCard` with a dice row. Opens from the HUD's **Guns** tile (the old Eggs
  tile).
- **`Main.Frames.TrainingLeave`**: a red Leave button, bottom right.
- **Renamed to Range**: `HUD.Stats.Range`, `HUD.X2Range`, `Main.Frames.X2Training`,
  the Shop's Range sections and 2x Range pass tile, the Animal Index's
  `RangeFrame`, and the admin rows (AddRange, SetRange, UpgradeTraining,
  RangeBoost, GrantGun with `Picker = "Guns"`).
- **Removed** (their code is gone): `GrowingEggs`, `DropEgg`, the Sell panel's
  Eggs tab, `HUD.PurchaseSpeedPopup`, `HUD.Monetization`, `Main.DangerCorners`,
  and the admin rows InstantNight, GrowAllEggs and FreezeGuards.

## Sounds (`SoundService.SFX`)

All the names the configs ask for exist. `GunShot` is Kill Zombies'
`RifleShot1`; `DrumRoll`, `HopBoing`, `wind_loop`, `Pop_Up_Sound`, `UI_click`
and `WoodUILand` come from Throw Food. `RangeBoost` is the old `SpeedBoost`. Several are placeholders from the throw
loop; swap in real ones when you have them.

## Still to do (needs you)

- **Icons.** The HUD Range stat still shows the lightning (speed) icon, and the
  Guns tile uses Kill Zombies' weapons icon.
- **Animations.** The gun hold and shoot animations use Kill Zombies' ids. Check
  they play in this game; if it belongs to a group, re-upload them to that group.
- **Creator Dashboard.** Rename the old Speed passes and products to Range.
  `MonetizationConfig` lists which ones.
- **Data.** Old egg and food data is left alone, not migrated. The Studio store
  key is bumped (`Studio_Store_45`); bump `Test_Store_3` too before the live
  test place gets the new loop.
