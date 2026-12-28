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
