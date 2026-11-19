--------------------------------------------------
-- Energy of a section, flat or rising (or falling) across its bars.
--
--     energy = 0.6                       -- the whole section
--     energy = { from = 0.6, to = 0.9 }  -- a ramp from the first bar to the last
--
-- The energy scales the velocities (Dynamics), drives the automation and
-- chooses the default transitions.
--------------------------------------------------

local Energy = {}

-- Returns the energy at the start and at the end of a section.
function Energy.Range(section)

    local energy = section.energy

    if type(energy) == "table" then
        return energy.from or 1, energy.to or energy.from or 1
    end

    return energy or 1, energy or 1

end

function Energy.Start(section)

    local from = Energy.Range(section)

    return from

end

function Energy.End(section)

    local _, to = Energy.Range(section)

    return to

end

function Energy.IsRamp(section)

    local from, to = Energy.Range(section)

    return from ~= to

end

-- Energy of bar `bar` (1-based): the ramp reaches `to` on the last bar.
function Energy.At(section, bar)

    local from, to = Energy.Range(section)
    local bars = section.bars or 1

    if bars <= 1 or from == to then
        return from
    end

    local progress = math.max(0, math.min(1, (bar - 1) / (bars - 1)))

    return from + (to - from) * progress

end

-- Returns `section.energy` with its start set to `start` and the same
-- span, kept between 0 and 1 (used when the user edits the energy).
function Energy.WithStart(energy, start)

    if type(energy) ~= "table" then
        return start
    end

    local from = energy.from or 1
    local to = energy.to or from

    return {
        from = start,
        to = math.max(0, math.min(1, start + (to - from)))
    }

end

return Energy
