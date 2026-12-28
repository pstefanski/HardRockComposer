local Harmony = require("Harmony")
local Labels = require("UI.Labels")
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

local TARGETS = Labels.TARGETS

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
    ImGui.SetNextItemWidth(ctx, 120)

    local changed, value = ImGui.InputDouble(ctx, "##tempo", options.tempo, 0, 0, "%.1f")

    ImGui.PopFont(ctx)

    if changed then
        options.tempo = ClampTempo(value)
    end

    ImGui.SameLine(ctx)
    ImGui.AlignTextToFramePadding(ctx)
    ImGui.TextDisabled(ctx, "BPM (quarter note)")

    if ImGui.Button(ctx, "-1", 40, 0) then
        options.tempo = ClampTempo(options.tempo - 1)
    end

    ImGui.SameLine(ctx)

    if ImGui.Button(ctx, "+1", 40, 0) then
        options.tempo = ClampTempo(options.tempo + 1)
    end

    ImGui.SameLine(ctx)

    if ImGui.Button(ctx, "Tap", 60, 0) then

        local tapped = Tap(window, ImGui.GetTime(ctx))

        if tapped then
            options.tempo = tapped
        end

    end

    ImGui.SetItemTooltip(ctx, "Click on each beat to set the tempo.")

    ImGui.Spacing(ctx)
    Widgets.Chip(ImGui, ctx, string.format("Time signature %d/%d, set by the style", settings.beats_per_bar,
        settings.beat_unit))

end

local function DrawKey(window, ImGui, ctx)

    local options = window.options

    Widgets.Caption(ImGui, ctx, "Key")

    local choices = {}

    for _, key in ipairs(Harmony.KEYS) do
        table.insert(choices, {
            id = key,
            label = key
        })
    end

    -- Two rows of six keys.
    local changed, value = Widgets.Segmented(ImGui, ctx, "Key", {table.unpack(choices, 1, 6)}, options.key, 44)

    if changed then
        options.key = value
    end

    changed, value = Widgets.Segmented(ImGui, ctx, "Key", {table.unpack(choices, 7, 12)}, options.key, 44)

    if changed then
        options.key = value
    end

    ImGui.Spacing(ctx)
    Widgets.Muted(ImGui, ctx, string.format("The chords of the style are written in %s and transposed.",
        window.style.settings.key or "E"))

end

local function DrawSeed(ImGui, ctx, label, value, button, tooltip)

    ImGui.SetNextItemWidth(ctx, 130)

    local changed, result = ImGui.InputInt(ctx, label, value)

    ImGui.SameLine(ctx)

    if ImGui.Button(ctx, button) then
        result, changed = math.random(1, 9999), true
    end

    ImGui.SetItemTooltip(ctx, tooltip)

    return changed, result

end

local function DrawVariations(window, ImGui, ctx)

    local options = window.options
    local changed, value

    Widgets.Caption(ImGui, ctx, "Variations")

    changed, value = DrawSeed(ImGui, ctx, "Structure seed", options.structure_seed, "New structure",
        "Draws the optional sections again.")

    if changed then
        options.structure_seed = value
    end

    changed, value = DrawSeed(ImGui, ctx, "Groove seed", options.drum_seed, "New grooves",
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

    for _, bars in ipairs(COUNT_INS) do

        table.insert(choices, {
            id = bars,
            label = bars == 0 and "None" or tostring(bars)
        })

        listed = listed or bars == options.count_in

    end

    if not listed then
        table.insert(choices, {
            id = options.count_in,
            label = tostring(options.count_in)
        })
    end

    Widgets.Caption(ImGui, ctx, "Count-in (bars)")

    local changed, value = Widgets.Segmented(ImGui, ctx, "Count-in", choices, options.count_in, 52)

    if changed then
        options.count_in = value
    end

end

local function DrawTarget(window, ImGui, ctx)

    local options = window.options

    Widgets.Caption(ImGui, ctx, "Generate into")

    local changed, value = Widgets.Segmented(ImGui, ctx, "Generate into", TARGETS, options.target, 140)

    if changed then
        options.target = value
    end

    for _, target in ipairs(TARGETS) do
        if target.id == options.target then
            Widgets.Muted(ImGui, ctx, target.tooltip)
        end
    end

end

function SongTab.Draw(window, ImGui, ctx)

    if ImGui.BeginTable(ctx, "song", 2, ImGui.TableFlags_None) then

        ImGui.TableNextRow(ctx)
        ImGui.TableNextColumn(ctx)

        if Widgets.BeginCard(ImGui, ctx, "tempo") then
            DrawTempo(window, ImGui, ctx)
        end

        Widgets.EndCard(ImGui, ctx)

        if Widgets.BeginCard(ImGui, ctx, "variations") then
            DrawVariations(window, ImGui, ctx)
        end

        Widgets.EndCard(ImGui, ctx)

        ImGui.TableNextColumn(ctx)

        if Widgets.BeginCard(ImGui, ctx, "key") then
            DrawKey(window, ImGui, ctx)
        end

        Widgets.EndCard(ImGui, ctx)

        if Widgets.BeginCard(ImGui, ctx, "output") then
            DrawCountIn(window, ImGui, ctx)
            ImGui.Spacing(ctx)
            DrawTarget(window, ImGui, ctx)
        end

        Widgets.EndCard(ImGui, ctx)

        ImGui.EndTable(ctx)

    end

    ImGui.Spacing(ctx)

    if ImGui.Button(ctx, "Reset to style defaults") then
        window:ResetOptions()
    end

    ImGui.SetItemTooltip(ctx, "Every choice of this style goes back to the style, except where to generate.")

end

-- Exposed for the tests.
SongTab.Tap = Tap

return SongTab
