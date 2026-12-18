local addonName, ns = ...
local L = ns.L
local Appearance = ns.Appearance
local Gauge = ns.ShieldGauge
local WHITE = "Interface\\Buttons\\WHITE8x8"
local FONT = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
local SHIELD_IDS = {
    [17] = true, [592] = true, [600] = true, [3747] = true,
    [6065] = true, [6066] = true, [10898] = true,
    [10899] = true, [10900] = true, [10901] = true,
}
local defaults = { x = 0, y = -145, width = 260, barHeight = 19, scale = 1, locked = true }
local groupDefaults = {
    weakenedSoul = { enabled = true, scale = 1, fontSize = 16, iconSize = 20, showIcon = true, crossIcon = true, invertCountdown = false, hideText = false, keepNumbers = true },
    shield = { enabled = true, scale = 1, fontSize = 12, hideText = false, keepNumbers = true, healthScale = false, gaugeSize = 200 },
    shadowform = ns.Shadowform.defaults,
}
local db, hud, bar, amountText, container, preview, liveRoot, auraRoot
local maximum, previousAmount, hasReference, previewStarted
local awaitingAbsorbReference, pendingShieldCast
local initialized, pendingLayout = false, false
local nativeFailure
local shieldButton, absorbLabel
local nativeParts, handles = {}, {}
local StopPreview, StartPreview
local absorbGate, absorbClip, timerFormatter
local liveGauge
local textRegions = {}
local nativeReadyCross, settingsPanel, selectedGroup = nil, nil, "weakenedSoul"
local focusedGroup
local ShowSettings, BeginEditing, EndEditing, OpenEditMode, CloseEditMode, SetupEditMode
local editModeActive, updatingControls = false, false
-- Group positions are offsets in HUD pixels. Text remains owned by its native aura
-- button even when its anchor is moved, so Blizzard still controls visibility.
local parts = {
    absorb = { title = "Absorb bar", point = "TOPLEFT", x = 0, y = -27, height = 19 },
    absorbLabel = { title = "Absorb label", point = "LEFT", relative = "absorb", relativePoint = "LEFT", x = 6, y = 0, width = 70, height = 18 },
    absorbAmount = { title = "Absorb number", point = "RIGHT", relative = "absorb", relativePoint = "RIGHT", x = -6, y = 0, width = 65, height = 18 },
    weakenedLabel = { title = "Shield Ready", point = "RIGHT", relativePoint = "TOPRIGHT", x = -26, y = -13, width = 112, height = 24 },
    weakenedTime = { title = "Debuff timer", point = "LEFT", relativePoint = "TOPRIGHT", x = -188, y = -13, width = 42, height = 24 },
    weakenedIcon = { title = "Shield unavailable", point = "LEFT", relative = "weakenedLabel", relativePoint = "RIGHT", x = 6, y = 0, width = 20, height = 20 },
    duration = { title = "Duration bar", point = "TOPLEFT", x = 0, y = -48, height = 3 },
    shieldLabel = { title = "Shield label", point = "TOPLEFT", x = 0, y = -56, width = 145, height = 18 },
    shieldTime = { title = "Shield timer", point = "TOPRIGHT", x = 0, y = -56, width = 70, height = 18 },
}

local function ReadyWidth()
    return Appearance.ReadyGeometry(db.groupOptions.weakenedSoul, 1).width
end

local function FontSize(size, group, role)
    local options = db.groupOptions[group]
    if role == "cross" then return options.iconSize * 1.1 * options.scale end
    return size * options.fontSize / groupDefaults[group].fontSize * options.scale
end
local groups = {
    weakenedSoul = { title = "Shield Ready and countdown", y = 0, height = 26, width = 188 },
    shield = { title = "Shield bars, text and countdown", y = -27, height = 47 },
    shadowform = { title = "Shadowform reminder", independent = true },
}
local groupPositions = { "weakenedSoul", "shield", "gauge", "shadowform" }

local function PositionKey(group)
    if group == "shield" and Gauge.IsGauge(db.appearance.shieldDisplay) then return "gauge" end
    return group
end

local function GaugeGeometry()
    local settings, offset = db.groupOptions.shield, db.groups.gauge
    return settings.gaugeSize * settings.scale, offset.x, 165 + offset.y
end

local function LayoutGauge()
    local settings = db.groupOptions.shield
    local style = db.appearance.shieldDisplay
    local active = Gauge.IsGauge(style)
    absorbGate:SetShown(settings.enabled and not active)
    liveGauge.root:SetShown(settings.enabled and active)
    if not active then return end
    local size, x, y = GaugeGeometry()
    local fontSize = FontSize(12, "shield", "number")
    local function Place(gauge)
        gauge.root:ClearAllPoints()
        gauge.root:SetPoint("CENTER", hud, "CENTER", x, y)
        Gauge.Layout(gauge, style, size, fontSize)
    end
    Place(liveGauge)
    if preview then Place(preview.gauge) end
end

local function PlacePart(region, key, relativeBar, relativeLabel)
    if not region then return end
    if not ns.CanAccessRegion(region) then pendingLayout = true; return end
    local spec = parts[key]
    local group = (key == "weakenedLabel" or key == "weakenedTime" or key == "weakenedIcon") and "weakenedSoul" or "shield"
    local offset = db.groups[group]
    local options, baseY = db.groupOptions[group], groups[group].y
    if group == "weakenedSoul" then
        local role = key == "weakenedTime" and "number" or (key == "weakenedIcon" and "icon" or "label")
        Appearance.PlaceReadyPart(region, role, options, hud, "TOPRIGHT", offset.x, offset.y - 13 * options.scale)
        return
    end
    if Gauge.IsGauge(db.appearance.shieldDisplay) and (key == "duration" or key == "shieldLabel" or key == "shieldTime") then
        local size, x, y = GaugeGeometry()
        local width = math.max(size, 195 * options.scale)
        y = y - size / 2 - 5 * options.scale
        region:ClearAllPoints()
        if key == "duration" then
            region:SetPoint("TOP", hud, "CENTER", x, y)
            region:SetSize(width, spec.height * options.scale)
        else
            local side = key == "shieldLabel" and -1 or 1
            region:SetPoint(spec.point, hud, "CENTER", x + side * width / 2, y - 8 * options.scale)
        end
        return
    end
    -- The absorb label and amount inherit movement through their bar anchor.
    local x, y = spec.relative and 0 or offset.x, spec.relative and 0 or offset.y
    local relative = spec.relative and (relativeBar or bar) or hud
    if spec.relative == "weakenedLabel" then relative = relativeLabel or nativeParts.weakenedLabel end
    if not ns.CanAccessRegion(relative) then pendingLayout = true; return end
    region:ClearAllPoints()
    local partX, partY = spec.x, spec.y
    if key == "duration" then partY = -27 - db.barHeight - 2 end
    if key == "shieldLabel" or key == "shieldTime" then partY = -27 - db.barHeight - 10 end
    partX = partX * options.scale
    partY = spec.relative and partY * options.scale or baseY + (partY - baseY) * options.scale
    region:SetPoint(spec.point, relative, spec.relativePoint or spec.point, partX + x, partY + y)
    if spec.height and not spec.width then
        region:SetSize(db.width * options.scale, (key == "absorb" and db.barHeight or spec.height) * options.scale)
    end
end

