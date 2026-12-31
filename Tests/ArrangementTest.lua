local Test = require("Test")
local MockReaper = require("MockReaper")
local Builder = require("Builder")
local StyleLoader = require("StyleLoader")
local Session = require("Session")
local Energy = require("Energy")
local Transitions = require("Transitions")
local Validator = require("Validator")
local DrumKit = require("DrumKit")

local PPQ = MockReaper.PPQ
local K = DrumKit.notes

local function Load(id, change)
    local style = Test.DeepCopy(StyleLoader.Load(id))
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

local function ItemsOn(state, trackName)
    local items = {}
    for _, item in ipairs(state.items) do
        if item.track.name == trackName then
            table.insert(items, item)
        end
    end
    return items
end

local function NoteAt(item, pitch, ppq)
    for _, note in ipairs(item.take.notes) do
        if note.pitch == pitch and math.abs(note.startPPQ - ppq) < 1e-6 then
            return note
        end
    end
    return nil
end

local function Track(state, name)
    for _, track in ipairs(state.tracks) do
        if track.name == name then
            return track
        end
    end
end

local function SectionIndex(context, id)
    for index, section in ipairs(context.song) do
        if section.id == id then
            return index
        end
    end
end

local function Section(style, id)
    for _, section in ipairs(style.structure) do
        if section.id == id then
            return section
        end
    end
end

local function Quiet(style)
    style.settings.humanization.enabled = false
end

--------------------------------------------------
-- Energy ramps
--------------------------------------------------

Test.Case("Energy: a ramp goes from its start on the first bar to its end on the last", function()
    local section = {
        bars = 4,
        energy = {
            from = 0.6,
            to = 0.9
        }
    }
    Test.Near(Energy.At(section, 1), 0.6, 1e-9)
    Test.Near(Energy.At(section, 4), 0.9, 1e-9)
    Test.Near(Energy.At(section, 2), 0.7, 1e-9)
    Test.True(Energy.IsRamp(section))
    Test.Equal(Energy.At({bars = 4, energy = 0.5}, 3), 0.5)
    Test.Equal(Energy.At({bars = 4}, 3), 1)
    Test.Equal(Energy.Start(section), 0.6)
    Test.Equal(Energy.End(section), 0.9)

    local moved = Energy.WithStart(section.energy, 0.8)
    Test.Equal(moved.from, 0.8)
    Test.Equal(moved.to, 1, "the span is kept within 0..1")
    Test.Equal(Energy.WithStart(0.4, 0.7), 0.7)
end)

Test.Case("Energy: the default transition compares the end of a ramp with the next start", function()
    local ramp = {
        energy = {
            from = 0.6,
            to = 1.0
        }
    }
    Test.Equal(Transitions.Default(ramp, {energy = 1.0}), "fill", "the ramp already reached the chorus")
    Test.Equal(Transitions.Default({energy = 0.6}, ramp), "fill", "the next section starts at 0.6")
end)

