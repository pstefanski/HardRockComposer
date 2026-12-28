local Reaper = require("Reaper")

--------------------------------------------------
-- Marks everything HardRock Composer creates in a project, so that an
-- update can find it again and leave the rest alone.
--
--   tracks             P_EXT:HRC_ID = the layout id of the track,
--                      "group:<id>" for a folder
--   items              P_EXT:HRC_ID = "generated" (MIDI and text items)
--   markers, regions   their indexes, saved with the project
--                      (HardRockComposer / markers = "M1,M2,R3,...")
--------------------------------------------------

local Marks = {}

Marks.KEY = "HRC_ID"
Marks.ITEM = "generated"

local SECTION = "HardRockComposer"
local MARKERS_KEY = "markers"

local GROUP_PREFIX = "group:"

function Marks.Track(track, id)

    Reaper.SetTrackExt(track, Marks.KEY, id)

end

function Marks.Group(track, id)

    Reaper.SetTrackExt(track, Marks.KEY, GROUP_PREFIX .. id)

end

-- Layout id of a marked track (nil for a folder or an unmarked track).
function Marks.TrackId(track)

    local mark = Reaper.GetTrackExt(track, Marks.KEY)

    if not mark or mark:sub(1, #GROUP_PREFIX) == GROUP_PREFIX then
        return nil
    end

    return mark

end

function Marks.IsMarkedTrack(track)

    return Reaper.GetTrackExt(track, Marks.KEY) ~= nil

end

function Marks.Item(item)

    Reaper.SetItemExt(item, Marks.KEY, Marks.ITEM)

    return item

end

function Marks.IsMarkedItem(item)

    return Reaper.GetItemExt(item, Marks.KEY) == Marks.ITEM

end

-- Saves the markers and regions of the song: { { index, isRegion } }.
function Marks.SaveMarkers(markers)

    local codes = {}

    for _, marker in ipairs(markers) do
        table.insert(codes, (marker.isRegion and "R" or "M") .. tostring(marker.index))
    end

    Reaper.SetProjectExt(SECTION, MARKERS_KEY, table.concat(codes, ","))

end

-- The markers and regions saved by the last generation, or nil when the
-- project has none (generated before the marks, or not generated).
function Marks.SavedMarkers()

    local saved = Reaper.GetProjectExt(SECTION, MARKERS_KEY)

    if not saved then
        return nil
    end

    local markers = {}

    for kind, index in saved:gmatch("([MR])(%d+)") do
        table.insert(markers, {
            index = tonumber(index),
            isRegion = kind == "R"
        })
    end

    return markers

end

return Marks