local function LayoutParts()
    LayoutGauge()
    PlacePart(absorbGate, "absorb")
    local clipScale = db.groupOptions.shield.scale
    absorbClip:SetSize(db.width * clipScale, db.barHeight * clipScale)
    PlacePart(bar, "absorb")
    PlacePart(absorbLabel, "absorbLabel")
    PlacePart(amountText, "absorbAmount")
    if not InCombatLockdown() then
        Appearance.UpdateTextVisibility()
        for key, region in pairs(nativeParts) do PlacePart(region, key) end
        for _, entry in ipairs(textRegions) do
            local size = FontSize(entry.size, entry.group, entry.role)
            if entry.applied ~= size then
                if ns.CanAccessRegion(entry.region) then
                    entry.region:SetFont(FONT, size, "OUTLINE")
                    entry.applied = size
                else pendingLayout = true end
            end
        end
        local ready = db.groupOptions.weakenedSoul
        for _, entry in ipairs({ { nativeParts.weakenedIcon, ready.showIcon }, { nativeReadyCross, ready.showIcon and ready.crossIcon } }) do
            if entry[1] then
                if ns.CanAccessRegion(entry[1]) then entry[1]:SetShown(entry[2])
                else pendingLayout = true end
            end
        end
    end
    if preview then
        for key in pairs(parts) do PlacePart(preview.parts[key], key, preview.absorb, preview.ws) end
    end
    local shieldScale = db.groupOptions.shield.scale
    bar.labelGap = 6 * shieldScale
    if preview then preview.absorb.labelGap = 6 * shieldScale end
    if bar.edge then bar.edge:SetSize(2 * shieldScale, db.barHeight * shieldScale) end
    if preview and preview.absorb.edge then preview.absorb.edge:SetSize(2 * shieldScale, db.barHeight * shieldScale) end
    Appearance.Layout(bar, db.width * shieldScale, db.barHeight * shieldScale)
    if preview then Appearance.Layout(preview.absorb, db.width * shieldScale, db.barHeight * shieldScale) end
    ns.Shadowform.Layout()
    for key, handle in pairs(handles) do
        local spec, offset = groups[key], db.groups[key]
        handle:ClearAllPoints()
        local options = db.groupOptions[key]
        if spec.independent then
            local frame = ns.Shadowform.GetFrame()
            handle:SetPoint("CENTER", frame, "CENTER"); handle:SetSize(frame:GetWidth(), frame:GetHeight())
        elseif key == "shield" and Gauge.IsGauge(db.appearance.shieldDisplay) then
            local size, x, y = GaugeGeometry()
            handle:SetPoint("CENTER", hud, "CENTER", x, y)
            handle:SetSize(size, size)
        else
            local point = spec.width and "TOPRIGHT" or "TOPLEFT"
            handle:SetPoint(point, hud, point, offset.x, spec.y + offset.y)
            local width = key == "weakenedSoul" and ReadyWidth() or db.width
            local height = key == "weakenedSoul" and math.max(26 * options.fontSize / 16, options.showIcon and options.iconSize + 6 or 0)
                or db.barHeight + 28
            handle:SetSize(width * options.scale, height * options.scale)
        end
        handle.disabledText:SetWidth(math.max(40, handle:GetWidth() - 12))
        -- Disabled groups stay selectable in Edit Mode so they can be enabled again.
        local available = key ~= "shadowform" or ns.Shadowform.IsLearned()
        handle:SetShown(not db.locked and available)
        handle.disabledText:SetShown(not db.locked and available and not options.enabled)
    end
    ns.Shadowform.Refresh()
    ns.Execute.Refresh()
end

local function Secret(value)
    return issecretvalue and issecretvalue(value) or false
end

local function Print(message)
    DEFAULT_CHAT_FRAME:AddMessage("|cffc8a0ffPriestShieldTracker:|r " .. L[message])
end

local function ClearGroupFocus()
    focusedGroup = nil
    for _, handle in pairs(handles) do
        if handle.selection then handle.selection:SetColorTexture(0.65, 0.45, 1, 0.18) end
    end
    if settingsPanel then settingsPanel:Hide() end
end

local function Text(parent, size, r, g, b, group, role)
    local text = parent:CreateFontString(nil, "OVERLAY")
    local applied = group and FontSize(size, group, role) or size
    text:SetFont(FONT, applied, "OUTLINE")
    if group then table.insert(textRegions, { region = text, size = size, group = group, role = role, applied = applied }) end
    text:SetTextColor(r or 1, g or 1, b or 1)
    if group then
        local key = group == "weakenedSoul" and (role == "cross" and "cross" or "ready")
            or (role == "number" and "numbers" or "labels")
        Appearance.Text(text, key)
        if role ~= "cross" then Appearance.DisplayText(text, role == "number" and "number" or "label", group) end
    end
    text:SetShadowOffset(1, -1)
    return text
end

local function BuildReadyIcon(parent)
    local icon = parent:CreateTexture(nil, "ARTWORK")
    Appearance.AttachAddonIcon(icon)
    local cross = Text(parent, 22, 1, 0.15, 0.15, "weakenedSoul", "cross")
    cross:SetPoint("CENTER", icon, "CENTER", 0, 0)
    cross:SetText("X")
    return icon, cross
end

local function NewBar(parent, height, r, g, b)
    local status = CreateFrame("StatusBar", nil, parent)
    status:SetHeight(height)
    status:SetStatusBarTexture(WHITE)
    status:SetStatusBarColor(r, g, b, 1)
    status:SetMinMaxValues(0, 1)
    status:SetValue(0)
    local background = status:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints()
    background:SetColorTexture(0.035, 0.025, 0.055, 0.85)
    status.background = background
    return status
end

local function BuildAbsorb(parent)
    local status = NewBar(parent, 19, 0.55, 0.28, 0.85)
    Appearance.Attach(status, "absorb")
    -- Keep readable text above the child frame that draws the liquid.
    local textLayer = CreateFrame("Frame", nil, status)
    textLayer:SetAllPoints(status)
    textLayer:SetFrameLevel(status:GetFrameLevel() + 3)
    local label = Text(textLayer, 11, 0.95, 0.91, 1, "shield")
    label:SetText(L["Absorb"])
    local amount = Text(textLayer, 12, 1, 1, 1, "shield", "number")
    -- Follow the native fill without inspecting its secret value or geometry.
    local edge = status:CreateTexture(nil, "OVERLAY")
    edge:SetColorTexture(1, 0.95, 1, 0.95)
    edge:SetSize(2, 19)
    edge:SetPoint("CENTER", status:GetStatusBarTexture(), "RIGHT", 0, 0)
    status.absorbLabel, status.amountText = label, amount
    status.edge = edge
    return status, label, amount
end

local function SetMaximum(value)
    maximum = value
    hasReference = true
    bar:SetMinMaxValues(0, value)
end

local function LearnReference(amount)
    if Secret(amount) then
        SetMaximum(amount) -- Native-only snapshot; never compare it or save it.
    elseif type(amount) == "number" and amount > 0 then
        SetMaximum(amount)
        db.reference = amount
    end
end

local function TrackShieldCast(event, unit, targetOrGUID, guidOrSpell, spellID)
    if Secret(unit) or unit ~= "player" then return end
    if event == "UNIT_SPELLCAST_SENT" then
        pendingShieldCast = nil
        if Secret(spellID) or not SHIELD_IDS[spellID] or Secret(targetOrGUID)
            or Secret(guidOrSpell) or type(guidOrSpell) ~= "string" then return end
        local name, realm
        if UnitName then name, realm = UnitName("player") end
        if Secret(name) or Secret(realm) or type(name) ~= "string" then return end
        local fullName = realm and realm ~= "" and name .. "-" .. realm or name
        if targetOrGUID == "player" or targetOrGUID == name or targetOrGUID == fullName then
            pendingShieldCast = { guid = guidOrSpell, started = GetTime() }
        end
    elseif pendingShieldCast and not Secret(targetOrGUID) and targetOrGUID == pendingShieldCast.guid then
        if event == "UNIT_SPELLCAST_SUCCEEDED" then
            pendingShieldCast.succeeded = true
            pendingShieldCast.sampleAt = GetTime() + 0.1
        else pendingShieldCast = nil end
    end
