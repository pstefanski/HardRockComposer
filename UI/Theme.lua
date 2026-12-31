local ColorsPalette = require("ColorsPalette")

--------------------------------------------------
-- The "studio" look of the window: graphite background, rounded panels
-- and one amber accent. Colors are RGBA integers (0xRRGGBBAA), as ReaImGui
-- expects them.
--------------------------------------------------

local Theme = {}

Theme.colors = {
    background = 0x17181BFF,
    header = 0x141518FF,
    line = 0x26282DFF,
    panel = 0x202227FF,
    border = 0x2F3238FF,
    field = 0x2A2D33FF,
    fieldBorder = 0x3A3D44FF,
    fieldHovered = 0x33363DFF,
    fieldActive = 0x3A3D44FF,
    text = 0xECECECFF,
    white = 0xFFFFFFFF,
    muted = 0x9A9EA6FF,
    caption = 0xA3A7AEFF,
    soft = 0xC9CCD2FF,
    dim = 0x5A5D64FF,
    todo = 0x8A8E96FF,
    accent = 0xF0A030FF,
    accentHovered = 0xF5B04AFF,
    accentActive = 0xD98E22FF,
    accentText = 0x17130BFF,
    ghostText = 0xF6B95AFF,
    warm = 0x2A2410FF,
    segment = 0x17181BFF,
    segmentBorder = 0x33363DFF,
    segmentOn = 0x3A3D44FF,
    segmentText = 0xB9BDC4FF,
    beat = 0x33363DFF,
    ok = 0x6BCB77FF,
    okText = 0x8FDD99FF,
    warning = 0xF6B95AFF,
    error = 0xE76F51FF,
    errorBackground = 0x2C1A16FF,
    errorIcon = 0xFF8A70FF,
    errorText = 0xFF9B84FF
}

-- Font sizes (the default font of ReaImGui, scaled).
Theme.sizes = {
    title = 14,
    heading = 22,
    big = 30,
    value = 15,
    small = 11,
    caption = 10
}

-- `color` with another opacity (0..1).
function Theme.Alpha(color, alpha)

    return (color & 0xFFFFFF00) | math.floor(alpha * 255 + 0.5)

end

-- An opaque color between a and b (t = 0 gives a, t = 1 gives b).
function Theme.Mix(a, b, t)

    local mixed = 0xFF

    for _, shift in ipairs({8, 16, 24}) do
        local from, to = (a >> shift) & 0xFF, (b >> shift) & 0xFF
        mixed = mixed | (math.floor(from + (to - from) * t + 0.5) << shift)
    end

    return mixed

end

-- The color of a section, as its REAPER region (Data/ColorsPalette).
function Theme.SectionColor(name)

    local rgb = ColorsPalette[name] or {120, 120, 120}

    return (rgb[1] << 24) | (rgb[2] << 16) | (rgb[3] << 8) | 0xFF

end

-- Dark text on light colors, white text on dark ones.
function Theme.TextOn(color)

    local r, g, b = (color >> 24) & 0xFF, (color >> 16) & 0xFF, (color >> 8) & 0xFF

    return (0.299 * r + 0.587 * g + 0.114 * b) > 140 and 0x10151DFF or Theme.colors.white

end

-- A lighter or darker variant of `color` (amount -1..1).
function Theme.Shade(color, amount)

    local function Channel(shift)

        local value = (color >> shift) & 0xFF

        if amount >= 0 then
            value = value + (255 - value) * amount
        else
            value = value * (1 + amount)
        end

        return math.floor(value + 0.5) << shift

    end

    return Channel(24) | Channel(16) | Channel(8) | (color & 0xFF)

end

local function StyleColors(ImGui)

    local c = Theme.colors

    return {
        {ImGui.Col_WindowBg, c.background},
        {ImGui.Col_ChildBg, c.panel},
        {ImGui.Col_PopupBg, c.panel},
        {ImGui.Col_Border, c.fieldBorder},
        {ImGui.Col_Text, c.text},
        {ImGui.Col_TextDisabled, c.muted},
        {ImGui.Col_TextLink, c.ghostText},
        {ImGui.Col_FrameBg, c.field},
        {ImGui.Col_FrameBgHovered, c.fieldHovered},
        {ImGui.Col_FrameBgActive, c.fieldActive},
        {ImGui.Col_Button, c.field},
        {ImGui.Col_ButtonHovered, c.fieldHovered},
        {ImGui.Col_ButtonActive, c.fieldActive},
        {ImGui.Col_Header, c.field},
        {ImGui.Col_HeaderHovered, c.fieldHovered},
        {ImGui.Col_HeaderActive, c.fieldActive},
        {ImGui.Col_TitleBg, c.background},
        {ImGui.Col_TitleBgActive, c.background},
        {ImGui.Col_CheckMark, c.accent},
        {ImGui.Col_SliderGrab, c.accent},
        {ImGui.Col_SliderGrabActive, c.accentActive},
        {ImGui.Col_PlotHistogram, c.accent},
        {ImGui.Col_PlotHistogramHovered, c.accent},
        {ImGui.Col_Separator, c.border},
        {ImGui.Col_TableHeaderBg, c.field},
        {ImGui.Col_TableBorderLight, c.border},
        {ImGui.Col_TableBorderStrong, c.border},
        {ImGui.Col_TableRowBgAlt, Theme.Alpha(c.field, 0.35)},
        {ImGui.Col_DragDropTarget, c.accent},
        {ImGui.Col_ScrollbarBg, c.background},
        {ImGui.Col_ScrollbarGrab, c.field}
    }

end

local function StyleVars(ImGui)

    return {
        {ImGui.StyleVar_WindowPadding, 18, 14},
        {ImGui.StyleVar_ChildBorderSize, 1},
        {ImGui.StyleVar_WindowRounding, 8},
        {ImGui.StyleVar_ChildRounding, 12},
        {ImGui.StyleVar_FrameRounding, 8},
        {ImGui.StyleVar_FrameBorderSize, 1},
        {ImGui.StyleVar_PopupRounding, 6},
        {ImGui.StyleVar_GrabRounding, 6},
        {ImGui.StyleVar_ScrollbarRounding, 6},
        {ImGui.StyleVar_FramePadding, 12, 6},
        {ImGui.StyleVar_ItemSpacing, 8, 7}
    }

end

-- Applies the theme until Theme.Pop. Call it around Begin/End.
function Theme.Push(ImGui, ctx)

    local colors, vars = StyleColors(ImGui), StyleVars(ImGui)

    for _, entry in ipairs(colors) do
        ImGui.PushStyleColor(ctx, entry[1], entry[2])
    end

    for _, entry in ipairs(vars) do
        ImGui.PushStyleVar(ctx, entry[1], entry[2], entry[3])
    end

    return {
        colors = #colors,
        vars = #vars
    }

end

function Theme.Pop(ImGui, ctx, pushed)

    ImGui.PopStyleVar(ctx, pushed.vars)
    ImGui.PopStyleColor(ctx, pushed.colors)

end

return Theme
