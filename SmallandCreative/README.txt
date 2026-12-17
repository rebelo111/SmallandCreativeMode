SMALLAND CREATIVE MODE v1.0 (UE4SS Lua mod)

KEYS
  F5        Noclip flight + invincibility (toggle)
              Space = up, Left Ctrl = down, hold Left Shift = 8x speed (up/down too)
              Also keeps health, stamina, mana, food and water full
  F8        Creative building on/off (ON by default):
              every recipe and building part unlocked, no materials needed
              for the builder's hammer or crafting, near-instant crafting
  Ctrl+F5   Stamina fix: clears stamina effects left stuck by sprinting or
            gliding (also runs automatically during and after noclip)

REQUIRES
  UE4SS (RE-UE4SS) v4.0.0 or newer

INSTALL
  Put this SmallandCreative folder in
  SMALLAND\Binaries\Win64\ue4ss\Mods\  (it has an enabled.txt, so it loads by itself)

NOTES
  - Single player or as host only.
  - Unlocks are not saved: restart the game to lock things again.
    Turning F8 off restores normal material costs straight away.
  - Items you craft or pick up and parts you place while creative is on
    still count toward normal progression, and that progress is saved.
    Use a separate world/character if you want to keep survival clean.
  - Keys and fly speed can be changed at the top of Scripts\main.lua.
  - Troubleshooting: set Debug = true at the top of Scripts\main.lua for
    extra log lines and a Ctrl+F8 status report in ue4ss\UE4SS.log.