end

local function TimerOptions()
    if not timerFormatter then
        timerFormatter = C_StringUtil.CreateNumericRuleFormatter()
        timerFormatter:SetBreakpoints({
            { threshold = 0, format = "%.1f", step = 0.1, rounding = Enum.NumericRuleFormatRounding.Nearest },
        })
    end
    local binding = C_DurationUtil.CreateDurationTextBinding()
    binding:SetFormatter(timerFormatter)
    binding:SetUpdateInterval(0.05)
    return { binding = binding }
end

local function UpdateAbsorb(absorbChanged)
    if not initialized then return end
    local amount = UnitGetTotalAbsorbs("player")
    local capture = absorbChanged and awaitingAbsorbReference
    if pendingShieldCast then
        if GetTime() - pendingShieldCast.started > 2 then pendingShieldCast = nil
        elseif pendingShieldCast.succeeded then
            if pendingShieldCast.hasAmount or absorbChanged or GetTime() >= pendingShieldCast.sampleAt then
                local snapshot = amount
                if pendingShieldCast.hasAmount then snapshot = pendingShieldCast.amount end
                LearnReference(snapshot)
                awaitingAbsorbReference, pendingShieldCast = false, nil
            end
        elseif absorbChanged then
            pendingShieldCast.amount, pendingShieldCast.hasAmount = amount, true
        end
    end
    if capture then LearnReference(amount); awaitingAbsorbReference = false end
    if not Secret(amount) then
        if type(amount) ~= "number" then amount = 0 end
        -- Learn the total at application/increase, never lower the reference
        -- merely because damage depleted it. Secret values never enter the DB.
        if amount > 0 and ((previousAmount and amount > previousAmount)
            or (not previousAmount and (not hasReference or (not Secret(maximum) and amount > maximum)))) then
            LearnReference(amount)
        end
        previousAmount = amount
    else
        previousAmount = nil
    end
    local displayMaximum
    if db.groupOptions.shield.healthScale then
        displayMaximum = UnitHealthMax("player")
    else
        if not hasReference and Secret(amount) then
            -- Start from the first observed amount, even on a restricted reload.
            -- The first absorb event replaces a potentially empty login snapshot.
            SetMaximum(amount)
            awaitingAbsorbReference = true
        end
        displayMaximum = hasReference and maximum or 1
    end
    bar:SetMinMaxValues(0, displayMaximum)
    Appearance.SetValue(bar, amount)
    amountText:SetFormattedText("%.0f", amount)
    -- SetValue explicitly accepts secret inputs from tainted addon execution.
    -- A 0..1 native fill clips the display to nothing at zero, or full width
    -- for positive whole-point absorbs. Never evaluate or inspect that fill.
    absorbGate:SetValue(amount, Enum.StatusBarInterpolation and Enum.StatusBarInterpolation.Immediate)
    if liveGauge.root:IsShown() then Gauge.SetValue(liveGauge, displayMaximum, amount) end
end

local function PlaceHud()
    hud:SetSize(db.width, math.max(80, db.barHeight + 61))
    hud:SetScale(db.scale)
    hud:ClearAllPoints()
    hud:SetPoint("CENTER", UIParent, "CENTER", db.x, db.y)
end

local function Layout()
    if InCombatLockdown() then pendingLayout = true; return end
    pendingLayout = false
    PlaceHud()
    hud:EnableMouse(not db.locked)
    hud.moveHint:SetShown(not db.locked)
    hud.moveHandle:SetShown(not db.locked)
    LayoutParts()
    -- Configure native slots through their public API.
    if container then
        for _, key in ipairs({ "weakenedSoul", "shield" }) do
            local ok = pcall(container.SetAuraSlotEnabled, container, key, db.groupOptions[key].enabled)
            if not ok then pendingLayout = true end
        end
    end
end

local function NativeTimer(button, shield)
    -- All timer regions must belong to the aura button: Blizzard owns their
    -- visibility and countdown in combat. Never poll or hook its aura state.
    button:EnableMouse(false)
    button:SetSize(db.width, shield and 24 or 26)
    if shield then
        button:SetPoint("TOPLEFT", container, "TOPLEFT", 0, -48)
        button:SetPoint("TOPRIGHT", container, "TOPRIGHT", 0, -48)
        local duration = NewBar(button, 3, 0.63, 0.43, 0.94)
        Appearance.Attach(duration, "duration")
        duration:SetPoint("TOPLEFT")
        duration:SetPoint("TOPRIGHT")
        local label = Text(button, 11, 0.8, 0.77, 0.86, "shield")
        label:SetPoint("TOPLEFT", 0, -8)
        label:SetText(L["Shield expires in"])
        local countdown = Text(button, 11, 0.9, 0.86, 1, "shield", "number")
        countdown:SetPoint("TOPRIGHT", 0, -8)
        button:SetDurationBar(duration, { direction = Enum.StatusBarTimerDirection.RemainingTime })
        button:SetDurationText(countdown, TimerOptions())
        nativeParts.duration = duration
        nativeParts.shieldLabel = label
        nativeParts.shieldTime = countdown
        PlacePart(duration, "duration")
        PlacePart(label, "shieldLabel")
        PlacePart(countdown, "shieldTime")
        shieldButton = button
    else
        button:SetPoint("TOPLEFT", container, "TOPLEFT", 0, 0)
        button:SetPoint("TOPRIGHT", container, "TOPRIGHT", 0, 0)
        local name = Text(button, 16, 0.94, 0.88, 0.74, "weakenedSoul")
        name:SetJustifyH("RIGHT")
        name:SetText(L["Shield Ready"])
        local countdown = Text(button, 18, 0.94, 0.88, 0.74, "weakenedSoul", "number")
        countdown:SetJustifyH("LEFT")
        button:SetDurationText(countdown, TimerOptions())
        nativeParts.weakenedLabel = name
        nativeParts.weakenedTime = countdown
        -- Static artwork owned by the aura button, so its visibility follows
        -- the game-controlled row without reading any restricted aura state.
        nativeParts.weakenedIcon, nativeReadyCross = BuildReadyIcon(button)
        PlacePart(name, "weakenedLabel")
        PlacePart(countdown, "weakenedTime")
        PlacePart(nativeParts.weakenedIcon, "weakenedIcon")
        nativeParts.weakenedIcon:SetShown(db.groupOptions.weakenedSoul.showIcon)
        nativeReadyCross:SetShown(db.groupOptions.weakenedSoul.showIcon and db.groupOptions.weakenedSoul.crossIcon)
    end
end

local function SetupNativeTimers()
    if not C_AuraContainerUtil and C_AddOns and C_AddOns.LoadAddOn then
        C_AddOns.LoadAddOn("Blizzard_AuraContainer")
    end
    if not C_AuraContainerUtil or not CustomAuraContainerSlotDefaultOptions then
        error(L["This client does not expose the native aura display."])
    end
    container = CreateFrame("AuraContainer", nil, auraRoot, "CustomAuraContainerTemplate")
    container:SetAllPoints(hud)
    container:SetFrameLevel(bar:GetFrameLevel() + 2)
    local neverSecret = C_Secrets and C_Secrets.GetSpellAuraSecrecy
        and C_Secrets.GetSpellAuraSecrecy(6788) == Enum.SecrecyLevel.NeverSecret
    local filters
    if neverSecret then
        filters = { includeSpellIDs = { [6788] = true } }
    else
        -- Friendly harmful auras cannot generally be selected by identity.
        -- Restrict to our own short, non-dispellable debuffs; ideal for solo.
        filters = {
            excludeDispelTypes = { Magic = true, Curse = true, Poison = true, Disease = true },
            maxDuration = 15.5,
            isBossOrRoleAura = false,
        }
    end
    container:AddAuraSlot("weakenedSoul", neverSecret and "HARMFUL" or "HARMFUL|PLAYER", {
        candidateFilters = filters,
        initializeFrame = function(button) NativeTimer(button, false) end,
    })
    container:AddAuraSlot("shield", "HELPFUL", {
        candidateFilters = { includeSpellIDs = SHIELD_IDS },
        initializeFrame = function(button) NativeTimer(button, true) end,
    })
    container:SetUnit("player")
    container:SetAuraSlotEnabled("weakenedSoul", db.groupOptions.weakenedSoul.enabled)
    container:SetAuraSlotEnabled("shield", db.groupOptions.shield.enabled)
    container:SetEnabled(true)
    LayoutParts()
