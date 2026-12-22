local addonName, addon = ...

local _, playerClass = UnitClass("player")
if playerClass ~= "WARRIOR" then return end

local rageBar, shieldBlockBar
local shieldBlockSource, shieldBlockDuration
local hookedCooldowns = {}

local RAGE_COLOR = { r = 1, g = 0, b = 0 }
local SHIELD_BLOCK_COLOR = { r = 0.2, g = 0.55, b = 1 }
local SPEC_PROTECTION = 73
local SHIELD_BLOCK_AURA_ID = 132404

local function IsProtection()
    local spec = GetSpecialization()
    return spec and GetSpecializationInfo(spec) == SPEC_PROTECTION
end

local function ResolveViewerSpellID(child)
    if child.GetAuraSpellID then
        local ok, spellID = pcall(child.GetAuraSpellID, child)
        if ok and spellID and not issecretvalue(spellID) then return spellID end
    end
    if child.GetSpellID then
        local ok, spellID = pcall(child.GetSpellID, child)
        if ok and spellID and not issecretvalue(spellID) then return spellID end
    end

    local cooldownID = child.cooldownID
        or (child.cooldownInfo and child.cooldownInfo.cooldownID)
    if cooldownID and C_CooldownViewer and C_CooldownViewer.GetCooldownViewerCooldownInfo then
        local info = C_CooldownViewer.GetCooldownViewerCooldownInfo(cooldownID)
        if info then
            if info.overrideSpellID == SHIELD_BLOCK_AURA_ID or info.spellID == SHIELD_BLOCK_AURA_ID then
                return SHIELD_BLOCK_AURA_ID
            end
            if info.linkedSpellIDs then
                for _, spellID in ipairs(info.linkedSpellIDs) do
                    if spellID == SHIELD_BLOCK_AURA_ID then return spellID end
                end
            end
        end
    end
end

-- Blizzard's viewer is an engine-owned, combat-safe source for restricted
-- auras. Pass its DurationObject straight to our bar without reading it in Lua.
local function HookShieldBlockSource(child)
    shieldBlockSource = child
    local cooldown = child.Cooldown or child.cooldown or child._cooldown
    if not cooldown or hookedCooldowns[cooldown] then return end
    hookedCooldowns[cooldown] = true
    if cooldown.SetCooldownFromDurationObject then
        hooksecurefunc(cooldown, "SetCooldownFromDurationObject", function(_, duration)
            if child == shieldBlockSource then
                shieldBlockDuration = duration
                addon.UpdateShieldBlock()
            end
        end)
    end
end

local function FindShieldBlockViewerFrame()
    local viewerNames = { "BuffBarCooldownViewer", "BuffIconCooldownViewer" }
    for _, viewerName in ipairs(viewerNames) do
        local viewer = _G[viewerName]
        local pool = viewer and viewer.itemFramePool
        if pool and pool.EnumerateActive then
            for child in pool:EnumerateActive() do
                local ok, spellID = pcall(ResolveViewerSpellID, child)
                if ok and spellID == SHIELD_BLOCK_AURA_ID then
                    HookShieldBlockSource(child)
                    return child
                end
            end
        end
    end
    shieldBlockSource = nil
end

local function SetShieldBlockTimer(duration)
    if duration and shieldBlockBar.SetTimerDuration
        and Enum and Enum.StatusBarTimerDirection then
        shieldBlockBar:SetTimerDuration(duration, nil,
            Enum.StatusBarTimerDirection.RemainingTime)
        if shieldBlockBar.SetToTargetValue then shieldBlockBar:SetToTargetValue() end
    else
        shieldBlockBar:SetMinMaxValues(0, 1)
        shieldBlockBar:SetValue(1)
    end
end

-- BuffBarCooldownViewer owns a real StatusBar whose min/max/value remain valid
-- secret-value sinks in restricted combat. Mirror those values directly; do
-- not inspect or calculate with them in Lua.
local function MirrorShieldBlockProgress()
    if shieldBlockSource and shieldBlockSource.IsActive
        and not shieldBlockSource:IsActive() then return false end
    local sourceBar = shieldBlockSource and shieldBlockSource.Bar
    if not sourceBar or not shieldBlockBar:IsShown() then return false end
    shieldBlockBar:SetMinMaxValues(sourceBar:GetMinMaxValues())
    shieldBlockBar:SetValue(sourceBar:GetValue())
    return true
end

