local Test = require("Test")
local MockReaper = require("MockReaper")
local Builder = require("Builder")
local Validator = require("Validator")
local StyleLoader = require("StyleLoader")
local Harmony = require("Harmony")
local DrumGroove = require("DrumGroove")
local DrumKit = require("DrumKit")

local PPQ = MockReaper.PPQ

local function Load(id, change)
    local style = Test.DeepCopy(StyleLoader.Load(id))
    style.settings.humanization.enabled = false
    if change then
        change(style)
    end
    return style
end

local function Build(style)
    local state = MockReaper.Reset()
    local context = Builder.Build(style)
    return state, context
end

local function Track(state, name)
    for _, track in ipairs(state.tracks) do
        if track.name == name then
            return track
        end
    end
    error("No track " .. name)
end

local function ItemsOn(state, name)
    local items = {}
    for _, item in ipairs(state.items) do
        if item.track.name == name then
            table.insert(items, item)
        end
    end
    return items
end

local function NotesBetween(item, fromPPQ, toPPQ)
    local notes = {}
    for _, note in ipairs(item.take.notes) do
        if note.startPPQ >= fromPPQ and note.startPPQ < toPPQ then
            table.insert(notes, note)
        end
    end
    return notes
end

local function Validate(style)
    return Validator.Validate({
        layout = style.layout,
        structure = style.structure,
        patternSets = style.patternSets,
        grooves = style.grooves,
        fills = style.fills,
        settings = style.settings,
        palette = require("ColorsPalette")
    })
end

--------------------------------------------------
-- Harmony
--------------------------------------------------

Test.Case("Harmony: parses roots, qualities and slash basses", function()
    local chord = Harmony.Parse("F#m")
    Test.Equal(chord.root, 6)
    Test.Equal(chord.quality, "m")
    Test.Equal(chord.bass, 6)
    Test.Equal(Harmony.Parse("Bb7").root, 10)
    Test.Equal(Harmony.Parse("E5").root, 4)
    Test.Equal(Harmony.Parse("D/F#").bass, 6)
    Test.Equal(Harmony.Parse("Cb").root, 11)
end)

Test.Case("Harmony: rejects unknown symbols", function()
    local chord, message = Harmony.Parse("H7")
    Test.Equal(chord, nil)
    Test.Equal(message, "unknown chord 'H7'")
    Test.Equal(select(2, Harmony.Parse("Exyz")), "unknown chord quality in 'Exyz'")
    Test.Equal(select(2, Harmony.Parse("C/X")), "unknown slash bass in 'C/X'")
end)

Test.Case("Harmony: bass notes stay between E2 and D#3 by default", function()
    Test.Equal(Harmony.BassPitch(4), 40)
    Test.Equal(Harmony.BassPitch(3), 51)
    Test.Equal(Harmony.BassPitch(0), 48)
end)

Test.Case("Harmony: the bass register can start on any note", function()
    Test.Equal(Harmony.BassPitch(4, 28), 28)
    Test.Equal(Harmony.BassPitch(3, 28), 39)
    Test.Equal(Harmony.BassPitch(0, 33), 36, "A1 register")
    Test.Equal(Harmony.BassPitch(9, 33), 33)
end)

Test.Case("Harmony: the progression repeats through the section", function()
    local section = {bars = 8, chords = {"E5", "D5", "A5"}}
    Test.Equal(Harmony.ChordAt(section, 0, 4).symbol, "E5")
    Test.Equal(Harmony.ChordAt(section, 3.9, 4).symbol, "E5")
    Test.Equal(Harmony.ChordAt(section, 4, 4).symbol, "D5")
    Test.Equal(Harmony.ChordAt(section, 12, 4).symbol, "E5")
    section.chord_bars = 0.5
    Test.Equal(Harmony.ChordAt(section, 2, 4).symbol, "D5")
    Test.Equal(Harmony.ChordAt({bars = 4}, 0, 4), nil)
end)

