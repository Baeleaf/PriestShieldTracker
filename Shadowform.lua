-- A separate, non-interactive reminder; never changes the shield HUD or casts a spell.
local _, ns = ...
local L = ns.L
local Reminder = {}
Reminder.defaults = { enabled = true, scale = 1, fontSize = 16, iconSize = 24, hideText = false, showIcon = true }
ns.Shadowform = Reminder
local db, popup, events
local engaged, previewUntil, elapsed = false, nil, 0
local plates = {}
local lastReason = "not in combat"
local spellDirty, learned, learnedSource = true, false, "unavailable"
local shadowName, shadowIDs = nil, {}
local activeSource, nativeFormState = "not checked", "not checked"
local editing, availabilityChanged = false, nil

local function Readable(value)
    return not (issecretvalue and issecretvalue(value))
end

local function True(value) return Readable(value) and (value == true or value == 1) end
local function False(value) return Readable(value) and (value == false or value == nil) end

local function ScanTalentSpell()
    local previous = learned
    spellDirty = false
    learned, learnedSource, shadowName, shadowIDs = false, "unavailable", nil, {}
    local names = { Shadowform = true }
    local info = C_Spell and C_Spell.GetSpellInfo and C_Spell.GetSpellInfo(15473)
    if info and Readable(info.name) and type(info.name) == "string" then
        names[info.name] = true; shadowName = info.name
    end
    -- Forever's classic talent API exposes the selected rank as its fifth result.
    -- Rank zero is authoritative even if a respec leaves a stale spellbook entry.
    local selected
    if GetNumTalentTabs and GetNumTalents and GetTalentInfo then
        local tabs = GetNumTalentTabs()
        if Readable(tabs) and type(tabs) == "number" then
            for tab = 1, tabs do
                local count = GetNumTalents(tab)
                if Readable(count) and type(count) == "number" then
                    for index = 1, count do
                        local name, _, _, _, rank = GetTalentInfo(tab, index)
                        if Readable(name) and type(name) == "string" and names[name]
                            and Readable(rank) and type(rank) == "number" then
                            selected = rank > 0; shadowName = name
                        end
                    end
                end
            end
        end
    end
    -- A learned Shadowform ability also identifies the talent when talent APIs
    -- are absent. Discover Forever's spell ID by localized name, as with SWD.
    local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player
    if bank and C_SpellBook and C_SpellBook.IsSpellKnown then
        learnedSource = "spellbook"
        if True(C_SpellBook.IsSpellKnown(15473, bank)) then learned = true end
        if C_SpellBook.GetNumSpellBookSkillLines and C_SpellBook.GetSpellBookSkillLineInfo
            and C_SpellBook.GetSpellBookItemInfo then
            for line = 1, C_SpellBook.GetNumSpellBookSkillLines() do
                local skill = C_SpellBook.GetSpellBookSkillLineInfo(line)
                if skill then
                    for slot = skill.itemIndexOffset + 1, skill.itemIndexOffset + skill.numSpellBookItems do
                        local spell = C_SpellBook.GetSpellBookItemInfo(slot, bank)
                        if spell and Readable(spell.name) and type(spell.name) == "string" and names[spell.name]
                            and not True(spell.isOffSpec) then
                            local id = spell.spellID or spell.actionID
                            if Readable(id) and type(id) == "number" and True(C_SpellBook.IsSpellKnown(id, bank)) then
                                learned = true; shadowIDs[id] = true; shadowName = spell.name
                            end
                        end
                    end
                end
            end
        end
    end
    if selected ~= nil then learned = selected; learnedSource = "talent rank" end
    if not next(shadowIDs) then shadowIDs[15473] = true end
    if learned ~= previous and availabilityChanged then availabilityChanged() end
end

function Reminder.IsLearned()
    if not db then return false end
    if spellDirty then ScanTalentSpell() end
    return learned
end

function Reminder.GetFrame() return popup end

function Reminder.SetEditing(value)
    editing = value == true and not InCombatLockdown()
    previewUntil = nil
    Reminder.Refresh()
