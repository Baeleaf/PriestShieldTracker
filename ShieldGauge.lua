-- A native status bar moves a clip up the artwork. Its range and value can
-- both be secret in combat, so Lua never calculates the fill fraction.
local _, ns = ...
local A = ns.Appearance
local G = {}
ns.ShieldGauge = G

local WHITE = "Interface\\Buttons\\WHITE8x8"
local ART = "Interface\\AddOns\\PriestShieldTracker\\Media\\ShieldGauge"
local FONT = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
local IMMEDIATE = Enum.StatusBarInterpolation and Enum.StatusBarInterpolation.Immediate
local gauges = {}
-- Vertical bounds in each 256 px texture, including the antialiased edges.
local shapes = {
    arcs = { file = "Arcs", top = 24, bottom = 232 },
    halo = { file = "Halo", top = 9, bottom = 247 },
    crescent = { file = "Crescent", top = 22, bottom = 234 },
}
G.choices = { { "bar", "Bar" }, { "arcs", "Split Arcs" }, { "halo", "Halo" }, { "crescent", "Crescent" } }

function G.IsGauge(style) return shapes[style] ~= nil end

local function Meter(parent, orientation)
    local meter = CreateFrame("StatusBar", nil, parent)
    meter:SetStatusBarTexture(WHITE)
    meter:SetStatusBarColor(1, 1, 1, 0)
    meter:SetOrientation(orientation)
    meter:SetMinMaxValues(0, 1)
    meter:SetValue(0)
    return meter
end

local function Artwork(parent, anchor, layer)
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetAllPoints(anchor)
    local texture = frame:CreateTexture(nil, layer)
    texture:SetAllPoints(frame)
    return texture, frame
end

local function Text(parent, color, role)
    local text = parent:CreateFontString(nil, "OVERLAY")
    text:SetFont(FONT, 12, "OUTLINE")
    text:SetShadowOffset(1, -1)
    A.Text(text, color)
    A.DisplayText(text, role, "shield")
    return text
end

local function Color(gauge, r, g, b)
    gauge.fill:SetVertexColor(0.22 + 0.78 * r, 0.22 + 0.78 * g, 0.22 + 0.78 * b, 1)
    gauge.track:SetVertexColor(0.22 + 0.3 * r, 0.22 + 0.3 * g, 0.22 + 0.3 * b, 0.55)
end

function G.Create(parent, live)
    local root = CreateFrame("Frame", nil, parent)
    local content = root
    local gate
    if live then
        -- As with the PST bar, a 0..1 horizontal gate hides the whole display
        -- at zero absorbs and fully exposes it for any positive whole point.
        gate = Meter(root, "HORIZONTAL")
        gate:SetPoint("TOPLEFT", root, "TOPLEFT")
        content = CreateFrame("Frame", nil, gate)
        content:SetClipsChildren(true)
        content:SetPoint("TOPRIGHT", gate:GetStatusBarTexture(), "TOPRIGHT")
    end
    local track = Artwork(content, root, "BACKGROUND")
    local meter = Meter(content, "VERTICAL")
    local clip = CreateFrame("Frame", nil, meter)
    clip:SetClipsChildren(true)
    clip:SetPoint("TOPLEFT", meter:GetStatusBarTexture(), "TOPLEFT")
    local fill, fillFrame = Artwork(clip, root, "ARTWORK")
    local textLayer = CreateFrame("Frame", nil, content)
    textLayer:SetAllPoints(root)
    textLayer:SetFrameLevel(fillFrame:GetFrameLevel() + 1)
    local amount = Text(textLayer, "numbers", "number")
    local label = Text(textLayer, "labels", "label")
    label:SetPoint("BOTTOM", amount, "TOP", 0, 2)
    label:SetText(ns.L["Absorb"])
    local gauge = { root = root, content = content, gate = gate, track = track, meter = meter,
        clip = clip, fill = fill, amount = amount, label = label }
    gauges[#gauges + 1] = gauge
    Color(gauge, A.Color("absorb"))
    root:Hide()
    return gauge
end

function G.Layout(gauge, style, size, fontSize)
    local shape = shapes[style]
    if not shape then return end
    if gauge.style ~= style then
        local file = ART .. shape.file
        gauge.track:SetTexture(file)
        gauge.fill:SetTexture(file)
        gauge.style = style
    end
    gauge.root:SetSize(size, size)
    if gauge.gate then
        gauge.gate:SetSize(size, size)
        gauge.content:SetSize(size, size)
    end
    local height = size * (shape.bottom - shape.top) / 256
    gauge.meter:ClearAllPoints()
    gauge.meter:SetPoint("TOPLEFT", gauge.root, "TOPLEFT", 0, -size * shape.top / 256)
    gauge.meter:SetSize(size, height)
    gauge.clip:SetSize(size, height)
    gauge.amount:SetFont(FONT, fontSize * 1.25, "OUTLINE")
    gauge.label:SetFont(FONT, fontSize, "OUTLINE")
    gauge.amount:ClearAllPoints()
    gauge.amount:SetPoint("CENTER", gauge.root, "CENTER", 0, -0.24 * size)
end

function G.SetValue(gauge, maximum, amount)
    gauge.meter:SetMinMaxValues(0, maximum)
    gauge.meter:SetValue(amount, IMMEDIATE)
    gauge.amount:SetFormattedText("%.0f", amount)
    if gauge.gate then gauge.gate:SetValue(amount, IMMEDIATE) end
end

function G.ApplyColors()
    local r, g, b = A.Color("absorb")
    for _, gauge in ipairs(gauges) do Color(gauge, r, g, b) end
end
