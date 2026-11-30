local Reaper = require("Reaper")
local Timing = require("Timing")
local Energy = require("Energy")

--------------------------------------------------
-- Drives track levels with the energy of each section.
--
--     automation = {
--         volume = { low = -3, high = 0 }   -- dB at energy 0 and energy 1
--     }
--
-- The offset is added to the track volume (`properties.volume`) and written
-- as a volume envelope, one point at the start of every section. A section
-- whose energy ramps gets a slope up to a second point at its end.
--------------------------------------------------

local Automation = {}

-- The end of a ramp sits this far before the next section.
local RAMP_END_QN = 1 / 16

function Automation.VolumeAt(volume, baseDb, energy)

    return baseDb + volume.low + (volume.high - volume.low) * energy

end

function Automation.Apply(context, settings)

    for _, entry in ipairs(context.tracks) do

        local volume = entry.data.automation and entry.data.automation.volume

        if volume and #context.song > 0 then

            local baseDb = entry.data.properties and entry.data.properties.volume or 0
            local envelope = Reaper.GetVolumeEnvelope(entry.track)

            for _, section in ipairs(context.song) do

                local time = Reaper.QNToTime(Timing.BarToQN(section.startBar, settings))
                local from, to = Energy.Range(section)

                if from == to then

                    Reaper.AddEnvelopePointDB(envelope, time, Automation.VolumeAt(volume, baseDb, from))

                else

                    -- Slope to the end of the section, just before the next point.
                    local endQN = Timing.BarToQN(section.endBar + 1, settings) - RAMP_END_QN

                    Reaper.AddEnvelopePointDB(envelope, time, Automation.VolumeAt(volume, baseDb, from), 0)
                    Reaper.AddEnvelopePointDB(envelope, Reaper.QNToTime(endQN), Automation.VolumeAt(volume, baseDb, to))

                end

            end

            Reaper.SortEnvelope(envelope)

        end

    end

end

return Automation
