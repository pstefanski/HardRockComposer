local Test = require("Test")
local MockReaper = require("MockReaper")
local FakeImGui = require("FakeImGui")
local Window = require("UI.Window")
local PluginScanner = require("PluginScanner")
local StyleLoader = require("StyleLoader")
local PresetStore = require("PresetStore")

-- Bootstrap.lua points the store to Presets/ in REAPER.
local function WithPresets(fn)
    PresetStore.SetDirectory(REPO_ROOT .. "Presets/")
    local ok, err = pcall(fn)
    PresetStore.SetDirectory(nil)
    if not ok then
        error(err, 0)
    end
end

local function Open(prepare)
    local state = MockReaper.Reset()
    if prepare then
        prepare(state)
    end
    local fake = FakeImGui.New()
    local window = Window.New()
    local function Frame()
        local open = window:Frame(fake.api, {})
        fake:AssertBalanced()
        return open
    end
    Test.True(Frame(), "first frame")
    return window, fake, Frame, state
end

-- Draws frames until the generation started by a click is done. Returns
-- what the last frame returned (false: the window closed) and the number
-- of frames drawn.
local function Finish(window, Frame)
    local open = Frame()
    local frames = 1
    while window:IsRunning() and open do
        open = Frame()
        frames = frames + 1
        assert(frames < 100, "the generation never ends")
    end
    if open and window.finished then
        open = Frame()
    end
    return open, frames
end

local function TextItems(state, trackName)
    for _, track in ipairs(state.tracks) do
        if track.name == trackName then
            return track.textItems or {}
        end
    end
    return {}
end

--------------------------------------------------
-- Plugin scanner
--------------------------------------------------

-- Names as REAPER lists them on the user's Mac.
local MAC = {
    "VST3i: EZdrummer 3 (Toontrack) (32 out)",
    "VST3i: MODO BASS 2 (IK Multimedia)",
    "VST3: TONEX (IK Multimedia)",
    "VST: ReaEQ (Cockos)",
    "VST: ReaComp (Cockos)",
    "VST: ReaDelay (Cockos)",
    "VST: ReaVerbate (Cockos)",
    "VSTi: ReaSynth (Cockos)",
    "VST3: UADx 1176 Rev A Compressor (Universal Audio (UADx))",
    "AU: UADx LA-2A Gray Compressor (Universal Audio (UADx))"
}

Test.Case("Scanner: matches names like REAPER", function()
    Test.True(PluginScanner.Matches("EZdrummer 3", MAC[1]))
    Test.True(PluginScanner.Matches("VST3: MODO BASS 2", MAC[2]), "VST3 also matches VST3i")
    Test.True(PluginScanner.Matches("VST: ReaSynth (Cockos)", MAC[8]), "VST also matches VSTi")
    Test.True(PluginScanner.Matches("tonex", MAC[3]), "case-insensitive")
    Test.True(not PluginScanner.Matches("AU: UADx 1176 Rev A Compressor", MAC[9]), "format must match")
    Test.True(not PluginScanner.Matches("VST3: UADx LA-2A Gray Compressor", MAC[10]))
end)

Test.Case("Scanner: reports the candidate REAPER should load", function()
    local status = {}
    WithPresets(function()
        for _, entry in ipairs(PluginScanner.Status(StyleLoader.Load("HardRock").layout, MAC)) do
            status[entry.id] = entry
        end
    end)
    Test.Equal(status.ezdrummer.status, "ok")
    Test.Equal(status.bass_bus_1176.status, "ok")
    Test.Equal(status.vocal_bus_la2a.status, "fallback")
    Test.Equal(status.vocal_bus_la2a.used, "AU: UADx LA-2A Gray Compressor")
    Test.Equal(status.drum_bus_api_2500.used, "VST: ReaComp (Cockos)")
    Test.Equal(status.drum_bus_studer.status, "skipped", "optional, not installed")
    Test.Equal(status.fx_delay_valhalla.used, "VST: ReaDelay (Cockos)")
    Test.Equal(status.ezdrummer.presetFile, true, "Presets/ has the EZdrummer state")
    Test.Equal(status.drum_bus_api_2500.preset, nil, "no preset for the stock fallback")
end)

Test.Case("Scanner: a required plugin without any candidate is missing", function()
    local status = PluginScanner.Status(StyleLoader.Load("HardRock").layout, {})
    local byId = {}
    for _, entry in ipairs(status) do
        byId[entry.id] = entry.status
    end
    Test.Equal(byId.eq, "missing")
    Test.Equal(byId.tonex_bass, "skipped")
end)

