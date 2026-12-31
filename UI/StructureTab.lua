local Session = require("Session")
local Theme = require("UI.Theme")
local Widgets = require("UI.Widgets")
local Labels = require("UI.Labels")
local Icons = require("UI.Icons")

--------------------------------------------------
-- Structure tab: the song as a track of blocks, its energy under it, the
-- sections of the style to add, and the settings of the selected section.
--
-- A block is as wide as its bars. Drag a block to move it, drop a section
-- of the library on the track to add it, click a block to edit it.
--------------------------------------------------

local StructureTab = {}

local TRACK_HEIGHT = 58
local ENERGY_HEIGHT = 46
local GAP = 4
local MIN_BLOCK = 46
local END_ZONE = 34
-- Width of the resize handle on the right edge of a block.
local HANDLE = 8
-- Size of the trash button in the top right corner of a block; its icon
-- is drawn at 16 px, the size of the icon grid.
local TRASH = 20

-- Drag and drop payloads.
local SECTION = "HRC_SECTION"
local LIBRARY = "HRC_LIBRARY"

local MAX_BARS = 256

--------------------------------------------------
-- Helpers
--------------------------------------------------

-- `text` shortened with ".." to fit in `width` pixels.
local function Fit(ImGui, ctx, text, width)

    if ImGui.CalcTextSize(ctx, text) <= width then
        return text
    end

    local length = utf8.len(text)

    if not length then
        return text:sub(1, 1) .. ".."
    end

    while length > 1 do

        length = length - 1

        local shortened = text:sub(1, utf8.offset(text, length + 1) - 1) .. ".."

        if ImGui.CalcTextSize(ctx, shortened) <= width then
            return shortened
        end

    end

    return ".."

end