Test.Case("Energy: the velocities rise along a ramp", function()
    local style = Load("HardRock", function(s)
        Quiet(s)
        Section(s, "verse_1").energy = {
            from = 0.3,
            to = 1.0
        }
    end)
    local state, context = Build(style)
    local index = SectionIndex(context, "verse_1")
    local verse = ItemsOn(state, "EZD MIDI")[index]
    -- Backbeat of bar 2 and bar 15 (same groove bar: answer of the phrase).
    local early = NoteAt(verse, K.snare, (4 + 1) * PPQ) or NoteAt(verse, K.snare_rimshot, (4 + 1) * PPQ)
    local late = NoteAt(verse, K.snare, (14 * 4 + 1) * PPQ) or NoteAt(verse, K.snare_rimshot, (14 * 4 + 1) * PPQ)
    Test.True(early and late, "backbeats found")
    Test.True(late.velocity > early.velocity + 10, early.velocity .. " -> " .. late.velocity)

    local bass = ItemsOn(state, "Bass MIDI")[index]
    local first, last = bass.take.notes[1], bass.take.notes[#bass.take.notes]
    Test.True(last.velocity > first.velocity, "the bass follows")
end)

Test.Case("Energy: the automation slopes along a ramp", function()
    local style = Load("HardRock", function(s)
        Section(s, "verse_1").energy = {
            from = 0.5,
            to = 1.0
        }
    end)
    local state, context = Build(style)
    local points = Track(state, "Drum Bus").envelopes.Volume.points
    local ramps = 0
    for _, section in ipairs(context.song) do
        if Energy.IsRamp(section) then
            ramps = ramps + 1
        end
    end
    Test.True(ramps >= 1)
    Test.Equal(#points, #context.song + ramps, "one more point for each ramp")
    -- Points: intro, verse start (linear), verse end, chorus...
    Test.Equal(points[2].shape, 0, "linear slope")
    Test.Near(points[2].value, 10 ^ (-1.5 / 20), 1e-9)
    Test.Equal(points[3].shape, 1)
    Test.Near(points[3].value, 1, 1e-9)
    Test.True(points[3].time < points[4].time, "the ramp ends before the chorus")
end)

Test.Case("Energy: a lift groove takes the second half of the section", function()
    local style = Load("HardRock", function(s)
        Quiet(s)
        Section(s, "verse_1").patterns.drums.lift = "chorus"
    end)
    local _, context = Build(style)
    local Arrangement = require("Arrangement")
    local index = SectionIndex(context, "verse_1")
    local plan = Arrangement.DrumPlan(context.song[index], context.song[index + 1], context.registry, 4)
    local function PatternOf(bar)
        for _, segment in ipairs(plan) do
            if segment.bar == bar then
                return segment.pattern
            end
        end
    end
    Test.Equal(PatternOf(8).name, "verse")
    Test.Equal(PatternOf(9), context.registry.grooves.chorus.opening, "the lift starts with its opening crash")
    Test.Equal(PatternOf(10).name, "chorus")
end)

Test.Case("Energy: the validator checks ramps and lift grooves", function()
    local style = Load("HardRock", function(s)
        Section(s, "verse_1").energy = {
            from = 0.5,
            to = 2
        }
        Section(s, "chorus_1").patterns.drums.lift = "polka"
    end)
    local errors = Validator.Validate({
        layout = style.layout,
        structure = style.structure,
        patternSets = style.patternSets,
        grooves = style.grooves,
        fills = style.fills,
        settings = style.settings,
        palette = require("ColorsPalette")
    })
    Test.Contains(errors, "section 'verse_1': energy ramp must be { from, to } between 0 and 1")
    Test.Contains(errors, "section 'chorus_1': unknown lift groove 'polka'")
end)

Test.Case("Energy: both ends of a ramp are chosen in the window", function()
    local style = Load("HardRock", function(s)
        Section(s, "verse_1").energy = {
            from = 0.5,
            to = 0.8
        }
    end)
    local options = Session.Defaults(style)
    Test.Equal(options.sections[2].energy, 0.5)
    Test.Equal(options.sections[2].energy_end, 0.8)
    options.sections[2].energy = 0.6
    local applied = Session.Apply(style, options)
    Test.Equal(applied.structure[2].energy.from, 0.6)
    Test.Equal(applied.structure[2].energy.to, 0.8)

    options.sections[2].energy_end = 0.6
    Test.Equal(Session.Apply(style, options).structure[2].energy, 0.6, "equal ends: flat")
    options.sections[3].energy = 0.2
    options.sections[3].energy_end = 0.9
    Test.Equal(Session.Apply(style, options).structure[3].energy.to, 0.9, "a flat section can ramp")

    -- Saved before the end could be chosen: the ramp keeps its span.
    local saved = Session.Normalize(style, {
        style = "HardRock",
        sections = {{source = "verse_1", energy = 0.6}}
    })
    Test.Near(saved.sections[1].energy_end, 0.9, 1e-9)
end)

--------------------------------------------------
-- Feels
--------------------------------------------------

local function Positions(pattern, pitch)
    local positions = {}
    for _, note in ipairs(pattern.notes) do
        if note.pitch == pitch then
            table.insert(positions, note.position)
        end
    end
    table.sort(positions)
    return table.concat(positions, ",")
end

local function Registry(timeSignature)
    local style = Load("HardRock")
    local context = {
        registry = {
            patterns = {}
        }
    }
    local settings = Test.DeepCopy(style.settings)
    if timeSignature then
        settings.beats_per_bar, settings.beat_unit = timeSignature[1], timeSignature[2]
    end
    require("DrumGroove").Apply(style.grooves, context, settings)
    return context.registry
end

Test.Case("Feel: half time moves the backbeat to the middle of the bar", function()
    local DrumGroove = require("DrumGroove")
    local registry = Registry()
    local phrase = DrumGroove.Get(registry, "verse", "half_time")
    Test.Equal(phrase.name, "verse@half_time")
    Test.Equal(DrumGroove.Get(registry, "verse", "half_time"), phrase, "kept in the registry")
    for _, bar in ipairs(phrase.bars) do
        local backbeats = {}
        for _, note in ipairs(bar.notes) do
            if (note.pitch == K.snare or note.pitch == K.snare_rimshot) and note.velocity >= 60 then
                table.insert(backbeats, note.position)
            end
        end
        Test.Equal(table.concat(backbeats, ","), "8", "one backbeat (ghost notes aside)")
        Test.True(not Positions(bar, K.kick):find("^8") and not Positions(bar, K.kick):find(",8,"),
            "no kick on the backbeat")
        Test.True(Positions(bar, K.closed_hat) ~= "" or Positions(bar, K.open_hat) ~= "", "the pulse goes on")
    end
    Test.Equal(DrumGroove.Get(registry, "verse"), registry.grooves.verse, "no feel: the groove as written")
end)

Test.Case("Feel: double time puts the kick on every beat and the snare in between", function()
    local DrumGroove = require("DrumGroove")
    local bar = DrumGroove.Get(Registry(), "verse", "double_time").bars[1]
    Test.Equal(Positions(bar, K.kick), "0,4,8,12")
    Test.Equal(Positions(bar, K.snare), "2,6,10,14")

    local triplet = DrumGroove.Get(Registry({12, 8}), "verse", "double_time").bars[1]
    Test.Equal(Positions(triplet, K.kick), "0,6,12,18")
    Test.Equal(Positions(triplet, K.snare), "4,10,16,22")
end)

Test.Case("Feel: a section in half time is generated and validated", function()
    local style = Load("HardRock", function(s)
        Quiet(s)
        Section(s, "solo").feel = "half_time"
    end)
    local state, context = Build(style)
    local index = SectionIndex(context, "solo")
    local solo = ItemsOn(state, "EZD MIDI")[index]
    Test.True(NoteAt(solo, K.snare, 6 * PPQ) ~= nil, "snare on beat 3 of bar 2")
    Test.True(NoteAt(solo, K.snare, 5 * PPQ) == nil, "nothing on beat 2")

    local broken = Load("HardRock", function(s)
        Section(s, "solo").feel = "triple_time"
        s.structure[1].patterns.drums = {primary = "intro_toms"}
        s.structure[1].feel = "half_time"
    end)
    local errors = Validator.Validate({
        layout = broken.layout,
        structure = broken.structure,
        patternSets = broken.patternSets,
        grooves = broken.grooves,
        fills = broken.fills,
        settings = broken.settings,
        palette = require("ColorsPalette")
    })
    Test.Contains(errors, "section 'solo': unknown feel 'triple_time' (half_time or double_time)")
    Test.Contains(errors, "section 'intro': feel needs a generated groove (drums.groove)")
end)

--------------------------------------------------
-- Breaks and endings
--------------------------------------------------

local function NotesBetween(item, fromPPQ, toPPQ)
    local notes = {}
    for _, note in ipairs(item.take.notes) do
        if note.startPPQ >= fromPPQ - 1e-6 and note.startPPQ < toPPQ - 1e-6 then
            table.insert(notes, note)
        end
    end
    return notes
end

local function ChordTexts(state)
    local texts = {}
    for _, item in ipairs(Track(state, "Chords").textItems or {}) do
        table.insert(texts, item.info.P_NOTES)
    end
    return texts
end

Test.Case("Breaks: the band plays the hits together and stops in between", function()
    local style = Load("HardRock", function(s)
        Quiet(s)
        Section(s, "verse_1").hits = {{
            bar = 4,
            positions = {0, 6},
            choke = true
        }}
    end)
    local state, context = Build(style)
    local index = SectionIndex(context, "verse_1")
    local bar = 3 * 4 * PPQ

    local drums = NotesBetween(ItemsOn(state, "EZD MIDI")[index], bar, bar + 4 * PPQ)
    local pitches = {}
    for _, note in ipairs(drums) do
        Test.True(note.startPPQ == bar or note.startPPQ == bar + 1.5 * PPQ, "only the hits")
        pitches[note.pitch] = (pitches[note.pitch] or 0) + 1
    end
    Test.Equal(pitches[K.kick], 2)
    Test.Equal((pitches[K.crash_2_muted] or 0) + (pitches[K.crash_1_muted] or 0), 2, "choked crashes")

    local bass = NotesBetween(ItemsOn(state, "Bass MIDI")[index], bar, bar + 4 * PPQ)
    Test.Equal(#bass, 2)
    Test.Equal(bass[1].startPPQ, bar)
    Test.Equal(bass[2].startPPQ, bar + 1.5 * PPQ)
    Test.True(bass[1].endPPQ - bass[1].startPPQ <= PPQ / 4 + 1e-6, "choked: short note")

    local texts = ChordTexts(state)
    Test.True(table.concat(texts, "|"):find("A5 (break)", 1, true) ~= nil, "the chord guide shows the break")
end)

Test.Case("Breaks: the song ends on a ringing hit after a fill", function()
    local style = Load("HardRock", function(s)
        Quiet(s)
        Section(s, "outro").ending = "ring"
    end)
    local state, context = Build(style)
    local index = SectionIndex(context, "outro")
    local outro = context.song[index]
    local lastBar = (outro.bars - 1) * 4 * PPQ

    local drums = ItemsOn(state, "EZD MIDI")[index]
    local last = NotesBetween(drums, lastBar, outro.bars * 4 * PPQ)
    for _, note in ipairs(last) do
        Test.Equal(note.startPPQ, lastBar, "one hit on the first beat")
    end
    local hit = {}
    for _, note in ipairs(last) do
        hit[note.pitch] = note
    end
    Test.True(hit[K.kick] and hit[K.snare] and hit[K.floor_tom], "kick, snare and floor tom")
    local crash = hit[K.crash] or hit[K.crash_1]
    Test.True(crash ~= nil and crash.endPPQ - crash.startPPQ >= 3.9 * PPQ, "the crash rings")

    local before = NotesBetween(drums, lastBar - 2 * PPQ, lastBar)
    local toms = 0
    for _, note in ipairs(before) do
        Test.True(note.pitch ~= K.crash and note.pitch ~= K.ride, "a fill before the hit")
        toms = toms + 1
    end
    Test.True(toms > 0)

    local bass = NotesBetween(ItemsOn(state, "Bass MIDI")[index], lastBar, outro.bars * 4 * PPQ)
    Test.Equal(#bass, 1)
    Test.True(bass[1].endPPQ - bass[1].startPPQ >= 3.9 * PPQ, "the bass holds the last note")

    local texts = ChordTexts(state)
    Test.True(texts[#texts]:find("(end)", 1, true) ~= nil)
end)

Test.Case("Breaks: the validator checks hits and endings", function()
    local style = Load("HardRock", function(s)
        Section(s, "outro").ending = "fade"
        Section(s, "verse_1").hits = {{
            bar = 40,
            positions = {16},
            choke = "yes"
        }}
    end)
    local errors = Validator.Validate({
        layout = style.layout,
        structure = style.structure,
        patternSets = style.patternSets,
        grooves = style.grooves,
        fills = style.fills,
        settings = style.settings,
        palette = require("ColorsPalette")
    })
    Test.Contains(errors, "section 'outro': unknown ending 'fade' (hit, ring or choke)")
    Test.Contains(errors, "section 'verse_1' hit #1: bar must be between 1 and the number of bars of the section")
    Test.Contains(errors, "section 'verse_1' hit #1: position 16 is outside the bar (0 to 15)")
    Test.Contains(errors, "section 'verse_1' hit #1: choke must be true or false")
end)

--------------------------------------------------
-- Grooves to choose from
--------------------------------------------------

local DrumGroove = require("DrumGroove")

Test.Case("Grooves: a section draws one groove of a list with the drum seed", function()
    local names = {"intro_toms", "intro_hats", "intro_ride"}
    Test.Equal(DrumGroove.Choose("verse", 7), "verse", "a single groove is kept")
    Test.Equal(DrumGroove.Choose(names, 7), DrumGroove.Choose(names, 7), "same seed, same groove")

    local drawn = {}
    for seed = 1, 20 do
        drawn[DrumGroove.Choose(names, seed)] = true
    end
    Test.True(drawn.intro_toms and drawn.intro_hats and drawn.intro_ride, "every groove comes out")
end)

Test.Case("Grooves: the Hard Rock intro does not always start on the toms", function()
    local starts = {}
    for seed = 1, 8 do
        local style = Load("HardRock", function(s)
            Quiet(s)
            s.settings.drum_seed = seed
        end)
        local state = Build(style)
        local intro = ItemsOn(state, "EZD MIDI")[1]
        local toms = NoteAt(intro, K.floor_tom, 0) ~= nil
        starts[toms and "toms" or "other"] = true
    end
    Test.True(starts.toms and starts.other, "the toms are one intro among others")
end)

Test.Case("Grooves: the validator checks every groove of a list", function()
    local style = Load("HardRock", function(s)
        s.structure[1].patterns.drums = {groove = {"intro_toms", "intro_harp"}}
        Section(s, "verse_1").patterns.drums = {groove = {}}
    end)
    local errors = Validator.Validate({
        layout = style.layout,
        structure = style.structure,
        patternSets = style.patternSets,
        grooves = style.grooves,
        fills = style.fills,
        settings = style.settings,
        palette = require("ColorsPalette")
    })
    Test.Contains(errors, "section 'intro': unknown drum groove 'intro_harp'")
    Test.Contains(errors, "section 'verse_1': drum groove list is empty")
end)
