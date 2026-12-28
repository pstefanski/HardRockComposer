local Test = require("Test")
local MockReaper = require("MockReaper")
local Session = require("Session")
local Serialize = require("Serialize")
local Harmony = require("Harmony")
local StyleLoader = require("StyleLoader")
local Validator = require("Validator")

local function Style(id)
    return StyleLoader.Load(id or "HardRock")
end

local function SectionIds(style)
    local ids = {}
    for _, section in ipairs(style.structure) do
        table.insert(ids, section.id)
    end
    return table.concat(ids, ",")
end

--------------------------------------------------
-- Serialize
--------------------------------------------------

Test.Case("Serialize: round trip of nested data", function()
    local value = {
        style = "HardRock",
        tempo = 140.5,
        seed = 42,
        flag = true,
        name = 'quote " and\nnewline',
        sections = {{source = "intro", energy = 0.3}, {source = "verse_1", energy = 1 / 3}}
    }
    local decoded = Serialize.Decode(Serialize.Encode(value))
    Test.Equal(decoded.tempo, 140.5)
    Test.Equal(math.type(decoded.seed), "integer")
    Test.Equal(decoded.flag, true)
    Test.Equal(decoded.name, value.name)
    Test.Equal(decoded.sections[2].energy, 1 / 3, "floats are exact")
    Test.Equal(Serialize.Encode(decoded), Serialize.Encode(value), "stable output")
end)

Test.Case("Serialize: decoding only produces data", function()
    Test.Equal(Serialize.Decode("os.exit(1)"), nil)
    Test.Equal(Serialize.Decode("{ x = os }").x, nil, "no library is reachable")
    Test.Equal(Serialize.Decode("{ broken"), nil)
    Test.Equal(Serialize.Decode(""), nil)
    Test.Equal(Serialize.Decode(nil), nil)
end)

--------------------------------------------------
-- Transposition
--------------------------------------------------

Test.Case("Harmony: transposes chord symbols", function()
    Test.Equal(Harmony.Transpose("E5", 3), "G5")
    Test.Equal(Harmony.Transpose("A7", 1), "Bb7")
    Test.Equal(Harmony.Transpose("F#m", -2), "Em")
    Test.Equal(Harmony.Transpose("D/F#", 2), "E/Ab")
    Test.Equal(Harmony.Transpose("B5", 1), "C5")
    Test.Equal(Harmony.Transpose("Cmaj7", 0), "Cmaj7")
    Test.Equal(Harmony.KeyPitch("Bb"), 10)
    Test.Equal(Harmony.KeyPitch("H"), nil)
end)

--------------------------------------------------
-- Defaults and Apply
--------------------------------------------------

