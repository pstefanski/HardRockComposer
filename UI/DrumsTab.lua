local Session = require("Session")
local Widgets = require("UI.Widgets")
local Labels = require("UI.Labels")

--------------------------------------------------
-- Drums & Bass tab: the feel of the whole song (swing, humanization),
-- the bass line, and a summary of what each section plays.
--------------------------------------------------

local DrumsTab = {}

local function Percent(value)

    return string.format("%d%%", math.floor(value * 100 + 0.5))

end

local function DrawGroove(window, ImGui, ctx)

    local options = window.options
    local defaults = Session.Defaults(window.style)
    local changed, value
    local drawn = false

    Widgets.Caption(ImGui, ctx, "Drums")

    if options.swing then

        changed, value = Widgets.Knob(ImGui, ctx, "Swing", options.swing, 0, 1, Percent, defaults.swing)

        if changed then
            options.swing = value
        end

        drawn = true

    end

    if options.humanize then

        if drawn then
            ImGui.SameLine(ctx, 0, 24)
        end

        changed, value = Widgets.Knob(ImGui, ctx, "Humanize", options.humanize, 0, 2, Percent, 1)

        if changed then
            options.humanize = value
        end

        drawn = true

    end

    if drawn then
        Widgets.Muted(ImGui, ctx, "Humanize 100% plays the timing and velocity variations of the style; " ..
            "0% plays straight.")
    else
        Widgets.Muted(ImGui, ctx, "This style has no swing or humanization setting.")
    end

end

local function DrawBass(window, ImGui, ctx)

    local options = window.options
    local defaults = Session.Defaults(window.style)

    Widgets.Caption(ImGui, ctx, "Bass line")

    if not options.bass_line then
        Widgets.Muted(ImGui, ctx, "This style has no bass line.")
        return
    end

    local choices = {{
        id = "style",
        label = "Style",
        tooltip = "Each section plays the bass of the style, or the one chosen in Structure."
    }}

    for index = 2, #Labels.BASS do
        table.insert(choices, Labels.BASS[index])
    end

    -- Two rows of three tiles.
    local width = math.floor((ImGui.GetContentRegionAvail(ctx) - 16) / 3)

    for row = 0, 1 do

        local changed, value = Widgets.Segmented(ImGui, ctx, "Bass line", {table.unpack(choices, row * 3 + 1,
            row * 3 + 3)}, options.bass_line, width, "tiles")

        if changed then
            options.bass_line = value
        end

    end

    ImGui.Spacing(ctx)

    local changed, value = Widgets.Knob(ImGui, ctx, "Passing notes", options.approach, 0, 1, Percent, defaults.approach)

    if changed then
        options.approach = value
    end

    ImGui.SameLine(ctx, 0, 24)

    changed, value = Widgets.Knob(ImGui, ctx, "Runs with fills", options.runs, 0, 1, Percent, defaults.runs)

    if changed then
        options.runs = value
    end

    Widgets.Muted(ImGui, ctx, "Passing notes: chance of a note leading to the next chord. " ..
        "Runs: chance of a bass run with each drum fill.")

end

local function DrawSummary(window, ImGui, ctx)

    local options = window.options
    local flags = ImGui.TableFlags_RowBg | ImGui.TableFlags_BordersInnerH

    Widgets.Caption(ImGui, ctx, "Sections (edited in Structure)")

    if not ImGui.BeginTable(ctx, "summary", 5, flags) then
        return
    end

    ImGui.TableSetupColumn(ctx, "Section", ImGui.TableColumnFlags_WidthStretch)
    ImGui.TableSetupColumn(ctx, "Feel", ImGui.TableColumnFlags_WidthFixed, 100)
    ImGui.TableSetupColumn(ctx, "Groove", ImGui.TableColumnFlags_WidthFixed, 120)
    ImGui.TableSetupColumn(ctx, "Bass", ImGui.TableColumnFlags_WidthFixed, 110)
    ImGui.TableSetupColumn(ctx, "Energy", ImGui.TableColumnFlags_WidthFixed, 110)
    ImGui.TableHeadersRow(ctx)

    for _, section in ipairs(options.sections) do

        local source = window:Source(section)
        local grooved = source and Session.HasGroove(source)
        local bass = options.bass_line == "style" and section.bass or options.bass_line
        local energy = Percent(section.energy)

        if math.abs(section.energy - section.energy_end) >= 0.005 then
            energy = energy .. " > " .. Percent(section.energy_end)
        end

        ImGui.TableNextRow(ctx)
        ImGui.TableNextColumn(ctx)

        if section.play == "never" then
            ImGui.TextDisabled(ctx, section.name .. " (off)")
        else
            ImGui.Text(ctx, section.name)
        end

        ImGui.TableNextColumn(ctx)
        ImGui.Text(ctx, grooved and Labels.Of(Labels.FEELS, section.feel) or "-")
        ImGui.TableNextColumn(ctx)
        ImGui.Text(ctx, grooved and (section.groove == "auto" and "Auto" or section.groove) or "Written")
        ImGui.TableNextColumn(ctx)
        ImGui.Text(ctx, bass and Labels.Of(Labels.BASS, bass) or "-")
        ImGui.TableNextColumn(ctx)
        ImGui.Text(ctx, energy)

    end

    ImGui.EndTable(ctx)

end

function DrumsTab.Draw(window, ImGui, ctx)

    if ImGui.BeginTable(ctx, "drums", 2, ImGui.TableFlags_SizingStretchSame) then

        ImGui.TableNextRow(ctx)
        ImGui.TableNextColumn(ctx)

        if Widgets.BeginCard(ImGui, ctx, "groove") then
            DrawGroove(window, ImGui, ctx)
        end

        Widgets.EndCard(ImGui, ctx)

        ImGui.TableNextColumn(ctx)

        if Widgets.BeginCard(ImGui, ctx, "bass") then
            DrawBass(window, ImGui, ctx)
        end

        Widgets.EndCard(ImGui, ctx)

        ImGui.EndTable(ctx)

    end

    if Widgets.BeginCard(ImGui, ctx, "summary") then
        DrawSummary(window, ImGui, ctx)
    end

    Widgets.EndCard(ImGui, ctx)

end

return DrumsTab
