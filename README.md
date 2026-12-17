# SmallandCreativeMode

Creative mode for **Smalland: Survive the Wilds**, as a [UE4SS](https://github.com/UE4SS-RE/RE-UE4SS) Lua mod (built for UE4SS v4.0.0; the game runs on Unreal Engine 4.27).

## Features
- **F5:** noclip flight + invincibility (Space up, Left Ctrl down, hold Left Shift for 8x speed in every direction, including up and down). Keeps health, stamina, mana, food and water full.
- **F8:** creative building (on by default). Every recipe and building part is unlocked, the builder's hammer and crafting need no materials, and crafting is near-instant.
- **Ctrl+F5:** stamina fix. Clears sprint/glide stamina effects that can get stuck while flying (this also runs automatically during and after noclip).
- **Debug mode:** set `Debug = true` at the top of `Scripts/main.lua` for extra log lines and a **Ctrl+F8** status report in `UE4SS.log` (stamina, regen rate, active effects, fly speed).

## Install
Copy the `SmallandCreative` folder into `SMALLAND\Binaries\Win64\ue4ss\Mods\`. It ships with `enabled.txt`, so it loads by itself.

## How it works
Built from the game's own data (FModel exports + reflected names in the executable):
- Invincibility holds `DamageTakenMultiplier` / `FallDamageMultiplier` on `SLAttributeSet` at 0 (what the game's `GE_Immortality` does) and tops up Health/Energy/Mana and Food/Water.
- Unlocks use the built-in `SLNarrativeComponent:SetCheat_AllProgressionRequirementsMet`; free materials use `SLCharacterInventory:SetCheat_AlwaysContainsItemCount`.
- As a fallback, loaded `SLCraftingRecipe` and `SLBuildingPartData` assets get their item quantities set to 0 and their progression requirements cleared, in memory only.

## Saves
The cheat switches and asset edits are never written to your save. But items you craft or pick up and building parts you place while creative is on are recorded in your progression list as usual, which can unlock things permanently. Use a separate character or world for creative building if you want to keep survival progress clean.

Single player or as host only.

## License
MIT. See [LICENSE](LICENSE).
