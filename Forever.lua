local addonName, addon = ...

-- WoW Forever module. Loaded only by ClassResourceBar_Camelot.toc in place of
-- the Retail class modules. Forever has no Retail specs or class resources
-- (Holy Power, Shards, Chi...), so a single module covers every class:
--   * primary bar: whatever the player's current power is (mana/rage/energy)
--   * combo point blocks: Rogues, and Druids in Cat Form
--   * druid mana bar: under the primary bar while in Bear/Cat Form
--   * energy tick spark (2s regen ticks) and mana five-second-rule spark
if not addon.isForever then return end

local _, playerClass = UnitClass("player")
local isRogue = playerClass == "ROGUE"
local isDruid = playerClass == "DRUID"

local PowerType = Enum and Enum.PowerType or {}
local POWER_MANA = PowerType.Mana or 0
local POWER_RAGE = PowerType.Rage or 1
local POWER_FOCUS = PowerType.Focus or 2
local POWER_ENERGY = PowerType.Energy or 3
local POWER_COMBO = PowerType.ComboPoints or 4

local MAX_BLOCKS = 10
local GAP = 2
local ENERGY_TICK = 2      -- seconds between energy regen ticks
local FIVE_SECOND_RULE = 5 -- seconds without spending mana before spirit regen resumes
local DEFAULT_TEXTURE = "Interface\\TargetingFrame\\UI-StatusBar"
local SPARK_TEXTURE = "Interface\\CastingBar\\UI-CastingBar-Spark"

-- Saved color key and default per power type
local POWER_COLORS = {
    [POWER_MANA] = { key = "mana", r = 0, g = 0, b = 1 },
    [POWER_RAGE] = { key = "rage", r = 1, g = 0, b = 0 },
    [POWER_FOCUS] = { key = "hunterFocus", r = 1, g = 0.5, b = 0.25 },
    [POWER_ENERGY] = { key = "energy", r = 1, g = 1, b = 0 },
}
local COMBO_COLOR = { r = 1, g = 0.9, b = 0 }

local primaryBar, druidManaBar
local comboBlocks = {}
local showCombo, showDruidMana = false, false

-- Tick / five-second-rule tracking
local lastEnergy, lastEnergyTick
local lastMana, lastManaSpend
local lastManaDrop, lastUnknownCast -- fallback pairing when spell costs can't be read
local CAST_PAIR_WINDOW = 1 -- seconds a mana drop and a cast may be apart to count as one spend

local function IsSecret(value)
    return issecretvalue and issecretvalue(value)
end

local function GetTexture()
    return MonkStaggerBarDB.barTexture or DEFAULT_TEXTURE
end

local function GetPowerColor(powerType, powerToken)
    local def = POWER_COLORS[powerType]
    if def then
        local c = MonkStaggerBarDB.colors[def.key] or def
        return c.r, c.g, c.b
    end
    local c = PowerBarColor and (PowerBarColor[powerToken] or PowerBarColor[powerType])
    if c then return c.r, c.g, c.b end
    return 1, 1, 1
end

local function CreateBar(frame)
    local bar = CreateFrame("StatusBar", nil, frame)
    bar:SetStatusBarTexture(GetTexture())
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(0)

    local bg = bar:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(true)
    bg:SetColorTexture(0, 0, 0, 0.5)

    bar.text = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    bar.text:SetPoint("CENTER")

    bar.spark = bar:CreateTexture(nil, "OVERLAY")
    bar.spark:SetTexture(SPARK_TEXTURE)
    bar.spark:SetBlendMode("ADD")
    bar.spark:SetWidth(16)
    bar.spark:Hide()

    return bar
end

local function SetSpark(bar, fraction)
    if not fraction then
        bar.spark:Hide()
        return
    end
    local w, h = bar:GetWidth(), bar:GetHeight()
    bar.spark:SetHeight(h * 2.2)
    bar.spark:ClearAllPoints()
    bar.spark:SetPoint("CENTER", bar, "LEFT", w * fraction, 0)
    bar.spark:Show()
end

local function GetComboPointCount()
    local cp = UnitPower("player", POWER_COMBO)
    if (not cp or cp == 0) and GetComboPoints then
        cp = GetComboPoints("player", "target")
    end
    return cp or 0
end

local function GetMaxComboPoints()
    local maxCP = UnitPowerMax("player", POWER_COMBO)
    if not maxCP or IsSecret(maxCP) or maxCP <= 0 then maxCP = 5 end
    return math.min(maxCP, MAX_BLOCKS)
end