end

local function BuildPreview()
    preview = CreateFrame("Frame", nil, hud)
    preview:SetAllPoints()
    preview:SetFrameLevel(bar:GetFrameLevel() + 5)
    preview.absorb, preview.absorbLabel, preview.absorbAmount = BuildAbsorb(preview)
    preview.gauge = Gauge.Create(preview)
    preview.absorb.fluidDemo = true
    preview.ws = Text(preview, 16, 0.94, 0.88, 0.74, "weakenedSoul")
    preview.ws:SetPoint("TOPLEFT", 0, -4)
    preview.ws:SetText(L["Shield Ready"])
    preview.ws:SetJustifyH("RIGHT")
    preview.wsTime = Text(preview, 18, 0.94, 0.88, 0.74, "weakenedSoul", "number")
    preview.wsTime:SetPoint("TOPRIGHT", 0, -3)
    preview.wsTime:SetJustifyH("LEFT")
    preview.readyIcon, preview.readyCross = BuildReadyIcon(preview)
    preview.readyIcon:SetShown(db.groupOptions.weakenedSoul.showIcon)
    preview.readyCross:SetShown(db.groupOptions.weakenedSoul.showIcon and db.groupOptions.weakenedSoul.crossIcon)
    preview.duration = NewBar(preview, 3, 0.63, 0.43, 0.94)
    Appearance.Attach(preview.duration, "duration")
    preview.duration:SetPoint("TOPLEFT", 0, -48)
    preview.duration:SetPoint("TOPRIGHT", 0, -48)
    preview.duration:SetMinMaxValues(0, 30)
    preview.label = Text(preview, 11, 0.8, 0.77, 0.86, "shield")
    preview.label:SetPoint("TOPLEFT", 0, -56)
    preview.label:SetText(L["Shield expires in"])
    preview.time = Text(preview, 11, 0.9, 0.86, 1, "shield", "number")
    preview.time:SetPoint("TOPRIGHT", 0, -56)
    preview.parts = {
        absorb = preview.absorb, absorbLabel = preview.absorbLabel, absorbAmount = preview.absorbAmount,
        weakenedLabel = preview.ws, weakenedTime = preview.wsTime,
        weakenedIcon = preview.readyIcon,
        duration = preview.duration, shieldLabel = preview.label, shieldTime = preview.time,
    }
    preview:Hide()
end

local function BuildHandles()
    for key, spec in pairs(groups) do
        if (key ~= "shadowform" or ns.Shadowform.IsLearned()) and not handles[key] then
            local groupKey = key
            local independent = spec.independent
            local handle = CreateFrame("Frame", nil, independent and UIParent or hud)
            handles[groupKey] = handle
            handle:SetFrameStrata("DIALOG")
            handle.groupKey = groupKey
            handle:SetFrameLevel(preview:GetFrameLevel() + 5)
            handle:EnableMouse(true)
            handle:RegisterForDrag("LeftButton")
            local background = handle:CreateTexture(nil, "BACKGROUND")
            handle.selection = background
            background:SetAllPoints()
            background:SetColorTexture(0.65, 0.45, 1, 0.18)
            handle.disabledText = Text(handle, 11, 0.85, 0.83, 0.9)
            handle.disabledText:SetPoint("CENTER")
            handle.disabledText:SetText(L["Disabled - click for settings"])
            handle:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                GameTooltip:SetText(string.format(L["%s: drag to move, click for settings"], L[spec.title]))
                GameTooltip:Show()
            end)
            handle:SetScript("OnLeave", function() GameTooltip:Hide() end)
            handle:SetScript("OnMouseUp", function(_, button)
                if button == "LeftButton" and not db.locked and not InCombatLockdown() then ShowSettings(groupKey) end
            end)
            handle:SetScript("OnDragStart", function(self)
                if db.locked or InCombatLockdown() then return end
                GameTooltip:Hide()
                ShowSettings(groupKey)
                local startX, startY = GetCursorPosition()
                local position = db.groups[PositionKey(groupKey)]
                local initialX, initialY = position.x, position.y
                self:SetScript("OnUpdate", function()
                    if InCombatLockdown() then self:SetScript("OnUpdate", nil); return end
                    local x, y = GetCursorPosition()
                    local scale = (independent and UIParent or hud):GetEffectiveScale()
                    position.x = initialX + (x - startX) / scale
                    position.y = initialY + (y - startY) / scale
                    LayoutParts()
                end)
            end)
            handle:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
        end
    end
end

local function TickPreview()
    if not previewStarted then return end
    local elapsed = db.locked and (GetTime() - previewStarted) % 18 or 0
    local remaining = math.max(0, 15 - elapsed)
    local readyEnabled, shieldEnabled = db.groupOptions.weakenedSoul.enabled, db.groupOptions.shield.enabled
    preview.ws:SetShown(readyEnabled and remaining > 0)
    preview.wsTime:SetShown(readyEnabled and remaining > 0)
    preview.readyIcon:SetShown(readyEnabled and remaining > 0 and db.groupOptions.weakenedSoul.showIcon)
    preview.readyCross:SetShown(readyEnabled and remaining > 0 and db.groupOptions.weakenedSoul.showIcon and db.groupOptions.weakenedSoul.crossIcon)
    preview.wsTime:SetFormattedText("%.1f", remaining)
    preview.duration:SetValue(30 - elapsed)
    preview.time:SetFormattedText("%.1f", 30 - elapsed)
    local absorb = math.max(0, 1100 - math.floor(elapsed / 2) * 145)
    local gauge = Gauge.IsGauge(db.appearance.shieldDisplay)
    preview.absorb:SetShown(shieldEnabled and not gauge)
    preview.gauge.root:SetShown(shieldEnabled and gauge and absorb > 0)
    preview.duration:SetShown(shieldEnabled and absorb > 0)
    preview.label:SetShown(shieldEnabled and absorb > 0)
    preview.time:SetShown(shieldEnabled and absorb > 0)
    local displayMaximum = db.groupOptions.shield.healthScale and 2400 or 1100
    if gauge then
        Gauge.SetValue(preview.gauge, displayMaximum, absorb)
    else
        preview.absorb:SetMinMaxValues(0, displayMaximum)
        Appearance.SetValue(preview.absorb, absorb)
        preview.absorbAmount:SetFormattedText("%.0f", absorb)
    end
end

local function RefreshDisplay()
    Layout(); TickPreview(); UpdateAbsorb()
end

local function SetShieldDisplay(style)
    db.appearance.shieldDisplay = style
    RefreshDisplay()
end

StopPreview = function()
    previewStarted = nil
    ns.Shadowform.SetEditing(false)
    hud:SetScript("OnUpdate", nil)
    preview:Hide()
    -- Only toggle our ordinary wrapper, including at combat entry. Never
    -- touch the restricted aura container/button to leave preview mode.
    liveRoot:Show()
    ns.Execute.SetPreview(false)
    UpdateAbsorb()
end

StartPreview = function()
    previewStarted = GetTime()
    ns.Shadowform.SetEditing(not db.locked)
    liveRoot:Hide()
    ns.Execute.SetPreview(true)
    preview:Show()
    hud:SetScript("OnUpdate", TickPreview)
    TickPreview()
