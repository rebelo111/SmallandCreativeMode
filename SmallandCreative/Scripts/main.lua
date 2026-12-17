--[[
  SmallandCreative v1.0  (UE4SS Lua mod for Smalland: Survive the Wilds)

  Keys
    F5        Creative movement: noclip flight + invincible (toggle)
                Space = up, Left Ctrl = down, hold Left Shift = 8x speed (all directions)
    F8        Creative building: all recipes unlocked + build/craft without
              materials (toggle, ON by default)
    Ctrl+F5   Stamina fix: clears stuck sprint/glide stamina effects
    Ctrl+F8   Status report to UE4SS.log (only when Debug = true in Config)

  How it works (names read from the game's files: FModel exports + the exe):

  Invincible
    The game's own GE_Immortality effect sets two attributes on the player's
    SLAttributeSet (pawn.AttributeSet) to 0: DamageTakenMultiplier and
    FallDamageMultiplier. This mod holds those at 0 and also keeps
    Health/MaxHealth, Energy/MaxEnergy, Mana/MaxMana (AttributeSet) and
    Food/MaxFood, Water/MaxWater (pawn.SurvivalAttributeSet) full.

  Noclip
    Standard Unreal flying + actor collision off on the player character.

  Recipes / free building
    1. The game ships two cheat switches:
         SLNarrativeComponent:SetCheat_AllProgressionRequirementsMet
             (every progression requirement counts as met = everything unlocked)
         SLCharacterInventory:SetCheat_AlwaysContainsItemCount
             (inventory counts as always having the items = no materials needed)
       The mod turns both on and reads them back to check they took.
    2. Backup in case the cheats are stubbed out in this build: it edits the
       loaded data assets directly.
         SLCraftingRecipe   Requirements.Items[].Quantity -> 0,
                            ProgressionRequirements.ProgressionRequirements cleared
         SLBuildingPartData ConstructionCost.Items[].Quantity -> 0,
                            ProgressionRequirements.ProgressionRequirements cleared
       Nothing is written to your save; restart the game to undo the unlocks.
]]

local Config = {
    CreativeKey = Key.F5,
    BuildKey    = Key.F8,

    FlyUpKey   = "SpaceBar",
    FlyDownKey = "LeftControl",
    FastKey    = "LeftShift",
    FlySpeed       = 1500.0,
    FastMultiplier = 8.0,   -- applies to forward/sideways AND up/down speed

    CreativeBuildOnAtStart = true,
    UseGameCheats  = true,   -- step 1 above
    EditDataAssets = true,   -- step 2 above
    FastCrafting   = true,   -- recipe CraftingTime -> 0.1 s and FuelConsumption -> 0 while creative building is on

    TickMs = 20,

    -- Debug: extra log lines and the Ctrl+F8 status report. Off for normal play.
    Debug = false,
}

local TAG = "[SmallandCreative] "
local function log(msg) print(TAG .. tostring(msg) .. "\n") end
local function dlog(msg) if Config.Debug then log(msg) end end
local function valid(o) return o ~= nil and o.IsValid ~= nil and o:IsValid() end

local S = {
    creative = false,
    build = Config.CreativeBuildOnAtStart,
    pawn = nil, pc = nil, cm = nil, attrs = nil, surv = nil,
    savedFly = nil, savedBrake = nil, savedPreventBack = nil,
    savedMult = {},        -- attribute name -> original CurrentValue
    origCost = {},         -- object full name -> { quantities... }, plus recipe time/fuel
    cheatStatus = "not tried",
    dataStatus = "not run",
}

---------------------------------------------------------------------------
-- Player
---------------------------------------------------------------------------

local function refreshPlayer()
    local pc
    pcall(function() pc = FindFirstOf("PlayerController") end)
    if not valid(pc) then S.pawn = nil return false end
    local pawn
    pcall(function() pawn = pc.Pawn end)
    if not valid(pawn) then S.pawn = nil return false end
    if S.pawn ~= pawn then
        S.pawn, S.pc = pawn, pc
        S.cm, S.attrs, S.surv = nil, nil, nil
        pcall(function() S.cm = pawn.CharacterMovement end)
        pcall(function() S.attrs = pawn.AttributeSet end)
        pcall(function() S.surv = pawn.SurvivalAttributeSet end)
        if not valid(S.cm) then S.cm = nil end
        if not valid(S.attrs) then S.attrs = nil end
        if not valid(S.surv) then S.surv = nil end
        S.savedFly, S.savedBrake, S.savedPreventBack = nil, nil, nil
        S.savedMult = {}
        dlog(("Player found. movement: %s, AttributeSet: %s, SurvivalAttributeSet: %s")
            :format(S.cm and "yes" or "NO", S.attrs and "yes" or "NO", S.surv and "yes" or "NO"))
    end
    S.pc = pc
    return true
end

local KeyStructs = {}
local function keyDown(keyName)
    if not S.pc then return false end
    local k = KeyStructs[keyName]
    if not k then k = { KeyName = FName(keyName) }; KeyStructs[keyName] = k end
    local ok, down = pcall(function() return S.pc:IsInputKeyDown(k) end)
    return ok and down == true
end

---------------------------------------------------------------------------
-- Stamina: clear stuck stamina-cost effects
--
-- Stamina regen (GE_CharStats_StaminaRegeneration) stops while the player has
-- the tag Character.Status.StaminaRegenBlocked, and a persistent stamina cost
-- (GE_StaminaCost_EffectLevel_Persistent and its children) overrides
-- StaminaDeltaPerSecond. Holding Shift (sprint) or Space (glide) while flying
-- in noclip can start these, and without landing they may never end.
---------------------------------------------------------------------------

local StaminaEffectPaths = {
    "/Game/AbilitySystem/Abilities/Movement/GE_Sprinting.GE_Sprinting_C",
    "/Game/AbilitySystem/Effects/StaminaCost/GE_SC_Sprint.GE_SC_Sprint_C",
    "/Game/AbilitySystem/Effects/StaminaCost/GE_SC_Glide.GE_SC_Glide_C",
    "/Game/AbilitySystem/Effects/StaminaCost/GE_SC_GlideDescentBonus.GE_SC_GlideDescentBonus_C",
    "/Game/Items/Gear/Wings/DrustanaWings1/GE_SC_Glide_WingsDrustana.GE_SC_Glide_WingsDrustana_C",
    "/Game/Items/Gear/Wings/Eadricarus/GE_SC_Glide_WingsEadricus.GE_SC_Glide_WingsEadricus_C",
    "/Game/Items/Gear/Wings/Icarus/GE_SC_Glide_WingsIcarus.GE_SC_Glide_WingsIcarus_C",
    "/Game/Items/Gear/Wings/Sapphire/GE_SC_Glide_WingsSapphire.GE_SC_Glide_WingsSapphire_C",
    "/Game/Items/Gear/Wings/Simple/GE_SC_Glide_WingsSimple.GE_SC_Glide_WingsSimple_C",
    "/Game/Items/Gear/Wings/SkadiWings1/GE_SC_Glide_WingsSkadi.GE_SC_Glide_WingsSkadi_C",
    "/Game/AbilitySystem/Effects/StaminaCost/GE_SC_GrappleIntermittentHalfSec.GE_SC_GrappleIntermittentHalfSec_C",
    "/Game/AbilitySystem/Effects/StaminaCost/GE_SC_Sliding.GE_SC_Sliding_C",
    "/Game/AbilitySystem/Effects/StaminaCost/GE_StaminaCost_EffectLevel_Persistent.GE_StaminaCost_EffectLevel_Persistent_C",
    "/Game/AbilitySystem/Effects/StaminaCost/GE_SC_BlockRegen_EffectLevelTenths.GE_SC_BlockRegen_EffectLevelTenths_C",
    "/Game/AbilitySystem/Effects/StaminaCost/GE_SC_BlockRegen_Short.GE_SC_BlockRegen_Short_C",
    "/Game/AbilitySystem/Effects/Water/GE_Drown_StaminaDrain.GE_Drown_StaminaDrain_C",
}

local function getASC()
    if not S.pawn then return nil end
    local asc
    pcall(function()
        local lib = StaticFindObject("/Script/GameplayAbilities.Default__AbilitySystemBlueprintLibrary")
        asc = lib:GetAbilitySystemComponent(S.pawn)
    end)
    if valid(asc) then return asc end
    return nil
end

local function activeEffectNames(asc)
    local names = {}
    pcall(function()
        asc.ActiveGameplayEffects.GameplayEffects_Internal:ForEach(function(_, e)
            pcall(function()
                local def = e:get().Spec.Def
                table.insert(names, def:GetClass():GetFName():ToString())
            end)
        end)
    end)
    return names
end

-- returns number of effects removed (nil if the ability system wasn't found)
local function clearStuckStamina()
    local asc = getASC()
    if not asc then return nil end
    local removed = 0
    for _, path in ipairs(StaminaEffectPaths) do
        local cls
        pcall(function() cls = StaticFindObject(path) end)
        if valid(cls) then
            pcall(function()
                local before = #activeEffectNames(asc)
                -- no instigator filter; if passing nil isn't accepted, filter by
                -- our own ability system (sprint/glide are self-applied)
                local ok = pcall(function() asc:RemoveActiveGameplayEffectBySourceEffect(cls, nil, -1) end)
                if not ok then asc:RemoveActiveGameplayEffectBySourceEffect(cls, asc, -1) end
                local after = #activeEffectNames(asc)
                if after < before then removed = removed + (before - after) end
            end)
        end
    end
    return removed
end

---------------------------------------------------------------------------
-- Attributes (FGameplayAttributeData: BaseValue / CurrentValue)
---------------------------------------------------------------------------

local function fillToMax(set, cur, max)
    if not set then return end
    pcall(function()
        local m = set[max].CurrentValue
        if type(m) ~= "number" or m <= 0 then return end
        local a = set[cur]
        if a.CurrentValue < m then a.CurrentValue = m end
        if a.BaseValue < m then a.BaseValue = m end
    end)
end

local function holdMultiplier(name, value)
    if not S.attrs then return end
    pcall(function()
        local a = S.attrs[name]
        if S.savedMult[name] == nil then S.savedMult[name] = a.CurrentValue end
        if a.CurrentValue ~= value then a.CurrentValue = value end
    end)
end

local function restoreMultipliers()
    if not S.attrs then return end
    for name, v in pairs(S.savedMult) do
        pcall(function() S.attrs[name].CurrentValue = v end)
    end
    S.savedMult = {}
end

local function godTick()
    holdMultiplier("DamageTakenMultiplier", 0.0)
    holdMultiplier("FallDamageMultiplier", 0.0)
    fillToMax(S.attrs, "Health", "MaxHealth")
    fillToMax(S.attrs, "Energy", "MaxEnergy")
    fillToMax(S.attrs, "Mana", "MaxMana")
    fillToMax(S.surv, "Food", "MaxFood")
    fillToMax(S.surv, "Water", "MaxWater")
    pcall(function() if S.pawn.bCanBeDamaged then S.pawn.bCanBeDamaged = false end end)
    S.godTicks = (S.godTicks or 0) + 1
    if S.godTicks % 10 == 0 then clearStuckStamina() end  -- about once a second
end

---------------------------------------------------------------------------
-- Noclip
---------------------------------------------------------------------------

local MOVE_FALLING, MOVE_FLYING = 3, 5

local function setCreative(on)
    if not refreshPlayer() then log("Load into a world first.") return end
    S.creative = on
    local pawn, cm = S.pawn, S.cm
    pcall(function() pawn:SetActorEnableCollision(not on) end)
    pcall(function() pawn.bCanBeDamaged = not on end)
    if on then
        if cm and S.savedFly == nil then
            pcall(function()
                S.savedFly = cm.MaxFlySpeed
                S.savedBrake = cm.BrakingDecelerationFlying
                S.savedAccel = cm.MaxAcceleration
            end)
        end
        pcall(function()
            S.savedPreventBack = pawn.bPreventBackwardsAccelerationWhenFlying
            pawn.bPreventBackwardsAccelerationWhenFlying = false
        end)
        if cm then pcall(function()
            cm.BrakingDecelerationFlying = 8000.0
            cm:SetMovementMode(MOVE_FLYING, 0)
        end) end
    else
        if cm then pcall(function()
            if S.savedFly then cm.MaxFlySpeed = S.savedFly end
            if S.savedBrake then cm.BrakingDecelerationFlying = S.savedBrake end
            if S.savedAccel then cm.MaxAcceleration = S.savedAccel end
            cm:SetMovementMode(MOVE_FALLING, 0)
        end) end
        if S.savedPreventBack ~= nil then
            pcall(function() pawn.bPreventBackwardsAccelerationWhenFlying = S.savedPreventBack end)
        end
        S.savedFly, S.savedBrake, S.savedPreventBack, S.savedAccel = nil, nil, nil, nil
        restoreMultipliers()
        local n = clearStuckStamina()
        if n and n > 0 then dlog("Cleared " .. n .. " leftover stamina-cost effect(s)") end
    end
    log("Creative movement (noclip + invincible): " .. (on and "ON" or "OFF"))
end

local function flyTick()
    local cm, pawn = S.cm, S.pawn
    local speed = Config.FlySpeed
    if keyDown(Config.FastKey) then speed = speed * Config.FastMultiplier end
    if cm then
        pcall(function()
            if cm.MovementMode ~= MOVE_FLYING then cm:SetMovementMode(MOVE_FLYING, 0) end
            cm.MaxFlySpeed = speed
            -- enough acceleration to reach the boosted speed quickly
            if cm.MaxAcceleration < speed * 4 then cm.MaxAcceleration = speed * 4 end
        end)
    end
    pcall(function() if pawn:GetActorEnableCollision() then pawn:SetActorEnableCollision(false) end end)

    -- Drive the velocity directly every tick, so speed changes (Shift boost)
    -- apply instantly in every direction, including up and down, instead of
    -- waiting on the movement component to accelerate.
    local z = 0.0
    if keyDown(Config.FlyUpKey) then z = 1.0
    elseif keyDown(Config.FlyDownKey) then z = -1.0 end
    if z ~= 0.0 then
        pcall(function() pawn:AddMovementInput({ X = 0.0, Y = 0.0, Z = z }, 1.0, true) end)
    end
    if cm then
        pcall(function()
            local x, y = 0.0, 0.0
            local inV = cm:GetLastInputVector()
            if inV then x, y = inV.X or 0.0, inV.Y or 0.0 end
            local len = math.sqrt(x * x + y * y + z * z)
            if len > 0.05 then
                cm.Velocity = { X = x / len * speed, Y = y / len * speed, Z = z / len * speed }
            end
            S.lastSpeed = speed
        end)
    end
end

---------------------------------------------------------------------------
-- Creative building: game cheats
---------------------------------------------------------------------------

local function callOnAll(className, setter, getter, value)
    local list
    pcall(function() list = FindAllOf(className) end)
    if not list then return 0, 0 end
    local tried, confirmed = 0, 0
    for _, obj in ipairs(list) do
        if valid(obj) and not obj:GetFullName():find("Default__", 1, true) then
            tried = tried + 1
            pcall(function() obj[setter](obj, value) end)
            local ok, r = pcall(function() return obj[getter](obj) end)
            if ok and r == value then confirmed = confirmed + 1 end
        end
    end
    return tried, confirmed
end

local function applyCheats(on)
    if not Config.UseGameCheats then S.cheatStatus = "disabled in config" return end
    local nT, nC = callOnAll("SLNarrativeComponent",
        "SetCheat_AllProgressionRequirementsMet", "GetCheat_AllProgressionRequirementsMet", on)
    local iT, iC = callOnAll("SLCharacterInventory",
        "SetCheat_AlwaysContainsItemCount", "GetCheat_AlwaysContainsItemCount", on)
    S.cheatStatus = ("all-unlocked cheat %d/%d confirmed, free-items cheat %d/%d confirmed"):format(nC, nT, iC, iT)
    dlog("Game cheats " .. (on and "ON" or "OFF") .. ": " .. S.cheatStatus)
end

---------------------------------------------------------------------------
-- Creative building: data assets
---------------------------------------------------------------------------

local function editItemList(obj, key, listProp, on)
    local saved = S.origCost[key]
    pcall(function()
        local i = 0
        obj[listProp].Items:ForEach(function(_, elem)
            i = i + 1
            local e = elem:get()
            if on then
                if saved[i] == nil then saved[i] = e.Quantity end
                if e.Quantity ~= 0 then e.Quantity = 0 end
            elseif saved[i] ~= nil then
                e.Quantity = saved[i]
            end
        end)
    end)
end

local function clearProgression(obj)
    local ok = pcall(function() obj.ProgressionRequirements.ProgressionRequirements:Empty() end)
    return ok
end

local function editAsset(obj, isRecipe, on)
    if not valid(obj) then return false end
    local key = obj:GetFullName()
    if key:find("Default__", 1, true) then return false end
    S.origCost[key] = S.origCost[key] or {}
    local saved = S.origCost[key]
    if isRecipe then
        editItemList(obj, key, "Requirements", on)
        if Config.FastCrafting then
            pcall(function()
                if on then
                    if saved.time == nil then saved.time = obj.CraftingTime; saved.fuel = obj.FuelConsumption end
                    obj.CraftingTime = 0.1
                    obj.FuelConsumption = 0
                elseif saved.time ~= nil then
                    obj.CraftingTime = saved.time
                    obj.FuelConsumption = saved.fuel
                end
            end)
        end
    else
        editItemList(obj, key, "ConstructionCost", on)
    end
    if on then clearProgression(obj) end
    return true
end

local function applyData(on)
    if not Config.EditDataAssets then S.dataStatus = "disabled in config" return end
    local r, b = 0, 0
    local recipes, parts
    pcall(function() recipes = FindAllOf("SLCraftingRecipe") end)
    pcall(function() parts = FindAllOf("SLBuildingPartData") end)
    for _, o in ipairs(recipes or {}) do if editAsset(o, true, on) then r = r + 1 end end
    for _, o in ipairs(parts or {}) do if editAsset(o, false, on) then b = b + 1 end end
    S.dataStatus = ("%d crafting recipes, %d building parts %s"):format(r, b, on and "made free + unlocked" or "costs restored")
    dlog("Data assets: " .. S.dataStatus)
end

local function applyBuild()
    applyCheats(S.build)
    applyData(S.build)
end

-- Assets that load later (e.g. building parts the first time a menu opens)
for _, info in ipairs({ { "/Script/SMALLAND.SLCraftingRecipe", true }, { "/Script/SMALLAND.SLBuildingPartData", false } }) do
    pcall(function()
        NotifyOnNewObject(info[1], function(obj)
            if not S.build or not Config.EditDataAssets then return end
            ExecuteWithDelay(500, function()
                ExecuteInGameThread(function() editAsset(obj, info[2], true) end)
            end)
        end)
    end)
end

---------------------------------------------------------------------------
-- Tick, keys, world load
---------------------------------------------------------------------------

local tickCount = 0
LoopInGameThreadWithDelay(Config.TickMs, function()
    if not S.creative then return false end
    local ok, err = pcall(function()
        if not refreshPlayer() then return end
        flyTick()
        tickCount = tickCount + 1
        if tickCount % 5 == 0 then godTick() end
    end)
    if not ok and not S.tickErrLogged then S.tickErrLogged = true; log("tick error: " .. tostring(err)) end
    return false
end)

RegisterKeyBind(Config.CreativeKey, function()
    ExecuteInGameThread(function() setCreative(not S.creative) end)
end)

RegisterKeyBind(Config.CreativeKey, { ModifierKey.CONTROL }, function()
    ExecuteInGameThread(function()
        if not refreshPlayer() then log("Load into a world first.") return end
        local n = clearStuckStamina()
        if n == nil then log("Stamina fix: couldn't find the player's ability system")
        else log("Stamina fix: removed " .. n .. " stamina-cost / regen-block effect(s)") end
    end)
end)

RegisterKeyBind(Config.BuildKey, function()
    ExecuteInGameThread(function()
        S.build = not S.build
        log("Creative building (unlock all + free): " .. (S.build and "ON" or "OFF"))
        applyBuild()
    end)
end)

if Config.Debug then
RegisterKeyBind(Config.BuildKey, { ModifierKey.CONTROL }, function()
    ExecuteInGameThread(function()
        refreshPlayer()
        log("---- status ----")
        log("Creative movement: " .. (S.creative and "ON" or "OFF") .. ", creative building: " .. (S.build and "ON" or "OFF"))
        log("Game cheats: " .. S.cheatStatus)
        log("Data assets: " .. S.dataStatus)
        if S.cm then
            pcall(function()
                local v = S.cm.Velocity
                log(("Fly speed setting %.0f, current speed %.0f, Shift held: %s"):format(
                    S.cm.MaxFlySpeed, math.sqrt(v.X * v.X + v.Y * v.Y + v.Z * v.Z), tostring(keyDown(Config.FastKey))))
            end)
        end
        if S.attrs then
            pcall(function()
                log(("Stamina %.1f/%.1f, StaminaDeltaPerSecond %.2f (base %.2f)"):format(
                    S.attrs.Energy.CurrentValue, S.attrs.MaxEnergy.CurrentValue,
                    S.attrs.StaminaDeltaPerSecond.CurrentValue, S.attrs.StaminaDeltaPerSecond.BaseValue))
            end)
        end
        local asc = getASC()
        if asc then
            log("Active effects: " .. table.concat(activeEffectNames(asc), ", "))
        else
            log("Active effects: ability system not found")
        end
        if S.attrs then
            pcall(function()
                log(("Health %.0f/%.0f  DamageTakenMultiplier %.2f  FallDamageMultiplier %.2f"):format(
                    S.attrs.Health.CurrentValue, S.attrs.MaxHealth.CurrentValue,
                    S.attrs.DamageTakenMultiplier.CurrentValue, S.attrs.FallDamageMultiplier.CurrentValue))
            end)
        end
    end)
end)
end

-- Re-apply after every spawn / world load (components and inventories are recreated)
pcall(function()
    RegisterHook("/Script/Engine.PlayerController:ClientRestart", function()
        S.pawn = nil
        ExecuteWithDelay(4000, function()
            ExecuteInGameThread(function()
                if S.build then applyBuild() end
                if S.creative then setCreative(true) end
            end)
        end)
    end)
end)

log("Loaded v1.0. F5 = noclip + invincible, F8 = creative building on/off, Ctrl+F5 = stamina fix." .. (Config.Debug and " Debug on: Ctrl+F8 = status." or ""))