-- Track energy regen ticks: the first gain at least ~2s after the previous one
-- re-anchors the timer; extra gains in between (Thistle Tea, talents) are ignored.
local function TrackEnergy(energy, now)
    if IsSecret(energy) then return end
    if lastEnergy and energy > lastEnergy then
        if not lastEnergyTick or (now - lastEnergyTick) >= ENERGY_TICK * 0.9 then
            lastEnergyTick = now
        end
    end
    lastEnergy = energy
end

-- The five-second rule restarts only when the player *spends* mana on a spell.
-- Mana lost to enemy effects (Mana Burn, Viper Sting, Drain Mana) doesn't count,
-- so a bare mana drop is ignored unless it pairs with one of our own casts.
local function TrackMana(mana, now)
    if IsSecret(mana) then return end
    if lastMana and mana < lastMana then
        lastManaDrop = now
        if lastUnknownCast and (now - lastUnknownCast) <= CAST_PAIR_WINDOW then
            lastManaSpend = now
            lastUnknownCast = nil
        end
    end
    lastMana = mana
end

-- true / false when the spell's cost is known, nil when it can't be read.
local function SpellCostsMana(spellID)
    local getCost = (C_Spell and C_Spell.GetSpellPowerCost) or GetSpellPowerCost
    if not getCost or not spellID or IsSecret(spellID) then return nil end
    local ok, costs = pcall(getCost, spellID)
    if not ok or type(costs) ~= "table" then return nil end
    for _, cost in ipairs(costs) do
        if cost.type == POWER_MANA then
            local amount, percent = cost.cost or 0, cost.costPercent or 0
            if IsSecret(amount) or IsSecret(percent) then return nil end
            return amount > 0 or percent > 0
        end
    end
    return false
end

local function OnSpellcastSucceeded(spellID)
    local now = GetTime()
    local costsMana = SpellCostsMana(spellID)
    if costsMana then
        lastManaSpend = now
    elseif costsMana == nil then
        -- Cost unknown: count it if a mana drop is seen just before or after.
        if lastManaDrop and (now - lastManaDrop) <= CAST_PAIR_WINDOW then
            lastManaSpend = lastManaDrop
            lastManaDrop = nil
        else
            lastUnknownCast = now
        end
    end
end

local function UpdateSpark(bar, powerType, power, maxPower, now)
    if IsSecret(power) or IsSecret(maxPower) then
        SetSpark(bar, nil)
        return
    end
    if powerType == POWER_ENERGY and MonkStaggerBarDB.foreverEnergyTick
        and lastEnergyTick and power < maxPower then
        SetSpark(bar, ((now - lastEnergyTick) % ENERGY_TICK) / ENERGY_TICK)
    elseif powerType == POWER_MANA and MonkStaggerBarDB.foreverFiveSecondRule
        and lastManaSpend and (now - lastManaSpend) < FIVE_SECOND_RULE and power < maxPower then
        SetSpark(bar, (now - lastManaSpend) / FIVE_SECOND_RULE)
    else
        SetSpark(bar, nil)
    end
end

function addon.UpdateForeverResources()
    if not primaryBar then return end
    local now = GetTime()

    -- Always sample energy/mana so tick timers stay in sync through form changes.
    local energy = UnitPower("player", POWER_ENERGY)
    local mana = UnitPower("player", POWER_MANA)
    TrackEnergy(energy, now)
    TrackMana(mana, now)

    -- Primary bar
    local powerType, powerToken = UnitPowerType("player")
    local power = UnitPower("player", powerType)
    local maxPower = UnitPowerMax("player", powerType)
    primaryBar:SetMinMaxValues(0, maxPower)
    primaryBar:SetValue(power)
    primaryBar.text:SetText(power)
    primaryBar:SetStatusBarColor(GetPowerColor(powerType, powerToken))
    UpdateSpark(primaryBar, powerType, power, maxPower, now)

    -- Druid mana while shapeshifted
    if showDruidMana then
        local maxMana = UnitPowerMax("player", POWER_MANA)
        druidManaBar:SetMinMaxValues(0, maxMana)
        druidManaBar:SetValue(mana)
        druidManaBar.text:SetText(mana)
        druidManaBar:SetStatusBarColor(GetPowerColor(POWER_MANA, "MANA"))
        UpdateSpark(druidManaBar, POWER_MANA, mana, maxMana, now)
    end

    -- Combo points
    if showCombo then
        local cp = GetComboPointCount()
        local maxCP = GetMaxComboPoints()
        local c = MonkStaggerBarDB.colors.comboPoints or COMBO_COLOR
        for i = 1, MAX_BLOCKS do
            local block = comboBlocks[i]
            if i <= maxCP then
                block:Show()
                if i <= cp then
                    block.fill:SetColorTexture(c.r, c.g, c.b)
                    block.fill:Show()
                else
                    block.fill:Hide()
                end
            else
                block:Hide()
            end
        end
    end
end

