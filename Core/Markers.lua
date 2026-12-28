local Reaper = require("Reaper")
local Timing = require("Timing")

local Markers = {}

function Markers.Apply(context, settings)

    if context.countIn then

        table.insert(context.markers, {
            index = Reaper.AddMarker("Count-in", 0),
            isRegion = false
        })

    end

    for _, section in ipairs(context.song) do

        local positionQN = Timing.BarToQN(section.startBar, settings)

        local position = Reaper.QNToTime(positionQN)

        table.insert(context.markers, {
            index = Reaper.AddMarker(section.name, position),
            isRegion = false
        })

    end

end

return Markers
