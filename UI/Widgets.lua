local Theme = require("UI.Theme")

--------------------------------------------------
-- Drawn controls of the window: knobs, segmented choices, chips, panels
-- and the step grid of the band hits.
--
-- Every function takes the ImGui module and the context first, like
-- ReaImGui itself, so that the tests can pass a fake ImGui.
--------------------------------------------------

local Widgets = {}

local KNOB_SIZE = 46
-- Pixels of vertical drag for the whole range of a knob.
local KNOB_DRAG = 160
-- The arc of a knob starts at 7:30 and ends at 4:30.
local ARC_START = math.pi * 0.75
local ARC_END = math.pi * 2.25

local function Clamp(value, low, high)

    return math.max(low, math.min(high, value))

end

-- The visible part of a label ("Energy in##section" -> "Energy in").
local function Visible(label)

    return (label:gsub("##.*$", ""))

end

-- Small upper-case title above a group of controls.
function Widgets.Caption(ImGui, ctx, text)

    ImGui.PushStyleColor(ctx, ImGui.Col_Text, Theme.colors.muted)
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

-- A rounded panel. Always call EndCard, even when nothing is drawn.
function Widgets.BeginCard(ImGui, ctx, id, width)

    local flags = ImGui.ChildFlags_Borders | ImGui.ChildFlags_AutoResizeY | ImGui.ChildFlags_AlwaysUseWindowPadding

    return ImGui.BeginChild(ctx, id, width or 0, 0, flags)

end

function Widgets.EndCard(ImGui, ctx)

    ImGui.EndChild(ctx)

end

local function PushAccent(ImGui, ctx)

    local c = Theme.colors

    ImGui.PushStyleColor(ctx, ImGui.Col_Button, c.accent)
    ImGui.PushStyleColor(ctx, ImGui.Col_ButtonHovered, c.accentHovered)
    ImGui.PushStyleColor(ctx, ImGui.Col_ButtonActive, c.accentActive)
    ImGui.PushStyleColor(ctx, ImGui.Col_Text, c.accentText)

end

local function PopAccent(ImGui, ctx)

    ImGui.PopStyleColor(ctx, 4)

end

-- The main action: a filled amber button.
function Widgets.AccentButton(ImGui, ctx, label, width, height)

    PushAccent(ImGui, ctx)

    local clicked = ImGui.Button(ctx, label, width or 0, height or 0)

    PopAccent(ImGui, ctx)

    return clicked

end

-- A secondary action: an outlined button.
function Widgets.GhostButton(ImGui, ctx, label, width, height)

    ImGui.PushStyleColor(ctx, ImGui.Col_Button, 0x00000000)
    ImGui.PushStyleColor(ctx, ImGui.Col_Border, Theme.colors.muted)
    ImGui.PushStyleVar(ctx, ImGui.StyleVar_FrameBorderSize, 1)

    local clicked = ImGui.Button(ctx, label, width or 0, height or 0)

    ImGui.PopStyleVar(ctx)
    ImGui.PopStyleColor(ctx, 2)

    return clicked

end

-- One choice among a few, as joined buttons. `choices` is a list of
-- { id, label, tooltip }. Returns changed and the id chosen.
function Widgets.Segmented(ImGui, ctx, id, choices, current, width)

    local result, changed = current, false

    ImGui.PushID(ctx, id)
    ImGui.PushStyleVar(ctx, ImGui.StyleVar_ItemSpacing, 2, 0)

    for index, choice in ipairs(choices) do

        if index > 1 then
            ImGui.SameLine(ctx)
        end

        local selected = choice.id == current

        if selected then
            PushAccent(ImGui, ctx)
        end

        if ImGui.Button(ctx, choice.label, width or 0, 0) and not selected then
            result, changed = choice.id, true
        end

        if selected then
            PopAccent(ImGui, ctx)
        end

        if choice.tooltip then
            ImGui.SetItemTooltip(ctx, choice.tooltip)
        end

    end

    ImGui.PopStyleVar(ctx)
    ImGui.PopID(ctx)

    return changed, result

end