end

local function AddSettingsSlider(panel, key, caption, low, high, step, y, format, getter, setter)
    local slider = CreateFrame("Slider", nil, panel)
    panel.controls[key] = slider
    slider:SetSize(252, 16)
    slider:SetPoint("TOPLEFT", 24, y - 20)
    slider:SetOrientation("HORIZONTAL")
    slider:SetMinMaxValues(low, high)
    slider:SetValueStep(step)
    slider:SetObeyStepOnDrag(true)
    slider:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
    local track = slider:CreateTexture(nil, "BACKGROUND")
    track:SetPoint("LEFT"); track:SetPoint("RIGHT"); track:SetHeight(4)
    track:SetColorTexture(0.25, 0.22, 0.34, 1)
    slider.caption = Text(slider, 12, 0.95, 0.92, 1)
    slider.caption:SetPoint("BOTTOMLEFT", slider, "TOPLEFT", 0, 3)
    slider.getter = getter
    slider.refresh = function()
        local value = getter()
        slider:SetValue(value)
        slider.caption:SetText(L[caption] .. ": " .. string.format(format, value))
    end
    slider:SetScript("OnValueChanged", function(_, value)
        if updatingControls or InCombatLockdown() or db.locked then return end
        value = math.max(low, math.min(high, math.floor(value / step + 0.5) * step))
        setter(value)
        slider.caption:SetText(L[caption] .. ": " .. string.format(format, value))
        Layout()
    end)
    local descriptions = {
        groupScale = "Resize this entire display group, including its text and icons.",
        fontSize = "Change the text size for this display group.",
        width = "Change the width of the absorb and shield expiration bars.",
        barHeight = "Change the height of the absorb bar.",
        gaugeSize = "Change the diameter of the absorb gauge.",
        iconSize = function()
            return selectedGroup == "shadowform" and "Change the icon size for this display group."
                or "Change the icon size for this display group."
        end,
    }
    ns.Options.Tooltip(slider, caption, descriptions[key])
    return slider
end

local function BuildSettingsPanel()
    local panel = CreateFrame("Frame", "PriestShieldTrackerEditSettings", UIParent, "BackdropTemplate")
    settingsPanel = panel
    panel.controls = {}
    panel:SetSize(300, 380)
    local position = db.menuPosition
    if type(position) == "table" and type(position.x) == "number" and type(position.y) == "number"
        and position.x == position.x and position.y == position.y
        and math.abs(position.x) < 10000 and math.abs(position.y) < 10000 then
        panel:SetPoint("CENTER", UIParent, "CENTER", position.x, position.y)
    else
        panel:SetPoint("RIGHT", UIParent, "RIGHT", -34, 0)
    end
    panel:SetMovable(true)
    panel:SetClampedToScreen(true)
    panel:SetFrameStrata("DIALOG")
    panel:EnableMouse(true)
    panel:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    panel:SetBackdropColor(0.035, 0.03, 0.055, 0.97)
    panel:SetBackdropBorderColor(0.5, 0.4, 0.7, 1)
    local titleBar = CreateFrame("Frame", nil, panel)
    panel.titleBar = titleBar
    titleBar:SetPoint("TOPLEFT", 1, -1)
    titleBar:SetPoint("TOPRIGHT", -1, -1)
    titleBar:SetHeight(36)
    titleBar:EnableMouse(true)
    titleBar:RegisterForDrag("LeftButton")
    local dragging = false
    local function StopMenuDrag()
        if not dragging then return end
        dragging = false
        panel:StopMovingOrSizing()
        local x, y = panel:GetCenter()
        if not x or not y then return end
        local ratio = panel:GetEffectiveScale() / UIParent:GetEffectiveScale()
        db.menuPosition = { x = x - UIParent:GetWidth() / ratio / 2, y = y - UIParent:GetHeight() / ratio / 2 }
        panel:ClearAllPoints()
        panel:SetPoint("CENTER", UIParent, "CENTER", db.menuPosition.x, db.menuPosition.y)
    end
    titleBar:SetScript("OnDragStart", function()
        if InCombatLockdown() then return end
        dragging = true
        panel:StartMoving()
    end)
    titleBar:SetScript("OnDragStop", StopMenuDrag)
    panel:SetScript("OnHide", StopMenuDrag)
    local title = Text(titleBar, 17, 0.96, 0.9, 1)
    title:SetPoint("CENTER", 0, -4); title:SetText("PriestShieldTracker")
    panel.subtitle = Text(panel, 12, 0.8, 0.78, 0.86)
    panel.subtitle:SetPoint("TOP", 0, -44)
    local enabled = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
    panel.controls.enabled = enabled
    enabled:SetSize(26, 26); enabled:SetPoint("TOPLEFT", 18, -64)
    enabled:SetHitRectInsets(0, -70, 0, 0)
    local enabledLabel = Text(enabled, 12)
    enabledLabel:SetPoint("LEFT", enabled, "RIGHT", 4, 0); enabledLabel:SetText(L["Enabled"])
    enabled.refresh = function() enabled:SetChecked(db.groupOptions[selectedGroup].enabled) end
    enabled:SetScript("OnClick", function(self)
        if updatingControls or InCombatLockdown() or db.locked then return end
        db.groupOptions[selectedGroup].enabled = self:GetChecked() and true or false
        Layout(); TickPreview()
    end)
    ns.Options.Tooltip(enabled, "Enabled", function()
        if selectedGroup == "shadowform" then
            return "Show a popup in combat with green-level enemies or harder. Hides in Shadowform or when combat ends."
        end
        if selectedGroup == "shield" then
            return Gauge.IsGauge(db.appearance.shieldDisplay)
                and "Show your absorb gauge and Power Word: Shield duration. You can select this group in Edit Mode to turn it back on."
                or "Show your remaining absorption and Power Word: Shield duration bars. Turn this off to hide both bars during play. You can still select this group in Edit Mode to turn it back on."
        end
        return "Show your personal Weakened Soul countdown and Shield Ready indicator. Turn this off to hide this group during play. You can still select it in Edit Mode to turn it back on."
    end)
    AddSettingsSlider(panel, "groupScale", "Group size", 50, 200, 5, -108, "%d%%",
        function() return db.groupOptions[selectedGroup].scale * 100 end,
        function(value) db.groupOptions[selectedGroup].scale = value / 100 end)
    AddSettingsSlider(panel, "fontSize", "Text size", 9, 28, 1, -158, "%d",
        function() return db.groupOptions[selectedGroup].fontSize end,
        function(value) db.groupOptions[selectedGroup].fontSize = value end)
    AddSettingsSlider(panel, "width", "Bar width", 180, 500, 5, -208, "%d",
        function() return db.width end, function(value) db.width = value end)
    AddSettingsSlider(panel, "barHeight", "Bar height", 12, 40, 1, -258, "%d",
        function() return db.barHeight end, function(value) db.barHeight = value end)
    AddSettingsSlider(panel, "gaugeSize", "Gauge diameter", 160, 320, 5, -208, "%d",
        function() return db.groupOptions.shield.gaugeSize end,
        function(value) db.groupOptions.shield.gaugeSize = value end)
    AddSettingsSlider(panel, "iconSize", "Icon size", 12, 40, 1, -208, "%d",
        function() return db.groupOptions[selectedGroup == "shadowform" and "shadowform" or "weakenedSoul"].iconSize end,
        function(value) if selectedGroup ~= "shield" then db.groupOptions[selectedGroup].iconSize = value end end)
    panel.sizeHeading = Text(panel, 16); panel.sizeHeading:SetText(L["Size"])
    panel.displayHeading = Text(panel, 16); panel.displayHeading:SetText(L["Display"])
    local function Check(key, caption, description)
        local check = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
        panel.controls[key] = check
        check:SetSize(26, 26); check:SetHitRectInsets(0, -230, 0, 0)
        check.caption = Text(check, 12)
        check.caption:SetPoint("LEFT", check, "RIGHT", 4, 0)
        check.caption:SetText(L[caption]); check.caption:SetWidth(232); check.caption:SetJustifyH("LEFT")
        check.refresh = function() check:SetChecked(db.groupOptions[selectedGroup][key] == true) end
        check:SetScript("OnClick", function(self)
            if updatingControls or InCombatLockdown() or db.locked then return end
            if type(db.groupOptions[selectedGroup][key]) ~= "boolean" then return end
            db.groupOptions[selectedGroup][key] = self:GetChecked() and true or false
            Layout(); TickPreview(); UpdateAbsorb(); ShowSettings(selectedGroup); ns.Options.Refresh()
        end)
        if description then ns.Options.Tooltip(check, caption, description) end
        return check
    end
    Check("hideText", "Hide display text") -- Deliberately no hover tooltip.
    Check("keepNumbers", "Keep numbers", function()
        return selectedGroup == "weakenedSoul" and "Keep the countdown visible when text is hidden."
            or "Keep the absorb amount and shield timer visible when text is hidden."
    end)
    Check("showIcon", "Show icon", "Show the icon for this group.")
    Check("invertCountdown", "Invert countdown", "Place the countdown after the text and icon.")
    Check("healthScale", "Scale absorb bar to maximum health", function()
        return Gauge.IsGauge(db.appearance.shieldDisplay)
            and "On: a full gauge equals your maximum health. Off: a new shield starts full."
            or "On: a full bar equals your maximum health. Off: a new shield starts full."
    end)
    panel.iconStyleLabel = Text(panel, 12); panel.iconStyleLabel:SetText(L["Icon style"])
    for _, choice in ipairs({ {"crossOn", "With cross", true}, {"crossOff", "Without cross", false} }) do
        local key, caption, value = choice[1], choice[2], choice[3]
        local radio = CreateFrame("CheckButton", nil, panel, "UIRadioButtonTemplate")
        panel.controls[key] = radio
        radio:SetSize(20, 20); radio:SetHitRectInsets(0, -228, 0, 0)
        local label = Text(radio, 12); label:SetPoint("LEFT", radio, "RIGHT", 8, 0)
        label:SetText(L[caption]); label:SetWidth(228); label:SetJustifyH("LEFT")
        radio.refresh = function() radio:SetChecked(db.groupOptions.weakenedSoul.crossIcon == value) end
        radio:SetScript("OnClick", function()
            if updatingControls or InCombatLockdown() or db.locked or selectedGroup ~= "weakenedSoul"
                or not db.groupOptions.weakenedSoul.showIcon then return end
            db.groupOptions.weakenedSoul.crossIcon = value
            Layout(); TickPreview(); ShowSettings(selectedGroup); ns.Options.Refresh()
        end)
    end
    local help = Text(panel, 11, 0.75, 0.73, 0.8)
    help:SetPoint("BOTTOM", 0, 65)
    help:SetWidth(260)
    help:SetText(L["Drag a group to move it.\nChanges save automatically for this character."])
    local reset = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    panel.resetButton = reset
    reset:SetSize(124, 26); reset:SetPoint("BOTTOMLEFT", 20, 20)
    reset:SetText(L["Reset group"])
    reset:SetScript("OnClick", function()
        if InCombatLockdown() or db.locked then return end
        for key, value in pairs(groupDefaults[selectedGroup]) do
            db.groupOptions[selectedGroup][key] = value
        end
        local positionKey = PositionKey(selectedGroup)
        db.groups[positionKey] = { x = 0, y = 0 }
        if positionKey == "shield" then db.width, db.barHeight = defaults.width, defaults.barHeight end
        Layout(); TickPreview(); ShowSettings(selectedGroup)
    end)
    local save = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    panel.saveButton = save
    save:SetSize(124, 26); save:SetPoint("BOTTOMRIGHT", -20, 20)
    save:SetText(L["Save"])
    save:SetScript("OnClick", function() CloseEditMode() end)
    ns.Options.Tooltip(reset, "Reset group", "Enable this group and restore its default position and sizes. The other group stays as it is.")
    ns.Options.Tooltip(save, "Save", "Finish editing and return to your live display. Changes are saved for this character.")
    panel:Hide()
