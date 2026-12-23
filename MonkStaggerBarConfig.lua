local addonName, addon = ...

-- Config UI. The same page builders serve two hosts:
--   * the standalone window (/msb, minimap button, Settings > AddOns): every class
--   * a LunaUITweaks config tab (when that addon is loaded): General + current class
-- Controls never rely on global names; they register in `controls` and are
-- re-synced with addon.RefreshConfig(tag) whenever the settings change elsewhere.

local Theme = addon.ConfigTheme
local Dropdown = addon.ConfigDropdown

local ACCENT = { 0.35, 0.9, 0.76 }
local LABEL = { 0.9, 0.94, 0.97 }
local CONTENT_WIDTH = 520

---------------------------------------------------------------------------
-- Control registry
---------------------------------------------------------------------------
local controls = {}

-- Re-read settings into every live control (or only those carrying `tag`).
function addon.RefreshConfig(tag)
    for i = 1, #controls do
        local c = controls[i]
        if not tag or c.tag == tag then c.refresh() end
    end
end

local function Register(refresh, tag)
    controls[#controls + 1] = { refresh = refresh, tag = tag }
    refresh()
end

---------------------------------------------------------------------------
-- Builder: stacks controls down a parent frame
---------------------------------------------------------------------------
local Builder = {}
Builder.__index = Builder

local function NewBuilder(parent, y)
    return setmetatable({ parent = parent, y = y or -12 }, Builder)
end

function Builder:Header(text)
    self.y = self.y - 10
    local fs = self.parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    fs:SetPoint("TOPLEFT", 20, self.y)
    fs:SetText(text)
    fs:SetTextColor(unpack(ACCENT))
    local line = self.parent:CreateTexture(nil, "ARTWORK")
    line:SetPoint("TOPLEFT", 20, self.y - 20)
    line:SetSize(CONTENT_WIDTH, 1)
    line:SetColorTexture(0.19, 0.35, 0.31, 1)
    self.y = self.y - 32
end

function Builder:Note(text)
    local fs = self.parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetPoint("TOPLEFT", 20, self.y)
    fs:SetWidth(CONTENT_WIDTH)
    fs:SetJustifyH("LEFT")
    fs:SetText(text)
    fs:SetTextColor(0.6, 0.66, 0.72)
    self.y = self.y - (fs:GetStringHeight() + 10)
end

function Builder:Slider(label, minVal, maxVal, step, getFunc, setFunc, tag)
    local parent = self.parent
    local text = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    text:SetPoint("TOPLEFT", 20, self.y)
    text:SetText(label)
    text:SetTextColor(unpack(LABEL))

    local slider = CreateFrame("Slider", nil, parent)
    slider:SetPoint("TOPLEFT", 20, self.y - 22)
    slider:SetSize(300, 14)
    slider:SetOrientation("HORIZONTAL")
    slider:SetMinMaxValues(minVal, maxVal)
    slider:SetValueStep(step)
    slider:SetObeyStepOnDrag(true)
    local track = slider:CreateTexture(nil, "BACKGROUND")
    track:SetPoint("LEFT")
    track:SetPoint("RIGHT")
    track:SetHeight(4)
    track:SetColorTexture(0.15, 0.2, 0.24, 1)
    slider:SetThumbTexture("Interface\\Buttons\\WHITE8X8")
    slider:GetThumbTexture():SetSize(8, 14)
    slider:GetThumbTexture():SetVertexColor(unpack(ACCENT))

    local editBox = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    editBox:SetSize(48, 20)
    editBox:SetPoint("LEFT", slider, "RIGHT", 14, 0)
    editBox:SetAutoFocus(false)
    editBox:SetMaxLetters(5)

    editBox:SetScript("OnEnterPressed", function(self)
        local val = tonumber(self:GetText())
        if val then
            slider:SetValue(math.max(minVal, math.min(maxVal, val)))
            self:ClearFocus()
        else
            self:SetText(math.floor(slider:GetValue() + 0.5))
        end
    end)
    editBox:SetScript("OnEscapePressed", function(self)
        self:SetText(math.floor(slider:GetValue() + 0.5))
        self:ClearFocus()
    end)

    slider:SetScript("OnValueChanged", function(self, value)
        if step >= 1 then value = math.floor(value + 0.5) end
        if not self.isUpdating then setFunc(value) end
        editBox:SetText(value)
    end)

    -- Display-only sync: the clamped/rounded value is never written back.
    Register(function()
        slider.isUpdating = true
        slider:SetValue(getFunc())
        slider.isUpdating = false
        editBox:SetText(math.floor(slider:GetValue() + 0.5))
    end, tag)

    self.y = self.y - 50
    return slider
end

function Builder:Check(label, getFunc, setFunc, tag)
    local cb = CreateFrame("CheckButton", nil, self.parent, "UICheckButtonTemplate")
    cb:SetSize(24, 24)
    cb:SetPoint("TOPLEFT", 16, self.y + 2)
    local text = self.parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    text:SetPoint("LEFT", cb, "RIGHT", 6, 0)
    text:SetText(label)
    text:SetTextColor(unpack(LABEL))
    cb:SetScript("OnClick", function(self) setFunc(self:GetChecked() and true or false) end)
    Register(function() cb:SetChecked(getFunc() and true or false) end, tag)
    self.y = self.y - 30
    return cb
end

function Builder:Color(label, key, default, onChange)
    local button = CreateFrame("Button", nil, self.parent)
    button:SetSize(260, 24)
    button:SetPoint("TOPLEFT", 20, self.y)
    button:RegisterForClicks("AnyUp")

    local border = button:CreateTexture(nil, "BACKGROUND")
    border:SetSize(24, 24)
    border:SetPoint("LEFT")
    border:SetColorTexture(0.19, 0.35, 0.31, 1)
    local swatch = button:CreateTexture(nil, "ARTWORK")
    swatch:SetSize(20, 20)
    swatch:SetPoint("CENTER", border)
    local text = button:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    text:SetPoint("LEFT", border, "RIGHT", 10, 0)
    text:SetText(label)
    text:SetTextColor(unpack(LABEL))

    local function Get()
        local c = MonkStaggerBarDB.colors[key] or default
        return c.r, c.g, c.b
    end
    local function Set(r, g, b)
        MonkStaggerBarDB.colors[key] = { r = r, g = g, b = b }
        swatch:SetColorTexture(r, g, b)
        if onChange then onChange() end
    end

    button:SetScript("OnClick", function()
        local r, g, b = Get()
        local function OnSwatch()
            Set(ColorPickerFrame:GetColorRGB())
        end
        local function OnCancel(previous)
            if previous then Set(previous.r, previous.g, previous.b) else Set(r, g, b) end
        end
        if ColorPickerFrame.SetupColorPickerAndShow then
            ColorPickerFrame:SetupColorPickerAndShow({
                swatchFunc = OnSwatch, cancelFunc = OnCancel,
                r = r, g = g, b = b, hasOpacity = false,
            })
        else
            ColorPickerFrame.func = OnSwatch
            ColorPickerFrame.hasOpacity = false
            ColorPickerFrame.cancelFunc = OnCancel
            ColorPickerFrame:SetColorRGB(r, g, b)
            ColorPickerFrame:Show()
        end
    end)

    Register(function() swatch:SetColorTexture(Get()) end)
    self.y = self.y - 32
    return button
end

function Builder:Dropdown(label, options, getFunc, setFunc)
    local text = self.parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    text:SetPoint("TOPLEFT", 20, self.y)
    text:SetText(label)
    text:SetTextColor(unpack(LABEL))
    local dd = Dropdown.Create(self.parent, nil, options, getFunc(), setFunc, 220)
    dd:SetPoint("TOPLEFT", 20, self.y - 22)
    Register(function() dd:SetSelectedValue(getFunc()) end)
    self.y = self.y - 58
    return dd
end

function Builder:Button(label, width, onClick)
    local btn = CreateFrame("Button", nil, self.parent, "UIPanelButtonTemplate")
    btn:SetSize(width, 24)
    btn:SetPoint("TOPLEFT", 20, self.y)
    btn:SetText(label)
    btn:SetScript("OnClick", onClick)
    self.y = self.y - 34
    return btn
end

-- Ratio slider stored as a 0..1 fraction, shown as a percentage.
function Builder:Ratio(label, key, default, minVal, maxVal, step, onChange)
    return self:Slider(label, minVal, maxVal, step,
        function() return (MonkStaggerBarDB[key] or default) * 100 end,
        function(v)
            MonkStaggerBarDB[key] = v / 100
            if onChange then onChange() end
        end)
end

local function Call(name)
    return function() if addon[name] then addon[name]() end end
end

---------------------------------------------------------------------------
-- Sections
---------------------------------------------------------------------------
local textureItems = {
    { text = "Default", value = "Interface\\TargetingFrame\\UI-StatusBar" },
    { text = "Smooth",  value = "Interface\\Buttons\\UI-Listbox-Highlight" },
    { text = "Raid",    value = "Interface\\RaidFrame\\Raid-Bar-Hp-Fill" },
    { text = "Flat",    value = "Interface\\Buttons\\WHITE8X8" },
    { text = "Glaze",   value = "Interface\\ChatFrame\\ChatFrameBackground" },
}

local unlocked = false -- standalone unlock state (Layout Mode owns it when Luna is loaded)

local function HostLayoutAPI()
    local api = _G.LunaUITweaksAPI
    if api and api.SetLayoutMode and api.IsLayoutModeActive then return api end
end

local function BuildGeneral(b)
    local limits = addon.SIZE_LIMITS
    -- Position range covers the whole screen (UIParent can exceed 2000 units
    -- wide on ultrawide monitors or with a small UI scale).
    local maxX = math.max(1000, math.ceil(UIParent:GetWidth() / 2))
    local maxY = math.max(1000, math.ceil(UIParent:GetHeight() / 2))
    local function Layout() if addon.UpdateLayout then addon.UpdateLayout() end end

    b:Header("Position & Size")
    b:Slider("Width", limits.minWidth, limits.maxWidth, 1,
        function() return MonkStaggerBarDB.width end,
        function(v) MonkStaggerBarDB.width = v; Layout() end, "geometry")
    b:Slider("Height", limits.minHeight, limits.maxHeight, 1,
        function() return MonkStaggerBarDB.height end,
        function(v) MonkStaggerBarDB.height = v; Layout() end, "geometry")
    b:Slider("X Position", -maxX, maxX, 1,
        function() return MonkStaggerBarDB.x end,
        function(v) MonkStaggerBarDB.x = v; Layout() end, "geometry")
    b:Slider("Y Position", -maxY, maxY, 1,
        function() return MonkStaggerBarDB.y end,
        function(v) MonkStaggerBarDB.y = v; Layout() end, "geometry")

    local api = HostLayoutAPI()
    b:Check(api and "Unlock Frame (Layout Mode)" or "Unlock Frame",
        function()
            local host = HostLayoutAPI()
            if host then return host.IsLayoutModeActive() end
            return unlocked
        end,
        function(checked)
            local host = HostLayoutAPI()
            if host then
                host.SetLayoutMode(checked)
                return
            end
            unlocked = checked
            local frame = addon.Frame
            if frame then
                frame:EnableMouse(checked)
                if frame.resizeGrip then frame.resizeGrip:SetShown(checked) end
            end
        end, "lock")
    if api then
        b:Note("Layout Mode moves the bar with the other Luna frames. Resize with the Width and Height sliders.")
    else
        b:Note("Drag the bar to move it and use the corner grip to resize.")
    end

    b:Header("Behavior")
    b:Check("Hide While Flying",
        function() return MonkStaggerBarDB.hideWhileFlying end,
        function(checked)
            MonkStaggerBarDB.hideWhileFlying = checked
            if addon.CheckFlyingState then addon.CheckFlyingState(0, true) end
        end)
    b:Check("Hide Blizzard Resource Bar",
        function() return MonkStaggerBarDB.hideBlizzardResourceBar end,
        function(checked)
            MonkStaggerBarDB.hideBlizzardResourceBar = checked
            if checked then
                if addon.UpdateBlizzardResourceBar then addon.UpdateBlizzardResourceBar() end
            else
                print("|cff00ff00Class Resource Bar:|r Blizzard resource bar will be restored after /reload")
                ReloadUI()
            end
        end)
    b:Check("Limit Updates to 30/Second",
        function() return MonkStaggerBarDB.limitUpdates end,
        function(checked) MonkStaggerBarDB.limitUpdates = checked end)

    b:Header("Appearance")
    b:Dropdown("Bar Texture", textureItems,
        function() return MonkStaggerBarDB.barTexture or "Interface\\TargetingFrame\\UI-StatusBar" end,
        function(v)
            MonkStaggerBarDB.barTexture = v
            if addon.UpdateTextures then addon.UpdateTextures() end
        end)
end

-- Per-class sections, in the order shown in the standalone navigation.
local classSections = {
    { token = "DEATHKNIGHT", name = "Death Knight", build = function(b)
        b:Ratio("Rune Height %", "runeHeightRatio", 0.2, 0, 100, 1, Call("UpdateLayout"))
        b:Color("Runic Power Color", "runicPower", { r = 0, g = 0.82, b = 1 }, Call("UpdateRunicPower"))
        b:Color("Runes Ready Color", "runesReady", { r = 0.69, g = 0.38, b = 1 }, Call("UpdateRunes"))
        b:Color("Runes Recharging Color", "runesRecharging", { r = 0.4, g = 0.4, b = 0.4 }, Call("UpdateRunes"))
    end },
    { token = "DEMONHUNTER", name = "Demon Hunter", build = function(b)
        b:Color("Fury Bar Color", "fury", { r = 0.64, g = 0.19, b = 0.79 }, Call("UpdateFury"))
    end },
    { token = "DRUID", name = "Druid", build = function(b)
        b:Ratio("Bottom Bar Height %", "druidBottomRatio", 0.2, 10, 90, 5, Call("UpdateDruidLayout"))
        b:Color("Rage Color", "rage", { r = 1, g = 0, b = 0 }, Call("UpdateDruidLayout"))
        b:Color("Energy Color", "energy", { r = 1, g = 1, b = 0 }, Call("UpdateDruidLayout"))
        b:Color("Mana Color", "mana", { r = 0, g = 0, b = 1 }, Call("UpdateDruidLayout"))
        b:Color("Astral Power Color", "astralPower", { r = 0, g = 0.5, b = 1 }, Call("UpdateDruidLayout"))
    end },
    { token = "EVOKER", name = "Evoker", build = function(b)
        b:Ratio("Mana Bar Height %", "evokerManaRatio", 0.2, 0, 100, 5, Call("OnLayoutUpdate"))
        b:Color("Essence Color", "essence", { r = 0.4, g = 0.8, b = 0.9 }, Call("UpdateEvokerResources"))
        b:Color("Mana Bar Color", "evokerMana", { r = 0, g = 0.5, b = 1 }, Call("UpdateEvokerResources"))
    end },
    { token = "HUNTER", name = "Hunter", build = function(b)
        b:Color("Focus Bar Color", "hunterFocus", { r = 1, g = 0.5, b = 0.25 }, Call("UpdateFocus"))
    end },
    { token = "MAGE", name = "Mage", build = function(b)
        b:Ratio("Mana Bar Height %", "mageManaRatio", 0.2, 0, 100, 5, Call("OnLayoutUpdate"))
        b:Color("Arcane Charges Color", "arcaneCharges", { r = 0.1, g = 0.5, b = 1 }, Call("UpdateMageResources"))
        b:Color("Mana Bar Color", "mageMana", { r = 0, g = 0, b = 1 }, Call("UpdateMageResources"))
    end },
    { token = "MONK", name = "Monk", build = function(b)
        b:Color("Stagger Light", "staggerLight", { r = 0, g = 1, b = 0 }, Call("UpdateStagger"))
        b:Color("Stagger Moderate", "staggerModerate", { r = 1, g = 1, b = 0 }, Call("UpdateStagger"))
        b:Color("Stagger Heavy", "staggerHeavy", { r = 1, g = 0, b = 0 }, Call("UpdateStagger"))
        b:Ratio("Mana Bar Height %", "monkManaRatio", 0.2, 0, 100, 5, Call("OnLayoutUpdate"))
        b:Ratio("WW Energy Height %", "windwalkerEnergyRatio", 0.2, 0, 100, 5, Call("OnLayoutUpdate"))
        b:Color("Chi Color", "chi", { r = 0.71, g = 1, b = 0.92 }, Call("UpdateMonkLayout"))
        b:Color("Mana Color", "monkMana", { r = 0, g = 0.5, b = 1 }, Call("UpdateMonkLayout"))
    end },
    { token = "PALADIN", name = "Paladin", build = function(b)
        b:Ratio("Mana Bar Height %", "paladinManaRatio", 0.2, 0, 100, 5, Call("OnLayoutUpdate"))
        b:Color("Holy Power Color", "holyPower", { r = 1, g = 0.9, b = 0 }, Call("UpdatePaladinResources"))
        b:Color("Mana Bar Color", "paladinMana", { r = 0, g = 0, b = 1 }, Call("UpdatePaladinResources"))
    end },
    { token = "PRIEST", name = "Priest", build = function(b)
        b:Ratio("Mana Bar Height %", "priestManaRatio", 0.2, 0, 100, 5, Call("OnLayoutUpdate"))
        b:Color("Insanity Color", "insanity", { r = 0.4, g = 0, b = 0.8 }, Call("UpdatePriestResources"))
        b:Color("Mana Bar Color", "priestMana", { r = 0, g = 0, b = 1 }, Call("UpdatePriestResources"))
    end },
    { token = "ROGUE", name = "Rogue", build = function(b)
        b:Ratio("Energy Bar Height %", "rogueEnergyRatio", 0.2, 0, 100, 5, Call("OnLayoutUpdate"))
        b:Color("Combo Points Color", "comboPoints", { r = 1, g = 0.9, b = 0 }, Call("UpdateRogueResources"))
        b:Color("Energy Bar Color", "energy", { r = 1, g = 1, b = 0 }, Call("UpdateRogueResources"))
    end },
    { token = "SHAMAN", name = "Shaman", build = function(b)
        b:Ratio("Mana Bar Height %", "shamanManaRatio", 0.2, 0, 100, 5, Call("OnLayoutUpdate"))
        b:Color("Maelstrom Color", "maelstrom", { r = 0, g = 0.5, b = 1 }, Call("UpdateShamanResources"))
        b:Color("Mana Bar Color", "shamanMana", { r = 0, g = 0, b = 1 }, Call("UpdateShamanResources"))
    end },
    { token = "WARLOCK", name = "Warlock", build = function(b)
        b:Ratio("Mana Bar Height %", "warlockManaRatio", 0.2, 0, 100, 5, Call("OnLayoutUpdate"))
        b:Color("Soul Shard Color", "warlockShards", { r = 0.58, g = 0.51, b = 0.79 }, Call("UpdateWarlockResources"))
        b:Color("Mana Bar Color", "warlockMana", { r = 0, g = 0, b = 1 }, Call("UpdateWarlockResources"))
    end },
    { token = "WARRIOR", name = "Warrior", build = function(b)
        b:Ratio("Shield Block Height %", "warriorShieldBlockRatio", 0.2, 10, 90, 5, Call("OnLayoutUpdate"))
        b:Color("Rage Bar Color", "rage", { r = 1, g = 0, b = 0 }, Call("UpdateRage"))
        b:Color("Shield Block Color", "shieldBlock", { r = 0.2, g = 0.55, b = 1 }, Call("UpdateShieldBlock"))
    end },
}

-- WoW Forever: one section for every class (see Forever.lua)
local foreverSection = { token = "FOREVER", name = "Resources", build = function(b)
    local function Refresh() if addon.OnLayoutUpdate then addon.OnLayoutUpdate() end end
    b:Ratio("Combo Point Height %", "foreverComboRatio", 0.5, 10, 80, 5, Refresh)
    b:Ratio("Druid Form Mana Height %", "foreverDruidManaRatio", 0.2, 10, 80, 5, Refresh)
    b:Check("Show Mana in Bear/Cat Form (Druid)",
        function() return MonkStaggerBarDB.foreverShowDruidMana end,
        function(v) MonkStaggerBarDB.foreverShowDruidMana = v; Refresh() end)
    b:Check("Show Energy Tick Spark",
        function() return MonkStaggerBarDB.foreverEnergyTick end,
        function(v) MonkStaggerBarDB.foreverEnergyTick = v; Refresh() end)
    b:Check("Show Five Second Rule Spark (Mana)",
        function() return MonkStaggerBarDB.foreverFiveSecondRule end,
        function(v) MonkStaggerBarDB.foreverFiveSecondRule = v; Refresh() end)
    local update = Call("UpdateForeverResources")
    b:Color("Mana Color", "mana", { r = 0, g = 0, b = 1 }, update)
    b:Color("Rage Color", "rage", { r = 1, g = 0, b = 0 }, update)
    b:Color("Energy Color", "energy", { r = 1, g = 1, b = 0 }, update)
    b:Color("Combo Points Color", "comboPoints", { r = 1, g = 0.9, b = 0 }, update)
end }

local function CurrentSection()
    if addon.isForever then return foreverSection end
    local _, token = UnitClass("player")
    for _, section in ipairs(classSections) do
        if section.token == token then return section end
    end
end

local function SectionList()
    if addon.isForever then return { foreverSection } end
    return classSections
end

---------------------------------------------------------------------------
-- Scrolling content area
---------------------------------------------------------------------------
-- Returns a scroll frame whose child is sized to its content by `fill(builder)`.
local function CreateScrollPage(parent, fill, startY)
    local scroll = CreateFrame("ScrollFrame", nil, parent)
    scroll:SetAllPoints()
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(CONTENT_WIDTH + 60, 10)
    scroll:SetScrollChild(child)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        local maxScroll = math.max(0, child:GetHeight() - self:GetHeight())
        self:SetVerticalScroll(math.max(0, math.min(maxScroll, self:GetVerticalScroll() - delta * 40)))
    end)
    local b = NewBuilder(child, startY)
    fill(b)
    child:SetHeight(-b.y + 20)

    -- Slim scrollbar so clipped content is discoverable.
    local bar = CreateFrame("Slider", nil, scroll)
    bar:SetPoint("TOPRIGHT", scroll, "TOPRIGHT", -2, -2)
    bar:SetPoint("BOTTOMRIGHT", scroll, "BOTTOMRIGHT", -2, 2)
    bar:SetWidth(8)
    bar:SetOrientation("VERTICAL")
    bar:SetValueStep(1)
    bar:SetThumbTexture("Interface\\Buttons\\WHITE8X8")
    bar:GetThumbTexture():SetSize(6, 30)
    bar:GetThumbTexture():SetVertexColor(unpack(ACCENT))
    local barTrack = bar:CreateTexture(nil, "BACKGROUND")
    barTrack:SetAllPoints()
    barTrack:SetColorTexture(0.15, 0.2, 0.24, 1)
    local function SyncBar()
        local range = math.max(0, child:GetHeight() - scroll:GetHeight())
        bar.syncing = true
        bar:SetMinMaxValues(0, range)
        bar:SetValue(scroll:GetVerticalScroll())
        bar.syncing = false
        bar:SetShown(range > 0)
    end
    bar:SetScript("OnValueChanged", function(_, value)
        if not bar.syncing then scroll:SetVerticalScroll(value) end
    end)
    scroll:SetScript("OnVerticalScroll", function(self, offset)
        if not bar.syncing then bar.syncing = true; bar:SetValue(offset); bar.syncing = false end
    end)
    scroll:SetScript("OnSizeChanged", SyncBar)
    scroll:HookScript("OnShow", SyncBar)
    return scroll, child
