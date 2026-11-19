local DrumKit = require("DrumKit")

--------------------------------------------------
-- Breaks: the whole band plays a few hits together and stops in between.
--
--     hits = {
--         { bar = 8, positions = {0, 6}, choke = true },   -- sixteenths, default {0}
--         ...
--     }
--
-- The drums play a crash and the kick on each hit (a choked crash with
-- `choke`) and nothing else in the bar; the bass plays the root of the
-- chord on the same hits.
--
-- The last bar of the song can be an ending:
--
--     ending = "hit"     -- one short hit on the first beat
--            | "ring"    -- the hit rings until the end of the bar
--            | "choke"   -- the crash is choked at once
--------------------------------------------------

local Breaks = {}

Breaks.ENDINGS = {
    hit = true,
    ring = true,
    choke = true
}

-- Choked articulation of each cymbal.
local MUTED = {
    crash = "crash_2_muted",
    crash_1 = "crash_1_muted",
    crash_3 = "crash_3_muted",
    crash_4 = "crash_4_muted",
    china = "china_muted",
    splash = "splash_muted",
    ride = "ride_muted"
}

function Breaks.Muted(voice)

    return MUTED[voice] or voice

end

-- Returns the break played in bar `bar` (1-based) of a section, or nil:
--
--     { positions = {...}, choke = bool, ring = bool, ending = bool }
function Breaks.At(section, bar)

    if section.ending and bar == section.bars then

        return {
            positions = {0},
            choke = section.ending == "choke",
            ring = section.ending == "ring",
            ending = true
        }

    end

    for _, hit in ipairs(section.hits or {}) do

        if hit.bar == bar then

            return {
                positions = hit.positions or {0},
                choke = hit.choke == true,
                ring = false,
                ending = false
            }

        end

    end

    return nil

end

-- Drum pattern of a break. `rules` are the fill rules (see DrumFill) and
-- `state.crashes` makes the crashes alternate as in the arrivals.
function Breaks.DrumPattern(brk, rules, barLength, state)

    local notes = {}

    local function Add(voice, position, velocity, length)

        table.insert(notes, {
            pitch = DrumKit.notes[voice],
            position = position,
            length = length or DrumKit.Length(voice),
            velocity = velocity
        })

    end

    -- The last hit of the song is played as loud as possible.
    local velocity = brk.ending and 127 or rules.crash

    for _, position in ipairs(brk.positions) do

        local crashes = rules.crashes
        local voice = crashes[state.crashes % #crashes + 1]

        state.crashes = state.crashes + 1

        if brk.choke then
            voice = Breaks.Muted(voice)
        end

        local length = brk.ring and (barLength - position) or nil

        Add(voice, position, velocity, length)
        Add("kick", position, velocity)

        -- The last hit of the song also takes the snare and the floor tom.
        if brk.ending then
            Add("snare", position, velocity)
            Add(rules.toms[#rules.toms], position, velocity)
        end

    end

    table.sort(notes, function(a, b)

        if a.position ~= b.position then
            return a.position < b.position
        end

        return a.pitch < b.pitch

    end)

    return {
        id = brk.ending and "ending" or "break",
        name = brk.ending and "ending" or "break",
        type = "drums",
        resolution = 16,
        bars = 1,
        notes = notes
    }

end

-- Bass hits of a break: { position, interval = 0, length } in sixteenths.
-- Choked hits are short, ringing ones last until the next hit.
function Breaks.BassHits(brk, barLength, beatLength)

    local hits = {}

    for index, position in ipairs(brk.positions) do

        local nextPosition = brk.positions[index + 1] or barLength
        local length

        if brk.ring then
            length = nextPosition - position
        elseif brk.choke then
            length = 1
        else
            length = math.min(nextPosition - position, beatLength / 2)
        end

        table.insert(hits, {
            position = position,
            interval = 0,
            length = length
        })

    end

    return hits

end

return Breaks