function addon.OnLayoutUpdate()
    if not primaryBar then return end
    local frame = addon.Frame
    local w, h = MonkStaggerBarDB.width, MonkStaggerBarDB.height

    local primaryType = UnitPowerType("player")
    local inForm = primaryType ~= POWER_MANA
    showCombo = isRogue or (isDruid and primaryType == POWER_ENERGY)
    local maxMana = UnitPowerMax("player", POWER_MANA)
    showDruidMana = isDruid and inForm and MonkStaggerBarDB.foreverShowDruidMana
        and (IsSecret(maxMana) or (maxMana or 0) > 0)

    -- Section heights (top: combo, middle: primary, bottom: druid mana)
    local sections = 1 + (showCombo and 1 or 0) + (showDruidMana and 1 or 0)
    local available = math.max(0, h - GAP * (sections - 1))
    local comboRatio = showCombo and (MonkStaggerBarDB.foreverComboRatio or 0.5) or 0
    local manaRatio = showDruidMana and (MonkStaggerBarDB.foreverDruidManaRatio or 0.2) or 0
    local total = comboRatio + manaRatio
    if total > 0.9 then
        -- Keep at least 10% of the height for the primary bar
        comboRatio = comboRatio * 0.9 / total
        manaRatio = manaRatio * 0.9 / total
    end
    local comboH = available * comboRatio
    local manaH = available * manaRatio
    local primaryH = available - comboH - manaH

    -- Combo blocks
    if showCombo then
        local maxCP = GetMaxComboPoints()
        local blockW = (w - GAP * (maxCP - 1)) / maxCP
        for i = 1, MAX_BLOCKS do
            local block = comboBlocks[i]
            block:ClearAllPoints()
            if i <= maxCP then
                block:SetSize(blockW, comboH)
                block:SetPoint("TOPLEFT", frame, "TOPLEFT", (i - 1) * (blockW + GAP), 0)
                block:Show()
            else
                block:Hide()
            end
        end
    else
        for i = 1, MAX_BLOCKS do comboBlocks[i]:Hide() end
    end

    -- Primary bar
    primaryBar:ClearAllPoints()
    primaryBar:SetSize(w, primaryH)
    primaryBar:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, showCombo and -(comboH + GAP) or 0)
    primaryBar:Show()

    -- Druid mana
    druidManaBar:ClearAllPoints()
    if showDruidMana then
        druidManaBar:SetSize(w, manaH)
        druidManaBar:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT")
        druidManaBar:Show()
    else
        druidManaBar:Hide()
    end

    addon.UpdateForeverResources()
end

function addon.OnTextureUpdate()
    if not primaryBar then return end
    local texture = GetTexture()
    primaryBar:SetStatusBarTexture(texture)
    druidManaBar:SetStatusBarTexture(texture)
end

function addon.InitializeModule()
    local frame = addon.Frame

    primaryBar = CreateBar(frame)
    druidManaBar = CreateBar(frame)
    druidManaBar:Hide()

    for i = 1, MAX_BLOCKS do
        local block = CreateFrame("Frame", nil, frame)
        block.bg = block:CreateTexture(nil, "BACKGROUND")
        block.bg:SetAllPoints(true)
        block.bg:SetColorTexture(0.1, 0.1, 0.1, 0.8)

        block.fill = block:CreateTexture(nil, "OVERLAY")
        block.fill:SetAllPoints(true)
        block.fill:Hide()

        block:Hide()
        comboBlocks[i] = block
    end

    local eventFrame = CreateFrame("Frame")
    eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
    eventFrame:RegisterEvent("UPDATE_SHAPESHIFT_FORM")
    eventFrame:RegisterEvent("PLAYER_TARGET_CHANGED")
    eventFrame:RegisterUnitEvent("UNIT_DISPLAYPOWER", "player")
    eventFrame:RegisterUnitEvent("UNIT_MAXPOWER", "player")
    eventFrame:RegisterUnitEvent("UNIT_POWER_UPDATE", "player")
    eventFrame:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
    eventFrame:SetScript("OnEvent", function(_, event, _, _, spellID)
        if event == "UNIT_SPELLCAST_SUCCEEDED" then
            OnSpellcastSucceeded(spellID)
            addon.UpdateForeverResources()
        elseif event == "UNIT_POWER_UPDATE" or event == "PLAYER_TARGET_CHANGED" then
            addon.UpdateForeverResources()
        else
            addon.OnLayoutUpdate()
        end
    end)

    -- Values are also polled at the core update rate so energy/mana sparks animate
    -- smoothly and regen ticks are caught between UNIT_POWER_UPDATE events.
    addon.ModuleOnUpdate = function()
        addon.UpdateForeverResources()
    end

    addon.OnLayoutUpdate()
end