function addon.InitializeModule()
    local frame = addon.Frame
    local texture = MonkStaggerBarDB.barTexture or "Interface\\TargetingFrame\\UI-StatusBar"

    rageBar = CreateFrame("StatusBar", nil, frame)
    rageBar:SetStatusBarTexture(texture)
    local rageBg = rageBar:CreateTexture(nil, "BACKGROUND")
    rageBg:SetAllPoints(true)
    rageBg:SetColorTexture(0, 0, 0, 0.5)
    rageBar.text = rageBar:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    rageBar.text:SetPoint("CENTER")

    shieldBlockBar = CreateFrame("StatusBar", nil, frame)
    shieldBlockBar:SetStatusBarTexture(texture)
    local shieldBg = shieldBlockBar:CreateTexture(nil, "BACKGROUND")
    shieldBg:SetAllPoints(true)
    shieldBg:SetColorTexture(0, 0, 0, 0.5)
    shieldBlockBar.text = shieldBlockBar:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    shieldBlockBar.text:SetPoint("CENTER")
    shieldBlockBar.text:SetText("Shield Block")

    local eventFrame = CreateFrame("Frame")
    eventFrame:RegisterUnitEvent("UNIT_POWER_UPDATE", "player")
    eventFrame:RegisterUnitEvent("UNIT_MAXPOWER", "player")
    eventFrame:RegisterUnitEvent("UNIT_AURA", "player")
    eventFrame:RegisterEvent("PLAYER_LOGIN")
    eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
    eventFrame:RegisterEvent("PLAYER_SPECIALIZATION_CHANGED")
    eventFrame:RegisterEvent("TRAIT_CONFIG_UPDATED")
    eventFrame:SetScript("OnEvent", function(_, event, arg1, arg2)
        if event == "UNIT_POWER_UPDATE" and arg1 == "player" and arg2 == "RAGE" then
            addon.UpdateRage()
        elseif event == "UNIT_MAXPOWER" and arg1 == "player" then
            addon.UpdateRage()
        elseif event == "UNIT_AURA" and arg1 == "player" then
            addon.UpdateShieldBlock()
        elseif event == "PLAYER_SPECIALIZATION_CHANGED" or event == "TRAIT_CONFIG_UPDATED" then
            addon.OnLayoutUpdate()
            addon.UpdateRage()
            addon.UpdateShieldBlock()
            C_Timer.After(0.2, FindShieldBlockViewerFrame)
        elseif event == "PLAYER_LOGIN" or event == "PLAYER_ENTERING_WORLD" then
            addon.OnLayoutUpdate()
            addon.UpdateRage()
            addon.UpdateShieldBlock()
            C_Timer.After(1, FindShieldBlockViewerFrame)
        end
    end)

    addon.OnLayoutUpdate()
    addon.UpdateRage()
    addon.UpdateShieldBlock()
    C_Timer.After(1, FindShieldBlockViewerFrame)
    C_Timer.After(3, FindShieldBlockViewerFrame)

    -- Blizzard animates its restricted aura bar internally. Mirror that small
    -- engine-owned StatusBar at the addon's configured update rate.
    addon.ModuleOnUpdate = function()
        if IsProtection() and shieldBlockSource then
            MirrorShieldBlockProgress()
        end
    end
end

function addon.UpdateRage()
    if not rageBar then return end
    local power = UnitPower("player", Enum.PowerType.Rage)
    local maxPower = UnitPowerMax("player", Enum.PowerType.Rage)
    rageBar:SetMinMaxValues(0, maxPower)
    rageBar:SetValue(power)
    rageBar.text:SetText(power)
    local c = MonkStaggerBarDB.colors.rage or RAGE_COLOR
    rageBar:SetStatusBarColor(c.r, c.g, c.b)
end

function addon.UpdateShieldBlock()
    if not shieldBlockBar or not IsProtection() then return end
    local active, duration

    if C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID then
        local aura = C_UnitAuras.GetPlayerAuraBySpellID(SHIELD_BLOCK_AURA_ID)
        if aura then
            active = true
            local instanceID = aura.auraInstanceID
            if instanceID and not issecretvalue(instanceID) and C_UnitAuras.GetAuraDuration then
                local ok, result = pcall(C_UnitAuras.GetAuraDuration, "player", instanceID)
                if ok then duration = result end
            end
            duration = duration or shieldBlockDuration
        end
    end

    if not active then
        if not shieldBlockSource or not InCombatLockdown() then
            FindShieldBlockViewerFrame()
        end
        if shieldBlockSource and shieldBlockSource.IsActive then
            active = shieldBlockSource:IsActive()
        else
            active = shieldBlockSource and shieldBlockSource:IsShown()
        end
        duration = active and shieldBlockDuration
    end

    if active then
        if not MirrorShieldBlockProgress() then
            SetShieldBlockTimer(duration)
        end
        shieldBlockBar.text:SetText("Shield Block")
    else
        shieldBlockBar:SetMinMaxValues(0, 1)
        shieldBlockBar:SetValue(0)
        shieldBlockBar.text:SetText("")
        shieldBlockDuration = nil
    end

    local c = MonkStaggerBarDB.colors.shieldBlock or SHIELD_BLOCK_COLOR
    shieldBlockBar:SetStatusBarColor(c.r, c.g, c.b)
end

function addon.OnLayoutUpdate()
    if not rageBar or not shieldBlockBar then return end
    local frame = addon.Frame
    local w, h = MonkStaggerBarDB.width, MonkStaggerBarDB.height
    rageBar:ClearAllPoints()
    shieldBlockBar:ClearAllPoints()

    if IsProtection() then
        local gap = 2
        local availableHeight = math.max(0, h - gap)
        local ratio = MonkStaggerBarDB.warriorShieldBlockRatio or 0.2
        rageBar:SetSize(w, availableHeight * (1 - ratio))
        rageBar:SetPoint("TOPLEFT", frame, "TOPLEFT")
        shieldBlockBar:SetSize(w, availableHeight * ratio)
        shieldBlockBar:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT")
        shieldBlockBar:Show()
    else
        rageBar:SetSize(w, h)
        rageBar:SetPoint("TOPLEFT", frame, "TOPLEFT")
        shieldBlockBar:Hide()
    end
    rageBar:Show()
end

function addon.OnTextureUpdate()
    if not rageBar then return end
    local texture = MonkStaggerBarDB.barTexture or "Interface\\TargetingFrame\\UI-StatusBar"
    rageBar:SetStatusBarTexture(texture)
    shieldBlockBar:SetStatusBarTexture(texture)
end
