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
    only = "update_midi",

    apply = function(style, context)

        Update.Locate(style.layout, context)

    end
}, {
    name = "Tempo",
    only = "update_midi",

    apply = function(style, context)

        Project.ApplyTempo(style.settings)

    end
}, {
    name = "Clear",
    only = "update_midi",

    apply = function(style, context)

        Update.Clear(context)

    end
}, {
    name = "Project",
    only = "generate",

    apply = function(style, context)

        Project.Apply(style.settings, Config)

    end
}, {
    name = "Tracks",
    only = "generate",

    apply = function(style, context)

        Tracks.Apply(style.layout, context)

    end
}, {
    name = "Routing",
    only = "generate",

    apply = function(style, context)

        Routing.Apply(context)

    end
}, {
    name = "Properties",
    only = "generate",

    apply = function(style, context)

        Properties.Apply(context)

    end
}, {
    name = "Plugins",
    only = "generate",

    apply = function(style, context)

        Plugins.Apply(context)

    end
}, {
    name = "Song",

    apply = function(style, context)

        Song.Apply(style.structure, context, style.settings)

    end
}, {
    name = "Markers",

    apply = function(style, context)

        Markers.Apply(context, style.settings)

    end
}, {
    name = "Regions",

    apply = function(style, context)

        Regions.Apply(context, style.settings)

    end
}, {
    name = "Patterns",

    apply = function(style, context)

        Patterns.Apply(style.patternSets, context)
        DrumGroove.Apply(style.grooves, context, style.settings)
        DrumFill.Apply(style.fills, context, style.settings)

    end
}, {
    name = "Arrangement",

    apply = function(style, context)

        Arrangement.Apply(context, style.settings)

    end
}, {
    name = "Bass",

    apply = function(style, context)

        Bass.Apply(context, style.settings)

    end
}, {
    name = "ChordGuide",

    apply = function(style, context)

        ChordGuide.Apply(context, style.settings)

    end
}, {
    name = "Automation",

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

-- style: see StyleLoader.Load
-- mode: "generate" (default) or "update_midi"
function Builder.Build(style, mode)

    mode = mode or "generate"

    if not Builder.MODES[mode] then
        error("Unknown build mode: " .. tostring(mode))
    end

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
            stage.apply(style, context)
        end

    end

    return context

end

return Builder
