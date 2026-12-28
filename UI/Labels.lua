--------------------------------------------------
-- Labels shown in the window for the values of the session (Session).
-- Each list keeps the order of the choices; Labels.Of finds one label.
--------------------------------------------------

local Labels = {}

Labels.PLAY = {{
    id = "always",
    label = "Always",
    tooltip = "The section is always played."
}, {
    id = "never",
    label = "Never",
    tooltip = "The section is kept in the list but not played."
}, {
    id = "seed",
    label = "Seed",
    tooltip = "The structure seed decides whether the section is played."
}}

Labels.TRANSITIONS = {{
    id = "auto",
    label = "Auto (style)"
}, {
    id = "none",
    label = "None"
}, {
    id = "pickup",
    label = "Pickup"
}, {
    id = "fill",
    label = "Fill"
}, {
    id = "big",
    label = "Big fill"
}, {
    id = "build",
    label = "Build (snare roll)"
}}

Labels.FEELS = {{
    id = "normal",
    label = "Normal"
}, {
    id = "half_time",
    label = "Half time",
    tooltip = "Backbeat on the third beat: the groove feels twice slower."
}, {
    id = "double_time",
    label = "Double time",
    tooltip = "Kick on every beat, snare in between: the groove feels twice faster."
}}

Labels.BASS = {{
    id = "style",
    label = "Style"
}, {
    id = "kick",
    label = "On the kick"
}, {
    id = "eighths",
    label = "Eighths"
}, {
    id = "boogie",
    label = "Boogie"
}, {
    id = "octaves",
    label = "Octaves"
}, {
    id = "drive",
    label = "Drive"
}}

Labels.ENDINGS = {{
    id = "none",
    label = "None"
}, {
    id = "hit",
    label = "Hit",
    tooltip = "One short hit of the whole band."
}, {
    id = "ring",
    label = "Ring",
    tooltip = "The last hit rings until the end of the bar."
}, {
    id = "choke",
    label = "Choke",
    tooltip = "The crash of the last hit is choked at once."
}}

Labels.TARGETS = {{
    id = "replace",
    label = "Current project",
    tooltip = "The tracks of the current project are replaced."
}, {
    id = "new_tab",
    label = "New project tab",
    tooltip = "The project is built in a new tab; the current one is kept."
}}

function Labels.Of(list, id)

    for _, entry in ipairs(list) do
        if entry.id == id then
            return entry.label
        end
    end

    return tostring(id)

end

-- The labels of a list, for ImGui.Combo, and the index (0-based) of `id`.
function Labels.Combo(list, id)

    local labels = {}
    local current = 0

    for index, entry in ipairs(list) do

        table.insert(labels, entry.label)

        if entry.id == id then
            current = index - 1
        end

    end

    return table.concat(labels, "\0") .. "\0", current

end

return Labels