-- Width of each block: proportional to its bars, never narrower than
-- MIN_BLOCK unless the track is too short for that.
local function BlockWidths(sections, available)

    local usable = math.max(1, available - END_ZONE - GAP * #sections)
    local widths = {}

    if MIN_BLOCK * #sections >= usable then

        for index in ipairs(sections) do
            widths[index] = usable / #sections
        end

        return widths

    end

    -- Blocks too narrow are set to MIN_BLOCK, the others share the rest.
    local fixed = {}
    local settled = false

    while not settled do

        local bars, room = 0, usable

        for index, section in ipairs(sections) do

            if fixed[index] then
                room = room - MIN_BLOCK
            else
                bars = bars + section.bars
            end

        end

        settled = true

        for index, section in ipairs(sections) do

            if fixed[index] then
                widths[index] = MIN_BLOCK
            else

                widths[index] = section.bars / bars * room

                if widths[index] < MIN_BLOCK then
                    fixed[index] = true
                    settled = false
                end

            end

        end

    end

    return widths

end

-- Sixteenths per beat: 4 in x/4, 6 in 12/8 (a dotted quarter).
local function StepsPerBeat(settings)

    if settings.beat_unit == 8 and settings.beats_per_bar % 3 == 0 then
        return 6
    end

    return math.max(1, math.floor(16 / settings.beat_unit))

end

local function Percent(value)

    return string.format("%d%%", math.floor(value * 100 + 0.5))

end

--------------------------------------------------
-- Track
--------------------------------------------------

-- Accepts a section or a library entry dropped before slot `slot`.
local function DropTarget(ImGui, ctx, drawList, slot, lineX, y)

    local action = nil

    if not ImGui.BeginDragDropTarget(ctx) then
        return nil
    end

    -- Where the section will land.
    ImGui.DrawList_AddRectFilled(drawList, lineX - 2, y - 4, lineX + 2, y + TRACK_HEIGHT + 4, Theme.colors.accent, 2)

    local flags = ImGui.DragDropFlags_AcceptNoDrawDefaultRect
    local dropped, payload = ImGui.AcceptDragDropPayload(ctx, SECTION, nil, flags)

    if dropped then
        action = {"move", tonumber(payload), slot}
    end

    dropped, payload = ImGui.AcceptDragDropPayload(ctx, LIBRARY, nil, flags)

    if dropped then
        action = {"insert", payload, slot}
    end

    ImGui.EndDragDropTarget(ctx)

    return action

end

-- The trash button of a block. Returns the action to remove it.
local function DrawTrash(window, ImGui, ctx, drawList, index, section, x, y, color, textColor)

    local action = nil

    ImGui.SetCursorScreenPos(ctx, x, y)

    if ImGui.InvisibleButton(ctx, "remove_" .. index, TRASH, TRASH) then
        action = {"remove", index}
    end

    local hovered = ImGui.IsItemHovered(ctx)

    if hovered then
        ImGui.DrawList_AddRectFilled(drawList, x, y, x + TRASH, y + TRASH, Theme.Shade(color, -0.25), 5)
        ImGui.SetTooltip(ctx, "Remove " .. section.name)
    end

    -- Opaque: a translucent color shows darker where two strokes meet.
    local iconColor = textColor

    if hovered then
        iconColor = Theme.colors.white
    elseif color & 0xFF == 0xFF then
        iconColor = Theme.Mix(color, textColor, 0.8)
    end

    Icons.Draw(ImGui, drawList, "trash", x + 2, y + 2, TRASH - 4, iconColor)

    return action

end

-- The right edge of a block: drag it to change the number of bars. The
-- scale (pixels per bar) is kept from the start of the drag, so that the
-- track does not move under the mouse while the bars change.
local function DrawResizeHandle(window, ImGui, ctx, drawList, index, section, x, y, width)

    local left = x + width - HANDLE + 2

    ImGui.SetCursorScreenPos(ctx, left, y)
    ImGui.InvisibleButton(ctx, "resize_" .. index, HANDLE, TRACK_HEIGHT)

    local active = ImGui.IsItemActive(ctx)
    local resizing = window.resizing

    if active or ImGui.IsItemHovered(ctx) then
        ImGui.SetMouseCursor(ctx, ImGui.MouseCursor_ResizeEW)
        ImGui.DrawList_AddRectFilled(drawList, left + 2, y + 14, left + 4, y + TRACK_HEIGHT - 14, Theme.colors.white,
            1)
        ImGui.SetTooltip(ctx, string.format("%d bars: drag to change", section.bars))
    end

    if active then

        if not resizing or resizing.index ~= index then
            resizing = {
                index = index,
                bars = section.bars,
                offset = 0,
                perBar = width / section.bars
            }
            window.resizing = resizing
        end

        local dx = ImGui.GetMouseDelta(ctx)

        resizing.offset = resizing.offset + dx
        section.bars = math.max(1, math.min(MAX_BARS, resizing.bars + math.floor(resizing.offset / resizing.perBar +
            0.5)))

    elseif resizing and resizing.index == index then

        window.resizing = nil

    end

end

local function DrawBlock(window, ImGui, ctx, drawList, index, section, x, y, width, count)

    local source = window:Source(section)
    local c = Theme.colors
    local action = nil

    ImGui.SetCursorScreenPos(ctx, x, y)
    -- The trash and the resize handle drawn over the block take the mouse.
    ImGui.SetNextItemAllowOverlap(ctx)

    if ImGui.InvisibleButton(ctx, "block_" .. index, width, TRACK_HEIGHT) then
        window.selected = index
    end

    local hovered = ImGui.IsItemHovered(ctx)

    if ImGui.BeginDragDropSource(ctx, ImGui.DragDropFlags_None) then
        ImGui.SetDragDropPayload(ctx, SECTION, tostring(index))
        ImGui.Text(ctx, "Move " .. section.name)
        ImGui.EndDragDropSource(ctx)
        window.dragging = index
    end

    local mouseX = ImGui.GetMousePos(ctx)
    local before = mouseX < x + width / 2

    action = DropTarget(ImGui, ctx, drawList, before and index or index + 1, before and x - GAP / 2 or
        x + width + GAP / 2, y)

    -- The block.
    local color = Theme.SectionColor(source and source.color)
    local textColor = Theme.TextOn(color)

    if section.play == "never" then
        color, textColor = Theme.Alpha(color, 0.25), c.muted
    end

    if hovered then
        color = Theme.Shade(color, 0.12)
    end

    if window.dragging == index then

        -- The place the block leaves while it is dragged.
        ImGui.DrawList_AddRectFilled(drawList, x, y, x + width, y + TRACK_HEIGHT, Theme.Alpha(color, 0.12), 8)
        ImGui.DrawList_AddRect(drawList, x, y, x + width, y + TRACK_HEIGHT, color, 8, ImGui.DrawFlags_None, 2)

        return action

    end

    ImGui.DrawList_AddRectFilled(drawList, x, y, x + width, y + TRACK_HEIGHT, color, 8)

    -- Hatched: played or not depending on the structure seed.
    if section.play == "seed" then

        ImGui.DrawList_PushClipRect(drawList, x, y, x + width, y + TRACK_HEIGHT, true)

        for offset = -TRACK_HEIGHT, width, 12 do
            ImGui.DrawList_AddLine(drawList, x + offset, y + TRACK_HEIGHT, x + offset + TRACK_HEIGHT, y, 0x00000024,
                6)
        end

        ImGui.DrawList_PopClipRect(drawList)

    end

    if window.selected == index then
        ImGui.DrawList_AddRect(drawList, x - 2, y - 2, x + width + 2, y + TRACK_HEIGHT + 2, c.white, 10,
            ImGui.DrawFlags_None, 2)
    end

    local detail = string.format("%d bars", section.bars)

    if section.play == "seed" then
        detail = detail .. string.format(" · %s", Percent(source and source.chance or 0.5))
    elseif section.play == "never" then
        detail = "off"
    end

    if section.feel ~= "normal" then
        detail = detail .. (section.feel == "half_time" and " · 1/2" or " · x2")
    end

    local trash = count > 1
    local nameWidth = width - 12 - (trash and TRASH + 4 or 0)

    ImGui.PushFont(ctx, nil, Theme.sizes.small + 1)
    ImGui.DrawList_AddText(drawList, x + 7, y + 8, textColor, Fit(ImGui, ctx, section.name, nameWidth))
    ImGui.PopFont(ctx)
    ImGui.DrawList_AddText(drawList, x + 7, y + 30, Theme.Alpha(textColor, 0.8), Fit(ImGui, ctx, detail, width - 12))

    if trash then
        action = DrawTrash(window, ImGui, ctx, drawList, index, section, x + width - TRASH - 4, y + 4, color,
            textColor) or action
    end

    DrawResizeHandle(window, ImGui, ctx, drawList, index, section, x, y, width)

    if hovered then
        ImGui.SetTooltip(ctx, string.format("%s: %d bars (%s)\nClick to edit, drag to move.", section.name,
            section.bars, window.Clock(window:Seconds(section.bars))))
    end

    return action

end

-- A diamond (band hits) or a square (ending) on the base line.
local function DrawMarker(ImGui, drawList, x, y, diamond)

    local c = Theme.colors
    local r = 4.5

    if diamond then
        ImGui.DrawList_AddTriangleFilled(drawList, x - r, y, x, y - r, x + r, y, c.background)
        ImGui.DrawList_AddTriangleFilled(drawList, x - r, y, x + r, y, x, y + r, c.background)
        ImGui.DrawList_PathLineTo(drawList, x - r, y)
        ImGui.DrawList_PathLineTo(drawList, x, y - r)
        ImGui.DrawList_PathLineTo(drawList, x + r, y)
        ImGui.DrawList_PathLineTo(drawList, x, y + r)
        ImGui.DrawList_PathLineTo(drawList, x - r, y)
        ImGui.DrawList_PathStroke(drawList, c.text, ImGui.DrawFlags_None, 1.5)
    else
        ImGui.DrawList_AddRectFilled(drawList, x - r, y - r, x + r, y + r, c.background)
        ImGui.DrawList_AddRect(drawList, x - r, y - r, x + r, y + r, c.text, 0, ImGui.DrawFlags_None, 1.5)
    end

end

local function DrawEnergy(ImGui, drawList, sections, positions, widths, y)

    local c = Theme.colors
    local base = y + ENERGY_HEIGHT

    ImGui.DrawList_AddLine(drawList, positions[1], base, positions[#positions] + widths[#widths], base, c.border, 1)

    for index, section in ipairs(sections) do

        local x0, x1 = positions[index], positions[index] + widths[index]
        local y0 = base - section.energy * (ENERGY_HEIGHT - 8)
        local y1 = base - section.energy_end * (ENERGY_HEIGHT - 8)
        local alpha = section.play == "never" and 0.06 or 0.18

        ImGui.DrawList_AddTriangleFilled(drawList, x0, base, x0, y0, x1, y1, Theme.Alpha(c.accent, alpha))
        ImGui.DrawList_AddTriangleFilled(drawList, x0, base, x1, y1, x1, base, Theme.Alpha(c.accent, alpha))

        if section.play ~= "never" then
            ImGui.DrawList_AddLine(drawList, x0, y0, x1, y1, c.accent, 2)
        end

    end

    -- Markers of the last bar: band hits, ending.
    for index, section in ipairs(sections) do

        local x = positions[index] + widths[index] - 6

        if section.ending ~= "none" then
            DrawMarker(ImGui, drawList, x, base - 5, false)
        elseif #section.hits.positions > 0 then
            DrawMarker(ImGui, drawList, x, base - 5, true)
        end

    end

end

local function DrawTrack(window, ImGui, ctx)

    local options = window.options
    local sections = options.sections
    local drawList = ImGui.GetWindowDrawList(ctx)
    local startX, startY = ImGui.GetCursorScreenPos(ctx)
    local available = ImGui.GetContentRegionAvail(ctx)
    local widths = BlockWidths(sections, available)
    local positions = {}
    local action = nil
    local x = startX

    window.dragging = nil

    for index, section in ipairs(sections) do

        positions[index] = x
        action = DrawBlock(window, ImGui, ctx, drawList, index, section, x, startY, widths[index], #sections) or action
        x = x + widths[index] + GAP

    end

    -- Drop zone after the last block.
    ImGui.SetCursorScreenPos(ctx, x, startY)
    ImGui.InvisibleButton(ctx, "block_end", END_ZONE, TRACK_HEIGHT)
    ImGui.SetItemTooltip(ctx, "Drop a section here to add it at the end.")
    ImGui.DrawList_AddRect(drawList, x, startY, x + END_ZONE, startY + TRACK_HEIGHT, Theme.colors.border, 8,
        ImGui.DrawFlags_None, 1)
    ImGui.DrawList_AddText(drawList, x + END_ZONE / 2 - 4, startY + TRACK_HEIGHT / 2 - 8, Theme.colors.muted, "+")

    action = DropTarget(ImGui, ctx, drawList, #sections + 1, x + GAP, startY) or action

    DrawEnergy(ImGui, drawList, sections, positions, widths, startY + TRACK_HEIGHT + 8)

    ImGui.SetCursorScreenPos(ctx, startX, startY + TRACK_HEIGHT + 8 + ENERGY_HEIGHT + 6)
    ImGui.Dummy(ctx, 1, 1)

    return action

end

local function Apply(window, action)

    if not action then
        return
    end

    local options = window.options
    local kind, value, slot = action[1], action[2], action[3]

    if kind == "move" and value then

        local target = value < slot and slot - 1 or slot

        if Session.MoveSectionTo(options, value, target) then
            window.selected = target
        end

    elseif kind == "remove" then

        if Session.RemoveSection(options, value) and window.selected > value then
            window.selected = window.selected - 1
        end

        window:SelectedSection()

    elseif kind == "insert" then

        if Session.InsertSection(window.style, options, value, slot) then
            window.selected = slot
        end

    end

end

local function DrawSong(window, ImGui, ctx)

    local bars, optional, seconds = window:Length()

    Widgets.Caption(ImGui, ctx, "Song")

    local action = DrawTrack(window, ImGui, ctx)

    local length = string.format("Length: %d bars (%s)", bars, window.Clock(seconds))

    if optional > 0 then
        length = length .. string.format(", + up to %d bars of optional sections drawn from the seed", optional)
    end

    ImGui.Text(ctx, length)
    Widgets.Muted(ImGui, ctx, "Click a block to edit it, drag it to move it, drag its right edge to change " ..
        "its bars. Under the track: the energy, " ..
        "band hits (diamond) and the ending (square). Hatched: played depending on the structure seed.")

    Apply(window, action)

end

--------------------------------------------------
-- Library
--------------------------------------------------

-- A section of the library: a pill outlined in its color, with a grip
-- and a dot. Returns true when clicked.
local function Pill(ImGui, ctx, drawList, source)

    local c = Theme.colors
    local color = Theme.SectionColor(source.color)
    local room = "  "

    while ImGui.CalcTextSize(ctx, room) < 30 do
        room = room .. " "
    end

    ImGui.PushStyleVar(ctx, ImGui.StyleVar_FrameRounding, 14)
    ImGui.PushStyleColor(ctx, ImGui.Col_Button, 0x00000000)
    ImGui.PushStyleColor(ctx, ImGui.Col_ButtonHovered, Theme.Alpha(color, 0.25))
    ImGui.PushStyleColor(ctx, ImGui.Col_ButtonActive, Theme.Alpha(color, 0.4))
    ImGui.PushStyleColor(ctx, ImGui.Col_Border, color)

    local clicked = ImGui.Button(ctx, room .. source.name .. "###lib_" .. source.id)

    ImGui.PopStyleColor(ctx, 4)
    ImGui.PopStyleVar(ctx)

    local x, y = ImGui.GetItemRectMin(ctx)
    local _, bottom = ImGui.GetItemRectMax(ctx)
    local middle = (y + bottom) / 2

    Icons.Draw(ImGui, drawList, "grip", x + 8, middle - 6, 12, c.caption)
    ImGui.DrawList_AddCircleFilled(drawList, x + 26, middle, 4, color)

    return clicked

end

local function DrawLibrary(window, ImGui, ctx)

    Widgets.Caption(ImGui, ctx, "Sections of the style")

    local drawList = ImGui.GetWindowDrawList(ctx)
    local _, selected = window:SelectedSection()
    local available = ImGui.GetContentRegionAvail(ctx)
    local lineWidth = 0
    local insert = nil

    for index, source in ipairs(window.style.structure) do

        local width = ImGui.CalcTextSize(ctx, source.name) + 64

        if index > 1 and lineWidth + width < available then
            ImGui.SameLine(ctx, 0, 6)
        else
            lineWidth = 0
        end

        lineWidth = lineWidth + width + 6

        if Pill(ImGui, ctx, drawList, source) then
            insert = source.id
        end

        ImGui.SetItemTooltip(ctx, "Drag into the song, or click to add it after the selected section.")

        if ImGui.BeginDragDropSource(ctx, ImGui.DragDropFlags_None) then
            ImGui.SetDragDropPayload(ctx, LIBRARY, source.id)
            ImGui.Text(ctx, "Add " .. source.name)
            ImGui.EndDragDropSource(ctx)
        end

    end

    if insert and Session.InsertSection(window.style, window.options, insert, selected + 1) then
        window.selected = selected + 1
    end

end

--------------------------------------------------
-- Section panel
--------------------------------------------------

local function DrawPlay(window, ImGui, ctx, section, source)

    local choices = {Labels.PLAY[1], Labels.PLAY[2]}

    if source and source.chance then

        local seed = Labels.PLAY[3]

        table.insert(choices, {
            id = seed.id,
            label = string.format("Seed (%s)", Percent(source.chance)),
            tooltip = seed.tooltip
        })

    end

    Widgets.Caption(ImGui, ctx, "Play")

    local changed, value = Widgets.Segmented(ImGui, ctx, "Play", choices, section.play)

    if changed then
        section.play = value
    end

end

local function DrawBars(window, ImGui, ctx, section)

    Widgets.Caption(ImGui, ctx, "Bars")
    ImGui.SetNextItemWidth(ctx, 130)

    local changed, value = ImGui.InputInt(ctx, "##bars", section.bars, 1, 4)

    if changed then
        section.bars = math.max(1, math.min(MAX_BARS, value))
    end

    ImGui.SameLine(ctx)
    ImGui.AlignTextToFramePadding(ctx)
    ImGui.TextDisabled(ctx, window.Clock(window:Seconds(section.bars)))

end

local function DrawTransition(ImGui, ctx, section)

    Widgets.Caption(ImGui, ctx, "Transition to the next section")
    ImGui.SetNextItemWidth(ctx, 200)

    local items, current = Labels.Combo(Labels.TRANSITIONS, section.transition)
    local changed, value = ImGui.Combo(ctx, "##transition", current, items)

    if changed then
        section.transition = Labels.TRANSITIONS[value + 1].id
    end

end

local function DrawDrums(window, ImGui, ctx, section, source)

    if not (source and Session.HasGroove(source)) then
        Widgets.Caption(ImGui, ctx, "Drums")
        Widgets.Muted(ImGui, ctx, "Written pattern: no feel or groove to choose.")
        return
    end

    Widgets.Caption(ImGui, ctx, "Feel")

    local changed, value = Widgets.Segmented(ImGui, ctx, "Feel", Labels.FEELS, section.feel)

    if changed then
        section.feel = value
    end

    Widgets.Caption(ImGui, ctx, "Drum groove")

    local grooves = Session.Grooves(window.style)
    local styleGroove = source.patterns.drums.groove

    if type(styleGroove) == "table" then
        styleGroove = table.concat(styleGroove, ", ")
    end

    local list = {{
        id = "auto",
        label = "Auto (" .. tostring(styleGroove) .. ")"
    }}

    for _, name in ipairs(grooves) do
        table.insert(list, {
            id = name,
            label = name
        })
    end

    ImGui.SetNextItemWidth(ctx, 200)

    local items, current = Labels.Combo(list, section.groove)

    changed, value = ImGui.Combo(ctx, "##groove", current, items)

    if changed then
        section.groove = list[value + 1].id
    end

    ImGui.SetItemTooltip(ctx, "Auto: the groove of the style, drawn from the groove seed when there are several.")

end

local function DrawBass(window, ImGui, ctx, section, source)

    if not section.bass then
        return
    end

    Widgets.Caption(ImGui, ctx, "Bass")

    if window.options.bass_line ~= "style" then
        Widgets.Muted(ImGui, ctx, "Set for the whole song in Drums & Bass: " ..
            Labels.Of(Labels.BASS, window.options.bass_line) .. ".")
        return
    end

    local styleMode = source and source.bass and source.bass.mode or window.style.settings.bass.mode
    local list = {{
        id = "style",
        label = "Style (" .. Labels.Of(Labels.BASS, styleMode) .. ")"
    }}

    for index = 2, #Labels.BASS do
        table.insert(list, Labels.BASS[index])
    end

    ImGui.SetNextItemWidth(ctx, 200)

    local items, current = Labels.Combo(list, section.bass)
    local changed, value = ImGui.Combo(ctx, "##bass", current, items)

    if changed then
        section.bass = list[value + 1].id
    end

end

local function DrawEnergyKnobs(ImGui, ctx, section)

    Widgets.Caption(ImGui, ctx, "Energy")

    local changed, value = Widgets.Knob(ImGui, ctx, "Energy in", section.energy, 0, 1, Percent)

    if changed then
        section.energy = value
    end

    ImGui.SameLine(ctx, 0, 24)

    changed, value = Widgets.Knob(ImGui, ctx, "Energy out", section.energy_end, 0, 1, Percent)

    if changed then
        section.energy_end = value
    end

    local from, to = section.energy, section.energy_end

    if math.abs(from - to) < 0.005 then
        Widgets.Muted(ImGui, ctx, "Flat: the same energy on every bar.")
    else
        Widgets.Muted(ImGui, ctx, string.format("%s from %s to %s across the section.", to > from and "Rises" or
            "Falls", Percent(from), Percent(to)))
    end

end

local function DrawHits(window, ImGui, ctx, section)

    local settings = window.style.settings
    local steps = Session.Steps(window.style)
    local hits = section.hits
    local active = {}

    for _, position in ipairs(hits.positions) do
        active[position] = true
    end

    Widgets.Caption(ImGui, ctx, "Band hits (last bar)")

    ImGui.PushID(ctx, "Hits")

    local width = ImGui.GetContentRegionAvail(ctx)
    local clicked = Widgets.StepGrid(ImGui, ctx, steps, StepsPerBeat(settings), active, width)

    ImGui.PopID(ctx)

    if clicked then

        active[clicked] = not active[clicked] or nil

        local positions = {}

        for position in pairs(active) do
            table.insert(positions, position)
        end

        table.sort(positions)
        hits.positions = positions

    end

    local changed, value = Widgets.Segmented(ImGui, ctx, "Cymbal", {{
        id = false,
        label = "Open"
    }, {
        id = true,
        label = "Choked"
    }}, hits.choke)

    if changed then
        hits.choke = value
    end

    ImGui.SameLine(ctx)

    if ImGui.Button(ctx, "Clear hits") then
        hits.positions = {}
    end

    Widgets.Muted(ImGui, ctx, "The whole band hits together and stops in between.")

end

local function DrawEnding(ImGui, ctx, section)

    Widgets.Caption(ImGui, ctx, "Ending")

    local changed, value = Widgets.Segmented(ImGui, ctx, "Ending", Labels.ENDINGS, section.ending)

    if changed then
        section.ending = value
    end

end

local function DrawSection(window, ImGui, ctx)

    local options = window.options
    local section, index = window:SelectedSection()
    local source = window:Source(section)
    local pending = nil

    ImGui.PushID(ctx, "section")

    Widgets.Caption(ImGui, ctx, string.format("Section %d of %d", index, #options.sections))
    ImGui.SetNextItemWidth(ctx, 220)

    ImGui.PushFont(ctx, nil, Theme.sizes.title)

    local changed, value = ImGui.InputText(ctx, "##name", section.name)

    ImGui.PopFont(ctx)

    if changed and value ~= "" then
        section.name = value
    end

    ImGui.SameLine(ctx)

    if ImGui.Button(ctx, "Duplicate") then
        pending = "duplicate"
    end

    ImGui.SetItemTooltip(ctx, "Adds a copy right after this section.")

    ImGui.SameLine(ctx)
    ImGui.BeginDisabled(ctx, #options.sections <= 1)

    if ImGui.Button(ctx, "Remove") then
        pending = "remove"
    end

    ImGui.EndDisabled(ctx)

    if ImGui.BeginTable(ctx, "section", 2, ImGui.TableFlags_SizingStretchSame) then

        ImGui.TableNextRow(ctx)
        ImGui.TableNextColumn(ctx)

        DrawPlay(window, ImGui, ctx, section, source)
        DrawBars(window, ImGui, ctx, section)
        DrawTransition(ImGui, ctx, section)
        DrawDrums(window, ImGui, ctx, section, source)
        DrawBass(window, ImGui, ctx, section, source)

        ImGui.TableNextColumn(ctx)

        DrawEnergyKnobs(ImGui, ctx, section)
        ImGui.Spacing(ctx)
        DrawHits(window, ImGui, ctx, section)
        ImGui.Spacing(ctx)
        DrawEnding(ImGui, ctx, section)

        ImGui.EndTable(ctx)

    end

    ImGui.PopID(ctx)

    if pending == "duplicate" then
        Session.DuplicateSection(options, index)
        window.selected = index + 1
    elseif pending == "remove" then
        Session.RemoveSection(options, index)
        window:SelectedSection()
    end

end

function StructureTab.Draw(window, ImGui, ctx)

    if Widgets.BeginCard(ImGui, ctx, "track") then
        DrawSong(window, ImGui, ctx)
    end

    Widgets.EndCard(ImGui, ctx)

    if Widgets.BeginCard(ImGui, ctx, "library") then
        DrawLibrary(window, ImGui, ctx)
    end

    Widgets.EndCard(ImGui, ctx)

    if Widgets.BeginCard(ImGui, ctx, "panel") then
        DrawSection(window, ImGui, ctx)
    end

    Widgets.EndCard(ImGui, ctx)

end

-- Exposed for the tests.
StructureTab.BlockWidths = BlockWidths
StructureTab.StepsPerBeat = StepsPerBeat

return StructureTab
