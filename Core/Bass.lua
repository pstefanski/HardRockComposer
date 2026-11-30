local Reaper = require("Reaper")
local Timing = require("Timing")
local MidiWriter = require("MidiWriter")
local Harmony = require("Harmony")
local Arrangement = require("Arrangement")
local Energy = require("Energy")
local Breaks = require("Breaks")
local MidiNotes = require("Patterns.MidiNotes")

--------------------------------------------------
-- Generates a bass line from the section chords.
--
-- SongSettings.bass = {
--     mode = "kick" | "eighths" | "boogie" | "octaves" | "drive",
--     velocity = 100,     -- base velocity
--     legato = 0.9,       -- note length, as a share of the gap to the next note
--     lowest_note = 40    -- lowest MIDI note of the register (E2), optional
-- }
--
--   kick     plays the chord root on every kick drum hit
--   eighths  plays the root on every eighth note
--   boogie   shuffle root–5th–6th–5th, one interval per beat
--   octaves  eighth notes alternating the root and its octave
--   drive    root eighth notes, accented with the kick, muted in between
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
            pitch = Harmony.BassPitch(chord.bass, options.lowest) + hit.interval,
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
        lowest = bass.lowest_note or Harmony.BASS_LOW
    }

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
                    local _, beatLength = Timing.Beats(settings)
                    hits = Breaks.BassHits(brk, barLength, beatLength)
                else
                    hits = Hits(Bass.ModeOf(section, options.mode), plan, bar, settings, barLength)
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