Test.Case("Session: defaults follow the style", function()
    local style = Style("ClassicRock")
    local options = Session.Defaults(style)
    Test.Equal(options.style, "ClassicRock")
    Test.Equal(options.tempo, 120)
    Test.Equal(options.key, "A")
    Test.Equal(options.bass_line, "style")
    Test.Equal(options.swing, 0.3)
    Test.Equal(options.count_in, 0)
    Test.Equal(#options.sections, #style.structure)
    Test.Equal(options.sections[6].play, "seed", "bridge is optional")
    Test.Equal(options.sections[1].play, "always")
end)

Test.Case("Session: unchanged defaults give the style back", function()
    for _, entry in ipairs(StyleLoader.Available()) do
        local style = Style(entry.id)
        local applied = Session.Apply(style, Session.Defaults(style))
        Test.Equal(SectionIds(applied), SectionIds(style), entry.id)
        for index, section in ipairs(applied.structure) do
            Test.Equal(section.chance, style.structure[index].chance, entry.id .. " chance")
            Test.Equal(table.concat(section.chords or {}, " "), table.concat(style.structure[index].chords or {}, " "))
        end
    end
end)

Test.Case("Session: settings are applied to a copy of the style", function()
    local style = Style("HardRock")
    local options = Session.Defaults(style)
    options.tempo = 150
    options.structure_seed = 9
    options.drum_seed = 42
    options.count_in = 2
    options.bass_line = "kick"
    local applied = Session.Apply(style, options)
    Test.Equal(applied.settings.tempo, 150)
    Test.Equal(applied.settings.structure_seed, 9)
    Test.Equal(applied.settings.drum_seed, 42)
    Test.Equal(applied.settings.count_in.bars, 2)
    Test.Equal(applied.settings.bass.mode, "kick")
    Test.Equal(style.settings.tempo, 140, "the loaded style is not modified")
    Test.Equal(style.settings.bass.mode, "eighths")
end)

Test.Case("Session: the key transposes every chord", function()
    local style = Style("HardRock")
    local options = Session.Defaults(style)
    options.key = "G"
    local applied = Session.Apply(style, options)
    Test.Equal(applied.settings.key, "G")
    Test.Equal(table.concat(applied.structure[1].chords, " "), "G5 G5 Bb5 C5")
    Test.Equal(table.concat(style.structure[1].chords, " "), "E5 E5 G5 A5", "original untouched")
end)

Test.Case("Session: sections can be edited, reordered, duplicated and skipped", function()
    local style = Style("PunkRock")
    local options = Session.Defaults(style)

    options.sections[1].bars = 2
    options.sections[1].name = "Count"
    options.sections[2].energy = 0.5
    options.sections[2].energy_end = 0.5
    Session.DuplicateSection(options, 3)              -- chorus_1 twice
    Session.MoveSection(options, 2, -1)               -- verse_1 first
    options.sections[7].play = "always"               -- bridge (was seed)
    options.sections[#options.sections - 1].play = "never" -- chorus_4

    local applied = Session.Apply(style, options)
    Test.Equal(SectionIds(applied), "verse_1,intro,chorus_1,chorus_1_2,verse_2,chorus_2,bridge,chorus_3,outro")
    Test.Equal(applied.structure[2].bars, 2)
    Test.Equal(applied.structure[2].name, "Count")
    Test.Equal(applied.structure[1].energy, 0.5)
    Test.Equal(applied.structure[7].chance, nil, "forced bridge")

    local errors = Validator.Validate({
        layout = applied.layout,
        structure = applied.structure,
        patternSets = applied.patternSets,
        grooves = applied.grooves,
        fills = applied.fills,
        settings = applied.settings,
        palette = require("ColorsPalette")
    })
    Test.Equal(#errors, 0, table.concat(errors, "\n"))
end)

Test.Case("Session: a chosen transition replaces the fill of the style", function()
    local style = Style("HardRock")
    local options = Session.Defaults(style)
    Test.Equal(options.sections[1].transition, "auto")
    options.sections[1].transition = "build"

    local applied = Session.Apply(style, options)
    Test.Equal(applied.structure[1].transition, "build")
    Test.Equal(applied.structure[1].fill, nil, "the chosen transition wins")
    Test.Equal(applied.structure[2].transition, style.structure[2].transition, "auto keeps the style's choice")
    Test.Equal(applied.structure[2].fill, style.structure[2].fill)

    local normalized = Session.Normalize(style, {
        style = "HardRock",
        sections = {{source = "intro", transition = "build"}, {source = "verse_1", transition = "explode"}}
    })
    Test.Equal(normalized.sections[1].transition, "build")
    Test.Equal(normalized.sections[2].transition, "auto")
end)

Test.Case("Session: the last section cannot be removed, moves stay in range", function()
    local style = Style("HardRock")
    local options = Session.Defaults(style)
    Test.True(not Session.MoveSection(options, 1, -1))
    Test.True(not Session.MoveSection(options, #options.sections, 1))
    while #options.sections > 1 do
        Test.True(Session.RemoveSection(options, 1))
    end
    Test.True(not Session.RemoveSection(options, 1))
end)

Test.Case("Session: section feel, groove, bass, hits and ending reach the style", function()
    local style = Style("HardRock")
    local options = Session.Defaults(style)
    local bridge = options.sections[8]
    Test.Equal(bridge.source, "bridge")
    Test.Equal(bridge.feel, "half_time")
    Test.Equal(table.concat(bridge.hits.positions, ","), "0,6,12")
    Test.Equal(bridge.hits.choke, true)
    Test.Equal(options.sections[10].ending, "ring")
    Test.Equal(options.sections[1].bass, "style")

    local verse = options.sections[2]
    verse.feel = "double_time"
    verse.groove = "chorus"
    verse.bass = "octaves"
    verse.hits = {positions = {12, 0}, choke = false}
    verse.ending = "choke"
    bridge.feel = "normal"
    bridge.bars = 4
    bridge.hits = {positions = {}, choke = true}
    bridge.play = "always"
    options.sections[10].ending = "none"

    local applied = Session.Apply(style, options)
    local s = applied.structure
    Test.Equal(s[2].feel, "double_time")
    Test.Equal(s[2].patterns.drums.groove, "chorus")
    Test.Equal(s[2].bass.mode, "octaves")
    Test.Equal(s[2].hits[1].bar, 16, "hits on the last bar")
    Test.Equal(table.concat(s[2].hits[1].positions, ","), "0,12", "sorted")
    Test.Equal(s[2].hits[1].choke, false)
    Test.Equal(s[2].ending, "choke")
    Test.Equal(s[8].feel, nil, "normal feel")
    Test.Equal(s[8].hits, nil, "no hits left")
    Test.Equal(s[10].ending, nil)
    Test.Equal(style.structure[2].patterns.drums.groove, "verse", "the style is not modified")

    local errors = Validator.Validate({
        layout = applied.layout,
        structure = applied.structure,
        patternSets = applied.patternSets,
        grooves = applied.grooves,
        fills = applied.fills,
        settings = applied.settings,
        palette = require("ColorsPalette")
    })
    Test.Equal(#errors, 0, table.concat(errors, "\n"))
end)

Test.Case("Session: a shorter section keeps valid hits", function()
    local style = Style("HardRock")
    local options = Session.Defaults(style)
    options.sections[8].bars = 2
    local applied = Session.Apply(style, options)
    Test.Equal(applied.structure[8].hits[1].bar, 2, "the hits follow the last bar")
end)

Test.Case("Session: a global bass mode wins over the sections", function()
    local style = Style("HardRock")
    local options = Session.Defaults(style)
    options.sections[1].bass = "drive"
    options.bass_line = "eighths"
    local applied = Session.Apply(style, options)
    Test.Equal(applied.structure[1].bass, nil)
    Test.Equal(applied.settings.bass.mode, "eighths")
end)

Test.Case("Session: humanize, passing notes and runs scale the style", function()
    local style = Style("HardRock")
    local options = Session.Defaults(style)
    Test.Equal(options.humanize, 1)
    Test.Equal(options.approach, 0.35)
    Test.Equal(options.runs, 0.7)

    local same = Session.Apply(style, options).settings
    Test.Equal(same.humanization.velocity, 8)
    Test.Equal(same.bass.approach.chance, 0.35)
    Test.Equal(same.bass.fills, 0.7)

    options.humanize = 1.5
    options.approach = 0
    options.runs = 0.2
    local applied = Session.Apply(style, options).settings
    Test.Equal(applied.humanization.velocity, 12)
    Test.Equal(applied.humanization.timing, 12)
    Test.Equal(applied.bass.approach, nil)
    Test.Equal(applied.bass.fills, 0.2)

    options.humanize = 0
    Test.Equal(Session.Apply(style, options).settings.humanization.enabled, false)
end)

Test.Case("Session: sections are dragged to a position and added from the style", function()
    local style = Style("HardRock")
    local options = Session.Defaults(style)
    Test.True(Session.MoveSectionTo(options, 1, 3))
    Test.Equal(options.sections[3].source, "intro")
    Test.Equal(options.sections[1].source, "verse_1")
    Test.True(Session.MoveSectionTo(options, 3, 99), "clamped to the end")
    Test.Equal(options.sections[#options.sections].source, "intro")
    Test.True(not Session.MoveSectionTo(options, 2, 2))

    Test.True(Session.InsertSection(style, options, "solo", 1))
    Test.Equal(options.sections[1].source, "solo")
    Test.Equal(options.sections[1].energy_end, 1.0)
    Test.True(Session.InsertSection(style, options, "outro", 99))
    Test.Equal(options.sections[#options.sections].source, "outro")
    Test.True(not Session.InsertSection(style, options, "polka", 1))
end)

Test.Case("Session: section choices are repaired when loaded", function()
    local style = Style("HardRock")
    local options = Session.Normalize(style, {
        style = "HardRock",
        humanize = 5,
        approach = 0.5,
        runs = -1,
        sections = {
            {source = "verse_1", feel = "waltz", groove = "polka", bass = "slap", ending = "fade",
             hits = {positions = {3, 3, 40, 1.5, 0}, choke = "yes"}, energy_end = 2},
            {source = "chorus_1", feel = "half_time", groove = "solo", bass = "kick", ending = "hit"}
        }
    })
    Test.Equal(options.humanize, 1)
    Test.Equal(options.approach, 0.5)
    Test.Equal(options.runs, 0.7)
    local verse, chorus = options.sections[1], options.sections[2]
    Test.Equal(verse.feel, "normal")
    Test.Equal(verse.groove, "auto")
    Test.Equal(verse.bass, "style")
    Test.Equal(verse.ending, "none")
    Test.Equal(table.concat(verse.hits.positions, ","), "0,3", "valid, unique, sorted")
    Test.Equal(verse.hits.choke, false)
    Test.Equal(verse.energy_end, 0.6)
    Test.Equal(chorus.feel, "half_time")
    Test.Equal(chorus.groove, "solo")
    Test.Equal(chorus.bass, "kick")
    Test.Equal(chorus.ending, "hit")
    Test.Equal(#Session.Grooves(style), 8)
    Test.Equal(Session.Steps(Style("BluesRock")), 24, "12/8")
end)

--------------------------------------------------
-- Normalize and persistence
--------------------------------------------------

Test.Case("Session: invalid saved choices fall back to the defaults", function()
    local style = Style("BluesRock")
    local defaults = Session.Defaults(style)
    local options = Session.Normalize(style, {
        style = "BluesRock",
        tempo = -5,
        key = "H",
        structure_seed = 1.5,
        drum_seed = "seven",
        count_in = 99,
        swing = 0.4,
        target = "elsewhere",
        sections = {{source = "gone"}, {source = "intro", bars = 0, energy = 4, play = "seed"}}
    })
    Test.Equal(options.tempo, defaults.tempo)
    Test.Equal(options.key, "E")
    Test.Equal(options.structure_seed, defaults.structure_seed)
    Test.Equal(options.drum_seed, 1)
    Test.Equal(options.count_in, 0)
    Test.Equal(options.swing, nil, "Blues Rock has no swing setting")
    Test.Equal(options.target, "replace")
    Test.Equal(#options.sections, 1, "unknown sections are dropped")
    Test.Equal(options.sections[1].bars, 4)
    Test.Equal(options.sections[1].energy, 0.4)
    Test.Equal(options.sections[1].play, "always", "intro has no chance")

    Test.Equal(Session.Normalize(style, nil).tempo, defaults.tempo)
    Test.Equal(Session.Normalize(style, {style = "HardRock"}).key, "E")
end)

Test.Case("Session: choices are saved per style in REAPER", function()
    local state = MockReaper.Reset()
    local style = Style("HeavyRock")
    local options = Session.Defaults(style)
    options.tempo = 152
    options.key = "C"
    options.target = "new_tab"
    Session.Save(options)

    Test.Equal(Session.LastStyle(), "HeavyRock")
    Test.True(state.extState["HardRockComposer/session.HeavyRock"] ~= nil)

    local loaded = Session.Load(style)
    Test.Equal(loaded.tempo, 152)
    Test.Equal(loaded.key, "C")
    Test.Equal(loaded.target, "new_tab")

    Test.Equal(Session.Load(Style("PunkRock")).tempo, 190, "other styles keep their defaults")
end)
