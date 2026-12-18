-- Appearance lives in AddOns options; Edit Mode handles layout and group visibility.
local addonName, ns = ...
local L = ns.L
local A = ns.Appearance
local Gauge = ns.ShieldGauge
local O = {}
ns.Options = O
local db, callbacks, panel, canvas, category, picker, pickerSession, minimapButton
local WHITE = "Interface\\Buttons\\WHITE8x8"
local colorGroups = { bar = { "absorb", "duration" }, text = { "labels", "numbers", "ready", "cross" } }
local styles = { { "classic", "Classic" }, { "smooth", "Smooth" }, { "liquid", "Liquid" }, { "potion", "Potion (Simple)" }, { "potion_ornate", "Potion (Ornate)" } }

local function Label(parent, text, size, x, y, colorKey, role)
    local label = parent:CreateFontString(nil, "OVERLAY")
    label:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", size, colorKey and "OUTLINE" or "")
    if colorKey then label:SetShadowOffset(1, -1) end
    label:SetPoint("TOPLEFT", x, y)
    label:SetText(L[text])
    if colorKey then
        A.Text(label, colorKey)
        A.DisplayText(label, role or (colorKey == "numbers" and "number" or "label"), colorKey == "ready" and "weakenedSoul" or "shield")
    end
    return label
end

function O.Tooltip(widget, title, description)
    widget:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L[title])
        GameTooltip:AddLine(L[type(description) == "function" and description() or description], 1, 1, 1, true)
        GameTooltip:Show()
    end)
    widget:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

function O.ClosePicker()
    pickerSession = nil
    if picker then picker:Hide(); picker = nil end
end

function O.IsChoosingColor()
    return pickerSession ~= nil and picker ~= nil and picker:IsShown()
end

local function CanChange()
    return not InCombatLockdown() and panel and panel:IsVisible()
end

local function ChooseColor(group)
    if not CanChange() then return end
    if not ColorPickerFrame and C_AddOns and C_AddOns.LoadAddOn then C_AddOns.LoadAddOn("Blizzard_ColorPickerUI") end
    local frame = ColorPickerFrame
    if not frame or not frame.SetupColorPickerAndShow then callbacks.print("The game color picker is not available."); return end
    O.ClosePicker()
    local session, previous, preset = {}, {}, db.appearance.preset
    picker, pickerSession = frame, session
    for _, key in ipairs(colorGroups[group]) do previous[key] = { A.Color(key) } end
    local mainKey = group == "bar" and "absorb" or "numbers"
    local r, g, b = A.Color(mainKey)
    frame:SetupColorPickerAndShow({ r = r, g = g, b = b, hasOpacity = false,
        swatchFunc = function()
            if pickerSession ~= session or not CanChange() then return end
            local red, green, blue = frame:GetColorRGB()
            for _, key in ipairs(colorGroups[group]) do db.appearance.colors[key] = { red, green, blue } end
            db.appearance.preset = "Custom"
            A.Apply(); O.Refresh()
        end,
        cancelFunc = function()
            if pickerSession ~= session or not CanChange() then return end
            for key, color in pairs(previous) do db.appearance.colors[key] = color end
            db.appearance.preset = preset
            A.Apply(); O.Refresh()
            pickerSession = nil
        end,
    })
end

