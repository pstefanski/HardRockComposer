local Reaper = require("Reaper")
local Logger = require("Logger")
local Builder = require("Builder")
local Plugins = require("Plugins")
local Session = require("Session")

--------------------------------------------------
-- Generates a project from a style and the user's choices (Session).
-- Shared by the window and the direct generation (no ReaImGui).
--
-- The window runs a generation one stage at a time, so that it can show
-- the progress between two frames:
--
--     local job = Generator.Start(style, options, mode)
--     while job:Step() do
--         -- job.index, job.count, job.label: the stage about to run;
--         -- job.stages: every stage, as { name, label }
--     end
--     -- job.ok, job.result: as returned by Generator.Run
--------------------------------------------------

local Generator = {}

local Job = {}

Job.__index = Job

-- Runs until the next stage is announced. Returns true while stages remain.
function Job:Step()

    if self.done then
        return false
    end

    local resumed, a, b, c = coroutine.resume(self.coroutine)

    if not resumed then

        -- Only an error outside the build (which is caught below) ends here.
        self.done, self.ok, self.result = true, false, tostring(a)

    elseif coroutine.status(self.coroutine) == "dead" then

        self.done, self.ok, self.result = true, a, b

    else

        self.index, self.count, self.label = a, b, c

    end

    return not self.done

end

local function Run(style, options, mode, onStage)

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

    local ok, result = pcall(Builder.Build, configured, mode, onStage)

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

-- mode: "generate" (default) builds a whole project; "update_midi"
-- rewrites the tempo, the structure and the MIDI of the current project
-- (see Update).
--
-- Nothing runs before the first Step(). The undo block stays open from the
-- first stage to the last.
function Generator.Start(style, options, mode)

    mode = mode or "generate"

    local stages = Builder.Stages(mode)

    local job = setmetatable({
        mode = mode,
        index = 0,
        count = #stages,
        stages = stages,
        label = stages[1].label,
        done = false
    }, Job)

    job.coroutine = coroutine.create(function()

        return Run(style, options, mode, function(index, count, label)
            coroutine.yield(index, count, label)
        end)

    end)

    return job

end

-- Runs a whole generation at once.
-- Returns true and the build context, or false and an error message.
function Generator.Run(style, options, mode)

    local job = Generator.Start(style, options, mode)

    while job:Step() do
    end

    return job.ok, job.result

end

return Generator