end

ShowSettings = function(group)
    if db.locked or InCombatLockdown() then return end
    selectedGroup = group or selectedGroup
    if selectedGroup == "shadowform" and not ns.Shadowform.IsLearned() then ClearGroupFocus(); return end
    focusedGroup = selectedGroup
    for key, handle in pairs(handles) do
        handle.selection:SetColorTexture(0.65, 0.45, 1, key == focusedGroup and 0.36 or 0.18)
    end
    if not settingsPanel then BuildSettingsPanel() end
    updatingControls = true
    local controls = settingsPanel.controls
    for key, control in pairs(controls) do if control.refresh then control.refresh() end end
    for _, control in pairs(controls) do control:Hide() end
    controls.enabled:Show()
    local function Place(key, y, x)
        local control = controls[key]
        control:ClearAllPoints(); control:SetPoint("TOPLEFT", x or 18, y); control:Show()
    end
    settingsPanel.sizeHeading:ClearAllPoints(); settingsPanel.sizeHeading:SetPoint("TOPLEFT", 22, -108)
    Place("groupScale", -146, 24); Place("fontSize", -196, 24)
    local shield = selectedGroup == "shield"
    local ready = selectedGroup == "weakenedSoul"
    local gauge = shield and Gauge.IsGauge(db.appearance.shieldDisplay)
    if gauge then Place("gaugeSize", -246, 24)
    elseif shield then Place("width", -246, 24); Place("barHeight", -296, 24)
    else Place("iconSize", -246, 24) end
    local displayY = shield and not gauge and -346 or -296
    settingsPanel.displayHeading:ClearAllPoints(); settingsPanel.displayHeading:SetPoint("TOPLEFT", 22, displayY)
    Place("hideText", displayY - 30)
    if selectedGroup ~= "shadowform" then
        Place("keepNumbers", displayY - 60, 36)
        controls.keepNumbers:SetEnabled(db.groupOptions[selectedGroup].hideText)
    end
    if shield then
        controls.healthScale.caption:SetText(L[gauge and "Scale gauge to maximum health" or "Scale absorb bar to maximum health"])
        Place("healthScale", displayY - 102)
    else Place("showIcon", displayY - (ready and 94 or 66)) end
    settingsPanel.iconStyleLabel:SetShown(ready)
    if ready then
        settingsPanel.iconStyleLabel:ClearAllPoints(); settingsPanel.iconStyleLabel:SetPoint("TOPLEFT", 26, -428)
        Place("crossOn", -450, 36); Place("crossOff", -478, 36)
        controls.crossOn:SetEnabled(db.groupOptions.weakenedSoul.showIcon)
        controls.crossOff:SetEnabled(db.groupOptions.weakenedSoul.showIcon)
        Place("invertCountdown", -514)
    end
    settingsPanel:SetHeight(ready and 650 or (shield and (gauge and 530 or 580) or 480))
    settingsPanel.subtitle:SetText(L[selectedGroup == "shadowform" and "Shadowform reminder"
        or (selectedGroup == "shield" and "Absorb display" or "Shield Ready")])
    updatingControls = false
    settingsPanel:Show()
end

BeginEditing = function(fromEditMode)
    if not initialized or InCombatLockdown() then return end
    editModeActive = fromEditMode and true or false
    db.locked = false
    StartPreview(); Layout()
    ClearGroupFocus()
end

