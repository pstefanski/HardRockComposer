local Theme = require("UI.Theme")
local Widgets = require("UI.Widgets")

--------------------------------------------------
-- Plugins tab: which plugin each track will load, from a scan of the
-- installed plugins (PluginScanner).
--------------------------------------------------

local PluginsTab = {}

local STATUS = {
    ok = {"OK", "ok"},
    fallback = {"Fallback", "warning"},
    skipped = {"Skipped", "muted"},
    missing = {"Missing", "error"}
}

function PluginsTab.Draw(window, ImGui, ctx)

    if not Widgets.BeginCard(ImGui, ctx, "plugins") then
        Widgets.EndCard(ImGui, ctx)
        return
    end

    Widgets.Caption(ImGui, ctx, "Plugins")

    if ImGui.Button(ctx, "Scan installed plugins") then
        window:Scan()
    end

    ImGui.SameLine(ctx)
    ImGui.AlignTextToFramePadding(ctx)
    ImGui.TextDisabled(ctx, "Estimate from the installed plugins: the generation report is authoritative.")

    local flags = ImGui.TableFlags_RowBg | ImGui.TableFlags_BordersInnerH

    if window.scan and ImGui.BeginTable(ctx, "plugins", 4, flags) then

        ImGui.TableSetupColumn(ctx, "Plugin", ImGui.TableColumnFlags_WidthStretch)
        ImGui.TableSetupColumn(ctx, "Track", ImGui.TableColumnFlags_WidthFixed, 130)
        ImGui.TableSetupColumn(ctx, "Status", ImGui.TableColumnFlags_WidthFixed, 90)
        ImGui.TableSetupColumn(ctx, "Preset", ImGui.TableColumnFlags_WidthFixed, 100)
        ImGui.TableHeadersRow(ctx)

        for _, entry in ipairs(window.scan) do

            local status = STATUS[entry.status]

            ImGui.TableNextRow(ctx)

            ImGui.TableNextColumn(ctx)
            ImGui.Text(ctx, entry.used or entry.requested)
            ImGui.SetItemTooltip(ctx, entry.installed or ("Not installed: " .. entry.requested))

            ImGui.TableNextColumn(ctx)
            ImGui.Text(ctx, entry.track)

            ImGui.TableNextColumn(ctx)
            ImGui.TextColored(ctx, Theme.colors[status[2]], status[1])

            ImGui.TableNextColumn(ctx)

            if entry.preset == nil then
                ImGui.TextDisabled(ctx, "-")
            elseif entry.presetFile then
                ImGui.Text(ctx, "Presets/")
            else
                ImGui.TextDisabled(ctx, "REAPER only")
            end

        end

        ImGui.EndTable(ctx)

    end

    Widgets.EndCard(ImGui, ctx)

end

return PluginsTab
