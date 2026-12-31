local Theme = require("UI.Theme")
local Icons = require("UI.Icons")

--------------------------------------------------
-- Drawn controls of the window: knobs, segmented choices, tiles, chips,
-- panels, icon buttons and the step grid of the band hits.
--
-- Every function takes the ImGui module and the context first, like
-- ReaImGui itself, so that the tests can pass a fake ImGui.
--------------------------------------------------

local Widgets = {}

local KNOB_SIZE = 56
-- Pixels of vertical drag for the whole range of a knob.
local KNOB_DRAG = 160
-- The arc of a knob starts at 7:30 and ends at 4:30.
local ARC_START = math.pi * 0.75
local ARC_END = math.pi * 2.25

local ICON_SIZE = 15
-- Inner margin of a segmented strip.
local SEGMENT_PADDING = 3

local function Clamp(value, low, high)

    return math.max(low, math.min(high, value))

end

-- The visible part of a label ("Energy in##section" -> "Energy in").
local function Visible(label)

    return (label:gsub("##.*$", ""))

end

Widgets.Visible = Visible

-- Spaces wide enough to leave room for an icon before a label.
local function IconRoom(ImGui, ctx)

    local room = "  "

    while ImGui.CalcTextSize(ctx, room) < ICON_SIZE + 6 do
        room = room .. " "
    end

    return room

end

--------------------------------------------------
-- Text
--------------------------------------------------

-- Small upper-case title above a group of controls.
function Widgets.Caption(ImGui, ctx, text)

    ImGui.PushStyleColor(ctx, ImGui.Col_Text, Theme.colors.caption)
    ImGui.PushFont(ctx, nil, Theme.sizes.caption)
    ImGui.Text(ctx, text:upper())
    ImGui.PopFont(ctx)
    ImGui.PopStyleColor(ctx)

end

function Widgets.Muted(ImGui, ctx, text)

    ImGui.PushStyleColor(ctx, ImGui.Col_Text, Theme.colors.muted)
    ImGui.TextWrapped(ctx, text)
    ImGui.PopStyleColor(ctx)

end

-- An icon followed by a line of text.
function Widgets.IconText(ImGui, ctx, icon, text, iconColor, textColor)

    local drawList = ImGui.GetWindowDrawList(ctx)
    local x, y = ImGui.GetCursorScreenPos(ctx)
    local _, height = ImGui.CalcTextSize(ctx, "A")

    Icons.Draw(ImGui, drawList, icon, x, y + (height - 14) / 2, 14, iconColor)
    ImGui.SetCursorScreenPos(ctx, x + 22, y)
    ImGui.PushStyleColor(ctx, ImGui.Col_Text, textColor or Theme.colors.text)
    ImGui.TextWrapped(ctx, text)
    ImGui.PopStyleColor(ctx)

end

--------------------------------------------------
-- Panels
--------------------------------------------------

local TONES = {
    panel = {"panel", "border"},
    error = {"errorBackground", "error"},
    warning = {"warm", "accent"}
}

-- A rounded panel. Always call EndCard, even when nothing is drawn.
-- tone: "panel" (default), "error" or "warning".
function Widgets.BeginCard(ImGui, ctx, id, width, tone)

    local colors = TONES[tone or "panel"]
    local flags = ImGui.ChildFlags_Borders | ImGui.ChildFlags_AutoResizeY | ImGui.ChildFlags_AlwaysUseWindowPadding

    ImGui.PushStyleColor(ctx, ImGui.Col_ChildBg, Theme.colors[colors[1]])
    ImGui.PushStyleColor(ctx, ImGui.Col_Border, Theme.colors[colors[2]])
    ImGui.PushStyleVar(ctx, ImGui.StyleVar_WindowPadding, 16, 14)

    local visible = ImGui.BeginChild(ctx, id, width or 0, 0, flags)

    ImGui.PopStyleVar(ctx)
    ImGui.PopStyleColor(ctx, 2)

    return visible

end

function Widgets.EndCard(ImGui, ctx)

    ImGui.EndChild(ctx)

end

--------------------------------------------------
-- Buttons
--------------------------------------------------