end

local function FormState()
    if spellDirty then ScanTalentSpell() end
    activeSource, nativeFormState = "unavailable", "unavailable"
    if not learned then activeSource = "talent not learned"; return false, false end
    -- The engine's actual form category is independent of stance-bar entries
    -- and spell/aura IDs. Shadowform's category is 28 on the classic ruleset.
    local nativeInactive = false
    if GetShapeshiftFormID then
        local ok, form = pcall(GetShapeshiftFormID)
        if not ok then nativeFormState = "error"
        elseif not Readable(form) then nativeFormState = "protected"
        elseif form == nil or type(form) == "number" then
            nativeFormState = form == nil and "none" or tostring(form)
            if form == 28 then activeSource = "native form"; return true, true end
            nativeInactive = true
        end
    end
    -- Any positive buff match wins. A nil name lookup is not conclusive:
    -- Forever's learned spell and applied buff can resolve differently.
    local absent, unknown = false, false
    if C_UnitAuras then
        if shadowName and C_UnitAuras.GetAuraDataBySpellName then
            local ok, aura = pcall(C_UnitAuras.GetAuraDataBySpellName, "player", shadowName, "HELPFUL")
            if not ok or not Readable(aura) then unknown = true
            elseif aura ~= nil then activeSource = "player buff name"; return true, true
            else absent = true end
        end
        for id in pairs(shadowIDs) do
            if C_UnitAuras.GetPlayerAuraBySpellID then
                local ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, id)
                if not ok or not Readable(aura) then unknown = true
                elseif aura ~= nil then activeSource = "player buff ID"; return true, true
                else absent = true end
            end
            if C_UnitAuras.GetUnitAuraBySpellID then
                local ok, aura = pcall(C_UnitAuras.GetUnitAuraBySpellID, "player", id)
                if not ok or not Readable(aura) then unknown = true
                elseif aura ~= nil then activeSource = "unit buff ID"; return true, true
                else absent = true end
            end
        end
    end
    if nativeInactive then activeSource = "native form inactive"; return true, false end
    if absent and not unknown then activeSource = "no matching player buff"; return true, false end
    return true, nil -- Missing/protected buff data is not evidence the buff is absent.
end

local function Difficulty(unit)
    local color
    if C_PlayerInfo and C_PlayerInfo.GetContentDifficultyCreatureForPlayer then
        -- Forever uses the unit-based difficulty API. The old level-based
        -- GetCreatureDifficultyColor helper is no longer required to exist.
        local difficulty = C_PlayerInfo.GetContentDifficultyCreatureForPlayer(unit)
        if not Readable(difficulty) or type(difficulty) ~= "number" then
            return false, "difficulty is unavailable or protected"
        end
        local values = Enum and Enum.RelativeContentDifficulty
        if values and values.Trivial ~= nil then
            local qualifies = difficulty ~= values.Trivial
            return qualifies, qualifies and "green or harder" or "gray mob"
        end
        if GetDifficultyColor then color = GetDifficultyColor(difficulty) end
    elseif GetCreatureDifficultyColor and (UnitEffectiveLevel or UnitLevel) then
        local level = (UnitEffectiveLevel or UnitLevel)(unit)
        if not Readable(level) or type(level) ~= "number" then return false, "level is unavailable or protected" end
        if level == -1 then return true, "skull or boss" end
        if level <= 0 then return false, "unknown level" end
        color = GetCreatureDifficultyColor(level)
    end
    if not color then return false, "no supported difficulty API" end
    local r, g, b = color.r, color.g, color.b
    if not Readable(r) or not Readable(g) or not Readable(b)
        or type(r) ~= "number" or type(g) ~= "number" or type(b) ~= "number" then
        return false, "difficulty color is unavailable or protected"
    end
    local qualifies = r ~= g or g ~= b
    return qualifies, qualifies and "green or harder" or "gray mob"
end

