local Reaper = require("Reaper")
local Timing = require("Timing")
local MidiWriter = require("MidiWriter")
local Harmony = require("Harmony")
local Arrangement = require("Arrangement")
local Energy = require("Energy")
local Breaks = require("Breaks")
local MidiNotes = require("Patterns.MidiNotes")
local Random = require("Random")
local DrumGroove = require("DrumGroove")

--------------------------------------------------
-- Generates a bass line from the section chords.
--
-- SongSettings.bass = {
--     mode = "kick" | "eighths" | "boogie" | "octaves" | "drive",
--     velocity = 100,     -- base velocity
--     legato = 0.9,       -- note length, as a share of the gap to the next note
--     lowest_note = 40,   -- lowest MIDI note of the register (E2), optional
--     approach = {        -- passing notes, optional
--         chance = 0.4,   -- chance of one before each chord change
--         kinds = { "chromatic", "fifth", "scale" }   -- default: all three
--     },
--     fills = 0.8         -- chance of a run with the drum fills, optional
-- }
--
--   kick     plays the chord root on every kick drum hit
--   eighths  plays the root on every eighth note
--   boogie   shuffle root–5th–6th–5th, one interval per beat
--   octaves  eighth notes alternating the root and its octave
--   drive    root eighth notes, accented with the kick, muted in between
--
-- Before a chord change, the last note of the bar can lead to the next
-- root (drawn with the drum seed):
--
--   chromatic  a semitone below (or above) the next root
--   fifth      the fifth of the next root (a fourth below it)
--   scale      a whole tone below (or above) the next root
--
-- When the drums hand over to the next section with a fill of 2 beats or
-- more, the bass can play a run on the same beats, in eighth notes: the
-- root, then up to 4 notes climbing (or falling) to the next root,
-- chromatically or along the scale.
--
-- The notes stay in the register: lowest_note to lowest_note + 24.
--
-- A section can choose its own mode:
--
--     bass = { mode = "octaves" }
--
-- In the bars of a break or of the ending (see Breaks), every mode plays
-- the hits of the band and rests in between.
--------------------------------------------------

local Bass = {}

local BASS_TRACK = "bass_midi"

Bass.MODES = {
    kick = true,
    eighths = true,
    boogie = true,
    octaves = true,
    drive = true
}

-- Drive: velocity offsets and length of the accented and muted notes.
local DRIVE_ACCENT = 8
local DRIVE_MUTED = -12
local DRIVE_MUTED_LEGATO = 0.55

-- Mode played by `section`: its own or the one of the style.
function Bass.ModeOf(section, mode)

    return section.bass and section.bass.mode or mode

end

local BOOGIE_INTERVALS = {0, 7, 9, 7}

-- Span of the register above lowest_note.
Bass.RANGE = 24

local APPROACH_KINDS = {"chromatic", "fifth", "scale"}

-- Pitch leading to `target` (a MIDI note of the register).
local function ApproachPitch(kind, target, lowest, generator)

    local below, above

    if kind == "chromatic" then
        below, above = target - 1, target + 1
    elseif kind == "fifth" then
        below, above = target - 5, target + 7
    else
        below, above = target - 2, target + 2
    end

    -- From below most of the time, from above when the register ends.
    if below >= lowest and (kind == "fifth" or generator:Float() < 0.7) then
        return below
    end

    if above <= lowest + Bass.RANGE then
        return above
    end

    return below

end

