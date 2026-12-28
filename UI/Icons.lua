--------------------------------------------------
-- Icons drawn with the ImGui draw list (no icon font is needed). Each icon
-- is designed in a 16 x 16 box, scaled to `size` pixels:
--
--     Icons.Draw(ImGui, drawList, "dice", x, y, 15, color)
--------------------------------------------------

local Icons = {}

local STROKE = 1.5

-- Each outline is drawn as one path, so that ImGui joins its segments:
-- separate lines and arcs leave gaps and spikes where they meet. Corners
-- are rounded with short curves, which also keeps sharp angles (the
-- warning triangle) from ending in long miters.

-- Points of a quadratic curve from a to c, bent towards b.
local function Curve(points, ax, ay, bx, by, cx, cy)
    for step = 1, 6 do
        local t = step / 6
        local u = 1 - t
        points[#points + 1] = u * u * ax + 2 * u * t * bx + t * t * cx
        points[#points + 1] = u * u * ay + 2 * u * t * by + t * t * cy
    end
end

-- The corners of a polyline {x1, y1, x2, y2, ...} rounded by `radius`
-- (at most half of each side). A closed polyline rounds every corner.
local function Rounded(corners, radius, closed)

    local count = #corners // 2
    local points = {}

    local function Corner(index)
        index = (index - 1) % count + 1
        return corners[index * 2 - 1], corners[index * 2]
    end

    local function Toward(x1, y1, x2, y2, distance)
        local length = math.sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2)
        local d = math.min(distance, length / 2) / length
        return x1 + (x2 - x1) * d, y1 + (y2 - y1) * d
    end

    for index = 1, count do

        local x, y = Corner(index)

        if not closed and (index == 1 or index == count) then
            points[#points + 1] = x
            points[#points + 1] = y
        else
            local px, py = Corner(index - 1)
            local nx, ny = Corner(index + 1)
            local ax, ay = Toward(x, y, px, py, radius)
            local cx, cy = Toward(x, y, nx, ny, radius)
            points[#points + 1] = ax
            points[#points + 1] = ay
            Curve(points, ax, ay, x, y, cx, cy)
        end

    end

    return points

end

-- Points of an arc, angles in radians (0 = right, pi / 2 = down).
local function Arc(points, cx, cy, rx, ry, from, to)
    local steps = math.max(4, math.ceil(math.abs(to - from) / (math.pi / 12)))
    for step = 0, steps do
        local angle = from + (to - from) * step / steps
        points[#points + 1] = cx + math.cos(angle) * rx
        points[#points + 1] = cy + math.sin(angle) * ry
    end
    return points
end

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

    -- One stroke through points {x1, y1, x2, y2, ...}.
    function p.Path(points, closed, thickness)
        for index = 1, #points, 2 do
            ImGui.DrawList_PathLineTo(drawList, x + points[index] * s, y + points[index + 1] * s)
        end
        ImGui.DrawList_PathStroke(drawList, color, closed and ImGui.DrawFlags_Closed or ImGui.DrawFlags_None,
            (thickness or STROKE) * s)
    end

    -- A filled convex shape through points {x1, y1, ...}, clockwise.
    function p.Fill(points)
        for index = 1, #points, 2 do
            ImGui.DrawList_PathLineTo(drawList, x + points[index] * s, y + points[index + 1] * s)
        end
        ImGui.DrawList_PathFillConvex(drawList, color)
    end

    function p.Triangle(x1, y1, x2, y2, x3, y3)
        ImGui.DrawList_AddTriangleFilled(drawList, x + x1 * s, y + y1 * s, x + x2 * s, y + y2 * s, x + x3 * s,
            y + y3 * s, color)
    end

    return p

end

local SHAPES = {}

-- Two beamed eighth notes.
function SHAPES.song(p)
    p.Path({5.8, 12, 5.8, 4, 13, 2.3, 13, 10.3})
    p.Fill(Arc({}, 4, 12.2, 2.2, 1.7, 0, math.pi * 2))
    p.Fill(Arc({}, 11.2, 10.5, 2.2, 1.7, 0, math.pi * 2))
end

-- Three sections of a song.
function SHAPES.structure(p)
    p.Rect(1, 4.5, 5.5, 11.5, 1.5, true)
    p.Rect(6.75, 4.5, 11.75, 11.5, 1.5, true)
    p.Rect(13, 4.5, 15, 11.5, 1, true)
end

-- A snare drum with two lugs.
function SHAPES.drums(p)
    p.Path(Arc({}, 8, 5.5, 5.5, 2.2, 0, math.pi * 2), true)
    local body = Arc({2.5, 5.5}, 8, 10.5, 5.5, 2.2, math.pi, 0)
    body[#body + 1] = 13.5
    body[#body + 1] = 5.5
    p.Path(body)
    p.Line(5.5, 7.5, 5.5, 12.4)
    p.Line(10.5, 7.5, 10.5, 12.4)
end

-- A power plug.
function SHAPES.plugins(p)
    p.Line(6, 1.5, 6, 4.5)
    p.Line(10, 1.5, 10, 4.5)
    local body = Rounded({3.5, 7.5, 3.5, 4.5, 12.5, 4.5, 12.5, 7.5}, 1, false)
    Arc(body, 8, 7.5, 4.5, 4.5, 0, math.pi)
    p.Path(body, true)
    p.Line(8, 12, 8, 14.8)
end

function SHAPES.dice(p)
    p.Rect(2.25, 2.25, 13.75, 13.75, 2.5)
    p.Dot(5.5, 5.5, 1.15)
    p.Dot(8, 8, 1.15)
    p.Dot(10.5, 10.5, 1.15)
end

function SHAPES.lock(p)
    p.Rect(3.25, 7.25, 12.75, 14, 1.8)
    local shackle = Arc({5.25, 7.25}, 8, 5, 2.75, 2.75, math.pi, math.pi * 2)
    shackle[#shackle + 1] = 10.75
    shackle[#shackle + 1] = 7.25
    p.Path(shackle)
    p.Dot(8, 10.6, 1.1)
end

function SHAPES.warn(p)
    p.Path(Rounded({8, 2, 14.6, 13.5, 1.4, 13.5}, 1.6, true), true)
    p.Line(8, 6.3, 8, 9.4)
    p.Dot(8, 11.5, 0.95)
end

function SHAPES.grip(p)
    for _, row in ipairs({4, 8, 12}) do
        p.Dot(6, row, 1.1)
        p.Dot(10, row, 1.1)
    end
end

-- The bin floats under its lid. The icon is drawn in an opaque color, so
-- the handle may meet the lid without showing a darker joint.
function SHAPES.trash(p)
    p.Line(2, 4, 14, 4)
    p.Path(Rounded({6, 4, 6, 1.75, 10, 1.75, 10, 4}, 1, false))
    p.Path(Rounded({3.75, 6, 4.5, 14.25, 11.5, 14.25, 12.25, 6}, 1.5, false))
    p.Line(6.75, 8, 6.75, 11.75)
    p.Line(9.25, 8, 9.25, 11.75)
end

function SHAPES.check(p)
    p.Path(Rounded({3, 8.4, 6.4, 11.8, 13, 4.6}, 0.8, false), false, 2)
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

    -- On whole pixels, so that the strokes stay sharp.
    shape(Painter(ImGui, drawList, math.floor(x + 0.5), math.floor(y + 0.5), size, color))

end

return Icons
