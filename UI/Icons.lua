--------------------------------------------------
-- Icons drawn with the ImGui draw list (no icon font is needed). Each icon
-- is designed in a 16 x 16 box, scaled to `size` pixels:
--
--     Icons.Draw(ImGui, drawList, "dice", x, y, 15, color)
--------------------------------------------------

local Icons = {}

local STROKE = 1.6

local function Painter(ImGui, drawList, x, y, size, color)

    local s = size / 16
    local p = {}

    function p.Line(x1, y1, x2, y2, thickness)
        ImGui.DrawList_AddLine(drawList, x + x1 * s, y + y1 * s, x + x2 * s, y + y2 * s, color,
            (thickness or STROKE) * s)
    end

    function p.Dot(cx, cy, r)
        ImGui.DrawList_AddCircleFilled(drawList, x + cx * s, y + cy * s, r * s, color)
    end

    function p.Circle(cx, cy, r)
        ImGui.DrawList_AddCircle(drawList, x + cx * s, y + cy * s, r * s, color, 0, STROKE * s)
    end

    function p.Rect(x1, y1, x2, y2, rounding, filled)
        if filled then
            ImGui.DrawList_AddRectFilled(drawList, x + x1 * s, y + y1 * s, x + x2 * s, y + y2 * s, color,
                rounding * s)
        else
            ImGui.DrawList_AddRect(drawList, x + x1 * s, y + y1 * s, x + x2 * s, y + y2 * s, color, rounding * s,
                ImGui.DrawFlags_None, STROKE * s)
        end
    end

    -- An open path through points {x1, y1, x2, y2, ...}.
    function p.Path(points, thickness)
        for index = 1, #points, 2 do
            ImGui.DrawList_PathLineTo(drawList, x + points[index] * s, y + points[index + 1] * s)
        end
        ImGui.DrawList_PathStroke(drawList, color, ImGui.DrawFlags_None, (thickness or STROKE) * s)
    end

    function p.Arc(cx, cy, r, from, to)
        ImGui.DrawList_PathArcTo(drawList, x + cx * s, y + cy * s, r * s, from, to)
        ImGui.DrawList_PathStroke(drawList, color, ImGui.DrawFlags_None, STROKE * s)
    end

    -- Half an ellipse (top or bottom), as a path of short lines.
    function p.HalfEllipse(cx, cy, rx, ry, bottom)
        for step = 0, 12 do
            local angle = math.pi * step / 12
            ImGui.DrawList_PathLineTo(drawList, x + (cx - math.cos(angle) * rx) * s,
                y + (cy + (bottom and 1 or -1) * math.sin(angle) * ry) * s)
        end
        ImGui.DrawList_PathStroke(drawList, color, ImGui.DrawFlags_None, STROKE * s)
    end

    function p.Triangle(x1, y1, x2, y2, x3, y3)
        ImGui.DrawList_AddTriangleFilled(drawList, x + x1 * s, y + y1 * s, x + x2 * s, y + y2 * s, x + x3 * s,
            y + y3 * s, color)
    end

    return p

end

local SHAPES = {}

function SHAPES.song(p)
    p.Path({3, 13, 3, 4, 12, 2, 12, 11})
    p.Dot(4.5, 13, 2)
    p.Dot(10.5, 11, 2)
end

function SHAPES.structure(p)
    p.Rect(1.5, 5, 5.5, 11, 1, true)
    p.Rect(6.5, 5, 12.5, 11, 1, true)
    p.Rect(13.5, 5, 15.5, 11, 1, true)
end

function SHAPES.drums(p)
    p.HalfEllipse(8, 6, 6, 2.5, false)
    p.HalfEllipse(8, 6, 6, 2.5, true)
    p.Line(2, 6, 2, 11)
    p.Line(14, 6, 14, 11)
    p.HalfEllipse(8, 11, 6, 2.5, true)
end

function SHAPES.plugins(p)
    p.Line(6, 2, 6, 6)
    p.Line(10, 2, 10, 6)
    p.Path({4, 9, 4, 6, 12, 6, 12, 9})
    p.Arc(8, 9, 4, 0, math.pi)
    p.Line(8, 13, 8, 15)
end

function SHAPES.dice(p)
    p.Rect(2, 2, 14, 14, 3)
    p.Dot(5.5, 5.5, 1.2)
    p.Dot(8, 8, 1.2)
    p.Dot(10.5, 10.5, 1.2)
end

function SHAPES.lock(p)
    p.Rect(3, 7, 13, 14, 2)
    p.Line(5.5, 7, 5.5, 5)
    p.Line(10.5, 7, 10.5, 5)
    p.Arc(8, 5, 2.5, math.pi, math.pi * 2)
end

function SHAPES.warn(p)
    p.Path({8, 2, 14.5, 13.5, 1.5, 13.5, 8, 2})
    p.Line(8, 6.5, 8, 10)
    p.Dot(8, 12, 0.9)
end

function SHAPES.grip(p)
    for _, row in ipairs({4, 8, 12}) do
        p.Dot(6, row, 1.1)
        p.Dot(10, row, 1.1)
    end
end

function SHAPES.trash(p)
    p.Line(2.5, 4, 13.5, 4)
    p.Path({6, 4, 6, 2.5, 10, 2.5, 10, 4})
    p.Path({3.8, 4, 4.8, 14, 11.2, 14, 12.2, 4})
    p.Line(6.7, 6.5, 6.9, 11.5)
    p.Line(9.3, 6.5, 9.1, 11.5)
end

function SHAPES.check(p)
    p.Path({3, 8.5, 6.5, 12, 13, 4.5}, 2)
end

function SHAPES.circle(p)
    p.Circle(8, 8, 5.5)
end

function SHAPES.dot(p)
    p.Dot(8, 8, 5.5)
end

-- The lightning bolt of the logo: the outline of the mockup
-- (A 9.1,2.7  B 4.8,9.1  C 8,9.1  D 6.9,13.3  E 11.2,6.9  F 8,6.9),
-- cut into four triangles.
function SHAPES.bolt(p)
    local ax, ay, bx, by, cx, cy = 9.07, 2.67, 4.8, 9.07, 8, 9.07
    local dx, dy, ex, ey, fx, fy = 6.93, 13.33, 11.2, 6.93, 8, 6.93
    p.Triangle(fx, fy, ax, ay, bx, by)
    p.Triangle(fx, fy, bx, by, cx, cy)
    p.Triangle(cx, cy, dx, dy, ex, ey)
    p.Triangle(cx, cy, ex, ey, fx, fy)
end

Icons.NAMES = SHAPES

function Icons.Draw(ImGui, drawList, name, x, y, size, color)

    local shape = SHAPES[name]

    assert(shape, "unknown icon " .. tostring(name))

    shape(Painter(ImGui, drawList, x, y, size, color))

end

return Icons