-- Replaces the last note of the bar (or adds one on the last off-beat)
-- with a passing note towards `targetRoot`.
local function AddApproach(hits, approach, targetRoot, options, generator, barLength, beatLength)

    local kinds = approach.kinds or APPROACH_KINDS
    local kind = kinds[generator:Int(1, #kinds)]
    local pitch = ApproachPitch(kind, Harmony.BassPitch(targetRoot, options.lowest), options.lowest, generator)

    local last = hits[#hits]

    if last and last.position >= barLength - beatLength then

        last.pitch = pitch

    else

        table.insert(hits, {
            position = barLength - beatLength // 2,
            interval = 0,
            pitch = pitch
        })

    end

end

-- Last notes of a run towards the target (offsets from the target).
local RUNS = {
    { -4, -3, -2, -1 },   -- chromatic, climbing
    { 4, 3, 2, 1 },       -- chromatic, falling
    { -9, -7, -5, -2 },   -- scale, climbing
    { 7, 5, 3, 2 }        -- scale, falling
}

-- Start (in sixteenths) of the fill handing over to the next section in
-- `bar`, when it lasts at least two beats.
local function TransitionFillStart(plan, bar, qnPerBar)

    for _, segment in ipairs(plan or {}) do

        if segment.bar == bar and segment.transition and segment.toQN - segment.fromQN >= 2 - 1e-9 and
            segment.toQN >= qnPerBar - 1e-9 then

            return segment.fromQN * 4

        end

    end

    return nil

end

-- Replaces the notes from `start` to the end of the bar with a run in
-- eighth notes towards `targetRoot`.
local function AddRun(hits, start, targetRoot, options, generator, barLength)

    local target = Harmony.BassPitch(targetRoot, options.lowest)
    local run = RUNS[generator:Int(1, #RUNS)]

    -- A climbing run that would leave the register climbs to the octave.
    if target + run[1] < options.lowest then
        target = target + 12
    end

    local kept = {}

    for _, hit in ipairs(hits) do
        if hit.position < start then
            table.insert(kept, hit)
        end
    end

    local positions = {}

    for position = math.ceil(start), barLength - 1, 2 do
        table.insert(positions, position)
    end

    for index, position in ipairs(positions) do

        -- The last notes of the run lead to the target; before them, the root.
        local step = #run - (#positions - index)
        local pitch = step >= 1 and target + run[step] or nil

        table.insert(kept, {
            position = position,
            interval = 0,
            pitch = pitch,
            velocity = index * 2
        })

    end

    for index = #hits, 1, -1 do
        hits[index] = nil
    end

    for index, hit in ipairs(kept) do
        hits[index] = hit
    end

end

-- Root of the chord that follows bar `bar`, or nil.
local function NextRoot(section, nextSection, bar, qnPerBar)

    local chord

    if bar < section.bars then
        chord = Harmony.ChordAt(section, bar * qnPerBar, qnPerBar)
    elseif nextSection then
        chord = Harmony.ChordAt(nextSection, 0, qnPerBar)
    end

    return chord and chord.bass

end

-- Kick positions (sixteenths) played in `bar` according to the drum plan.
local function KickPositions(plan, bar)

    local positions = {}
    local seen = {}

    for _, segment in ipairs(plan or {}) do

        if segment.bar == bar then

            for _, note in ipairs(segment.pattern.notes) do

                local qn = note.position / 4

                if note.pitch == MidiNotes.drums.kick and qn >= segment.fromQN and qn < segment.toQN and
                    not seen[note.position] then

                    seen[note.position] = true

                    table.insert(positions, note.position)

                end

            end

        end

    end

    table.sort(positions)

    if #positions == 0 or positions[1] > 0 then

        table.insert(positions, 1, 0)

    end

    return positions

end

-- Returns the list of { position, interval } of a bar.
local function Hits(mode, plan, bar, settings, barLength)

    local hits = {}

    if mode == "kick" then

        for _, position in ipairs(KickPositions(plan, bar)) do
            table.insert(hits, {
                position = position,
                interval = 0
            })
        end

    elseif mode == "eighths" then

        for position = 0, barLength - 1, 2 do
            table.insert(hits, {
                position = position,
                interval = 0
            })
        end

    elseif mode == "octaves" then

        for position = 0, barLength - 1, 2 do
            table.insert(hits, {
                position = position,
                interval = (position // 2) % 2 == 1 and 12 or 0
            })
        end

    elseif mode == "drive" then

        -- Eighth notes plus the kicks off the eighth grid; the notes played
        -- with the kick are accented, the others muted.
        local kicks = {}

        for _, position in ipairs(KickPositions(plan, bar)) do
            kicks[position] = true
        end

        for position = 0, barLength - 1 do

            if position % 2 == 0 or kicks[position] then

                local accent = kicks[position] == true

                table.insert(hits, {
                    position = position,
                    interval = 0,
                    velocity = accent and DRIVE_ACCENT or DRIVE_MUTED,
                    legato = not accent and DRIVE_MUTED_LEGATO or nil
                })

            end

        end

    else

        local count, beatLength = Timing.Beats(settings)

        for beat = 1, count do

            local start = (beat - 1) * beatLength
            local interval = BOOGIE_INTERVALS[(beat - 1) % #BOOGIE_INTERVALS + 1]

            table.insert(hits, {
                position = start,
                interval = interval
            })
            table.insert(hits, {
                position = start + beatLength * 2 / 3,
                interval = interval
            })

        end

    end

    return hits

end

local function BarNotes(section, bar, hits, options, qnPerBar, barLength)

    local notes = {}

    for index, hit in ipairs(hits) do

        local nextPosition = hits[index + 1] and hits[index + 1].position or barLength
        local chord = Harmony.ChordAt(section, (bar - 1) * qnPerBar + hit.position / 4, qnPerBar)

        local velocity = options.velocity + (hit.velocity or 0)

        if hit.position == 0 then
            velocity = velocity + 10
        end

        velocity = math.max(1, math.min(127, velocity))

        table.insert(notes, {
            pitch = hit.pitch or Harmony.BassPitch(chord.bass, options.lowest) + hit.interval,
            position = hit.position,
            length = hit.length or (nextPosition - hit.position) * (hit.legato or options.legato),
            velocity = velocity
        })

    end

    return notes

end

function Bass.Apply(context, settings)

    local bass = settings.bass

    if not bass then
        return
    end

    local trackEntry = context.registry.tracks[BASS_TRACK]

    if not trackEntry then
        error("Missing MIDI track: " .. BASS_TRACK)
    end

    local options = {
        mode = bass.mode or "kick",
        velocity = bass.velocity or 100,
        legato = bass.legato or 0.9,
        lowest = bass.lowest_note or Harmony.BASS_LOW,
        approach = bass.approach,
        fills = bass.fills or 0
    }

    local _, beatLength = Timing.Beats(settings)

    local qnPerBar = Timing.QNPerBar(settings)
    local barLength = qnPerBar * 4

    for index, section in ipairs(context.song) do

        if section.chords and #section.chords > 0 then

            local plan = Arrangement.DrumPlan(section, context.song[index + 1], context.registry, qnPerBar, {
                previous = context.song[index - 1]
            })

            local feel = {
                humanization = settings.humanization,
                swing = settings.swing
            }

            local startQN = Timing.BarToQN(section.startBar, settings)
            local endQN = Timing.BarToQN(section.endBar + 1, settings)

            local item = MidiWriter.CreateItem(trackEntry.track, startQN, endQN)
            local take = Reaper.GetActiveTake(item)

            for bar = 1, section.bars do

                local hits

                -- In a break the bass plays the hits of the band, and only them.
                local brk = Breaks.At(section, bar)

                if brk then

                    hits = Breaks.BassHits(brk, barLength, beatLength)

                else

                    hits = Hits(Bass.ModeOf(section, options.mode), plan, bar, settings, barLength)

                    local approach = options.approach
                    local target = NextRoot(section, context.song[index + 1], bar, qnPerBar)
                    local fillStart = target and options.fills > 0 and TransitionFillStart(plan, bar, qnPerBar)

                    if fillStart then

                        local generator = Random.New(DrumGroove.Seed(settings.drum_seed,
                            "bass-run:" .. tostring(section.id) .. "#" .. bar))

                        if generator:Float() < options.fills then
                            AddRun(hits, fillStart, target, options, generator, barLength)
                        else
                            fillStart = nil
                        end

                    end

                    if not fillStart and approach and (approach.chance or 0) > 0 then

                        local current = Harmony.ChordAt(section, (bar - 1) * qnPerBar + qnPerBar - 1e-6, qnPerBar)
                        local generator = Random.New(DrumGroove.Seed(settings.drum_seed,
                            "bass:" .. tostring(section.id) .. "#" .. bar))

                        if target and current and target ~= current.bass and generator:Float() < approach.chance then
                            AddApproach(hits, approach, target, options, generator, barLength, beatLength)
                        end

                    end

                end

                local pattern = {
                    bars = 1,
                    notes = BarNotes(section, bar, hits, options, qnPerBar, barLength)
                }

                feel.energy = Energy.At(section, bar)

                MidiWriter.WritePattern(take, pattern, startQN + (bar - 1) * qnPerBar, qnPerBar, feel)

            end

            Reaper.SortMidi(take)

        end

    end

    Reaper.UpdateArrange()

end

return Bass