--------------------------------------------------
-- Window
--------------------------------------------------

-- Only the tab chosen is drawn.
local function ShowTab(fake, Frame, id)
    fake:Click("tab_" .. id)
    Frame()
end

local function Sources(window)
    local ids = {}
    for _, section in ipairs(window.options.sections) do
        table.insert(ids, section.source)
    end
    return table.concat(ids, ",")
end

Test.Case("Window: draws every style", function()
    local window, fake, Frame = Open()
    for index, entry in ipairs(StyleLoader.Available()) do
        fake:Set("##style", index - 1)
        Frame()
        Test.Equal(window.style.id, entry.id)
        Frame()
    end
    fake:Set("##style", 0)
    Frame()
    Frame()
    Test.True(fake:HasText("140 BPM · E · 4/4"), "summary of the style")
    Test.True(fake:HasText("10 sections"))
    Test.True(fake:HasText("4/4 · set by the style"))
    Test.True(fake:HasText("v0.16"))
    fake:Set("##style", 2)
    Frame()
    Frame()
    Test.True(fake:HasText("12/8 · set by the style"))
    for _, tab in ipairs({"structure", "drums", "plugins", "song"}) do
        ShowTab(fake, Frame, tab)
        Test.Equal(window.tab, tab)
    end
    fake:Set("##style", 0)
    Frame()
    ShowTab(fake, Frame, "structure")
    Test.True(fake:HasText("Pre-Chorus 1"), "the blocks of the track")
end)

Test.Case("Window: opens on the last style used", function()
    local window = Open(function(state)
        state.extState["HardRockComposer/style"] = "PunkRock"
    end)
    Test.Equal(window.style.id, "PunkRock")
    local stale = Open(function(state)
        state.extState["HardRockComposer/style"] = "Polka"
    end)
    Test.Equal(stale.style.id, "HardRock", "unknown style: Config.Style")
end)