local function PushAccent(ImGui, ctx)

    local c = Theme.colors

    ImGui.PushStyleColor(ctx, ImGui.Col_Button, c.accent)
    ImGui.PushStyleColor(ctx, ImGui.Col_ButtonHovered, c.accentHovered)
    ImGui.PushStyleColor(ctx, ImGui.Col_ButtonActive, c.accentActive)
    ImGui.PushStyleColor(ctx, ImGui.Col_Border, c.accent)
    ImGui.PushStyleColor(ctx, ImGui.Col_Text, c.accentText)

end

local function PopAccent(ImGui, ctx)

    ImGui.PopStyleColor(ctx, 5)

end

-- The main action: a filled amber button.
function Widgets.AccentButton(ImGui, ctx, label, width, height)

    PushAccent(ImGui, ctx)

    local clicked = ImGui.Button(ctx, label, width or 0, height or 0)

    PopAccent(ImGui, ctx)

    return clicked

end

-- A secondary action: an amber outline.
function Widgets.GhostButton(ImGui, ctx, label, width, height)

    local c = Theme.colors

    ImGui.PushStyleColor(ctx, ImGui.Col_Button, 0x00000000)
    ImGui.PushStyleColor(ctx, ImGui.Col_ButtonHovered, Theme.Alpha(c.accent, 0.12))
    ImGui.PushStyleColor(ctx, ImGui.Col_ButtonActive, Theme.Alpha(c.accent, 0.22))
    ImGui.PushStyleColor(ctx, ImGui.Col_Border, c.accent)
    ImGui.PushStyleColor(ctx, ImGui.Col_Text, c.ghostText)

    local clicked = ImGui.Button(ctx, label, width or 0, height or 0)

    ImGui.PopStyleColor(ctx, 5)

    return clicked

end

-- A button with an icon before its label. `id` names the button (the
-- label can be shared by several buttons, as "New").
function Widgets.IconButton(ImGui, ctx, icon, label, id, iconColor)

    local clicked = ImGui.Button(ctx, IconRoom(ImGui, ctx) .. label .. "###" .. id)
    local x, y = ImGui.GetItemRectMin(ctx)
    local _, bottom = ImGui.GetItemRectMax(ctx)

    Icons.Draw(ImGui, ImGui.GetWindowDrawList(ctx), icon, x + 11, y + (bottom - y - ICON_SIZE) / 2, ICON_SIZE,
        iconColor or Theme.colors.text)

    return clicked

end

--------------------------------------------------
-- Choices
--------------------------------------------------

local function ChoiceWidth(ImGui, ctx, choice, width)

    return width or (ImGui.CalcTextSize(ctx, choice.label) + 24)

end