EndEditing = function()
    if not initialized then return end
    editModeActive = false
    db.locked = true
    for _, handle in pairs(handles) do handle:SetScript("OnUpdate", nil); handle:Hide() end
    hud:StopMovingOrSizing(); hud:EnableMouse(false)
    hud.moveHandle:Hide(); hud.moveHint:Hide()
    ClearGroupFocus()
    StopPreview(); Layout()
end

OpenEditMode = function()
    if InCombatLockdown() then Print("Open Edit Mode after combat."); return end
    if not EditModeManagerFrame and C_AddOns and C_AddOns.LoadAddOn then C_AddOns.LoadAddOn("Blizzard_EditMode") end
    if EditModeManagerFrame and EventRegistry and EventRegistry.RegisterCallback then
        ShowUIPanel(EditModeManagerFrame)
        BeginEditing(true)
    else
        BeginEditing(false)
    end
end

CloseEditMode = function()
    if EditModeManagerFrame and EditModeManagerFrame:IsShown() and not InCombatLockdown() then
        HideUIPanel(EditModeManagerFrame)
    end
    EndEditing()
end

SetupEditMode = function()
    if not EventRegistry or not EventRegistry.RegisterCallback then return end
    EventRegistry:RegisterCallback("EditMode.Enter", function() BeginEditing(true) end, hud)
    EventRegistry:RegisterCallback("EditMode.Exit", function() EndEditing() end, hud)
    if EditModeManagerFrame and EditModeManagerFrame:IsShown() then BeginEditing(true) end
end

local function Initialize()
    if initialized then return end
    if select(2, UnitClass("player")) ~= "PRIEST" then return end
    db = type(PriestShieldTrackerDB) == "table" and PriestShieldTrackerDB
        or ns.ImportPreviousSettings() or {}
    PriestShieldTrackerDB = db
    if type(PriestShieldTrackerAccountDB) ~= "table" then PriestShieldTrackerAccountDB = {} end
    Appearance.Init(db, PriestShieldTrackerAccountDB)
    if not Gauge.IsGauge(db.appearance.shieldDisplay) then db.appearance.shieldDisplay = "bar" end
    for key, value in pairs(defaults) do
        if type(db[key]) ~= type(value) then db[key] = value end
    end
    -- Editing is a session action; never reopen a saved sample on login.
    db.locked = true
    db.width = math.max(180, math.min(500, db.width))
    db.barHeight = math.max(12, math.min(40, db.barHeight))
    db.scale = math.max(0.5, math.min(2, db.scale))
    if type(db.groupOptions) ~= "table" then db.groupOptions = {} end
    if type(db.groupOptions.shadowform) ~= "table" then db.groupOptions.shadowform = {} end
    if type(db.groupOptions.shadowform.enabled) ~= "boolean" and type(db.shadowformEnabled) == "boolean" then
        db.groupOptions.shadowform.enabled = db.shadowformEnabled
    end
    db.shadowformEnabled = nil
    for group, options in pairs(groupDefaults) do
        if type(db.groupOptions[group]) ~= "table" then db.groupOptions[group] = {} end
        local saved = db.groupOptions[group]
        -- Carry the beta.12 global preferences into each affected group once.
        if group ~= "shadowform" then
            for _, key in ipairs({ "hideText", "keepNumbers", "healthScale" }) do
                if options[key] ~= nil and type(saved[key]) ~= "boolean" and type(db.appearance[key]) == "boolean" then
                    saved[key] = db.appearance[key]
                end
            end
        end
        for key, value in pairs(options) do
            if type(saved[key]) ~= type(value) or (type(value) == "number" and (saved[key] ~= saved[key] or math.abs(saved[key]) > 10000)) then saved[key] = value end
        end
        saved.scale = math.max(0.5, math.min(2, saved.scale))
        saved.fontSize = math.max(9, math.min(28, saved.fontSize))
        if saved.iconSize then saved.iconSize = math.max(12, math.min(40, saved.iconSize)) end
    end
    local shield = db.groupOptions.shield
    shield.gaugeSize = math.max(160, math.min(320, shield.gaugeSize))
    db.appearance.hideText, db.appearance.keepNumbers, db.appearance.healthScale = nil, nil, nil
    if type(db.groups) ~= "table" then
        -- Keep each group's main element where it was placed, then restore
        -- consistent internal spacing instead of retaining separate text offsets.
        local previous = type(db.positions) == "table" and db.positions or {}
        db.groups = { weakenedSoul = previous.weakenedLabel, shield = previous.absorb }
    end
    db.positions = nil
    for _, key in ipairs(groupPositions) do
        local position = db.groups[key]
        if type(position) ~= "table" then position = {}; db.groups[key] = position end
        for _, axis in ipairs({ "x", "y" }) do
            local value = position[axis]
            if type(value) ~= "number" or value ~= value or math.abs(value) > 10000 then position[axis] = 0 end
        end
    end
    hud = CreateFrame("Frame", "PriestShieldTrackerHUD", UIParent)
    hud:SetFrameStrata("MEDIUM")
    hud:SetMovable(true)
    hud:SetClampedToScreen(true)
    hud:RegisterForDrag("LeftButton")
    hud:SetScript("OnDragStart", function(self)
        if not db.locked and not InCombatLockdown() then self:StartMoving() end
    end)
    hud:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local x, y = self:GetCenter()
        -- Frame centers are in their own effective scale coordinate systems.
        local ratio = self:GetEffectiveScale() / UIParent:GetEffectiveScale()
        db.x = x - UIParent:GetWidth() / ratio / 2
        db.y = y - UIParent:GetHeight() / ratio / 2
        Layout()
    end)
    liveRoot = CreateFrame("Frame", nil, hud)
    liveRoot:SetAllPoints(hud)
    auraRoot = CreateFrame("Frame", nil, liveRoot)
    auraRoot:SetAllPoints(hud)
    absorbGate = CreateFrame("StatusBar", nil, liveRoot)
    absorbGate:SetShown(db.groupOptions.shield.enabled)
    absorbGate:SetStatusBarTexture(WHITE)
    absorbGate:SetStatusBarColor(1, 1, 1, 0)
    absorbGate:SetMinMaxValues(0, 1)
    absorbGate:SetValue(0)
    absorbClip = CreateFrame("Frame", nil, absorbGate)
    -- Keep the clip nonzero: its right edge follows the fill, sliding the
    -- fixed-size window completely left of our bar when absorption is zero.
    absorbClip:SetPoint("TOPRIGHT", absorbGate:GetStatusBarTexture(), "TOPRIGHT", 0, 0)
    absorbClip:SetClipsChildren(true)
    bar, absorbLabel, amountText = BuildAbsorb(absorbClip)
    liveGauge = Gauge.Create(liveRoot, true)
    hud.moveHandle = CreateFrame("Frame", nil, hud)
    hud.moveHandle:SetFrameStrata("DIALOG")
    hud.moveHandle:SetSize(ns.IsEnglish and 280 or 420, 20)
    hud.moveHandle:SetPoint("BOTTOM", hud, "TOP", 0, 4)
    hud.moveHandle:EnableMouse(true)
    hud.moveHandle:RegisterForDrag("LeftButton")
    hud.moveHandle:SetScript("OnDragStart", function() hud:GetScript("OnDragStart")(hud) end)
    hud.moveHandle:SetScript("OnDragStop", function() hud:GetScript("OnDragStop")(hud) end)
    hud.moveHint = Text(hud.moveHandle, 10, 0.85, 0.8, 0.95)
    hud.moveHint:SetPoint("CENTER")
    hud.moveHint:SetText(L["Move entire display  |  Click a group for settings"])
    if InCombatLockdown() then PlaceHud(); LayoutGauge() else Layout() end
    if type(db.reference) == "number" and db.reference > 0 then SetMaximum(db.reference) end
    BuildPreview()
    ns.Execute.Initialize(db)
    ns.Shadowform.Initialize(db, function()
        if not initialized then return end
        if focusedGroup == "shadowform" and not ns.Shadowform.IsLearned() then ClearGroupFocus() end
        if not InCombatLockdown() then BuildHandles() end
        Layout()
    end)
    local ok, failure = pcall(SetupNativeTimers)
    if not ok then
        nativeFailure = tostring(failure)
        auraRoot:Hide()
        shieldButton = nil
        nativeParts = {}
        Print("Absorb bar loaded; timers could not start. Use /priestshieldtracker status for details.")
    end
    BuildHandles()
    initialized = true
    Layout()
    Appearance.Apply()
    UpdateAbsorb()
    SetupEditMode()
    ns.GroupFrames.Initialize(db)
    ns.Options.Initialize(db, {
        print = Print,
        prepare = function() CloseEditMode() end,
        edit = function() OpenEditMode(); ShowSettings("weakenedSoul") end,
        toggleEdit = function()
            if not db.locked or (EditModeManagerFrame and EditModeManagerFrame:IsShown()) then
                CloseEditMode()
            else
                OpenEditMode(); ShowSettings("weakenedSoul")
            end
        end,
        layout = RefreshDisplay,
        shieldDisplay = SetShieldDisplay,
    })
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("GLOBAL_MOUSE_DOWN")
events:RegisterUnitEvent("UNIT_ABSORB_AMOUNT_CHANGED", "player")
events:RegisterUnitEvent("UNIT_AURA", "player")
events:RegisterUnitEvent("UNIT_HEALTH", "player")
events:RegisterUnitEvent("UNIT_MAXHEALTH", "player")
for _, event in ipairs({ "UNIT_SPELLCAST_SENT", "UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_FAILED",
    "UNIT_SPELLCAST_FAILED_QUIET", "UNIT_SPELLCAST_INTERRUPTED" }) do events:RegisterUnitEvent(event, "player") end
