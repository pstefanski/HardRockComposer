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
    Test.Equal(#points, #context.song + 1, "one more point for the ramp")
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

Test.Case("Energy: editing the start of a ramp in the window keeps its span", function()
    local style = Load("HardRock", function(s)
        Section(s, "verse_1").energy = {
            from = 0.5,
            to = 0.8
        }
    end)
    local options = Session.Defaults(style)
    Test.Equal(options.sections[2].energy, 0.5)
    options.sections[2].energy = 0.6
    local applied = Session.Apply(style, options)
    Test.Equal(applied.structure[2].energy.from, 0.6)
    Test.Near(applied.structure[2].energy.to, 0.9, 1e-9)
end)
