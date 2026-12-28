local Reaper = require("Reaper")
local Marks = require("Marks")
local Timing = require("Timing")
local Harmony = require("Harmony")
local Breaks = require("Breaks")

--------------------------------------------------
-- Writes the chord changes of every section on the "Chords" track, as
-- empty items whose text shows the chord symbol. The bars of a break show
-- "(break)" after the chord, the last hit of the song "(end)".
--------------------------------------------------

local ChordGuide = {}

local CHORD_TRACK = "chords"

local function Label(section, bar, symbol)

    local brk = Breaks.At(section, bar)

    if not brk then
        return symbol
    end

    return symbol .. (brk.ending and " (end)" or " (break)")

end

-- Splits a chord change where the bars switch between playing and break.
local function Pieces(section, change, qnPerBar)

    local pieces = {}
    local qn = change.fromQN

    local function BarAt(position)
        return math.floor(position / qnPerBar + 1e-9) + 1
    end

    while qn < change.toQN - 1e-9 do

        local text = Label(section, BarAt(qn), change.chord.symbol)
        local stop = qn

        repeat
            stop = math.min(change.toQN, BarAt(stop) * qnPerBar)
        until stop >= change.toQN - 1e-9 or Label(section, BarAt(stop), change.chord.symbol) ~= text

        table.insert(pieces, {
            fromQN = qn,
            toQN = stop,
            text = text
        })

        qn = stop

    end

    return pieces

end

function ChordGuide.Apply(context, settings)

    local trackEntry = context.registry.tracks[CHORD_TRACK]

    if not trackEntry then
        return
    end

    local qnPerBar = Timing.QNPerBar(settings)

    for _, section in ipairs(context.song) do

        local sectionQN = Timing.BarToQN(section.startBar, settings)

        for _, change in ipairs(Harmony.Changes(section, qnPerBar)) do

            for _, piece in ipairs(Pieces(section, change, qnPerBar)) do

                local startTime = Reaper.QNToTime(sectionQN + piece.fromQN)
                local endTime = Reaper.QNToTime(sectionQN + piece.toQN)

                Marks.Item(Reaper.CreateTextItem(trackEntry.track, startTime, endTime, piece.text))

            end

        end

    end

end

return ChordGuide