local function Qualifies(unit)
    if not UnitExists or not UnitCanAttack or not UnitIsPlayer or not UnitIsDeadOrGhost
        or not UnitAffectingCombat then return false, "unit API unavailable" end
    if not True(UnitExists(unit)) then return false, "no target" end
    if not True(UnitCanAttack("player", unit)) then return false, "not attackable" end
    if not True(UnitAffectingCombat(unit)) then return false, "enemy not in combat" end
    local player, dead = UnitIsPlayer(unit), UnitIsDeadOrGhost(unit)
    if not False(player) then return false, "player or protected identity" end
    if not False(dead) then return false, "dead or protected death state" end
    if UnitPlayerControlled then
        local controlled = UnitPlayerControlled(unit)
        if not False(controlled) then return false, "pet or protected ownership" end
    end
    return Difficulty(unit)
end

local function HasOpponent()
    if Qualifies("target") or Qualifies("focus") then return true end
    for unit in pairs(plates) do if Qualifies(unit) then return true end end
    for index = 1, 5 do if Qualifies("boss" .. index) then return true end end
    return false
end

function Reminder.Refresh()
    if not popup then return end
    local inCombat = UnitAffectingCombat and True(UnitAffectingCombat("player")) or InCombatLockdown()
    if not inCombat then engaged = false end
    if not db.groupOptions.shadowform.enabled or (UnitIsDeadOrGhost and True(UnitIsDeadOrGhost("player"))) then
        previewUntil = nil; popup:Hide(); return
    end
    if inCombat then previewUntil = nil; editing = false end
    if editing then popup:SetShown(Reminder.IsLearned()); return end
    local learned, active = FormState()
    if inCombat and learned and not engaged then
        engaged = HasOpponent()
        local _, reason = Qualifies("target")
        lastReason = engaged and "qualifying fight detected" or reason
    end
    if not inCombat then lastReason = "not in combat"
    elseif not learned then lastReason = "Shadowform talent not learned"
    elseif active == nil then lastReason = "Shadowform buff state unavailable or protected"
    elseif active then lastReason = "Shadowform buff active" end
    -- Remember a qualifying pull across target loss, healing targets, and despawns.
    -- Entering Shadowform hides immediately; dropping it again during that pull reminds again.
    local preview = previewUntil and GetTime() < previewUntil
    if preview or (inCombat and engaged and learned and active == false) then popup:Show()
    else previewUntil = nil; popup:Hide() end
end

function Reminder.Test()
    if InCombatLockdown() or not db or not db.groupOptions.shadowform.enabled or not Reminder.IsLearned() then return end
    previewUntil = GetTime() + 5
    Reminder.Refresh()
end

-- Public flags and explanations only; never stringify a protected API value.
function Reminder.Status()
    if not popup then return "Shadowform reminder is not initialized." end
    Reminder.Refresh()
    local learned, active = FormState()
    local _, targetReason = Qualifies("target")
    local path = C_PlayerInfo and C_PlayerInfo.GetContentDifficultyCreatureForPlayer and "native unit difficulty"
        or (GetCreatureDifficultyColor and "legacy level color" or "unavailable")
    return "Shadowform reminder: " .. (db.groupOptions.shadowform.enabled and "enabled" or "disabled")
        .. "; learned=" .. tostring(learned) .. " (" .. learnedSource .. "); active=" .. (active == nil and "unknown" or tostring(active))
        .. " (" .. activeSource .. "); nativeForm=" .. nativeFormState
        .. "; shown=" .. tostring(popup:IsShown()) .. "; " .. lastReason
        .. "; target=" .. targetReason .. "; API=" .. path
end

