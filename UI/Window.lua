local Config = require("Config")
local StyleLoader = require("StyleLoader")
local Session = require("Session")
local Generator = require("Generator")
local Plugins = require("Plugins")
local PluginScanner = require("PluginScanner")
local Timing = require("Timing")
local Version = require("Version")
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
-- The header (style, Update MIDI only, Generate) and the row of tabs with
-- the summary of the song stay visible above the tab drawn: Song,
-- Structure, Drums & Bass or Plugins.
--------------------------------------------------

local Window = {}

Window.__index = Window

local MIN_WIDTH, MIN_HEIGHT = 820, 560

-- Heights of the header and of the row of tabs, in pixels.
local HEADER_HEIGHT = 50
local TABS_HEIGHT = 46

local TABS = {{
    id = "song",
    label = "Song",
    icon = "song",
    module = SongTab
}, {
    id = "structure",
    label = "Structure",
    icon = "structure",
    module = StructureTab
}, {
    id = "drums",
    label = "Drums & Bass",
    icon = "drums",
    module = DrumsTab
}, {
    id = "plugins",
    label = "Plugins",
    icon = "plugins",
    module = PluginsTab
}}

--------------------------------------------------
-- State
--------------------------------------------------

function Window.New()

    local self = setmetatable({
        tab = "song"
    }, Window)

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
-- Header and tabs
--------------------------------------------------

local function ShortVersion()

    return "v" .. (Version.VERSION:match("^(%d+%.%d+)") or Version.VERSION)

end

function Window:DrawHeader(ImGui, ctx)

    local c = Theme.colors
    local options = self.options
    local settings = self.style.settings
    local drawList = ImGui.GetWindowDrawList(ctx)
    local windowX = ImGui.GetWindowPos(ctx)
    local windowWidth = ImGui.GetWindowWidth(ctx)
    local x, y = ImGui.GetCursorScreenPos(ctx)
    local available = ImGui.GetContentRegionAvail(ctx)

    -- Bands behind the header and the tabs.
    ImGui.DrawList_AddRectFilled(drawList, windowX, y - 14, windowX + windowWidth, y + HEADER_HEIGHT, c.header)
    ImGui.DrawList_AddLine(drawList, windowX, y + HEADER_HEIGHT, windowX + windowWidth, y + HEADER_HEIGHT, c.line)
    ImGui.DrawList_AddLine(drawList, windowX, y + HEADER_HEIGHT + TABS_HEIGHT, windowX + windowWidth,
        y + HEADER_HEIGHT + TABS_HEIGHT, c.line)

    -- Logo, name and version.
    ImGui.SetCursorScreenPos(ctx, x, y + 4)
    Widgets.Logo(ImGui, ctx, 30)
    ImGui.SetCursorScreenPos(ctx, x + 40, y + 4)
    ImGui.PushFont(ctx, nil, Theme.sizes.title)
    ImGui.Text(ctx, "HARDROCK COMPOSER")
    ImGui.PopFont(ctx)
    ImGui.SetCursorScreenPos(ctx, x + 40, y + 22)
    ImGui.PushFont(ctx, nil, Theme.sizes.small)
    ImGui.TextDisabled(ctx, ShortVersion())
    ImGui.PopFont(ctx)

    ImGui.BeginDisabled(ctx, self:IsRunning())

    -- Style.
    local names = {}
    local current = 0

    for index, style in ipairs(self.styles) do

        table.insert(names, style.name)

        if style.id == self.style.id then
            current = index - 1
        end

    end

    ImGui.SetCursorScreenPos(ctx, x + 230, y - 2)
    Widgets.Caption(ImGui, ctx, "Style")
    ImGui.SetCursorScreenPos(ctx, x + 230, y + 14)
    ImGui.SetNextItemWidth(ctx, 170)

    local changed, value = ImGui.Combo(ctx, "##style", current, table.concat(names, "\0") .. "\0")

    if changed then
        self:Save()
        self:SelectStyle(self.styles[value + 1].id)
    end

    ImGui.SetItemTooltip(ctx, "The instruments, grooves and song of the project.")
    ImGui.SameLine(ctx, 0, 12)
    ImGui.AlignTextToFramePadding(ctx)
    ImGui.TextDisabled(ctx, string.format("%g BPM · %s · %d/%d", options.tempo, options.key, settings.beats_per_bar,
        settings.beat_unit))

    -- Actions, on the right.
    ImGui.SetCursorScreenPos(ctx, x + available - 276, y + 14)

    if Widgets.GhostButton(ImGui, ctx, "Update MIDI only", 150, 0) then
        self:Generate("update_midi")
    end

    ImGui.SetItemTooltip(ctx, "Rewrites the tempo, the structure, the MIDI, the chords and the automation " ..
        "of the current project.\nKeeps the tracks, the plugins, the routing and the recordings.")

    ImGui.SameLine(ctx)

    if Widgets.AccentButton(ImGui, ctx, "Generate", 118, 0) then
        self:Generate()
    end

    ImGui.SetItemTooltip(ctx, options.target == "new_tab" and "Builds the whole project in a new tab." or
        "Builds the whole project in the current tab: its tracks are replaced.")

    self:DrawTabRow(ImGui, ctx, x, y + HEADER_HEIGHT + 8, available)

    ImGui.EndDisabled(ctx)

    ImGui.SetCursorScreenPos(ctx, x, y + HEADER_HEIGHT + TABS_HEIGHT + 12)
    ImGui.Dummy(ctx, 1, 1)

