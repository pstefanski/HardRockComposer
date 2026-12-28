local Tracks = require("Tracks")
local Routing = require("Routing")
local Properties = require("Properties")
local Song = require("Song")
local Markers = require("Markers")
local Regions = require("Regions")
local Plugins = require("Plugins")
local Patterns = require("Patterns")
local Arrangement = require("Arrangement")
local DrumGroove = require("DrumGroove")
local DrumFill = require("DrumFill")
local Bass = require("Bass")
local ChordGuide = require("ChordGuide")
local Automation = require("Automation")
local ColorsPalette = require("ColorsPalette")
local Project = require("Project")
local Validator = require("Validator")
local Config = require("Config")
local Update = require("Update")

local Builder = {}

--------------------------------------------------
-- Build stages
--------------------------------------------------

-- `only` limits a stage to one mode: "generate" (a whole new project) or
-- "update_midi" (see Update). The others run in both modes.
local stages = {{
    name = "Locate",
    label = "Finding the tracks",
    only = "update_midi",

    apply = function(style, context)

        Update.Locate(style.layout, context)

    end
}, {
    name = "Tempo",
    label = "Tempo and time signature",
    only = "update_midi",

    apply = function(style, context)

        Project.ApplyTempo(style.settings)

    end
}, {
    name = "Clear",
    label = "Clearing the previous song",
    only = "update_midi",

    apply = function(style, context)

        Update.Clear(context)

    end
}, {
    name = "Project",
    label = "Project settings",
    only = "generate",

    apply = function(style, context)

        Project.Apply(style.settings, Config)

    end
}, {
    name = "Tracks",
    label = "Tracks",
    only = "generate",

    apply = function(style, context)

        Tracks.Apply(style.layout, context)

    end
}, {
    name = "Routing",
    label = "Routing",
    only = "generate",

    apply = function(style, context)

        Routing.Apply(context)

    end
}, {
    name = "Properties",
    label = "Track properties",
    only = "generate",

    apply = function(style, context)

        Properties.Apply(context)

    end
}, {
    name = "Plugins",
    label = "Plugins and presets",
    only = "generate",

    apply = function(style, context)

        Plugins.Apply(context)

    end
}, {
    name = "Song",
    label = "Song structure",

    apply = function(style, context)

        Song.Apply(style.structure, context, style.settings)

    end
}, {
    name = "Markers",
    label = "Markers",

    apply = function(style, context)

        Markers.Apply(context, style.settings)

    end
}, {
    name = "Regions",
    label = "Regions",

    apply = function(style, context)

        Regions.Apply(context, style.settings)

    end
}, {
    name = "Patterns",
    label = "Drum patterns and fills",

    apply = function(style, context)

        Patterns.Apply(style.patternSets, context)
        DrumGroove.Apply(style.grooves, context, style.settings)
        DrumFill.Apply(style.fills, context, style.settings)

    end
}, {
    name = "Arrangement",
    label = "Drums",

    apply = function(style, context)

        Arrangement.Apply(context, style.settings)

    end
}, {
    name = "Bass",
    label = "Bass line",

    apply = function(style, context)

        Bass.Apply(context, style.settings)

    end
}, {
    name = "ChordGuide",
    label = "Chord guide",

    apply = function(style, context)

        ChordGuide.Apply(context, style.settings)

    end
}, {
    name = "Automation",
    label = "Automation",

    apply = function(style, context)

        Automation.Apply(context, style.settings)

    end
}}

--------------------------------------------------
-- Builder
--------------------------------------------------

Builder.MODES = {
    generate = true,
    update_midi = true
}

-- The stages run in `mode`, as { name, label } (the label is shown in the
-- window while the stage runs). The first one checks the style.
function Builder.Stages(mode)

    mode = mode or "generate"

    local list = {{
        name = "Check",
        label = "Checking the style"
    }}

    for _, stage in ipairs(stages) do

        if stage.only == nil or stage.only == mode then

            table.insert(list, {
                name = stage.name,
                label = stage.label
            })

        end

    end

    return list

end

-- style: see StyleLoader.Load
-- mode: "generate" (default) or "update_midi"
-- onStage: optional, called before each stage with (index, count, label)
function Builder.Build(style, mode, onStage)

    mode = mode or "generate"

    if not Builder.MODES[mode] then
        error("Unknown build mode: " .. tostring(mode))
    end

    local count = #Builder.Stages(mode)
    local index = 0

    local function Announce(label)

        index = index + 1

        if onStage then
            onStage(index, count, label)
        end

    end

    Announce("Checking the style")

    Validator.Assert({

        layout = style.layout,
        structure = style.structure,
        patternSets = style.patternSets,
        grooves = style.grooves,
        fills = style.fills,
        settings = style.settings,
        palette = ColorsPalette

    })

    local context = {

        groups = {},
        tracks = {},
        song = {},
        markers = {},
        report = {},

        registry = {

            groups = {},
            tracks = {},
            plugins = {},
            song = {},
            patterns = {},
            grooves = {}

        }

    }

    for _, stage in ipairs(stages) do

        if stage.only == nil or stage.only == mode then
            Announce(stage.label)
            stage.apply(style, context)
        end

    end

    return context

end

return Builder