Test.Case("Harmony: changes merge repeated chords", function()
    local changes = Harmony.Changes({bars = 4, chords = {"E7", "E7", "A7"}}, 4)
    Test.Equal(#changes, 3)
    Test.Equal(changes[1].chord.symbol, "E7")
    Test.Equal(changes[1].toQN, 8)
    Test.Equal(changes[2].chord.symbol, "A7")
    Test.Equal(changes[3].fromQN, 12)
    Test.Equal(changes[3].toQN, 16)
end)

--------------------------------------------------
-- Bass
--------------------------------------------------

-- The bass of the style, reduced to one mode without passing notes or runs.
local function PlainBass(style, mode)
    style.settings.bass.mode = mode
    style.settings.bass.approach = nil
    style.settings.bass.fills = nil
    for _, section in ipairs(style.structure) do
        section.bass = nil
    end
end

local function KickBass(style)
    PlainBass(style, "kick")
end

-- Kick positions (sixteenths) of bar `bar` of a groove section.
local function GrooveKicks(context, groove, bar)
    local positions = {}
    local pattern = DrumGroove.BarPattern(context.registry.grooves[groove], bar)
    for _, note in ipairs(pattern.notes) do
        if note.pitch == DrumKit.notes.kick then
            table.insert(positions, note.position)
        end
    end
    table.sort(positions)
    return positions
end

Test.Case("Bass: kick mode plays the root on every kick", function()
    local state, context = Build(Load("HardRock", KickBass))
    Test.Equal(context.song[2].id, "verse_1")
    local verse = ItemsOn(state, "Bass MIDI")[2]

    -- Bar 1 (E5): one E2 on every kick of the verse groove.
    local kicks = GrooveKicks(context, "verse", 1)
    local bar1 = NotesBetween(verse, 0, 4 * PPQ)
    Test.Equal(#bar1, #kicks)
    for index, note in ipairs(bar1) do
        Test.Equal(note.pitch, 40, "E2")
        Test.Equal(note.startPPQ, kicks[index] / 4 * PPQ)
    end

    -- Bar 3 (D5): D3.
    local bar3 = NotesBetween(verse, 8 * PPQ, 12 * PPQ)
    Test.Equal(bar3[1].pitch, 50)
end)

Test.Case("Bass: kick mode follows the optional kicks of the groove", function()
    local state, context = Build(Load("HardRock", KickBass))
    local verse = ItemsOn(state, "Bass MIDI")[2]
    local counts = {}
    -- Bars 1 to 3 of the phrase (bar 4 may end with a pickup).
    for bar = 1, 3 do
        local kicks = GrooveKicks(context, "verse", bar)
        local notes = NotesBetween(verse, (bar - 1) * 4 * PPQ, bar * 4 * PPQ)
        Test.Equal(#notes, #kicks, "bar " .. bar)
        counts[#kicks] = true
    end
    Test.True(next(counts, next(counts)) ~= nil, "the bars of the phrase differ")
end)

Test.Case("Bass: boogie mode walks root, fifth, sixth, fifth in 12/8", function()
    local state, context = Build(Load("BluesRock"))
    Test.Equal(context.song[2].id, "verse_1")
    local bar1 = NotesBetween(ItemsOn(state, "Bass MIDI")[2], 0, 6 * PPQ)
    Test.Equal(#bar1, 8)
    local expected = {40, 40, 47, 47, 49, 49, 47, 47}
    for index, note in ipairs(bar1) do
        Test.Equal(note.pitch, expected[index], "note " .. index)
    end
    -- Shuffle: second note of each beat on the third triplet.
    Test.Equal(bar1[2].startPPQ, PPQ)
    Test.Equal(bar1[3].startPPQ, 1.5 * PPQ)
end)

Test.Case("Bass: Hard Rock drives the verse on root eighth notes", function()
    local state, context = Build(Load("HardRock"))
    Test.Equal(context.song[2].id, "verse_1")
    local bar1 = NotesBetween(ItemsOn(state, "Bass MIDI")[2], 0, 4 * PPQ)
    local eighths = {}
    for _, note in ipairs(bar1) do
        Test.Equal(note.pitch, 40, "E2")
        if note.startPPQ % (PPQ / 2) == 0 then
            eighths[note.startPPQ] = true
        end
    end
    for index = 0, 7 do
        Test.True(eighths[index * PPQ / 2], "eighth note " .. index)
    end
end)

Test.Case("Bass: eighths mode drives every eighth note", function()
    local state = Build(Load("PunkRock", function(style)
        PlainBass(style, "eighths")
    end))
    local bar1 = NotesBetween(ItemsOn(state, "Bass MIDI")[2], 0, 4 * PPQ)
    Test.Equal(#bar1, 8)
    for index, note in ipairs(bar1) do
        Test.Equal(note.startPPQ, (index - 1) * PPQ / 2)
        Test.Equal(note.pitch, 43, "G2")
    end
end)

Test.Case("Bass: lowest_note moves the register", function()
    local state = Build(Load("HardRock", function(style)
        style.settings.bass.lowest_note = 28
    end))
    local bar1 = NotesBetween(ItemsOn(state, "Bass MIDI")[2], 0, 4 * PPQ)
    Test.Equal(bar1[1].pitch, 28, "E1")
end)

Test.Case("Bass: no bass settings, no bass line", function()
    local state = Build(Load("HardRock", function(style)
        style.settings.bass = nil
    end))
    Test.Equal(#ItemsOn(state, "Bass MIDI"), 0)
end)

--------------------------------------------------
-- Chord guide
--------------------------------------------------

Test.Case("Chord guide: one text item per chord change", function()
    local style = Load("HardRock")
    local state, context = Build(style)
    local items = Track(state, "Chords").textItems
    local expected = 0
    for _, section in ipairs(context.song) do
        expected = expected + #Harmony.Changes(section, 4)
    end
    -- The band hits at the end of the bridge split its last D5 in two.
    Test.Equal(#items, expected + 1)
    Test.Equal(items[#items].info.P_NOTES, "E5 (end)")

    -- Intro: E5 E5 G5 A5 → E5 lasts two bars.
    Test.Equal(items[1].info.P_NOTES, "E5")
    Test.Equal(items[1].info.D_POSITION, 0)
    Test.Near(items[1].info.D_LENGTH, 8 * 60 / style.settings.tempo)
    Test.Equal(items[2].info.P_NOTES, "G5")
end)

--------------------------------------------------
-- Automation
--------------------------------------------------

Test.Case("Automation: bus levels follow the section energy", function()
    local style = Load("HardRock")
    local state, context = Build(style)

    local points = Track(state, "Drum Bus").envelopes.Volume.points
    local ramps = 0
    for _, section in ipairs(context.song) do
        if require("Energy").IsRamp(section) then
            ramps = ramps + 1
        end
    end
    Test.Equal(#points, #context.song + ramps, "two points for each ramp")
    Test.Equal(points[1].shape, 1, "square points")

    -- Intro energy 0.3: -3 + 3 * 0.3 = -2.1 dB.
    Test.Near(points[1].value, 10 ^ (-2.1 / 20), 1e-9)

    -- Hall: louder in calm sections (0 dB at energy 0, -6 dB at energy 1).
    local hall = Track(state, "Hall").envelopes.Volume.points
    Test.Near(hall[1].value, 10 ^ (-1.8 / 20), 1e-9)
    -- Intro, verse, pre-chorus start and end, chorus.
    Test.Near(hall[5].value, 10 ^ (-6 / 20), 1e-9, "chorus at full energy")
end)

Test.Case("Automation: tracks without automation have no envelope", function()
    local state = Build(Load("HardRock"))
    Test.Equal(Track(state, "Kick").envelopes, nil)
end)

--------------------------------------------------
-- Count-in
--------------------------------------------------

Test.Case("Count-in: shifts the song and clicks every beat", function()
    local style = Load("HardRock", function(s)
        s.settings.count_in = {bars = 2}
    end)
    local state, context = Build(style)
    Test.Equal(context.song[1].startBar, 3)
    Test.Equal(state.markers[1].name, "Count-in")
    Test.Equal(state.markers[1].position, 0)

    local drums = ItemsOn(state, "EZD MIDI")
    local countIn = drums[#drums]
    Test.Equal(countIn.startQN, 0)
    Test.Equal(countIn.endQN, 8)
    Test.Equal(#countIn.take.notes, 8)
    Test.Equal(countIn.take.notes[1].pitch, 37)
    Test.Equal(countIn.take.notes[1].velocity, 110)

    Test.Equal(drums[1].startQN, 8, "intro after the count-in")
end)

Test.Case("Count-in: counts dotted quarters in 12/8", function()
    local style = Load("BluesRock", function(s)
        s.settings.count_in = {bars = 1}
    end)
    local state = Build(style)
    local drums = ItemsOn(state, "EZD MIDI")
    local countIn = drums[#drums]
    Test.Equal(#countIn.take.notes, 4)
    Test.Equal(countIn.take.notes[2].startPPQ, 1.5 * PPQ)
end)

--------------------------------------------------
-- Validation
--------------------------------------------------

Test.Case("Validator: checks chords, bass, count-in and automation", function()
    local style = Load("HardRock")
    style.structure[1].chords = {"E5", "H7"}
    style.structure[2].chord_bars = 0
    style.structure[3].chords = {}
    style.settings.bass.mode = "slap"
    style.settings.bass.lowest_note = 120
    style.settings.count_in = {bars = 0}
    style.structure[4].bass = { mode = "slap" }
    style.structure[5].bass = "octaves"
    style.layout[2].tracks[#style.layout[2].tracks].automation.volume.high = nil
    local errors = Validate(style)
    Test.Contains(errors, "section 'intro': unknown chord 'H7'")
    Test.Contains(errors, "chord_bars must be a positive number")
    Test.Contains(errors, "chords must be a non-empty list")
    Test.Contains(errors, "bass.mode must be kick, eighths, boogie, octaves or drive")
    Test.Contains(errors, "bass.lowest_note must be a MIDI note between 0 and 103 (two octaves below 127)")
    Test.Contains(errors, "count_in.bars must be a positive integer")
    Test.Contains(errors, "section '" .. style.structure[4].id .. "': bass.mode must be kick, eighths, boogie, octaves or drive")
    Test.Contains(errors, "section '" .. style.structure[5].id .. "': bass must be a table, such as { mode = \"octaves\" }")
    Test.Contains(errors, "track 'drum_bus': automation.volume needs low and high levels")
end)

Test.Case("Validator: chords and bass need their tracks", function()
    local style = Load("HardRock")
    table.remove(style.layout, 1)
    for _, group in ipairs(style.layout) do
        for index = #group.tracks, 1, -1 do
            if group.tracks[index].id == "bass_midi" then
                table.remove(group.tracks, index)
            end
        end
    end
    local errors = Validate(style)
    Test.Contains(errors, "chords require a 'chords' track")
    Test.Contains(errors, "the bass line requires a 'bass_midi' track")
end)

--------------------------------------------------
-- Bass phrasing
--------------------------------------------------

local function BassNotesOfSection(state, context, id)
    for index, section in ipairs(context.song) do
        if section.id == id then
            local items = {}
            for _, item in ipairs(state.items) do
                if item.track.name == "Bass MIDI" then
                    table.insert(items, item)
                end
            end
            return items[index].take.notes, section
        end
    end
end

Test.Case("Bass: a section can play its own mode", function()
    local style = Load("HardRock", function(s)
        s.settings.humanization.enabled = false
        s.settings.bass.mode = "kick"
        s.structure[2].bass = { mode = "octaves" }
    end)
    local state = MockReaper.Reset()
    local context = Builder.Build(style)
    local notes = BassNotesOfSection(state, context, style.structure[2].id)
    Test.Equal(notes[2].pitch - notes[1].pitch, 12, "the octave answers the root")
    Test.Equal(notes[2].startPPQ - notes[1].startPPQ, PPQ / 2, "on the eighth notes")
    Test.Equal(notes[3].pitch, notes[1].pitch)
end)

Test.Case("Bass: drive accents the notes played with the kick", function()
    local style = Load("HardRock", function(s)
        s.settings.humanization.enabled = false
        s.settings.bass.mode = "drive"
    end)
    local state = MockReaper.Reset()
    local context = Builder.Build(style)
    local notes = BassNotesOfSection(state, context, "verse_1")
    -- Bar 2: the kick plays on beat 3 (accented), never on the "and" of 1.
    local onBeat, offBeat
    for _, note in ipairs(notes) do
        if note.startPPQ == 4 * PPQ + 2 * PPQ then onBeat = note end
        if note.startPPQ == 4 * PPQ + 0.5 * PPQ then offBeat = note end
    end
    Test.True(onBeat and offBeat, "eighth notes")
    Test.True(onBeat.velocity > offBeat.velocity, "accent with the kick")
    Test.True(offBeat.endPPQ - offBeat.startPPQ < PPQ / 2 * 0.6, "muted notes are short")
end)

Test.Case("Bass: a mode chosen for the song replaces the modes of the sections", function()
    local Session = require("Session")
    local style = Load("HardRock", function(s)
        s.structure[2].bass = { mode = "octaves" }
    end)
    local options = Session.Defaults(style)
    Test.Equal(options.bass_line, "style")
    Test.Equal(Session.Apply(style, options).structure[2].bass.mode, "octaves")
    options.bass_line = "boogie"
    local applied = Session.Apply(style, options)
    Test.Equal(applied.settings.bass.mode, "boogie")
    Test.Equal(applied.structure[2].bass, nil)
end)

local function LastNoteOfBar(notes, bar)
    local last
    for _, note in ipairs(notes) do
        if note.startPPQ < bar * 4 * PPQ and note.startPPQ >= (bar - 1) * 4 * PPQ then
            last = note
        end
    end
    return last
end

Test.Case("Bass: passing notes lead to the next chord", function()
    local function VerseNotes(kinds)
        local style = Load("HardRock", function(s)
            s.settings.bass.approach = { chance = 1, kinds = kinds }
        end)
        local state = MockReaper.Reset()
        local context = Builder.Build(style)
        return (BassNotesOfSection(state, context, "verse_1"))
    end

    -- Verse: E5 E5 D5 A5 (E = 40, D = 50, A = 45).
    local notes = VerseNotes({"chromatic"})
    Test.Equal(LastNoteOfBar(notes, 1).pitch, 40, "no change, no passing note")
    local pitch = LastNoteOfBar(notes, 2).pitch
    Test.True(pitch == 49 or pitch == 51, "a semitone from D: " .. pitch)

    notes = VerseNotes({"fifth"})
    Test.Equal(LastNoteOfBar(notes, 3).pitch, 40, "E leads to A")

    notes = VerseNotes({"scale"})
    pitch = LastNoteOfBar(notes, 2).pitch
    Test.True(pitch == 48 or pitch == 52, "a whole tone from D: " .. pitch)

    -- Without approach, the root is kept.
    local style = Load("HardRock", function(s)
        s.settings.bass.approach = nil
    end)
    local state = MockReaper.Reset()
    local context = Builder.Build(style)
    Test.Equal(LastNoteOfBar((BassNotesOfSection(state, context, "verse_1")), 2).pitch, 40)
end)

Test.Case("Validator: checks the passing notes of the bass", function()
    local style = Load("HardRock")
    style.settings.bass.approach = { chance = 2, kinds = {"chromatic", "blue"} }
    local errors = Validate(style)
    Test.Contains(errors, "bass.approach.chance must be between 0 and 1")
    Test.Contains(errors, "unknown bass approach 'blue' (chromatic, fifth or scale)")
end)

Test.Case("Bass: a run leads to the next section with the drum fill", function()
    for seed = 1, 6 do
        local style = Load("HardRock", function(s)
            s.settings.bass.fills = 1
            s.settings.drum_seed = seed
        end)
        local state = MockReaper.Reset()
        local context = Builder.Build(style)
        local notes, intro = BassNotesOfSection(state, context, "intro")

        -- The intro (A5 in its last bar) hands over to the verse (E) with
        -- a whole-bar fill: four roots, then four notes moving to E.
        local lastBar = {}
        for _, note in ipairs(notes) do
            if note.startPPQ >= (intro.bars - 1) * 4 * PPQ then
                table.insert(lastBar, note)
            end
        end
        Test.Equal(#lastBar, 8, "eighth notes")
        Test.Equal(lastBar[1].pitch, 45)
        local run = {lastBar[5].pitch, lastBar[6].pitch, lastBar[7].pitch, lastBar[8].pitch}
        local climbing = run[1] < run[2] and run[2] < run[3] and run[3] < run[4]
        local falling = run[1] > run[2] and run[2] > run[3] and run[3] > run[4]
        Test.True(climbing or falling, "seed " .. seed .. ": " .. table.concat(run, " "))
        local gap = math.min(math.abs(run[4] - 40), math.abs(run[4] - 52))
        Test.True(gap >= 1 and gap <= 2, "the run ends next to E")
        for _, pitch in ipairs(run) do
            Test.True(pitch >= 40 and pitch <= 64, "in the register")
        end
    end
end)

Test.Case("Bass: every style stays in its register", function()
    for _, entry in ipairs(StyleLoader.Available()) do
        for seed = 1, 4 do
            local style = Load(entry.id, function(s)
                s.settings.drum_seed = seed
                s.settings.structure_seed = seed
                s.settings.bass.fills = 1
                s.settings.bass.approach = { chance = 1 }
            end)
            local lowest = style.settings.bass.lowest_note or Harmony.BASS_LOW
            local state = Build(style)
            for _, item in ipairs(ItemsOn(state, "Bass MIDI")) do
                for _, note in ipairs(item.take.notes) do
                    Test.True(note.pitch >= lowest and note.pitch <= lowest + 24,
                        entry.id .. " seed " .. seed .. ": " .. note.pitch)
                end
            end
        end
    end
end)