function Reminder.Layout()
    if not popup or InCombatLockdown() then return end
    local options, position = db.groupOptions.shadowform, db.groups.shadowform
    local scale, fontSize = options.scale, options.fontSize * options.scale
    local iconSize = options.showIcon and options.iconSize * scale or 0
    local gap = options.showIcon and not options.hideText and 8 * scale or 0
    popup.icon:SetSize(options.iconSize * scale, options.iconSize * scale)
    popup.icon:SetShown(options.showIcon)
    popup.label:SetAlpha(options.hideText and 0 or 1)
    popup.label:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", fontSize, "OUTLINE")
    popup.label:SetWidth(0)
    local textWidth = popup.label.GetStringWidth and popup.label:GetStringWidth() or 212 * fontSize / 14
    popup.label:SetWidth(textWidth)
    popup.label:ClearAllPoints(); popup.label:SetPoint("LEFT", iconSize + gap, 0)
    popup:SetSize(math.max(40, iconSize + gap + (options.hideText and 0 or textWidth)), math.max(iconSize, fontSize * 1.5))
    popup:ClearAllPoints(); popup:SetPoint("CENTER", UIParent, "CENTER", position.x, 135 + position.y)
end

function Reminder.CancelPreview()
    previewUntil = nil
    Reminder.Refresh()
end

function Reminder.Initialize(saved, onAvailabilityChanged)
    db = saved
    availabilityChanged = onAvailabilityChanged
    popup = CreateFrame("Frame", "PriestShieldTrackerShadowformReminder", UIParent)
    popup:SetSize(240, 34); popup:SetPoint("CENTER", UIParent, "CENTER", 0, 135)
    popup:SetFrameStrata("HIGH"); popup:EnableMouse(false)
    popup.icon = popup:CreateTexture(nil, "ARTWORK")
    popup.icon:SetSize(20, 20); popup.icon:SetPoint("LEFT", 0, 0)
    popup.icon:SetTexture("Interface\\Icons\\Spell_Shadow_Shadowform")
    popup.label = popup:CreateFontString(nil, "OVERLAY")
    popup.label:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 14, "OUTLINE")
    popup.label:SetPoint("LEFT", 28, 0); popup.label:SetWidth(212)
    popup.label:SetJustifyH("LEFT"); popup.label:SetTextColor(1, 0.85, 1, 1)
    popup.label:SetText(L["Not In Shadowform!"])
    Reminder.Layout()
    popup:Hide()
    events = CreateFrame("Frame")
    for _, event in ipairs({ "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_ENTERING_WORLD",
        "PLAYER_TARGET_CHANGED", "PLAYER_FOCUS_CHANGED", "UPDATE_SHAPESHIFT_FORM", "UPDATE_SHAPESHIFT_FORMS",
        "SPELLS_CHANGED", "LEARNED_SPELL_IN_SKILL_LINE", "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST",
        "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED" }) do events:RegisterEvent(event) end
    events:RegisterUnitEvent("UNIT_AURA", "player")
    events:SetScript("OnEvent", function(_, event, unit)
        if event == "SPELLS_CHANGED" or event == "LEARNED_SPELL_IN_SKILL_LINE"
            or event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_REGEN_DISABLED"
            or event == "UPDATE_SHAPESHIFT_FORMS" then spellDirty = true end
        if event == "NAME_PLATE_UNIT_ADDED" or event == "NAME_PLATE_UNIT_REMOVED" then
            if Readable(unit) and type(unit) == "string" then
                plates[unit] = event == "NAME_PLATE_UNIT_ADDED" and true or nil
            end
        elseif event == "PLAYER_ENTERING_WORLD" then
            engaged = false; plates = {}; previewUntil = nil
            if C_NamePlate and C_NamePlate.GetNamePlates then
                for _, plate in ipairs(C_NamePlate.GetNamePlates()) do
                    local token = plate.namePlateUnitToken
                    if Readable(token) and type(token) == "string" then plates[token] = true end
                end
            end
        elseif event == "PLAYER_REGEN_ENABLED" then
            engaged = false; previewUntil = nil; popup:Hide(); return
        end
        Reminder.Refresh()
    end)
    events:SetScript("OnUpdate", function(_, delta)
        elapsed = elapsed + delta
        if elapsed < 0.2 then return end
        elapsed = 0
        if InCombatLockdown() or previewUntil then Reminder.Refresh() end
    end)
    Reminder.Refresh()
end
