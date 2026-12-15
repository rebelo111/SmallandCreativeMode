SMALLAND CREATIVE MODE v2 (UE4SS Lua mod)

KEYS
  F5        Noclip flight + invincibility (toggle)
              Space = up, Left Ctrl = down, hold Left Shift = 8x speed (up/down too)
              Also keeps health, stamina, mana, food and water full
  F8        Creative building on/off (ON by default):
              every recipe and building part unlocked, no materials needed
              for the builder's hammer or crafting, near-instant crafting
  Ctrl+F5   Stamina fix: clears stamina effects left stuck by sprinting or
            gliding (also runs automatically during and after noclip)
  Ctrl+F8   Writes a status report to ue4ss\UE4SS.log

INSTALL
  Put this SmallandCreative folder in
  SMALLAND\Binaries\Win64\ue4ss\Mods\  (it has an enabled.txt, so it loads by itself)

NOTES
  - Single player or as host only.
  - Unlocks are not saved: restart the game to lock things again.
    Turning F8 off restores normal material costs straight away.
  - The F5/F8 keys don't clash with your other mods
    (NameDumper uses F6/F7, FloatSwim uses F9).
  - If something doesn't work, press Ctrl+F8 and check UE4SS.log for
    lines starting with [SmallandCreative].