-- A rounded label with a colored dot (summary of the song, legend).
function Widgets.Chip(ImGui, ctx, text, color)

    local drawList = ImGui.GetWindowDrawList(ctx)
    local x, y = ImGui.GetCursorScreenPos(ctx)
    local textWidth, textHeight = ImGui.CalcTextSize(ctx, text)
    local dot = color and 12 or 0
    local width, height = textWidth + 20 + dot, textHeight + 8

    ImGui.DrawList_AddRectFilled(drawList, x, y, x + width, y + height, Theme.colors.field, height / 2)

    if color then
        ImGui.DrawList_AddCircleFilled(drawList, x + 13, y + height / 2, 4, color)
    end

    ImGui.DrawList_AddText(drawList, x + 10 + dot, y + 4, Theme.colors.text, text)
    ImGui.Dummy(ctx, width, height)

end

-- A rotary control: drag up or down, double-click to reset. `format`
-- turns the value into the text shown under the knob.
function Widgets.Knob(ImGui, ctx, label, value, min, max, format, default)

    local drawList = ImGui.GetWindowDrawList(ctx)
    local caption = Visible(label)
    local text = format(value)
    local captionWidth = ImGui.CalcTextSize(ctx, caption)
    local valueWidth = ImGui.CalcTextSize(ctx, "100%")
    -- The knob is centered in a slot as wide as its caption.
    local slot = math.max(KNOB_SIZE, captionWidth, valueWidth)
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

    if changed then
        text = format(value)
    end

    local c = Theme.colors
    local cx, cy = left + KNOB_SIZE / 2, y + KNOB_SIZE / 2
    local radius = KNOB_SIZE / 2 - 3
    local angle = ARC_START + (ARC_END - ARC_START) * (value - min) / (max - min)

    ImGui.DrawList_AddCircleFilled(drawList, cx, cy, radius - 5, c.field)
    ImGui.DrawList_PathArcTo(drawList, cx, cy, radius, ARC_START, ARC_END)
    ImGui.DrawList_PathStroke(drawList, c.border, ImGui.DrawFlags_None, 4)

    if value > min then
        ImGui.DrawList_PathArcTo(drawList, cx, cy, radius, ARC_START, angle)
        ImGui.DrawList_PathStroke(drawList, c.accent, ImGui.DrawFlags_None, 4)
    end

    ImGui.DrawList_AddLine(drawList, cx + math.cos(angle) * (radius - 14), cy + math.sin(angle) * (radius - 14),
        cx + math.cos(angle) * (radius - 6), cy + math.sin(angle) * (radius - 6), c.text, 2)

    local center = x + slot / 2
    local textWidth, textHeight = ImGui.CalcTextSize(ctx, text)

    ImGui.SetCursorScreenPos(ctx, center - textWidth / 2, y + KNOB_SIZE + 2)
    ImGui.Text(ctx, text)

    ImGui.SetCursorScreenPos(ctx, center - captionWidth / 2, y + KNOB_SIZE + 6 + textHeight)
    ImGui.PushStyleColor(ctx, ImGui.Col_Text, c.muted)
    ImGui.Text(ctx, caption)
    ImGui.PopStyleColor(ctx)
    ImGui.EndGroup(ctx)

    return changed, value

end

-- One button per sixteenth of a bar, the beats marked. Returns the
-- position clicked, or nil. `active` is a set of positions.
function Widgets.StepGrid(ImGui, ctx, steps, perBeat, active, width)

    local drawList = ImGui.GetWindowDrawList(ctx)
    local gap = 3
    local size = math.max(10, math.min(26, (width - gap * (steps - 1)) / steps))
    local clicked = nil
    local c = Theme.colors

    ImGui.PushStyleVar(ctx, ImGui.StyleVar_ItemSpacing, gap, 0)

    for position = 0, steps - 1 do

        if position > 0 then
            ImGui.SameLine(ctx)
        end

        local x, y = ImGui.GetCursorScreenPos(ctx)

        if ImGui.InvisibleButton(ctx, "step_" .. position, size, size + 8) then
            clicked = position
        end

        local color = active[position] and c.accent or c.field

        if not active[position] and ImGui.IsItemHovered(ctx) then
            color = c.fieldHovered
        end

        ImGui.DrawList_AddRectFilled(drawList, x, y, x + size, y + size + 8, color, 4)

        if position % perBeat == 0 then
            ImGui.DrawList_AddRectFilled(drawList, x, y + size + 10, x + size, y + size + 12, c.muted)
        end

    end

    ImGui.PopStyleVar(ctx)
    ImGui.Dummy(ctx, 1, 6)

    return clicked

end

return Widgets
