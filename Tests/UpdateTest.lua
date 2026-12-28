local Test = require("Test")
local MockReaper = require("MockReaper")
local Builder = require("Builder")
local StyleLoader = require("StyleLoader")
local Marks = require("Marks")

local function Load(id, change)
    local style = Test.DeepCopy(StyleLoader.Load(id))
    style.settings.humanization.enabled = false
    if change then
        change(style)
    end
    return style
end

local function TrackNamed(state, name)
    for _, track in ipairs(state.tracks) do
        if track.name == name then
            return track
        end
    end
end

--------------------------------------------------
-- Marks
--------------------------------------------------

Test.Case("Marks: every track, item, marker and region created is marked", function()
    local state = MockReaper.Reset()
    local context = Builder.Build(Load("HardRock"))

    for _, track in ipairs(state.tracks) do
        Test.True(Marks.IsMarkedTrack(track), "track " .. track.name)
    end
    Test.Equal(Marks.TrackId(TrackNamed(state, "Bass MIDI")), "bass_midi")
    Test.Equal(Marks.TrackId(TrackNamed(state, "DRUMS")), nil, "a folder is not a layout track")

    for _, item in ipairs(state.items) do
        Test.True(Marks.IsMarkedItem(item), "MIDI item")
    end
    local chords = TrackNamed(state, "Chords")
    Test.True(#chords.textItems > 0)
    for _, item in ipairs(chords.textItems) do
        Test.True(Marks.IsMarkedItem(item), "text item")
    end

    local saved = Marks.SavedMarkers()
    Test.Equal(#saved, #state.markers)
    Test.Equal(#saved, 2 * #context.song, "one marker and one region per section")
    for index, marker in ipairs(saved) do
        Test.Equal(marker.index, state.markers[index].index)
        Test.Equal(marker.isRegion, state.markers[index].isRegion)
    end
end)

--------------------------------------------------
-- Update of the MIDI only
--------------------------------------------------

local Generator = require("Generator")
local Session = require("Session")

local function CountFX(state)
    local count = 0
    for _, track in ipairs(state.tracks) do
        count = count + #track.fx
    end
    return count
end

local function EnvelopePoints(state)
    local count = 0
    for _, track in ipairs(state.tracks) do
        for _, envelope in pairs(track.envelopes or {}) do
            count = count + #envelope.points
        end
    end
    return count
end

-- Generates `style`, then records audio on the DI and adds a marker of the user.
local function GeneratedProject(style)
    local state = MockReaper.Reset()
    Builder.Build(style)
    MockReaper.AddAudioItem(TrackNamed(state, "DI"))
    reaper.AddProjectMarker(0, false, 12.5, 0, "Idea", -1)
    return state
end

-- What a fresh generation of `style` writes.
local function Fresh(style)
    local state = MockReaper.Reset()
    local context = Builder.Build(style)
    return {
        items = #state.items,
        markers = #state.markers,
        envelope = EnvelopePoints(state),
        chords = #TrackNamed(state, "Chords").textItems,
        sections = #context.song
    }
end

Test.Case("Update: rewrites tempo, structure and MIDI and keeps the rest", function()
    local state = GeneratedProject(Load("HardRock"))
    local tracks = {table.unpack(state.tracks)}
    local fx = CountFX(state)

    local changed = Load("HardRock", function(s)
        s.settings.tempo = 150
        s.settings.structure_seed = 7
        s.settings.drum_seed = 3
    end)
    local context = Builder.Build(changed, "update_midi")

    Test.Equal(#state.tracks, #tracks, "no track created")
    for index, track in ipairs(tracks) do
        Test.True(state.tracks[index] == track, "same track " .. track.name)
    end
    Test.Equal(CountFX(state), fx, "plugins untouched")
    Test.Equal(#TrackNamed(state, "DI").audioItems, 1, "the recording is kept")
    Test.Equal(state.bpm, 150)
    Test.Equal(#state.tempoMarkers, 1)

    local expected = Fresh(changed)
    Test.Equal(#context.song, expected.sections)
    Test.Equal(#state.items, expected.items, "the old MIDI items are replaced")
    Test.Equal(#state.markers, expected.markers + 1, "the user's marker stays")
    Test.Equal(EnvelopePoints(state), expected.envelope, "the automation is written again")
    Test.Equal(#TrackNamed(state, "Chords").textItems, expected.chords, "the chords are replaced")
    local idea = false
    for _, marker in ipairs(state.markers) do
        idea = idea or marker.name == "Idea"
    end
    Test.True(idea, "Idea marker kept")
    Test.Equal(#context.update.warnings, 0)
end)

Test.Case("Update: an older project is found by its track names", function()
    local state = GeneratedProject(Load("HardRock"))

    -- Remove every mark, as in a project generated before them.
    for _, track in ipairs(state.tracks) do
        track.ext = nil
        for _, item in ipairs(track.textItems or {}) do
            item.info["P_EXT:HRC_ID"] = nil
        end
    end
    for _, item in ipairs(state.items) do
        item.info["P_EXT:HRC_ID"] = nil
    end
    state.projExt = {}

    local style = Load("HardRock")
    local context = Builder.Build(style, "update_midi")
    local expected = Fresh(style)

    Test.True(context.update.legacy)
    Test.Equal(#state.items, expected.items, "no duplicated MIDI")
    Test.Equal(#TrackNamed(state, "Chords").textItems, expected.chords, "no duplicated chord")
    Test.Equal(#TrackNamed(state, "DI").audioItems, 1, "the recording is kept")
    Test.Equal(#state.markers, expected.markers, "every marker is replaced")
    Test.Equal(Marks.TrackId(TrackNamed(state, "Bass MIDI")), "bass_midi", "the project is marked now")
    Test.True(#context.update.warnings >= 2)
end)

Test.Case("Update: refuses to run without the MIDI tracks, before any change", function()
    local style = Load("HardRock")
    local state = GeneratedProject(style)
    reaper.DeleteTrack(TrackNamed(state, "Bass MIDI"))
    local items, markers = #state.items, #state.markers

    local options = Session.Defaults(style)
    options.tempo = 99
    local ok, message = Generator.Run(style, options, "update_midi")

    Test.Equal(ok, false)
    Test.Equal(message, "Missing track(s) for the update: Bass MIDI. Generate the project again.")
    Test.Equal(state.bpm, 140, "tempo unchanged")
    Test.Equal(#state.items, items)
    Test.Equal(#state.markers, markers)

    MockReaper.Reset()
    ok, message = Generator.Run(style, Session.Defaults(style), "update_midi")
    Test.Equal(ok, false)
    Test.Equal(message, "No HardRock Composer track in this project: generate the project first.")
end)

Test.Case("Update: never opens a new tab", function()
    local style = Load("ClassicRock")
    local state = GeneratedProject(style)
    local options = Session.Defaults(style)
    options.target = "new_tab"
    local ok = Generator.Run(style, options, "update_midi")
    Test.True(ok)
    Test.Equal(state.newTabs, 0)
    Test.Equal(#TrackNamed(state, "DI").audioItems, 1)
end)
