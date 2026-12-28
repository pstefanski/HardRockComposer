local Config = require("Config")
local StyleLoader = require("StyleLoader")
local Session = require("Session")
local Generator = require("Generator")
local Plugins = require("Plugins")
local PluginScanner = require("PluginScanner")
local Timing = require("Timing")
local Theme = require("UI.Theme")
local Widgets = require("UI.Widgets")
local SongTab = require("UI.SongTab")
local StructureTab = require("UI.StructureTab")
local DrumsTab = require("UI.DrumsTab")
local PluginsTab = require("UI.PluginsTab")

--------------------------------------------------
-- The HardRock Composer window.
--
-- Drawing only: every decision is delegated to Session, Generator and
-- PluginScanner. ReaImGui is passed to Frame(), so the window can be run
-- with a fake ImGui in the tests.
--
-- The header (style, Generate, Update MIDI only, song summary) stays
-- visible above four tabs: Song, Structure, Drums & Bass and Plugins.
--------------------------------------------------

local Window = {}

Window.__index = Window

local HEADER_BUTTONS_WIDTH = 290
local MIN_WIDTH, MIN_HEIGHT = 820, 560

--------------------------------------------------
-- State
--------------------------------------------------

function Window.New()

    local self = setmetatable({}, Window)

    self.styles = StyleLoader.Available()

    local lastStyle = Session.LastStyle()

    self:SelectStyle(StyleLoader.Exists(lastStyle) and lastStyle or Config.Style)

    return self

end

function Window:SelectStyle(id)

    self.style = StyleLoader.Load(id)
    self.options = Session.Load(self.style)
    self.scan = nil
    self.result = nil
    self.selected = 1

end

function Window:Save()

    Session.Save(self.options)

end

