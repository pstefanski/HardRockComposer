local Harmony = require("Harmony")
local Theme = require("UI.Theme")
local Widgets = require("UI.Widgets")

--------------------------------------------------
-- Song tab: tempo, key, seeds, count-in and where to generate.
--------------------------------------------------

local SongTab = {}

local MIN_TEMPO, MAX_TEMPO = 20, 400
-- Taps further apart start a new measure of the tempo.
local TAP_TIMEOUT = 2
local TAPS = 6

local COUNT_INS = {0, 1, 2, 4}

local TARGETS = {{
    id = "replace",
    label = "The current project",
    detail = "Deletes every track of the project",
    icon = "warn"
}, {
    id = "new_tab",
    label = "A new project tab",
    detail = "Keeps the current project open"
}}

local function ClampTempo(value)

    return math.max(MIN_TEMPO, math.min(MAX_TEMPO, value))

end

-- Tap tempo: the average interval of the last taps.
local function Tap(window, now)

    local taps = window.taps or {}

    if #taps > 0 and now - taps[#taps] > TAP_TIMEOUT then
        taps = {}
    end

    table.insert(taps, now)

    while #taps > TAPS do
        table.remove(taps, 1)
    end

    window.taps = taps

    if #taps < 2 then
        return nil
    end

    local interval = (taps[#taps] - taps[1]) / (#taps - 1)

    if interval <= 0 then
        return nil
    end

    return ClampTempo(math.floor(60 / interval + 0.5))

end

local function DrawTempo(window, ImGui, ctx)

    local options = window.options
    local settings = window.style.settings

    Widgets.Caption(ImGui, ctx, "Tempo")

    ImGui.PushFont(ctx, nil, Theme.sizes.big)
    ImGui.SetNextItemWidth(ctx, 130)

    local changed, value = ImGui.InputDouble(ctx, "##tempo", options.tempo, 0, 0, "%.1f")

    ImGui.PopFont(ctx)

    if changed then
        options.tempo = ClampTempo(value)
    end

    ImGui.SameLine(ctx)
    ImGui.AlignTextToFramePadding(ctx)
    ImGui.TextDisabled(ctx, "BPM, quarter note")

    if ImGui.Button(ctx, "-1") then
        options.tempo = ClampTempo(options.tempo - 1)
    end

    ImGui.SameLine(ctx)

    if ImGui.Button(ctx, "+1") then
        options.tempo = ClampTempo(options.tempo + 1)
    end

    ImGui.SameLine(ctx)

    if ImGui.Button(ctx, "Tap") then

        local tapped = Tap(window, ImGui.GetTime(ctx))

        if tapped then
            options.tempo = tapped
        end

    end

    ImGui.SetItemTooltip(ctx, "Click on each beat to set the tempo.")
    ImGui.SameLine(ctx, 0, 14)

    local x, y = ImGui.GetCursorScreenPos(ctx)

    ImGui.SetCursorScreenPos(ctx, x, y + 3)
    Widgets.Chip(ImGui, ctx, string.format("%d/%d · set by the style", settings.beats_per_bar, settings.beat_unit),
        "lock")

end

local function DrawKey(window, ImGui, ctx)

    local options = window.options
    local choices = {}

    for _, key in ipairs(Harmony.KEYS) do
        table.insert(choices, {
            id = key,
            label = key
        })
    end

    Widgets.Caption(ImGui, ctx, "Key")

    -- Two rows of six keys.
    local available = ImGui.GetContentRegionAvail(ctx)
    local width = math.floor((available - 5 * 4) / 6)
    local changed, value = Widgets.Segmented(ImGui, ctx, "Key", {table.unpack(choices, 1, 6)}, options.key, width,
        "keys")

    if changed then
        options.key = value
    end

    changed, value = Widgets.Segmented(ImGui, ctx, "Key", {table.unpack(choices, 7, 12)}, options.key, width, "keys")

    if changed then
        options.key = value
    end

    Widgets.Muted(ImGui, ctx, string.format("The chords of the style are in %s and follow the key.",
        window.style.settings.key or "E"))

end

local function DrawSeed(ImGui, ctx, label, id, value, tooltip)

    ImGui.AlignTextToFramePadding(ctx)
    ImGui.Text(ctx, label)
    ImGui.SameLine(ctx, 90)
    ImGui.SetNextItemWidth(ctx, 120)

    local changed, result = ImGui.InputInt(ctx, "##" .. id .. "_seed", value)

    ImGui.SameLine(ctx)

    if Widgets.IconButton(ImGui, ctx, "dice", "New", "new_" .. id) then
        result, changed = math.random(1, 9999), true
    end

    ImGui.SetItemTooltip(ctx, tooltip)

    return changed, result

end

local function DrawVariations(window, ImGui, ctx)

    local options = window.options
    local changed, value

    Widgets.Caption(ImGui, ctx, "Variations")

    changed, value = DrawSeed(ImGui, ctx, "Structure", "structure", options.structure_seed,
        "Draws the optional sections again.")

    if changed then
        options.structure_seed = value
    end

    changed, value = DrawSeed(ImGui, ctx, "Grooves", "grooves", options.drum_seed,
        "Draws the drum grooves, the fills and the bass passing notes again.")

    if changed then
        options.drum_seed = value
    end

    Widgets.Muted(ImGui, ctx, "The same seeds always give the same song.")

end

local function DrawCountIn(window, ImGui, ctx)

    local options = window.options
    local choices = {}
    local listed = false

    local function Label(bars)
        return bars == 0 and "None" or bars == 1 and "1 bar" or string.format("%d bars", bars)
    end

    for _, bars in ipairs(COUNT_INS) do

        table.insert(choices, {
            id = bars,
            label = Label(bars)
        })

        listed = listed or bars == options.count_in

    end

    if not listed then
        table.insert(choices, {
            id = options.count_in,
            label = Label(options.count_in)
        })
    end

    Widgets.Caption(ImGui, ctx, "Count-in")

    local changed, value = Widgets.Segmented(ImGui, ctx, "Count-in", choices, options.count_in)

    if changed then
        options.count_in = value
    end

    Widgets.Muted(ImGui, ctx, "Bars of count-in before the song.")

end

local function DrawTarget(window, ImGui, ctx)

    local options = window.options

    Widgets.Caption(ImGui, ctx, "Generate into")

    local available = ImGui.GetContentRegionAvail(ctx)
    local changed, value = Widgets.Tiles(ImGui, ctx, "Generate into", TARGETS, options.target, (available - 10) / 2)

    if changed then
        options.target = value
    end

end

local function Card(id, draw, window, ImGui, ctx)

    if Widgets.BeginCard(ImGui, ctx, id) then
        draw(window, ImGui, ctx)
    end

    Widgets.EndCard(ImGui, ctx)

end

function SongTab.Draw(window, ImGui, ctx)

    if ImGui.BeginTable(ctx, "song", 2, ImGui.TableFlags_SizingStretchSame) then

        ImGui.TableNextRow(ctx)
        ImGui.TableNextColumn(ctx)
        Card("tempo", DrawTempo, window, ImGui, ctx)
        ImGui.TableNextColumn(ctx)
        Card("key", DrawKey, window, ImGui, ctx)

        ImGui.TableNextRow(ctx)
        ImGui.TableNextColumn(ctx)
        Card("variations", DrawVariations, window, ImGui, ctx)
        ImGui.TableNextColumn(ctx)
        Card("count_in", DrawCountIn, window, ImGui, ctx)

        ImGui.EndTable(ctx)

    end

    Card("target", DrawTarget, window, ImGui, ctx)

    ImGui.Spacing(ctx)

    if ImGui.TextLink(ctx, "Reset to style defaults") then
        window:ResetOptions()
    end

    ImGui.SetItemTooltip(ctx, "Every choice of this style goes back to the style, except where to generate.")
    ImGui.SameLine(ctx)
    ImGui.TextDisabled(ctx, "Choices are remembered for each style.")

end

-- Exposed for the tests.
SongTab.Tap = Tap

return SongTab