end

---------------------------------------------------------------------------
-- Panel setup (shared). opts.mode: "host" or "standalone"
---------------------------------------------------------------------------
function addon.ConfigSetup(panel, navBtn, window, opts)
    local mode = opts and opts.mode or "host"
    panel:HookScript("OnShow", function() addon.RefreshConfig() end)

    if mode == "host" then
        -- One scroll: General, then the current class.
        CreateScrollPage(panel, function(b)
            b:Button("Open full config (all classes)", 240, function() addon.OpenConfig() end)
            BuildGeneral(b)
            local section = CurrentSection()
            if section then
                b:Header(section.name)
                section.build(b)
            end
        end, -8)
        return
    end

    -- Standalone: navigation on the left, one scroll page per entry
    local nav = CreateFrame("Frame", nil, panel)
    nav:SetPoint("TOPLEFT")
    nav:SetPoint("BOTTOMLEFT")
    nav:SetWidth(150)
    local divider = panel:CreateTexture(nil, "ARTWORK")
    divider:SetPoint("TOPLEFT", nav, "TOPRIGHT", 4, 0)
    divider:SetPoint("BOTTOMLEFT", nav, "BOTTOMRIGHT", 4, 0)
    divider:SetWidth(1)
    divider:SetColorTexture(0.19, 0.25, 0.29, 1)
    local content = CreateFrame("Frame", nil, panel)
    content:SetPoint("TOPLEFT", nav, "TOPRIGHT", 10, 0)
    content:SetPoint("BOTTOMRIGHT")

    local entries = { { name = "General", build = BuildGeneral } }
    for _, section in ipairs(SectionList()) do
        entries[#entries + 1] = { name = section.name, build = section.build, token = section.token }
    end

    local _, playerToken = UnitClass("player")
    local pages, buttons = {}, {}
    local function Select(entry)
        for _, e in ipairs(entries) do
            if pages[e] then pages[e]:Hide() end
            buttons[e].selected = false
            buttons[e]:RefreshTheme()
        end
        if not pages[entry] then
            pages[entry] = CreateScrollPage(content, entry.build, -4)
            Theme.SkinTree(pages[entry])
        end
        pages[entry]:Show()
        buttons[entry].selected = true
        buttons[entry]:RefreshTheme()
        addon.RefreshConfig()
    end

    for i, entry in ipairs(entries) do
        local btn = CreateFrame("Button", nil, nav)
        btn:SetSize(140, 26)
        btn:SetPoint("TOPLEFT", 0, -(i - 1) * 28)
        btn.text = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        btn.text:SetPoint("LEFT", 12, 0)
        local label = entry.name
        if not addon.isForever and entry.token == playerToken then
            label = label .. "  |cff59e6c2*|r"
        end
        btn.text:SetText(label)
        Theme.Navigation(btn)
        btn:RefreshTheme()
        btn:SetScript("OnClick", function() Select(entry) end)
        buttons[entry] = btn
    end

    Select(entries[1])
end

---------------------------------------------------------------------------
-- Standalone window
---------------------------------------------------------------------------
local configWindow

local function CreateWindow()
    local WIDTH, HEIGHT = 760, 660
    configWindow = CreateFrame("Frame", "ClassResourceBarConfigWindow", UIParent)
    configWindow:SetSize(WIDTH, HEIGHT)
    local function FitToScreen()
        local w, h = UIParent:GetSize()
        if w and h and w > 0 and h > 0 then
            configWindow:SetScale(math.min(1, (w - 24) / WIDTH, (h - 24) / HEIGHT))
        end
    end
    configWindow:HookScript("OnShow", FitToScreen)
    configWindow:RegisterEvent("DISPLAY_SIZE_CHANGED")
    configWindow:RegisterEvent("UI_SCALE_CHANGED")
    FitToScreen()
    configWindow:SetClampedToScreen(true)
    Theme.Window(configWindow, "CLASS RESOURCE BAR")
    configWindow:SetPoint("CENTER")
    configWindow:SetMovable(true)
    configWindow:EnableMouse(true)
    configWindow:SetFrameStrata("DIALOG")
    -- Escape closes through our own key handler. UISpecialFrames would make
    -- Blizzard's CloseAllWindows read an addon-written entry and taint it.
    -- SetPropagateKeyboardInput is blocked in combat, and a keyboard-enabled frame
    -- that doesn't propagate swallows every keybind. So the keyboard is only ever
    -- switched on out of combat, and is off if the window is hidden when a fight
    -- starts; opened mid-fight, Escape starts working once combat ends.
    local function EnableKeys()
        if InCombatLockdown() then return end
        configWindow:SetPropagateKeyboardInput(true)
        configWindow:EnableKeyboard(true)
    end
    configWindow:SetScript("OnKeyDown", function(self, key)
        if key ~= "ESCAPE" then return end
        if not InCombatLockdown() then self:SetPropagateKeyboardInput(false) end
        self:Hide()
    end)
    configWindow:HookScript("OnShow", EnableKeys)
    configWindow:RegisterEvent("PLAYER_REGEN_DISABLED")
    configWindow:RegisterEvent("PLAYER_REGEN_ENABLED")
    configWindow:SetScript("OnEvent", function(self, event)
        if event == "PLAYER_REGEN_DISABLED" then
            -- Fires just before lockdown begins, so this is still allowed.
            if not self:IsShown() then self:EnableKeyboard(false) end
        elseif event == "PLAYER_REGEN_ENABLED" then
            if self:IsShown() then EnableKeys() end
        else
            FitToScreen()
        end
    end)
    configWindow:RegisterForDrag("LeftButton")
    configWindow:SetScript("OnDragStart", configWindow.StartMoving)
    configWindow:SetScript("OnDragStop", configWindow.StopMovingOrSizing)

    local content = CreateFrame("Frame", nil, configWindow)
    content:SetPoint("TOPLEFT", 12, -52)
    content:SetPoint("BOTTOMRIGHT", -12, 18)
    addon.ConfigSetup(content, nil, configWindow, { mode = "standalone" })
    Theme.SkinTree(configWindow)
    configWindow:Hide()
end

function addon.OpenConfig()
    if not MonkStaggerBarDB then return end
    if not configWindow then CreateWindow() end
    configWindow:Show()
end

function addon.ToggleConfig()
    if configWindow and configWindow:IsShown() then
        configWindow:Hide()
    else
        addon.OpenConfig()
    end
end

---------------------------------------------------------------------------
-- Registration (called from Core on ADDON_LOADED, after the DB exists)
---------------------------------------------------------------------------
function addon.RegisterConfigIntegrations()
    -- Blizzard Settings > AddOns entry that opens the standalone window
    if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
        local settingsFrame = CreateFrame("Frame")
        settingsFrame:SetScript("OnShow", function(self)
            self:Hide()
            if SettingsPanel then HideUIPanel(SettingsPanel) end
            addon.OpenConfig()
        end)
        local category = Settings.RegisterCanvasLayoutCategory(settingsFrame, "Class Resource Bar")
        category.ID = addonName
        Settings.RegisterAddOnCategory(category)
    end

    -- LunaUITweaks config tab. The host calls setup unprotected, so guard it.
    local api = _G.LunaUITweaksAPI
    if api and api.RegisterConfigPanel then
        api.RegisterConfigPanel("classResourceBar", "Class Resource Bar",
            "Interface\\AddOns\\ClassResourceBar\\MonkStaggerBarIcon.png",
            function(panel, navBtn, window)
                local ok, err = pcall(addon.ConfigSetup, panel, navBtn, window, { mode = "host" })
                if not ok then
                    local fs = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                    fs:SetPoint("TOPLEFT", 20, -20)
                    fs:SetText("Class Resource Bar config failed to load. Use /msb instead.")
                    geterrorhandler()(err)
                end
            end)
    end
end