-- The section edited in the Structure tab.
function Window:SelectedSection()

    self.selected = math.max(1, math.min(#self.options.sections, self.selected or 1))

    return self.options.sections[self.selected], self.selected

end

-- The section of the style a session section comes from.
function Window:Source(section)

    for _, source in ipairs(self.style.structure) do
        if source.id == section.source then
            return source
        end
    end

    return nil

end

-- Bars and seconds of the song: the sections always played, and the
-- optional ones drawn from the seed.
function Window:Length()

    local bars, optional = 0, 0

    for _, section in ipairs(self.options.sections) do

        if section.play == "always" then
            bars = bars + section.bars
        elseif section.play == "seed" then
            optional = optional + section.bars
        end

    end

    return bars, optional, self:Seconds(bars)

end

function Window:Seconds(bars)

    return bars * Timing.QNPerBar(self.style.settings) * 60 / self.options.tempo

end

function Window.Clock(seconds)

    return string.format("%d:%02d", math.floor(seconds / 60), math.floor(seconds % 60))

end

-- mode: "generate" (default) or "update_midi" (see Generator.Run).
-- Starts the generation: one stage runs per frame (see Window:Advance).
function Window:Generate(mode)

    self:Save()

    self.result = nil
    self.job = Generator.Start(self.style, self.options, mode)
    self.job:Step()

end

-- Runs the next stage of the generation, and records its result once
-- the last stage is done.
function Window:Advance()

    local job = self.job

    if not job or job:Step() then
        return
    end

    self.job = nil

    local ok, result = job.ok, job.result

    if ok and job.mode == "update_midi" then

        self.result = {
            ok = true,
            update = true,
            sections = #result.song,
            warnings = result.update.warnings
        }

    elseif ok then

        self.result = {
            ok = true,
            sections = #result.song,
            summary = Plugins.Summary(result)
        }

    else

        self.result = {
            ok = false,
            update = job.mode == "update_midi",
            message = result
        }

    end

    -- The window closes after a success; it stays open to show an error
    -- or the warnings of an update.
    self.finished = ok and not (result.update and #result.update.warnings > 0)

end

function Window:IsRunning()

    return self.job ~= nil

end

function Window:Scan()

    self.scan = PluginScanner.Scan(self.style.layout)

end

function Window:ResetOptions()

    local target = self.options.target

    self.options = Session.Defaults(self.style)
    self.options.target = target
    self.selected = 1

end

--------------------------------------------------
-- Header
--------------------------------------------------

function Window:DrawHeader(ImGui, ctx)

    local options = self.options
    local settings = self.style.settings
    local running = self:IsRunning()

    ImGui.PushStyleColor(ctx, ImGui.Col_Text, Theme.colors.accent)
    ImGui.PushFont(ctx, nil, Theme.sizes.title)
    ImGui.AlignTextToFramePadding(ctx)
    ImGui.Text(ctx, "HARDROCK COMPOSER")
    ImGui.PopFont(ctx)
    ImGui.PopStyleColor(ctx)

    ImGui.SameLine(ctx, 0, 18)
    ImGui.BeginDisabled(ctx, running)

    local names = {}
    local current = 0

    for index, style in ipairs(self.styles) do

        table.insert(names, style.name)

        if style.id == self.style.id then
            current = index - 1
        end

    end

    ImGui.SetNextItemWidth(ctx, 150)

    local changed, value = ImGui.Combo(ctx, "##style", current, table.concat(names, "\0") .. "\0")

    if changed then
        self:Save()
        self:SelectStyle(self.styles[value + 1].id)
    end

    ImGui.SetItemTooltip(ctx, "Style: the instruments, grooves and song of the project.")

    ImGui.SameLine(ctx)
    ImGui.AlignTextToFramePadding(ctx)
    ImGui.TextDisabled(ctx, string.format("%g BPM  ·  %s  ·  %d/%d", options.tempo, options.key, settings.beats_per_bar,
        settings.beat_unit))

    ImGui.SameLine(ctx)

    local available = ImGui.GetContentRegionAvail(ctx)

    if available > HEADER_BUTTONS_WIDTH then
        ImGui.Dummy(ctx, available - HEADER_BUTTONS_WIDTH, 1)
        ImGui.SameLine(ctx)
    end

    if Widgets.GhostButton(ImGui, ctx, "Update MIDI only", 150, 0) then
        self:Generate("update_midi")
    end

    ImGui.SetItemTooltip(ctx, "Rewrites the tempo, the structure, the MIDI, the chords and the automation " ..
        "of the current project.\nKeeps the tracks, the plugins, the routing and the recordings.")

    ImGui.SameLine(ctx)

    if Widgets.AccentButton(ImGui, ctx, "Generate", 120, 0) then
        self:Generate()
    end

    ImGui.SetItemTooltip(ctx, options.target == "new_tab" and "Builds the whole project in a new tab." or
        "Builds the whole project in the current tab: its tracks are replaced.")

    ImGui.EndDisabled(ctx)

    -- Summary of the song.
    local bars, optional, seconds = self:Length()

    Widgets.Chip(ImGui, ctx, string.format("%d sections", #options.sections))
    ImGui.SameLine(ctx)
    Widgets.Chip(ImGui, ctx, string.format("%d bars", bars))
    ImGui.SameLine(ctx)
    Widgets.Chip(ImGui, ctx, Window.Clock(seconds))

    if optional > 0 then
        ImGui.SameLine(ctx)
        Widgets.Chip(ImGui, ctx, string.format("+ up to %d bars from the seed", optional))
    end

    ImGui.Spacing(ctx)

end

--------------------------------------------------
-- Progress and result
--------------------------------------------------

function Window:DrawProgress(ImGui, ctx)

    local job = self.job
    local c = Theme.colors

    if Widgets.BeginCard(ImGui, ctx, "progress") then

        ImGui.PushFont(ctx, nil, Theme.sizes.title)
        ImGui.Text(ctx, job.mode == "update_midi" and "Updating the MIDI..." or "Generating the project...")
        ImGui.PopFont(ctx)

        ImGui.PushStyleColor(ctx, ImGui.Col_FrameBg, c.field)
        ImGui.ProgressBar(ctx, (job.index - 1) / job.count, -1, 22,
            string.format("Step %d of %d - %s...", job.index, job.count, job.label))
        ImGui.PopStyleColor(ctx)
        ImGui.Spacing(ctx)

        for index, stage in ipairs(job.stages) do

            local color = index < job.index and c.ok or index == job.index and c.accent or c.dim
            local mark = index < job.index and "done" or index == job.index and "now" or ""

            ImGui.PushStyleColor(ctx, ImGui.Col_Text, color)
            ImGui.Text(ctx, string.format("%-5s %s", mark, stage.label))
            ImGui.PopStyleColor(ctx)

        end

        ImGui.Spacing(ctx)
        Widgets.Muted(ImGui, ctx, "The whole generation is one undo point in REAPER.")

    end

    Widgets.EndCard(ImGui, ctx)

end

function Window:DrawResult(ImGui, ctx)

    local result = self.result

    if not result then
        return
    end

    local c = Theme.colors

    if Widgets.BeginCard(ImGui, ctx, "result") then

        if result.ok and result.update then

            ImGui.TextColored(ctx, c.ok, string.format("Updated %d sections (MIDI only).", result.sections))

            for _, warning in ipairs(result.warnings) do
                ImGui.TextColored(ctx, c.warning, warning)
            end

            if ImGui.Button(ctx, "Close") then
                self.finished = true
            end

        elseif result.ok then

            local summary = result.summary

            ImGui.TextColored(ctx, c.ok, string.format("Generated %d sections.", result.sections))
            ImGui.Text(ctx, string.format("Plugins: %d loaded, %d substituted, %d missing", summary.loaded,
                #summary.substituted, #summary.missing))

        else

            ImGui.TextColored(ctx, c.error, result.update and "Update failed:" or "Generation failed:")
            ImGui.TextWrapped(ctx, result.message)

            if result.update then
                Widgets.Muted(ImGui, ctx, "Nothing was changed in the project.")
            end

        end

    end

    Widgets.EndCard(ImGui, ctx)

end

--------------------------------------------------
-- Frame
--------------------------------------------------

function Window:DrawTabs(ImGui, ctx)

    if not ImGui.BeginTabBar(ctx, "tabs") then
        return
    end

    local tabs = {{"Song", SongTab}, {"Structure", StructureTab}, {"Drums & Bass", DrumsTab}, {"Plugins", PluginsTab}}

    for _, tab in ipairs(tabs) do

        if ImGui.BeginTabItem(ctx, tab[1]) then
            ImGui.Spacing(ctx)
            tab[2].Draw(self, ImGui, ctx)
            ImGui.EndTabItem(ctx)
        end

    end

    ImGui.EndTabBar(ctx)

end

-- Draws one frame. Returns false once the window is closed, or after a
-- successful generation.
function Window:Frame(ImGui, ctx)

    self:Advance()

    if self.finished then
        self:Save()
        return false
    end

    local pushed = Theme.Push(ImGui, ctx)

    -- ReaImGui remembers the size of the window: the minimum keeps the
    -- track readable after a smaller window of an older version.
    ImGui.SetNextWindowSize(ctx, 920, 760, ImGui.Cond_FirstUseEver)
    ImGui.SetNextWindowSizeConstraints(ctx, MIN_WIDTH, MIN_HEIGHT, 10000, 10000)

    -- No close button while a generation runs: it must reach its last stage.
    local running = self:IsRunning()
    local visible, open = ImGui.Begin(ctx, "HardRock Composer", not running and true or nil,
        ImGui.WindowFlags_NoCollapse)

    if running then
        open = true
    end

    if visible then

        self:DrawHeader(ImGui, ctx)

        if self:IsRunning() then
            self:DrawProgress(ImGui, ctx)
        else
            self:DrawResult(ImGui, ctx)
            self:DrawTabs(ImGui, ctx)
        end

        ImGui.End(ctx)

    end

    Theme.Pop(ImGui, ctx, pushed)

    if not open then
        self:Save()
    end

    return open

end

return Window