Test.Case("Window: Generate builds the project, saves the choices and closes", function()
    local window, fake, Frame, state = Open()
    fake:Set("##tempo", 150)
    Frame()
    fake:Click("Generate")
    Test.True(Frame(), "the generation starts")
    Test.True(window:IsRunning())
    Test.Equal(#state.tracks, 0, "one stage per frame: nothing built yet")
    Test.True(Frame())
    Test.True(fake:HasText("Step 2 of 14 · Project settings"))
    Test.True(fake:HasText("GENERATING"))
    Test.True(fake:HasText("Hard Rock · 150 BPM in E"))
    Test.True(not fake.closable, "no close button while it runs")
    local open, frames = Finish(window, Frame)
    Test.Equal(open, false, "the window closes after a success")
    Test.Equal(frames, 13)
    Test.True(window.result.ok, window.result.message)
    Test.Equal(window.result.summary.loaded, 26)
    Test.Equal(state.bpm, 150)
    Test.Equal(state.undo.blocks, 1, "one undo point")
    Test.True(state.extState["HardRockComposer/session.HardRock"]:find("tempo=150", 1, true) ~= nil)
end)

Test.Case("Window: tempo buttons and tap tempo", function()
    local window, fake, Frame = Open()
    fake:Click("+1")
    Frame()
    Test.Equal(window.options.tempo, 141)
    fake:Click("-1")
    Frame()
    Test.Equal(window.options.tempo, 140)
    for _, time in ipairs({10, 10.5, 11, 11.5}) do
        fake.time = time
        fake:Click("Tap")
        Frame()
    end
    Test.Equal(window.options.tempo, 120)
    fake.time = 20 -- a pause starts a new measure
    fake:Click("Tap")
    Frame()
    Test.Equal(window.options.tempo, 120)
    fake:Set("##tempo", 1000)
    Frame()
    Test.Equal(window.options.tempo, 400, "clamped")
end)

Test.Case("Window: key, removed section and target reach the generated project", function()
    local window, fake, Frame, state = Open()
    fake:Click("Key/G")
    fake:Click("Generate into/A new project tab")
    Frame()
    Test.Equal(window.options.key, "G")
    Test.Equal(window.options.target, "new_tab")
    ShowTab(fake, Frame, "structure")
    fake:Click("section/Remove") -- the intro, selected first
    Frame()
    Test.Equal(window.options.sections[1].source, "verse_1")
    fake:Click("Generate")
    Finish(window, Frame)
    Test.Equal(state.newTabs, 1)
    Test.Equal(TextItems(state, "Chords")[1].info.P_NOTES, "G5", "verse in G")
    Test.Equal(state.markers[1].name, "Verse 1")
end)

Test.Case("Window: the groove seed reaches the build and is saved", function()
    local window, fake, Frame, state = Open()
    fake:Set("##grooves_seed", 77)
    Frame()
    Test.Equal(window.options.drum_seed, 77)
    fake:Click("new_grooves")
    Frame()
    Test.True(window.options.drum_seed ~= 77, "a new seed is drawn")
    fake:Set("##grooves_seed", 77)
    fake:Click("Count-in/2 bars")
    Frame()
    Test.Equal(window.options.count_in, 2)
    fake:Click("Generate")
    Finish(window, Frame)
    Test.True(window.result.ok, window.result.message)
    Test.True(state.extState["HardRockComposer/session.HardRock"]:find("drum_seed=77", 1, true) ~= nil)
end)

Test.Case("Window: blocks are dragged to another place in the song", function()
    local window, fake, Frame = Open()
    ShowTab(fake, Frame, "structure")
    fake:DragDrop("block_5", "block_2") -- Verse 2 before Verse 1
    Frame()
    Frame()
    Test.Equal(Sources(window), "intro,verse_2,verse_1,pre_chorus_1,chorus_1,pre_chorus_2,chorus_2,bridge,solo,outro")
    Test.Equal(window.selected, 2, "the moved block is selected")
    fake:DragDrop("block_1", "block_3", "after") -- the intro after Verse 1
    Frame()
    Frame()
    Test.Equal(Sources(window), "verse_2,verse_1,intro,pre_chorus_1,chorus_1,pre_chorus_2,chorus_2,bridge,solo,outro")
    Test.Equal(window.selected, 3)
end)

Test.Case("Window: sections of the style are added from the library", function()
    local window, fake, Frame = Open()
    ShowTab(fake, Frame, "structure")
    fake:DragDrop("lib_solo", "block_end")
    Frame()
    Frame()
    Test.Equal(window.options.sections[11].source, "solo")
    Test.Equal(window.selected, 11)
    fake:DragDrop("lib_intro", "block_3")
    Frame()
    Frame()
    Test.Equal(window.options.sections[3].source, "intro")
    fake:Click("block_1")
    Frame()
    fake:Click("lib_outro") -- after the selected section
    Frame()
    Test.Equal(window.options.sections[2].source, "outro")
    Test.Equal(#window.options.sections, 13)
    Frame()
    Test.True(fake:HasText("13 sections"))
end)

Test.Case("Window: blocks are resized by their edge and removed by their trash", function()
    local window, fake, Frame = Open()
    ShowTab(fake, Frame, "structure")
    local verse = window.options.sections[2]
    local bars = verse.bars
    fake:Drag("resize_2", 0, 10000)
    Frame()
    Test.Equal(verse.bars, 256, "the bars stop at the maximum")
    Test.True(window.resizing ~= nil, "the drag is in progress")
    Frame()
    Test.Equal(window.resizing, nil, "the drag ends with the mouse")
    fake:Drag("resize_2", 0, -10000)
    Frame()
    Test.Equal(verse.bars, 1, "the bars stop at one")
    Frame()
    Test.True(bars > 1)
    fake:Click("block_8")
    Frame()
    fake:Click("remove_3")
    Frame()
    Frame()
    Test.Equal(#window.options.sections, 9)
    Test.Equal(Sources(window), "intro,verse_1,chorus_1,verse_2,pre_chorus_2,chorus_2,bridge,solo,outro")
    Test.Equal(window.options.sections[window.selected].source, "bridge", "the selection follows its section")
    Test.True(fake:HasText("9 sections"))
end)

Test.Case("Window: the section panel edits the selected section", function()
    local window, fake, Frame, state = Open()
    ShowTab(fake, Frame, "structure")
    fake:Click("block_8")
    Frame()
    local bridge = window.options.sections[8]
    Test.Equal(bridge.source, "bridge")
    Test.True(fake:HasText("SECTION 8 OF 10"))
    Test.True(fake:HasText("Seed (50%)"))

    fake:Click("section/Play/Always")
    fake:Click("section/Feel/Double time")
    fake:Set("section/##groove", 3) -- after Auto: chorus, intro_hats, ...
    fake:Set("section/##bass", 4) -- Octaves
    fake:Set("section/##transition", 5) -- Build
    fake:Click("section/Hits/step_4")
    fake:Click("section/Cymbal/Open")
    fake:Click("section/Ending/Ring")
    fake:Drag("section/Energy out", -32) -- 0.7 + 32/160
    Frame()
    Test.Equal(bridge.play, "always")
    Test.Equal(bridge.feel, "double_time")
    Test.Equal(bridge.groove, require("Session").Grooves(window.style)[3])
    Test.Equal(bridge.bass, "octaves")
    Test.Equal(bridge.transition, "build")
    Test.Equal(table.concat(bridge.hits.positions, ","), "0,4,6,12")
    Test.Equal(bridge.hits.choke, false)
    Test.Equal(bridge.ending, "ring")
    Test.Near(bridge.energy, 0.7, 1e-9)
    Test.Near(bridge.energy_end, 0.9, 1e-9)
    Test.True(fake:HasText("Rises from 70% to 90% across the section."))

    fake:Click("section/Clear hits")
    fake:Set("section/##bars", 0)
    Frame()
    Test.Equal(#bridge.hits.positions, 0)
    Test.Equal(bridge.bars, 1, "bars are clamped")
    Test.True(fake:HasText("Length:"))

    fake:Click("section/Duplicate")
    Frame()
    Test.Equal(window.options.sections[9].source, "bridge")
    Test.Equal(window.selected, 9)

    fake:Click("Generate")
    Finish(window, Frame)
    Test.True(window.result.ok, window.result.message)
end)

Test.Case("Window: drums and bass of the whole song", function()
    local window, fake, Frame = Open()
    ShowTab(fake, Frame, "drums")
    Test.True(fake:HasText("SECTIONS (EDITED IN STRUCTURE)"))
    fake:Drag("Humanize", -80)
    fake:Drag("Passing notes", 160)
    Frame()
    Test.Equal(window.options.humanize, 2)
    Test.Equal(window.options.approach, 0)
    fake:DoubleClick("Passing notes")
    Frame()
    Test.Equal(window.options.approach, 0.35, "double-click resets")
    fake:Click("Bass line/Drive")
    Frame()
    Frame()
    Test.Equal(window.options.bass_line, "drive")
    ShowTab(fake, Frame, "structure")
    Test.True(fake:HasText("Set for the whole song in Drums & Bass: Drive."))
    fake:Click("Generate")
    Finish(window, Frame)
    Test.True(window.result.ok, window.result.message)
end)

Test.Case("Window: swing knob of a style with swing", function()
    local window, fake, Frame = Open(function(state)
        state.extState["HardRockComposer/style"] = "ClassicRock"
    end)
    ShowTab(fake, Frame, "drums")
    fake:Drag("Swing", 16)
    Frame()
    Test.Near(window.options.swing, 0.2, 1e-9)
end)

Test.Case("Window: a failed generation is shown and the window stays open", function()
    local window, fake, Frame = Open()
    for _, section in ipairs(window.options.sections) do
        section.play = "never"
    end
    fake:Click("Generate")
    Test.Equal(Finish(window, Frame), true, "still open")
    Frame()
    Test.True(not window.result.ok)
    Test.True(fake:HasText("Generation failed"))
    Test.True(fake:HasText("the song has no section"))
end)

Test.Case("Window: plugin scan in the Plugins tab", function()
    local window, fake, Frame = Open(function(state)
        state.installedFX = MAC
    end)
    ShowTab(fake, Frame, "plugins")
    fake:Click("Scan installed plugins")
    WithPresets(function()
        Frame()
    end)
    Frame()
    Test.True(window.scan ~= nil)
    Test.True(fake:HasText("Fallback"))
    Test.True(fake:HasText("Presets/"))
end)

Test.Case("Window: closing saves the choices", function()
    local window, fake, Frame, state = Open()
    window.options.tempo = 133
    fake:Close()
    Test.Equal(Frame(), false)
    Test.True(state.extState["HardRockComposer/session.HardRock"]:find("tempo=133", 1, true) ~= nil)
end)

Test.Case("Window: the block widths follow the bars", function()
    local StructureTab = require("UI.StructureTab")
    local widths = StructureTab.BlockWidths({{bars = 8}, {bars = 16}, {bars = 1}}, 600)
    Test.Near(widths[2] / widths[1], 2, 1e-9)
    Test.Equal(widths[3], 46, "never narrower than a label")
    Test.Near(widths[1] + widths[2] + widths[3], 600 - 34 - 12, 1e-9, "the whole track")
    local narrow = StructureTab.BlockWidths({{bars = 1}, {bars = 8}, {bars = 1}}, 100)
    Test.Near(narrow[1], narrow[2], 1e-9, "a short track: equal blocks")
    Test.Equal(StructureTab.StepsPerBeat({beats_per_bar = 4, beat_unit = 4}), 4)
    Test.Equal(StructureTab.StepsPerBeat({beats_per_bar = 12, beat_unit = 8}), 6)
end)

--------------------------------------------------
-- Main.lua
--------------------------------------------------

local function RunMain(withImGui)
    local state = MockReaper.Reset()
    rawset(reaper, "get_action_context", function()
        return true, REPO_ROOT .. "Main.lua"
    end)
    if withImGui then
        rawset(reaper, "ImGui_GetBuiltinPath", function()
            return TESTS_DIR .. "imgui"
        end)
    end
    local ok, err = pcall(dofile, REPO_ROOT .. "Main.lua")
    rawset(reaper, "ImGui_GetBuiltinPath", nil)
    rawset(reaper, "get_action_context", nil)
    assert(ok, err)
    return state
end

Test.Case("Main: without ReaImGui, generates directly", function()
    local state = RunMain(false)
    Test.True(#state.tracks > 0)
    Test.True(table.concat(state.console):find("[INFO] Done.", 1, true) ~= nil)
    Test.Equal(#state.deferred, 0)
end)

Test.Case("Main: with ReaImGui, opens the window and generates on click", function()
    local state = RunMain(true)
    Test.Equal(#state.tracks, 0, "nothing before the click")
    MockReaper.RunDeferred(1)
    local fake = LAST_FAKE_IMGUI
    fake:Click("Generate")
    MockReaper.RunDeferred(1)
    Test.Equal(#state.tracks, 0, "the first frame only starts the generation")
    MockReaper.RunDeferred(30)
    Test.True(#state.tracks > 0)
    Test.Equal(#state.deferred, 0, "the loop stops when the generation is done")
    fake:AssertBalanced()
end)

Test.Case("Window: Update MIDI only rewrites the song of the current project", function()
    local window, fake, Frame, state = Open()
    fake:Click("Generate")
    Finish(window, Frame)
    window.finished = false -- reopened
    local tracks = #state.tracks
    MockReaper.AddAudioItem(state.tracks[#state.tracks])

    fake:Set("##tempo", 160)
    Frame()
    fake:Click("Update MIDI only")
    Frame()
    Test.True(fake:HasText("UPDATING THE MIDI"))
    Test.Equal(Finish(window, Frame), false, "no warning: closed")
    Test.True(window.result.ok, window.result.message)
    Test.Equal(state.bpm, 160)
    Test.Equal(#state.tracks, tracks, "no track created")
    Test.Equal(#state.tracks[#state.tracks].audioItems, 1, "the recording is kept")
end)

Test.Case("Window: Update MIDI only explains why it cannot run", function()
    local window, fake, Frame = Open()
    fake:Click("Update MIDI only")
    Test.Equal(Finish(window, Frame), true)
    Frame()
    Test.Equal(window.result.ok, false)
    Test.True(fake:HasText("Update failed"))
    Test.True(fake:HasText("generate the project first"))
    Test.True(fake:HasText("Nothing was changed in the project."))
end)

Test.Case("Window: an update with warnings stays open to show them", function()
    local window, fake, Frame, state = Open()
    fake:Click("Generate")
    Finish(window, Frame)
    window.finished = false -- reopened

    -- A project generated before the marks: found by its track names.
    state.projExt = {}
    for _, track in ipairs(state.tracks) do
        track.ext = nil
    end

    fake:Click("Update MIDI only")
    Test.Equal(Finish(window, Frame), true, "still open")
    Frame()
    Test.True(window.result.ok, window.result.message)
    Test.True(#window.result.warnings > 0)
    Test.True(fake:HasText("10 sections updated (MIDI only)"))
    Test.True(fake:HasText("generated by an earlier version"))
    fake:Click("Close")
    Frame()
    Test.Equal(Frame(), false, "closed by its button")
end)

Test.Case("Window: every icon is drawn, text stays readable on the blocks", function()
    local Icons = require("UI.Icons")
    local Theme = require("UI.Theme")
    local fake = FakeImGui.New()
    local count = 0
    for name in pairs(Icons.NAMES) do
        Icons.Draw(fake.api, {}, name, 0, 0, 16, Theme.colors.text)
        count = count + 1
    end
    Test.Equal(count, 13)
    fake:AssertBalanced()
    Test.Equal(Theme.TextOn(Theme.SectionColor("pre_chorus")), 0x10151DFF, "dark text on a light block")
    Test.Equal(Theme.TextOn(Theme.SectionColor("verse")), Theme.colors.white)
end)