end

function Window:DrawTabRow(ImGui, ctx, x, y, available)

    local c = Theme.colors
    local drawList = ImGui.GetWindowDrawList(ctx)

    ImGui.SetCursorScreenPos(ctx, x, y)
    ImGui.PushStyleVar(ctx, ImGui.StyleVar_FrameBorderSize, 0)

    for index, tab in ipairs(TABS) do

        if index > 1 then
            ImGui.SameLine(ctx, 0, 4)
        end

        local selected = self.tab == tab.id

        ImGui.PushStyleColor(ctx, ImGui.Col_Button, selected and c.field or 0x00000000)
        ImGui.PushStyleColor(ctx, ImGui.Col_ButtonHovered, c.field)
        ImGui.PushStyleColor(ctx, ImGui.Col_ButtonActive, c.fieldActive)
        ImGui.PushStyleColor(ctx, ImGui.Col_Text, selected and c.white or c.caption)

        if Widgets.IconButton(ImGui, ctx, tab.icon, tab.label, "tab_" .. tab.id, selected and c.white or c.caption) then
            self.tab = tab.id
        end

        ImGui.PopStyleColor(ctx, 4)

        if selected then

            local left = ImGui.GetItemRectMin(ctx)
            local right, bottom = ImGui.GetItemRectMax(ctx)

            ImGui.DrawList_AddRectFilled(drawList, left + 2, bottom - 2, right - 2, bottom, c.accent, 1)

        end

    end

    ImGui.PopStyleVar(ctx)

    -- Summary of the song, on the right.
    local bars, optional, seconds = self:Length()
    local chips = {string.format("%d sections", #self.options.sections), string.format("%d bars", bars),
                   Window.Clock(seconds)}

    if optional > 0 then
        table.insert(chips, string.format("+%d bars from the seed", optional))
    end

    local width = 0

    for _, chip in ipairs(chips) do
        width = width + Widgets.ChipWidth(ImGui, ctx, chip) + 6
    end

    local chipY = y + 5

    for index, chip in ipairs(chips) do

        if index == 1 then
            ImGui.SetCursorScreenPos(ctx, x + available - width, chipY)
        else
            ImGui.SameLine(ctx, 0, 6)
        end

        Widgets.Chip(ImGui, ctx, chip)

    end

end

--------------------------------------------------
-- Progress and result
--------------------------------------------------

function Window:DrawProgress(ImGui, ctx)

    local job = self.job
    local c = Theme.colors
    local fraction = (job.index - 1) / job.count

    if Widgets.BeginCard(ImGui, ctx, "progress") then

        Widgets.Caption(ImGui, ctx, job.mode == "update_midi" and "Updating the MIDI" or "Generating")

        ImGui.PushFont(ctx, nil, Theme.sizes.heading)
        ImGui.Text(ctx, string.format("%s · %g BPM in %s", self.style.name, self.options.tempo, self.options.key))
        ImGui.PopFont(ctx)

        ImGui.PushStyleVar(ctx, ImGui.StyleVar_FrameRounding, 7)
        ImGui.PushStyleVar(ctx, ImGui.StyleVar_FrameBorderSize, 0)
        ImGui.ProgressBar(ctx, fraction, -1, 14, "")
        ImGui.PopStyleVar(ctx, 2)

        local percent = string.format("%d%%", math.floor(fraction * 100 + 0.5))
        local width = ImGui.GetContentRegionAvail(ctx)
        local percentWidth = ImGui.CalcTextSize(ctx, percent)

        ImGui.Text(ctx, string.format("Step %d of %d · %s", job.index, job.count, job.label))
        -- Right-aligned: the offset counts from the left edge of the card,
        -- padding (16 px) included.
        ImGui.SameLine(ctx, 16 + width - percentWidth)
        ImGui.Text(ctx, percent)
        ImGui.Spacing(ctx)

        if ImGui.BeginTable(ctx, "stages", 2, ImGui.TableFlags_SizingStretchSame) then

            for index, stage in ipairs(job.stages) do

                local done, now = index < job.index, index == job.index

                ImGui.TableNextColumn(ctx)
                Widgets.IconText(ImGui, ctx, done and "check" or now and "dot" or "circle", stage.label,
                    done and c.ok or now and c.accent or c.dim, (done or now) and c.text or c.todo)

            end

            ImGui.EndTable(ctx)

        end

        ImGui.Spacing(ctx)
        Widgets.Muted(ImGui, ctx, "The window closes when the project is ready; the summary stays in the " ..
            "REAPER console. Undo removes the whole generation at once.")

    end

    Widgets.EndCard(ImGui, ctx)

end

function Window:DrawResult(ImGui, ctx)

    local result = self.result

    if not result then
        return
    end

    local c = Theme.colors

    if result.ok and result.update then

        if Widgets.BeginCard(ImGui, ctx, "result", 0, "warning") then

            Widgets.IconText(ImGui, ctx, "check", string.format("%d sections updated (MIDI only)", result.sections),
                c.ok, c.okText)
            ImGui.Indent(ctx, 22)

            for _, warning in ipairs(result.warnings) do
                Widgets.IconText(ImGui, ctx, "warn", warning, c.ghostText, c.ghostText)
            end

            if ImGui.Button(ctx, "Close") then
                self.finished = true
            end

            ImGui.Unindent(ctx, 22)

        end

        Widgets.EndCard(ImGui, ctx)

    elseif result.ok then

        if Widgets.BeginCard(ImGui, ctx, "result") then
            Widgets.IconText(ImGui, ctx, "check", string.format("%d sections generated", result.sections), c.ok,
                c.okText)
        end

        Widgets.EndCard(ImGui, ctx)

    else

        if Widgets.BeginCard(ImGui, ctx, "result", 0, "error") then

            Widgets.IconText(ImGui, ctx, "warn", result.update and "Update failed" or "Generation failed",
                c.errorIcon, c.errorText)
            ImGui.Indent(ctx, 22)
            ImGui.TextWrapped(ctx, result.message)

            if result.update then
                Widgets.Muted(ImGui, ctx, "Nothing was changed in the project.")
            end

            ImGui.Unindent(ctx, 22)

        end

        Widgets.EndCard(ImGui, ctx)

    end

    ImGui.Spacing(ctx)

end

--------------------------------------------------
-- Frame
--------------------------------------------------

function Window:DrawTab(ImGui, ctx)

    for _, tab in ipairs(TABS) do
        if tab.id == self.tab then
            tab.module.Draw(self, ImGui, ctx)
        end
    end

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
            self:DrawTab(ImGui, ctx)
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