-- Joined buttons on a dark strip, the choice underlined in amber.
local function DrawStrip(ImGui, ctx, choices, current, width)

    local c = Theme.colors
    local drawList = ImGui.GetWindowDrawList(ctx)
    local height = ImGui.GetFrameHeight(ctx)
    local total = SEGMENT_PADDING * (#choices + 1)
    local result, changed = current, false

    for _, choice in ipairs(choices) do
        total = total + ChoiceWidth(ImGui, ctx, choice, width)
    end

    local x, y = ImGui.GetCursorScreenPos(ctx)
    local bottom = y + height + SEGMENT_PADDING * 2

    ImGui.BeginGroup(ctx)
    ImGui.DrawList_AddRectFilled(drawList, x, y, x + total, bottom, c.segment, 8)
    ImGui.DrawList_AddRect(drawList, x, y, x + total, bottom, c.segmentBorder, 8, ImGui.DrawFlags_None, 1)

    ImGui.PushStyleVar(ctx, ImGui.StyleVar_ItemSpacing, SEGMENT_PADDING, 0)
    ImGui.PushStyleVar(ctx, ImGui.StyleVar_FrameBorderSize, 0)
    ImGui.PushStyleVar(ctx, ImGui.StyleVar_FrameRounding, 6)
    ImGui.PushStyleColor(ctx, ImGui.Col_Button, 0x00000000)
    ImGui.PushStyleColor(ctx, ImGui.Col_ButtonHovered, c.field)
    ImGui.PushStyleColor(ctx, ImGui.Col_ButtonActive, c.segmentOn)

    ImGui.SetCursorScreenPos(ctx, x + SEGMENT_PADDING, y + SEGMENT_PADDING)

    for index, choice in ipairs(choices) do

        if index > 1 then
            ImGui.SameLine(ctx)
        end

        local selected = choice.id == current

        ImGui.PushStyleColor(ctx, ImGui.Col_Text, selected and c.white or c.segmentText)

        if selected then
            ImGui.PushStyleColor(ctx, ImGui.Col_Button, c.segmentOn)
            ImGui.PushStyleColor(ctx, ImGui.Col_ButtonHovered, c.segmentOn)
        end

        if ImGui.Button(ctx, choice.label, ChoiceWidth(ImGui, ctx, choice, width), height) and not selected then
            result, changed = choice.id, true
        end

        if selected then

            local left = ImGui.GetItemRectMin(ctx)
            local right, lower = ImGui.GetItemRectMax(ctx)

            ImGui.DrawList_AddRectFilled(drawList, left + 2, lower - 2, right - 2, lower, c.accent, 1)
            ImGui.PopStyleColor(ctx, 2)

        end

        ImGui.PopStyleColor(ctx)

        if choice.tooltip then
            ImGui.SetItemTooltip(ctx, choice.tooltip)
        end

    end

    ImGui.PopStyleColor(ctx, 3)
    ImGui.PopStyleVar(ctx, 3)

    -- The strip takes its whole size in the layout.
    ImGui.SetCursorScreenPos(ctx, x, y)
    ImGui.Dummy(ctx, total, bottom - y)
    ImGui.EndGroup(ctx)

    return changed, result

end

-- Separate buttons: the choice filled in amber (keys), or outlined in
-- amber on a warm background (tiles).
local function DrawButtons(ImGui, ctx, choices, current, width, style)

    local c = Theme.colors
    local result, changed = current, false
    local keys = style == "keys"

    ImGui.PushStyleVar(ctx, ImGui.StyleVar_ItemSpacing, keys and 4 or 8, keys and 4 or 8)

    for index, choice in ipairs(choices) do

        if index > 1 then
            ImGui.SameLine(ctx)
        end

        local selected = choice.id == current

        if selected and keys then
            PushAccent(ImGui, ctx)
        elseif selected then
            ImGui.PushStyleColor(ctx, ImGui.Col_Button, c.warm)
            ImGui.PushStyleColor(ctx, ImGui.Col_ButtonHovered, c.warm)
            ImGui.PushStyleColor(ctx, ImGui.Col_ButtonActive, c.warm)
            ImGui.PushStyleColor(ctx, ImGui.Col_Border, c.accent)
            ImGui.PushStyleColor(ctx, ImGui.Col_Text, c.white)
            ImGui.PushStyleVar(ctx, ImGui.StyleVar_FrameBorderSize, 2)
        else
            ImGui.PushStyleColor(ctx, ImGui.Col_Button, keys and c.field or c.panel)
            ImGui.PushStyleColor(ctx, ImGui.Col_ButtonHovered, c.fieldHovered)
            ImGui.PushStyleColor(ctx, ImGui.Col_ButtonActive, c.fieldActive)
            ImGui.PushStyleColor(ctx, ImGui.Col_Border, keys and c.field or c.fieldBorder)
            ImGui.PushStyleColor(ctx, ImGui.Col_Text, c.soft)
        end

        if ImGui.Button(ctx, choice.label, ChoiceWidth(ImGui, ctx, choice, width), keys and 0 or 34) and
            not selected then
            result, changed = choice.id, true
        end

        ImGui.PopStyleColor(ctx, 5)

        if selected and not keys then
            ImGui.PopStyleVar(ctx)
        end

        if choice.tooltip then
            ImGui.SetItemTooltip(ctx, choice.tooltip)
        end

    end

    ImGui.PopStyleVar(ctx)

    return changed, result

end

-- One choice among a few. `choices` is a list of { id, label, tooltip }.
-- style: "strip" (default: joined buttons on a dark strip, the choice
-- underlined), "keys" (separate buttons, the choice filled in amber) or
-- "tiles" (larger buttons, the choice outlined in amber).
-- Returns changed and the id chosen.
function Widgets.Segmented(ImGui, ctx, id, choices, current, width, style)

    ImGui.PushID(ctx, id)

    local changed, result

    if (style or "strip") == "strip" then
        changed, result = DrawStrip(ImGui, ctx, choices, current, width)
    else
        changed, result = DrawButtons(ImGui, ctx, choices, current, width, style)
    end

    ImGui.PopID(ctx)

    return changed, result

end

-- Large choices with a title and a description line (and an icon).
-- `choices` is a list of { id, label, detail, icon }.
function Widgets.Tiles(ImGui, ctx, id, choices, current, width)

    local c = Theme.colors
    local drawList = ImGui.GetWindowDrawList(ctx)
    local result, changed = current, false
    local height = 58

    ImGui.PushID(ctx, id)

    for index, choice in ipairs(choices) do

        if index > 1 then
            ImGui.SameLine(ctx, 0, 10)
        end

        local x, y = ImGui.GetCursorScreenPos(ctx)
        local selected = choice.id == current

        if ImGui.InvisibleButton(ctx, choice.label, width, height) and not selected then
            result, changed = choice.id, true
        end

        local hovered = ImGui.IsItemHovered(ctx)
        local background = selected and c.warm or (hovered and c.field or c.panel)
        local detailColor = selected and c.ghostText or c.muted
        local detailX = x + 13

        ImGui.DrawList_AddRectFilled(drawList, x, y, x + width, y + height, background, 10)
        ImGui.DrawList_AddRect(drawList, x, y, x + width, y + height, selected and c.accent or c.fieldBorder, 10,
            ImGui.DrawFlags_None, selected and 2 or 1)
        ImGui.DrawList_AddText(drawList, x + 13, y + 10, c.white, choice.label)

        if choice.icon then
            Icons.Draw(ImGui, drawList, choice.icon, x + 13, y + 32, 14, detailColor)
            detailX = detailX + 20
        end

        ImGui.DrawList_AddText(drawList, detailX, y + 32, detailColor, choice.detail)

    end

    ImGui.PopID(ctx)

    return changed, result

end

--------------------------------------------------
-- Chips, logo
--------------------------------------------------

function Widgets.ChipWidth(ImGui, ctx, text, icon)

    return ImGui.CalcTextSize(ctx, text) + 22 + (icon and 18 or 0)

end

-- A rounded label, with an optional icon.
function Widgets.Chip(ImGui, ctx, text, icon)

    local c = Theme.colors
    local drawList = ImGui.GetWindowDrawList(ctx)
    local x, y = ImGui.GetCursorScreenPos(ctx)
    local _, textHeight = ImGui.CalcTextSize(ctx, text)
    local room = icon and 18 or 0
    local width, height = Widgets.ChipWidth(ImGui, ctx, text, icon), textHeight + 8

    ImGui.DrawList_AddRectFilled(drawList, x, y, x + width, y + height, c.field, height / 2)

    if icon then
        Icons.Draw(ImGui, drawList, icon, x + 10, y + (height - 13) / 2, 13, c.soft)
    end

    ImGui.DrawList_AddText(drawList, x + 11 + room, y + 4, c.soft, text)
    ImGui.Dummy(ctx, width, height)

end

-- The amber square with a lightning bolt.
function Widgets.Logo(ImGui, ctx, size)

    local drawList = ImGui.GetWindowDrawList(ctx)
    local x, y = ImGui.GetCursorScreenPos(ctx)

    ImGui.DrawList_AddRectFilled(drawList, x, y, x + size, y + size, Theme.colors.accent, size * 0.27)
    Icons.Draw(ImGui, drawList, "bolt", x, y, size, Theme.colors.accentText)
    ImGui.Dummy(ctx, size, size)

end

--------------------------------------------------
-- Knob
--------------------------------------------------

-- A rotary control: drag up or down, double-click to reset. `format`
-- turns the value into the text shown under the knob.
function Widgets.Knob(ImGui, ctx, label, value, min, max, format, default)

    local c = Theme.colors
    local drawList = ImGui.GetWindowDrawList(ctx)
    local caption = Visible(label):upper()

    ImGui.PushFont(ctx, nil, Theme.sizes.caption)

    local captionWidth = ImGui.CalcTextSize(ctx, caption)

    ImGui.PopFont(ctx)

    -- The knob is centered in a slot as wide as its caption.
    local slot = math.max(KNOB_SIZE + 16, captionWidth)
    local x, y = ImGui.GetCursorScreenPos(ctx)
    local left = x + (slot - KNOB_SIZE) / 2
    local changed = false

    ImGui.BeginGroup(ctx)
    ImGui.SetCursorScreenPos(ctx, left, y)
    ImGui.InvisibleButton(ctx, label, KNOB_SIZE, KNOB_SIZE)

    if ImGui.IsItemActive(ctx) then

        local _, dy = ImGui.GetMouseDelta(ctx)

        if dy ~= 0 then
            value = Clamp(value - dy * (max - min) / KNOB_DRAG, min, max)
            changed = true
        end

    end

    if default ~= nil and ImGui.IsItemHovered(ctx) and ImGui.IsMouseDoubleClicked(ctx, ImGui.MouseButton_Left) then
        value, changed = default, true
    end

    ImGui.SetItemTooltip(ctx, default ~= nil and "Drag up or down. Double-click to reset." or "Drag up or down.")

    local cx, cy = left + KNOB_SIZE / 2, y + KNOB_SIZE / 2
    local radius = KNOB_SIZE / 2 - 4
    local angle = ARC_START + (ARC_END - ARC_START) * (value - min) / (max - min)

    ImGui.DrawList_PathArcTo(drawList, cx, cy, radius, ARC_START, ARC_END)
    ImGui.DrawList_PathStroke(drawList, c.fieldBorder, ImGui.DrawFlags_None, 5)

    if value > min then
        ImGui.DrawList_PathArcTo(drawList, cx, cy, radius, ARC_START, angle)
        ImGui.DrawList_PathStroke(drawList, c.accent, ImGui.DrawFlags_None, 5)
    end

    ImGui.DrawList_AddCircleFilled(drawList, cx, cy, radius - 8, c.field)
    ImGui.DrawList_AddCircle(drawList, cx, cy, radius - 8, c.fieldBorder, 0, 1)
    ImGui.DrawList_AddLine(drawList, cx, cy, cx + math.cos(angle) * (radius - 9), cy + math.sin(angle) * (radius - 9),
        c.text, 2.5)

    local text = format(value)
    local center = x + slot / 2

    ImGui.PushFont(ctx, nil, Theme.sizes.value)

    local textWidth, textHeight = ImGui.CalcTextSize(ctx, text)

    ImGui.SetCursorScreenPos(ctx, center - textWidth / 2, y + KNOB_SIZE + 4)
    ImGui.Text(ctx, text)
    ImGui.PopFont(ctx)

    ImGui.PushFont(ctx, nil, Theme.sizes.caption)
    ImGui.SetCursorScreenPos(ctx, center - captionWidth / 2, y + KNOB_SIZE + 8 + textHeight)
    ImGui.PushStyleColor(ctx, ImGui.Col_Text, c.caption)
    ImGui.Text(ctx, caption)
    ImGui.PopStyleColor(ctx)
    ImGui.PopFont(ctx)
    ImGui.EndGroup(ctx)

    return changed, value

end

--------------------------------------------------
-- Step grid
--------------------------------------------------

-- One button per sixteenth of a bar, the beats lighter. Returns the
-- position clicked, or nil. `active` is a set of positions.
function Widgets.StepGrid(ImGui, ctx, steps, perBeat, active, width)

    local drawList = ImGui.GetWindowDrawList(ctx)
    local gap = 3
    local size = math.max(10, math.min(40, (width - gap * (steps - 1)) / steps))
    local clicked = nil
    local c = Theme.colors

    ImGui.PushStyleVar(ctx, ImGui.StyleVar_ItemSpacing, gap, 0)

    for position = 0, steps - 1 do

        if position > 0 then
            ImGui.SameLine(ctx)
        end

        local x, y = ImGui.GetCursorScreenPos(ctx)

        if ImGui.InvisibleButton(ctx, "step_" .. position, size, 26) then
            clicked = position
        end

        local color = position % perBeat == 0 and c.beat or c.field

        if active[position] then
            color = c.accent
        elseif ImGui.IsItemHovered(ctx) then
            color = c.fieldActive
        end

        ImGui.DrawList_AddRectFilled(drawList, x, y, x + size, y + 26, color, 4)

    end

    ImGui.PopStyleVar(ctx)

    return clicked

end

return Widgets