-- Absorb events can be absent or arrive before the unit cache has settled.
-- Refresh from the unit API independently of previews and native aura state.
-- Restricted values still go directly to native widgets, never Lua arithmetic.
local refreshElapsed, layoutRetryElapsed = 0, 0
events:SetScript("OnUpdate", function(_, elapsed)
    if not initialized then return end
    refreshElapsed = refreshElapsed + elapsed
    layoutRetryElapsed = layoutRetryElapsed + elapsed
    if refreshElapsed < 0.1 then return end
    refreshElapsed = 0
    UpdateAbsorb()
    if layoutRetryElapsed >= 1 then
        layoutRetryElapsed = 0
        if not InCombatLockdown() then
            if pendingLayout then Layout() end
            if Appearance.pending then Appearance.Apply() end
            Appearance.RotateIfDue()
        end
    end
end)
events:SetScript("OnEvent", function(_, event, argument, castTargetOrGUID, castGUIDOrSpell, spellID)
    if event == "PLAYER_LOGIN" then Initialize(); return end
    if not initialized then return end
    if event:find("UNIT_SPELLCAST_", 1, true) == 1 then
        TrackShieldCast(event, argument, castTargetOrGUID, castGUIDOrSpell, spellID)
    end
    if event == "UNIT_ABSORB_AMOUNT_CHANGED" then Appearance.Pulse() end
    if event == "GLOBAL_MOUSE_DOWN" then
        if not focusedGroup or not settingsPanel or not settingsPanel:IsShown() then return end
        -- Interacting with the selected group's controls retains selection.
        if settingsPanel:IsMouseOver() then return end
        -- Let a left-click on either element switch focus on mouse-up.
        if argument == "LeftButton" then
            for _, handle in pairs(handles) do
                if handle:IsShown() and handle:IsMouseOver() then return end
            end
        end
        ClearGroupFocus()
        return
    end
    if event == "PLAYER_REGEN_DISABLED" then
        ns.Options.ClosePicker(); ns.Options.Refresh()
        if editModeActive then EndEditing() else StopPreview() end
        ClearGroupFocus()
        hud:StopMovingOrSizing()
        hud:EnableMouse(false)
        hud.moveHint:Hide()
        hud.moveHandle:Hide()
        for _, handle in pairs(handles) do handle:SetScript("OnUpdate", nil); handle:Hide() end
    elseif event == "PLAYER_REGEN_ENABLED" or event == "PLAYER_ENTERING_WORLD" then
        BuildHandles()
        Layout()
        Appearance.Apply(); ns.Options.Refresh()
        if not db.locked then StartPreview() end
    end
    UpdateAbsorb(event == "UNIT_ABSORB_AMOUNT_CHANGED")
end)

SLASH_PRIESTSHIELDTRACKER1 = "/priestshieldtracker"
SLASH_PRIESTSHIELDTRACKER2 = "/pst"
SLASH_PRIESTSHIELDTRACKER3 = "/ss"
SlashCmdList.PRIESTSHIELDTRACKER = function(message)
    if not initialized then Print("This tracker is for priest characters on WoW Forever."); return end
    local command, argument = (message or ""):lower():match("^%s*(%S*)%s*(.-)%s*$")
    if command == "status" then
        Print(nativeFailure or "Native timers active. Absorb values include all active shields.")
        return
    end
    if command == "execute" then Print(ns.Execute.Status()); return end
    if command == "shadowstatus" then Print(ns.Shadowform.Status()); return end
    if command == "glowdebug" then
        for _, line in ipairs(ns.Execute.DebugLines()) do Print(line) end
        return
    end
    if InCombatLockdown() then Print("Change the layout or preview after combat."); return end
    if command == "settings" or command == "options" then
        ns.Options.Open()
    elseif command == "" or command == "edit" or command == "unlock" then
        OpenEditMode()
    elseif command == "lock" then
        CloseEditMode()
    elseif command == "test" then
        if not db.locked then Print("Finish Edit Mode, then /pst test for the animated preview.")
        elseif previewStarted then StopPreview() else StartPreview() end
    elseif command == "glowtest" then
        ns.Execute.TestGlow()
    elseif command == "gauge" then
        if argument ~= "bar" and not Gauge.IsGauge(argument) then
            Print("/pst gauge arcs | halo | crescent | bar")
            return
        end
        SetShieldDisplay(argument)
        if focusedGroup == "shield" then ShowSettings("shield") end
        ns.Options.Refresh()
    elseif command == "scale" or command == "width" then
        local value = tonumber(argument)
        local low, high = command == "scale" and 0.5 or 180, command == "scale" and 2 or 500
        if not value or value ~= value or value < low or value > high then
            Print(string.format(L["%s must be between %s and %s."], command, low, high)); return
        end
        db[command] = value
        Layout()
    elseif command == "calibrate" then
        StopPreview()
        local amount = UnitGetTotalAbsorbs("player")
        if not Secret(amount) and type(amount) == "number" and amount > 0 then
            SetMaximum(amount)
            db.reference = amount
            previousAmount = amount
            UpdateAbsorb()
            Print("Current absorb is now the full-bar reference.")
        else Print("Apply a fresh shield outside combat, then calibrate.") end
    elseif command == "reset" then
        StopPreview()
        local wasEditing = not db.locked
        for key, value in pairs(defaults) do db[key] = value end
        for _, key in ipairs(groupPositions) do db.groups[key] = { x = 0, y = 0 } end
        for group, options in pairs(groupDefaults) do
            for key, value in pairs(options) do db.groupOptions[group][key] = value end
        end
        db.executeEnabled = true
        ns.Shadowform.Refresh()
        db.appearance.style, db.appearance.shieldDisplay = "liquid", "bar"
        Appearance.Preset("Soul")
        Layout()
        if wasEditing then BeginEditing(editModeActive) end
    else
        Print("/pst edit | settings | test | gauge | calibrate | reset | status | glowdebug")
    end
end
