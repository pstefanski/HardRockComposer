local Reaper = require("Reaper")
local Logger = require("Logger")
local Builder = require("Builder")
local Plugins = require("Plugins")
local Session = require("Session")

--------------------------------------------------
-- Generates a project from a style and the user's choices (Session).
-- Shared by the window and the direct generation (no ReaImGui).
--------------------------------------------------

local Generator = {}

-- mode: "generate" (default) builds a whole project; "update_midi"
-- rewrites the tempo, the structure and the MIDI of the current project
-- (see Update).
--
-- Returns true and the build context, or false and an error message.
function Generator.Run(style, options, mode)

    mode = mode or "generate"

    local configured = Session.Apply(style, options)
    local update = mode == "update_midi"

    if options.target == "new_tab" and not update then
        Reaper.NewProjectTab()
    end

    Logger.Info("Style: " .. style.name)

    if update then
        Logger.Info("Update of the MIDI only")
    end

    Reaper.BeginUndo()

    local ok, result = pcall(Builder.Build, configured, mode)

    Reaper.EndUndo("HardRock Composer: " .. (update and "update MIDI, " or "") .. style.name)

    if not ok then
        Logger.Error(tostring(result))
        return false, tostring(result)
    end

    if not update then
        Plugins.LogSummary(result)
    end

    Logger.Info("Done.")

    return true, result

end

return Generator