local function Button(caption, x, y, width, action)
    local button = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    button:SetSize(width, 26); button:SetPoint("TOPLEFT", x, y)
    button:SetText(L[caption])
    button:SetScript("OnClick", function() if CanChange() then action() end end)
    panel.widgets[#panel.widgets + 1] = button
    return button
end

local function Dropdown(caption, y, choices, getter, setter, description)
    Label(panel, caption, 13, 20, y - 7)
    local dropdown = CreateFrame("DropdownButton", nil, panel, "WowStyle1DropdownTemplate")
    dropdown:SetWidth(220); dropdown:SetPoint("TOPLEFT", 200, y)
    dropdown:SetupMenu(function(_, root)
        for _, choice in ipairs(choices) do
            local value, text = choice[1], choice[2]
            root:CreateRadio(L[text], function() return getter() == value end, function()
                if not CanChange() then return end
                O.ClosePicker(); setter(value); O.Refresh()
            end)
        end
    end)
    panel.widgets[#panel.widgets + 1] = dropdown
    O.Tooltip(dropdown, caption, description)
    return dropdown
end

function O.Refresh()
    if not panel then return end
    panel.palette:SetDefaultText(L["Choose a palette"])
    panel.style:GenerateMenu(); panel.palette:GenerateMenu()
    panel.shieldDisplay:GenerateMenu()
    panel.addonIcon:SetDefaultText(L[A.AddonIconName()])
    panel.addonIcon:GenerateMenu()
    panel.barColor.swatch:SetColorTexture(A.Color("absorb"))
    panel.textColor.swatch:SetColorTexture(A.Color("numbers"))
    panel.groupFrames:SetChecked(db.groupFrames.enabled)
    panel.executeEnabled:SetChecked(db.executeEnabled)
    local gaugeStyle = Gauge.IsGauge(db.appearance.shieldDisplay)
    local ready = db.groupOptions.weakenedSoul
    local sampleScale = math.min(1, (gaugeStyle and 248 or 376) / A.ReadyGeometry(ready, 1).width)
    local sampleRight = A.ReadyGeometry(ready, sampleScale).contentWidth / 2
    if gaugeStyle then sampleRight = sampleRight + 65 end
    for _, entry in ipairs({ {panel.sampleReadyLabel, "label"}, {panel.sampleReadyNumber, "number"}, {panel.sampleReadyIcon, "icon"} }) do
        A.PlaceReadyPart(entry[1], entry[2], ready, panel.sample, "TOP", sampleRight, -40, sampleScale)
    end
    panel.sampleReadyLabel:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", ready.fontSize * sampleScale, "OUTLINE")
    panel.sampleReadyNumber:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 18 * ready.fontSize / 16 * sampleScale, "OUTLINE")
    panel.sampleReadyIcon:SetShown(ready.enabled and ready.showIcon)
    panel.sampleReadyCross:SetShown(ready.enabled and ready.showIcon and ready.crossIcon)
    panel.sampleReadyCross:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", ready.iconSize * 1.1 * sampleScale, "OUTLINE")
    panel.sampleReadyLabel:SetShown(ready.enabled); panel.sampleReadyNumber:SetShown(ready.enabled)
    A.UpdateTextVisibility()
    panel.layoutAbsorbPreview(gaugeStyle)
    panel.groupOthers:SetChecked(ns.Native.ShowsOthers())
    panel.groupCorner:SetDefaultText(L[({ tl = "Top left", tr = "Top right", bl = "Bottom left", br = "Bottom right", c = "Center" })[db.groupFrames.corner]])
    panel.groupSize:SetDefaultText(string.format(L["%d px"], db.groupFrames.size))
    panel.groupTime:SetDefaultText(L[({ seconds = "Seconds (5s)", number = "Number (5)", icon = "Icon only" })[db.groupFrames.timeFormat]])
    panel.groupSoon:SetDefaultText(db.groupFrames.soonReady == 0 and L["Off"] or string.format(L[db.groupFrames.soonReady == 1 and "%d second" or "%d seconds"], db.groupFrames.soonReady))
    for _, widget in ipairs(panel.widgets) do widget:SetEnabled(not InCombatLockdown()) end
    panel.style:SetEnabled(not InCombatLockdown() and not gaugeStyle)
    panel.groupOthers:SetEnabled(not InCombatLockdown() and ns.Native.strategy ~= "all")
    panel.groupFrameNote:SetText(L[ns.Native.strategy == "all"
        and "Weakened Soul from every priest can be shown accurately."
        or "Other debuffs can look like another priest's Weakened Soul. Off by default to avoid false alerts."])
    panel.updateRaidPreview()
    panel.hint:SetText(L[InCombatLockdown() and "Appearance can be changed after combat."
        or "Your icon choice applies to all characters."])
end

local function EditLayout(toggle)
    if InCombatLockdown() then callbacks.print("Open Edit Mode after combat."); return end
    O.ClosePicker()
    ns.Shadowform.CancelPreview()
    if SettingsPanel and SettingsPanel:IsShown() then HideUIPanel(SettingsPanel) end
    if toggle then callbacks.toggleEdit() else callbacks.edit() end
end

local function Check(caption, x, y, action, description, hitWidth)
    local check = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
    check:SetSize(26, 26); check:SetPoint("TOPLEFT", x, y)
    check:SetHitRectInsets(0, -(ns.IsEnglish and (hitWidth or 200) or 374), 0, 0)
    local captionText = Label(check, caption, 12, 30, -6)
    if not ns.IsEnglish then captionText:SetWidth(360); captionText:SetJustifyH("LEFT") end
    panel.widgets[#panel.widgets + 1] = check
    check:SetScript("OnClick", function(self)
        if not CanChange() then return end
        action(self:GetChecked() and true or false)
        O.Refresh()
    end)
    O.Tooltip(check, caption, description)
    return check
end

local function SetMinimapButtonShown(shown)
    db.showMinimapButton = shown
    if minimapButton then minimapButton:SetShown(shown) end
    if panel then panel.showMinimapButton:SetChecked(shown) end
end

local function BuildPage()
    local translatedOffset = ns.IsEnglish and 0 or 34
    canvas = CreateFrame("Frame", nil, UIParent)
    canvas:Hide()
    local scroll = CreateFrame("ScrollFrame", nil, canvas, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 0, -4)
    scroll:SetPoint("BOTTOMRIGHT", -28, ns.IsEnglish and 30 or 64)
    panel = CreateFrame("Frame", "PriestShieldTrackerOptions", scroll)
    panel:SetSize(560, 1140 + translatedOffset)
    scroll:SetScrollChild(panel)
    panel.widgets = {}
    Label(panel, "PriestShieldTracker", 22, 20, -16)
    local intro = Label(panel, "Choose your look here. Move and resize the display in Edit Mode.", 12, 20, -49)
    intro:SetWidth(400); intro:SetJustifyH("LEFT")
    panel.showMinimapButton = Check("Show minimap button", 16, -80, SetMinimapButtonShown,
        "Use the minimap button to open settings or Edit Mode.")
    local sample = CreateFrame("Frame", nil, panel)
    panel.sample = sample
    sample:SetPoint("TOPLEFT", 20, -112); sample:SetSize(400, 126)
    local backdrop = sample:CreateTexture(nil, "BACKGROUND")
    backdrop:SetAllPoints(); backdrop:SetColorTexture(0.025, 0.02, 0.04, 0.9)
    Label(sample, "Preview", 11, 12, -8)
    panel.sampleReadyLabel = Label(sample, "Shield Ready", 14, 150, -8, "ready")
    panel.sampleReadyNumber = Label(sample, "15.0", 14, 320, -8, "ready", "number")
    panel.sampleReadyIcon = sample:CreateTexture(nil, "ARTWORK")
    A.AttachAddonIcon(panel.sampleReadyIcon)
    panel.sampleReadyCross = Label(sample, "X", 22, 0, 0)
    panel.sampleReadyCross:ClearAllPoints(); panel.sampleReadyCross:SetPoint("CENTER", panel.sampleReadyIcon, "CENTER")
    A.Text(panel.sampleReadyCross, "cross")

    local meter = CreateFrame("StatusBar", nil, sample)
    meter:SetSize(376, 22); meter:SetPoint("TOPLEFT", 12, -66)
    meter:SetStatusBarTexture(WHITE); meter:SetMinMaxValues(0, 1500)
    A.Attach(meter, "absorb"); A.Layout(meter, 376, 22)
    meter.fluidDemo = true
    panel.previewAbsorb = meter
    local sampleGauge = Gauge.Create(sample)
    sampleGauge.root:SetPoint("TOPLEFT", sample, "TOPLEFT", 17, -24)
    local textLayer = CreateFrame("Frame", nil, meter)
    textLayer:SetAllPoints(); textLayer:SetFrameLevel(meter:GetFrameLevel() + 3)
    meter.absorbLabel = Label(textLayer, "Absorb", 12, 6, -4, "labels")
    local amount = Label(textLayer, "", 12, 315, -4, "numbers")
    local duration = CreateFrame("StatusBar", nil, sample)
    duration:SetSize(376, 3); duration:SetPoint("TOPLEFT", 12, -94)
    duration:SetStatusBarTexture(WHITE); duration:SetMinMaxValues(0, 30); duration:SetValue(22)
    A.Attach(duration, "duration")
    local durationLabel = Label(sample, "Shield expires in", 11, 12, -102, "labels")
    Label(sample, "22.0", 11, 347, -102, "numbers")
    local sampleStarted, sampleElapsed = GetTime(), 0
    local function UpdateSample(_, delta)
        if delta then
            sampleElapsed = sampleElapsed + delta
            if sampleElapsed < 0.05 then return end
            sampleElapsed = 0
        end
        local remaining = math.max(0, 15 - (GetTime() - sampleStarted) % 15.8)
        panel.sampleReadyNumber:SetFormattedText("%.1f", remaining)
        local value = 1400 - math.floor((GetTime() % 12) / 2) * 180
        local maximum = db.groupOptions.shield.healthScale and 3000 or 1400
        if Gauge.IsGauge(db.appearance.shieldDisplay) then
            Gauge.SetValue(sampleGauge, maximum, value)
        else
            meter:SetMinMaxValues(0, maximum)
            A.SetValue(meter, value); amount:SetFormattedText("%.0f", value)
        end
    end
    panel.layoutAbsorbPreview = function(gaugeStyle)
        local x = gaugeStyle and 140 or 12
        duration:ClearAllPoints(); duration:SetPoint("TOPLEFT", sample, "TOPLEFT", x, -94)
        duration:SetWidth(388 - x)
        durationLabel:ClearAllPoints(); durationLabel:SetPoint("TOPLEFT", sample, "TOPLEFT", x, -102)
        meter:SetShown(not gaugeStyle)
        sampleGauge.root:SetShown(gaugeStyle)
        if gaugeStyle then Gauge.Layout(sampleGauge, db.appearance.shieldDisplay, 94, 11) end
        UpdateSample()
    end
    UpdateSample()
    sample:SetScript("OnUpdate", UpdateSample)
    sample:SetScript("OnShow", function() sampleStarted, sampleElapsed = GetTime(), 0; UpdateSample() end)
    local appearanceRule = panel:CreateTexture(nil, "ARTWORK")
    appearanceRule:SetPoint("TOPLEFT", 20, -250); appearanceRule:SetSize(400, 1)
    appearanceRule:SetColorTexture(0.5, 0.4, 0.7, 0.55)
    Label(panel, "Appearance", 18, 20, -266)
    panel.shieldDisplay = Dropdown("Shield display", -294, Gauge.choices, function() return db.appearance.shieldDisplay end,
        callbacks.shieldDisplay,
        "Choose a bar or a gauge for your remaining absorption. Use Edit Mode to move and resize the gauge.")
    panel.style = Dropdown("Bar style", -332, styles, function() return db.appearance.style end,
        function(value) db.appearance.style = value; A.Apply() end,
        "Choose a bar style. The preview shows your choice.")
    local palettes = {}
    for _, name in ipairs(A.presetNames) do palettes[#palettes + 1] = { name, name } end
    palettes[#palettes + 1] = { "Random", "Random" }
    panel.palette = Dropdown("Color palette", -370, palettes, function() return db.appearance.preset end,
        function(value) A.Preset(value) end,
        "Choose matching bar and text colors. You can adjust them with Bar color and Text color.")
    Label(panel, "Custom colors", 13, 20, -415)
    panel.barColor = Button("Bar color", 200, -408, 105, function() ChooseColor("bar") end)
    panel.textColor = Button("Text color", 315, -408, 105, function() ChooseColor("text") end)
    O.Tooltip(panel.barColor, "Bar color", "Change the fill color of both your absorb bar and shield expiration bar.")
    O.Tooltip(panel.textColor, "Text color", "Change the labels, numbers, Shield Ready text, and crossed-out shield mark together.")
    for _, button in ipairs({ panel.barColor, panel.textColor }) do
        button.swatch = button:CreateTexture(nil, "OVERLAY")
        button.swatch:SetSize(12, 12); button.swatch:SetPoint("LEFT", 5, 0)
    end
    local contentOffset = translatedOffset + 160
    local function Section(caption, y)
        local rule = panel:CreateTexture(nil, "ARTWORK")
        rule:SetPoint("TOPLEFT", 20, y + 16); rule:SetSize(400, 1)
        rule:SetColorTexture(0.5, 0.4, 0.7, 0.55)
        local heading = Label(panel, caption, 18, 20, y)
        panel.sections = panel.sections or {}
        panel.sections[caption] = { heading = heading, divider = rule }
    end
    Section("Party and raid frames", -482)
    local function UpdateGroupFrameSettings()
        ns.GroupFrames.Configure()
        callbacks.layout()
    end
    panel.groupFrames = Check("Show Weakened Soul icons", 16, -514, function(value)
        db.groupFrames.enabled = value
        UpdateGroupFrameSettings()
    end,
        "Show Weakened Soul on Blizzard party and raid frames after you shield someone. The countdown shows when they can receive another shield.")
    panel.groupOthers = Check("Include other priests", ns.IsEnglish and 260 or 16, -354 - contentOffset, function(value)
        db.groupFrames.showOthers = value
        UpdateGroupFrameSettings()
    end,
        function()
            if ns.Native.strategy == "all" then
                return "Weakened Soul from every priest is already included accurately. Yours have a red border; other priests' have a purple border."
            end
            return "Also show Weakened Soul from other priests, with a purple border. Yours have a red border. Off by default because some other debuffs can look like their Weakened Soul."
        end, 160)
    panel.groupFrameNote = Label(panel, "", 11, 20, -387 - contentOffset)
    panel.groupFrameNote:SetWidth(400); panel.groupFrameNote:SetJustifyH("LEFT")
    panel.groupCorner = Dropdown("Icon position", -428 - contentOffset,
        { { "tr", "Top right" }, { "tl", "Top left" }, { "br", "Bottom right" }, { "bl", "Bottom left" }, { "c", "Center" } },
        function() return db.groupFrames.corner end, function(value) db.groupFrames.corner = value; ns.GroupFrames.Configure() end,
        "Choose the corner or center of each party or raid frame where the Weakened Soul icon appears.")
    panel.groupSize = Dropdown("Icon size", -464 - contentOffset, { { 12, "12 px" }, { 16, "16 px" }, { 20, "20 px" }, { 24, "24 px" }, { 32, "32 px" } },
        function() return db.groupFrames.size end, function(value) db.groupFrames.size = value; ns.GroupFrames.Configure() end,
        "Set the size of the Weakened Soul icons on party and raid frames. The sample frames below update immediately.")
    panel.groupTime = Dropdown("Countdown", -500 - contentOffset, { { "seconds", "Seconds (5s)" }, { "number", "Number (5)" }, { "icon", "Icon only" } },
        function() return db.groupFrames.timeFormat end, function(value) db.groupFrames.timeFormat = value; ns.GroupFrames.Configure() end,
        "Show seconds with an s, just the number, or only the icon and its cooldown swipe.")
    panel.groupSoon = Dropdown("Turn green at", -536 - contentOffset, { { 0, "Off" }, { 1, "1 second" }, { 2, "2 seconds" }, { 3, "3 seconds" }, { 5, "5 seconds" } },
        function() return db.groupFrames.soonReady end, function(value) db.groupFrames.soonReady = value; ns.GroupFrames.Configure() end,
        "Turn the countdown text green when less than this much time remains before the player can receive another shield. Off keeps it white; Icon only hides the text.")
    Label(panel, "Raid frame preview", 14, 20, -582 - contentOffset)
    local raidSample = CreateFrame("Frame", nil, panel)
    raidSample:SetPoint("TOPLEFT", 20, -608 - contentOffset); raidSample:SetSize(400, 94)
    panel.raidPreview = {}
    for index, key in ipairs({ "mine", "others" }) do
        local card = CreateFrame("Frame", nil, raidSample)
        card:SetSize(190, 50); card:SetPoint("TOPLEFT", (index - 1) * 210, 0)
        local background = card:CreateTexture(nil, "BACKGROUND")
        background:SetAllPoints(); background:SetColorTexture(0.025, 0.025, 0.025, 1)
        local health = card:CreateTexture(nil, "ARTWORK")
        health:SetPoint("TOPLEFT", 1, -1); health:SetSize(188, 48)
        health:SetColorTexture(0.08, 0.3, 0.16, 1)
        Label(card, index == 1 and "Party member" or "Raid member", 11, 7, -8)
        Label(card, "100%", 10, 7, -30)
        Label(raidSample, index == 1 and "Your shield" or "Other priest", 11, (index - 1) * 210, -58)
        panel.raidPreview[key] = ns.Native.CreatePreview(card, key)
    end
    Label(raidSample, "Sample players and timers", 10, 0, -80)
    local sampleStarted, sampleElapsed = GetTime(), 0
    panel.updateRaidPreview = function()
        local remaining = 15 - ((GetTime() - sampleStarted) % 15)
        for _, handle in pairs(panel.raidPreview) do ns.Native.UpdatePreview(handle, remaining) end
    end
    raidSample:SetScript("OnUpdate", function(_, dt)
        sampleElapsed = sampleElapsed + dt
        if sampleElapsed < 0.1 then return end
        sampleElapsed = 0; panel.updateRaidPreview()
    end)
    Section("Shadow Word: Death", -896 - translatedOffset)
    panel.executeEnabled = Check("Enabled", 20, -768 - contentOffset, function(value)
        db.executeEnabled = value
        callbacks.layout()
    end, "Show the Shadow Word: Death glow on action buttons and cooldown manager icons.", 100)
    panel.executeNote = Label(panel, "Ignores resistances, absorbs, and damage reduction.", 11, 20, -804 - contentOffset)
    panel.executeNote:SetWidth(400); panel.executeNote:SetJustifyH("LEFT")
    panel.editButton = Button("Edit layout", 20, -852 - contentOffset, 190, EditLayout)
    panel.resetButton = Button("Reset appearance", 230, -852 - contentOffset, 190, function()
        O.ClosePicker(); db.appearance.style, db.appearance.shieldDisplay = "liquid", "bar"
        A.Preset("Soul")
        callbacks.layout(); O.Refresh()
    end)
    O.Tooltip(panel.editButton, "Edit layout", "Move and resize each personal display group. Click a group to turn it on or off with its Enabled checkbox.")
    O.Tooltip(panel.resetButton, "Reset appearance", "Restore the Liquid bar display and the Soul palette. Edit Mode settings stay as they are.")
    panel.addonIcon = Dropdown("Customize addon icon", -892 - contentOffset, A.iconChoices,
        A.GetAddonIcon, A.SetAddonIcon,
        "Choose the icon used by the minimap button and Shield Ready indicator")
    local iconPreview = panel:CreateTexture(nil, "ARTWORK")
    iconPreview:SetSize(22, 22)
    iconPreview:SetPoint("LEFT", panel.addonIcon, "RIGHT", 10, 0)
    A.AttachAddonIcon(iconPreview)
    panel.hint = Label(panel, "", 11, 20, -934 - contentOffset)
    -- Keep the version visible at the bottom of the pane while content scrolls.
    local version = C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(addonName, "Version")
        or (GetAddOnMetadata and GetAddOnMetadata(addonName, "Version")) or L["Unknown"]
    panel.version = Label(canvas, string.format(L["Version %s"], version), 10, 0, 0)
    panel.version:ClearAllPoints()
    panel.version:SetPoint("BOTTOMRIGHT", canvas, "BOTTOMRIGHT", -42, 10)
    panel.version:SetTextColor(0.65, 0.65, 0.65)
    if not ns.IsEnglish then
        panel.translationNote = Label(canvas, "Wording mistakes? Report them via a GitHub issue or CurseForge comment.", 10, 0, 0)
        panel.translationNote:ClearAllPoints()
        panel.translationNote:SetPoint("BOTTOMRIGHT", canvas, "BOTTOMRIGHT", -42, 30)
        panel.translationNote:SetWidth(400)
        panel.translationNote:SetJustifyH("RIGHT")
        panel.translationNote:SetTextColor(0.75, 0.75, 0.75)
    end
    panel:SetScript("OnShow", O.Refresh)
    local function ClosePage()
        O.ClosePicker(); ns.Shadowform.CancelPreview()
    end
    panel:SetScript("OnHide", ClosePage)
    canvas:SetScript("OnShow", O.Refresh)
    canvas:SetScript("OnHide", ClosePage)
    A.Apply()
end

function O.Open()
    if InCombatLockdown() then callbacks.print("Open settings after combat."); return end
    if not category then callbacks.print("AddOns options are not available on this client."); return end
    callbacks.prepare()
    Settings.OpenToCategory(category:GetID())
end

function O.Toggle()
    if panel and panel:IsVisible() and SettingsPanel and SettingsPanel:IsShown() then
        O.ClosePicker()
        ns.Shadowform.CancelPreview()
        HideUIPanel(SettingsPanel)
    else
        O.Open()
    end
end

local function BuildMinimapButton()
    if not Minimap then return end
    local button = CreateFrame("Button", "PriestShieldTrackerMinimapButton", Minimap)
    button:SetSize(32, 32); button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(Minimap:GetFrameLevel() + 5)
    minimapButton = button
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp", "MiddleButtonUp")
    button:RegisterForDrag("LeftButton")
    local icon = button:CreateTexture(nil, "BACKGROUND")
    icon:SetSize(18, 18)
    -- The ring texture opening is offset from the button center.
    icon:SetPoint("CENTER", button, "TOPLEFT", 17, -16.5)
    A.AttachAddonIcon(icon)
    local mask = button:CreateMaskTexture()
    mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(icon)
    icon:AddMaskTexture(mask)
    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetSize(54, 54); border:SetPoint("TOPLEFT")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    local function Position()
        local angle = math.rad(db.minimapAngle)
        local radius = Minimap:GetWidth() / 2 + 8
        button:ClearAllPoints()
        button:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
    end
    local function Drag()
        local x, y = GetCursorPosition()
        local cx, cy = Minimap:GetCenter()
        if not cx or not cy then return end
        local scale = Minimap:GetEffectiveScale()
        db.minimapAngle = math.deg(math.atan2(y / scale - cy, x / scale - cx)) % 360
        Position()
    end
    button:SetScript("OnMouseDown", function() button.dragged = false end)
    button:SetScript("OnDragStart", function()
        button.dragged = true; GameTooltip:Hide(); button:SetScript("OnUpdate", Drag)
    end)
    button:SetScript("OnDragStop", function() Drag(); button:SetScript("OnUpdate", nil) end)
    button:SetScript("OnClick", function(_, mouseButton)
        if button.dragged then button.dragged = false; return end
        if mouseButton == "RightButton" then
            EditLayout(true)
        elseif mouseButton == "LeftButton" then
            O.Toggle()
        elseif mouseButton == "MiddleButton" then
            GameTooltip:Hide()
            SetMinimapButtonShown(false)
        end
    end)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT"); GameTooltip:SetText("PriestShieldTracker")
        GameTooltip:AddLine(L["Left-click: Toggle settings"], 1, 1, 1)
        GameTooltip:AddLine(L["Right-click: Toggle Edit Mode"], 1, 1, 1)
        GameTooltip:AddLine(L["Middle-click: Hide minimap button"], 1, 1, 1)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    Position()
end

function O.Initialize(savedDB, actions)
    db, callbacks = savedDB, actions
    if type(db.minimapAngle) ~= "number" or db.minimapAngle ~= db.minimapAngle or math.abs(db.minimapAngle) == math.huge then db.minimapAngle = 200 end
    db.minimapAngle = db.minimapAngle % 360
    if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
        BuildPage()
        category = Settings.RegisterCanvasLayoutCategory(canvas, "PriestShieldTracker")
        Settings.RegisterAddOnCategory(category)
        O.Refresh()
    end
    BuildMinimapButton()
    SetMinimapButtonShown(db.showMinimapButton ~= false)
end
