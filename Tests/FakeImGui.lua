--------------------------------------------------
-- Stand-in for ReaImGui used to run the window in the tests.
--
-- Only the functions the window uses exist: calling any other one fails,
-- which catches typos. Every Push must be popped and every Begin ended,
-- as in ReaImGui (see fake:AssertBalanced). Widgets return "unchanged"
-- unless the test scripted an interaction:
--
--     fake:Click("Generate")              -- next Button/InvisibleButton with this id
--     fake:Click("Key/G")                 -- id inside PushID("Key")
--     fake:Click("new_grooves")           -- "  New###new_grooves": the id after ###
--     fake:Set("##tempo", 150)            -- next widget with this id returns true, 150
--     fake:Drag("section/Energy in", -32) -- the knob is held and moved 32 px up
--     fake:Drag("resize_2", 0, 40)        -- held and moved 40 px right
--     fake:DoubleClick("Swing")           -- double-click on the item
--     fake:DragDrop("block_5", "block_2") -- drags an item and drops it on another
--                                         -- (on its left half; "after": right half)
--     fake:Close()                        -- the window is closed on the next frame
--
-- The texts drawn (Text, TextColored, DrawList_AddText, ProgressBar and
-- the labels of the buttons) are kept for fake:HasText.
--------------------------------------------------

local FakeImGui = {}

-- Constants used by the window: any value, as long as they are distinct.
local CONSTANTS = {
    "Cond_FirstUseEver", "WindowFlags_NoCollapse", "TableFlags_None", "TableFlags_SizingStretchSame", "TableFlags_Borders", "TableFlags_RowBg",
    "TableFlags_BordersInnerH", "TableColumnFlags_WidthFixed", "TableColumnFlags_WidthStretch", "ChildFlags_Borders",
    "ChildFlags_AutoResizeY", "ChildFlags_AlwaysUseWindowPadding", "DragDropFlags_None",
    "DragDropFlags_AcceptNoDrawDefaultRect", "DrawFlags_None", "DrawFlags_Closed", "MouseButton_Left", "Col_WindowBg", "Col_ChildBg",
    "Col_PopupBg", "Col_Border", "Col_Text", "Col_TextDisabled", "Col_FrameBg", "Col_FrameBgHovered",
    "Col_FrameBgActive", "Col_Button", "Col_ButtonHovered", "Col_ButtonActive", "Col_Header", "Col_HeaderHovered",
    "Col_HeaderActive", "Col_Tab", "Col_TabHovered", "Col_TabSelected", "Col_TabSelectedOverline", "Col_TitleBg",
    "Col_TitleBgActive", "Col_CheckMark", "Col_SliderGrab", "Col_SliderGrabActive", "Col_PlotHistogram",
    "Col_Separator", "Col_TableHeaderBg", "Col_TableBorderLight", "Col_TableBorderStrong", "Col_TableRowBgAlt",
    "Col_DragDropTarget", "Col_ScrollbarBg", "Col_ScrollbarGrab", "Col_TextLink", "Col_PlotHistogramHovered",
    "StyleVar_ChildBorderSize", "StyleVar_WindowPadding", "StyleVar_WindowRounding",
    "StyleVar_ChildRounding", "StyleVar_FrameRounding", "StyleVar_PopupRounding", "StyleVar_GrabRounding",
    "StyleVar_TabRounding", "StyleVar_ScrollbarRounding", "StyleVar_FramePadding", "StyleVar_ItemSpacing",
    "StyleVar_FrameBorderSize", "MouseCursor_ResizeEW"
}

-- Width of the content region, in pixels.
local AVAILABLE_WIDTH = 860

function FakeImGui.New()

    local fake = {
        texts = {},
        clicks = {},
        values = {},
        drags = {},
        doubleClicks = {},
        ids = {},
        disabled = {},
        stacks = {
            color = 0,
            var = 0,
            font = 0,
            child = 0,
            group = 0,
            source = 0,
            target = 0,
            clip = 0
        },
        lastItem = nil,
        drop = nil,
        payload = nil,
        mouseX = 0,
        time = 0,
        closing = false
    }

    local api = {}

    for index, name in ipairs(CONSTANTS) do
        api[name] = 1 << (index - 1)
    end

    -- As in ReaImGui, "Label###id" is identified by "id" only.
    local function Id(label)
        label = label:match("###(.*)$") or label
        if #fake.ids == 0 then
            return label
        end
        return table.concat(fake.ids, "/") .. "/" .. label
    end

    local function Item(label)
        fake.lastItem = Id(label)
        return fake.lastItem
    end

    local function Disabled()
        for _, disabled in ipairs(fake.disabled) do
            if disabled then
                return true
            end
        end
        return false
    end

    local function Widget(label, current)
        local id = Item(label)
        local value = fake.values[id]
        if value ~= nil then
            fake.values[id] = nil
            return true, value
        end
        return false, current
    end

    local function Clicked(label)
        local id = Item(label)
        if fake.clicks[id] and not Disabled() then
            fake.clicks[id] = nil
            return true
        end
        return false
    end

    local function Text(_, text)
        assert(type(text) == "string", "Text expects a string")
        table.insert(fake.texts, text)
    end

    local function Push(stack)
        fake.stacks[stack] = fake.stacks[stack] + 1
    end

    local function Pop(stack, count)
        count = count or 1
        assert(fake.stacks[stack] >= count, "Pop without Push: " .. stack)
        fake.stacks[stack] = fake.stacks[stack] - count
    end

    local function NoOp() end

    --------------------------------------------------
    -- Window and layout
    --------------------------------------------------

    function api.CreateContext()
        return {}
    end

    api.SetNextWindowSize = NoOp
    api.SetNextWindowSizeConstraints = NoOp

    function api.Begin(_, _, open)
        fake.texts = {}
        fake.closable = open ~= nil
        if fake.closing then
            fake.closing = false
            return true, false
        end
        return true, true
    end

    api.End = NoOp
    api.SameLine = NoOp
    api.Spacing = NoOp
    api.Dummy = NoOp
    api.AlignTextToFramePadding = NoOp
    api.SetNextItemWidth = NoOp
    api.SetCursorScreenPos = NoOp
    api.EndTabBar = NoOp
    api.EndTabItem = NoOp
    api.EndTable = NoOp
    api.TableSetupColumn = NoOp
    api.TableHeadersRow = NoOp
    api.TableNextRow = NoOp
    api.TableNextColumn = NoOp
    api.SetTooltip = NoOp
    api.SetItemTooltip = NoOp
    api.Indent = NoOp
    api.SetNextItemAllowOverlap = NoOp
    api.SetMouseCursor = NoOp
    api.Unindent = NoOp

    function api.BeginTabBar()
        return true
    end

    function api.BeginTabItem()
        return true
    end

    function api.BeginTable(_, id, columns, flags)
        assert(type(id) == "string" and math.type(columns) == "integer", "BeginTable expects an id and columns")
        -- In a panel that fits its content, a table without sizing gives its
        -- columns the width of their content: wrapped text gets one letter
        -- per line in ReaImGui.
        assert(fake.stacks.child == 0 or (flags or 0) ~= api.TableFlags_None,
            "BeginTable in a panel needs a sizing flag: " .. id)
        return true
    end

    function api.BeginChild(_, id)
        assert(type(id) == "string", "BeginChild expects a string id")
        Push("child")
        return true
    end

    function api.EndChild()
        Pop("child")
    end

    function api.BeginGroup()
        Push("group")
    end

    function api.EndGroup()
        Pop("group")
    end

    -- Like ReaImGui, the functions with output values return a trailing
    -- nil: passing their result as the last argument of a call breaks.
    function api.GetContentRegionAvail()
        return AVAILABLE_WIDTH, 600, nil
    end

    function api.GetCursorScreenPos()
        return 0, 0
    end

    function api.GetWindowPos()
        return 0, 0, nil
    end

    function api.GetWindowWidth()
        return AVAILABLE_WIDTH + 36
    end

    function api.GetFrameHeight()
        return 26
    end

    function api.GetItemRectMin()
        return 0, 0, nil
    end

    function api.GetItemRectMax()
        return 40, 26, nil
    end

    function api.GetMousePos()
        return fake.mouseX, 0
    end

    function api.CalcTextSize(_, text)
        return #text * 7, 13, nil
    end

    function api.GetTime()
        return fake.time
    end

    --------------------------------------------------
    -- Style
    --------------------------------------------------

    function api.PushStyleColor(_, index, color)
        assert(math.type(index) == "integer" and math.type(color) == "integer", "PushStyleColor expects integers")
        assert(color >= 0 and color <= 0xFFFFFFFF, "PushStyleColor expects an RGBA color")
        Push("color")
    end

    function api.PopStyleColor(_, count)
        Pop("color", count)
    end

    function api.PushStyleVar(_, index, value)
        assert(math.type(index) == "integer" and type(value) == "number", "PushStyleVar expects a var and a number")
        Push("var")
    end

    function api.PopStyleVar(_, count)
        Pop("var", count)
    end

    function api.PushFont(_, font, size)
        assert(font == nil and type(size) == "number", "PushFont expects nil and a size")
        Push("font")
    end

    function api.PopFont()
        Pop("font")
    end

    function api.BeginDisabled(_, disabled)
        table.insert(fake.disabled, disabled ~= false)
    end

    function api.EndDisabled()
        assert(#fake.disabled > 0, "EndDisabled without BeginDisabled")
        table.remove(fake.disabled)
    end

    function api.PushID(_, id)
        assert(type(id) == "string", "PushID expects a string id")
        table.insert(fake.ids, id)
    end

    function api.PopID()
        assert(#fake.ids > 0, "PopID without PushID")
        table.remove(fake.ids)
    end

    --------------------------------------------------
    -- Widgets
    --------------------------------------------------

    function api.Button(_, label)
        local visible = label:gsub("##.*$", ""):gsub("^%s+", "")
        Text(nil, visible)
        return Clicked(label)
    end

    function api.TextLink(_, label)
        Text(nil, label)
        return Clicked(label)
    end

    function api.InvisibleButton(_, label, width, height)
        assert(width > 0 and height > 0, "InvisibleButton needs a size: " .. label)
        return Clicked(label)
    end

    function api.IsItemHovered()
        return fake.doubleClicks[fake.lastItem] == true
    end

    function api.IsMouseDoubleClicked()
        local id = fake.lastItem
        if fake.doubleClicks[id] then
            fake.doubleClicks[id] = nil
            return true
        end
        return false
    end

    function api.IsItemActive()
        return fake.drags[fake.lastItem] ~= nil
    end

    function api.GetMouseDelta()
        local id = fake.lastItem
        local drag = fake.drags[id] or {0, 0}
        fake.drags[id] = nil
        return drag[1], drag[2], nil
    end

    function api.Combo(_, label, current, items)
        assert(math.type(current) == "integer", "Combo expects an integer index for " .. label)
        assert(type(items) == "string" and items:sub(-1) == "\0", "Combo items must end with \\0")
        return Widget(label, current)
    end

    function api.InputInt(_, label, value)
        assert(math.type(value) == "integer", "InputInt expects an integer for " .. label)
        return Widget(label, value)
    end

    function api.InputDouble(_, label, value)
        assert(type(value) == "number", "InputDouble expects a number for " .. label)
        return Widget(label, value)
    end

    function api.InputText(_, label, value)
        assert(type(value) == "string", "InputText expects a string")
        return Widget(label, value)
    end

    function api.ProgressBar(_, fraction, _, _, overlay)
        assert(type(fraction) == "number" and fraction >= 0 and fraction <= 1, "ProgressBar expects 0..1")
        fake.progress = fraction
        Text(nil, overlay or "")
    end

    api.Text = Text
    api.TextDisabled = Text
    api.TextWrapped = Text

    function api.TextColored(_, color, text)
        assert(math.type(color) == "integer", "TextColored expects an RGBA integer")
        Text(nil, text)
    end

    --------------------------------------------------
    -- Drag and drop
    --------------------------------------------------

    function api.BeginDragDropSource()
        if fake.drop and fake.drop.source == fake.lastItem then
            Push("source")
            return true
        end
        return false
    end

    function api.SetDragDropPayload(_, kind, data)
        assert(fake.stacks.source > 0, "SetDragDropPayload outside a drag source")
        assert(type(kind) == "string" and #kind <= 32 and type(data) == "string", "payload: type and string data")
        fake.payload = {
            kind = kind,
            data = data
        }
        return true
    end

    function api.EndDragDropSource()
        Pop("source")
    end

    function api.BeginDragDropTarget()
        if fake.payload and fake.drop and fake.drop.target == fake.lastItem then
            Push("target")
            return true
        end
        return false
    end

    function api.AcceptDragDropPayload(_, kind)
        assert(fake.stacks.target > 0, "AcceptDragDropPayload outside a drop target")
        local payload = fake.payload
        if payload and payload.kind == kind then
            fake.payload, fake.drop = nil, nil
            fake.mouseX = 0
            return true, payload.data
        end
        return false
    end

    function api.EndDragDropTarget()
        Pop("target")
    end

    --------------------------------------------------
    -- Drawing
    --------------------------------------------------

    function api.GetWindowDrawList()
        return {}
    end

    api.DrawList_AddRect = NoOp
    api.DrawList_AddRectFilled = NoOp
    api.DrawList_AddCircleFilled = NoOp
    api.DrawList_AddLine = NoOp
    api.DrawList_AddTriangleFilled = NoOp
    api.DrawList_PathArcTo = NoOp
    api.DrawList_PathStroke = NoOp
    api.DrawList_PathFillConvex = NoOp
    api.DrawList_PathLineTo = NoOp
    api.DrawList_AddCircle = NoOp

    -- The clip rects of a draw list must be balanced too.
    function api.DrawList_PushClipRect()
        Push("clip")
    end

    function api.DrawList_PopClipRect()
        Pop("clip")
    end

    function api.DrawList_AddText(_, x, y, color, text)
        assert(type(x) == "number" and type(y) == "number" and math.type(color) == "integer",
            "DrawList_AddText expects a position and a color")
        Text(nil, text)
    end

    setmetatable(api, {
        __index = function(_, name)
            error("FakeImGui: ImGui." .. tostring(name) .. " is not available", 2)
        end
    })

    fake.api = api

    --------------------------------------------------
    -- Scripting
    --------------------------------------------------

    function fake:Click(id)
        self.clicks[id] = true
    end

    function fake:Set(id, value)
        self.values[id] = value
    end

    -- The item is held for one frame while the mouse moves by dx, dy.
    function fake:Drag(id, dy, dx)
        self.drags[id] = {dx or 0, dy or 0}
    end

    function fake:DoubleClick(id)
        self.doubleClicks[id] = true
    end

    function fake:DragDrop(source, target, side)
        self.drop = {
            source = source,
            target = target
        }
        self.payload = nil
        self.mouseX = side == "after" and math.huge or -math.huge
    end

    function fake:Close()
        self.closing = true
    end

    function fake:HasText(fragment)
        for _, text in ipairs(self.texts) do
            if text:find(fragment, 1, true) then
                return true
            end
        end
        return false
    end

    -- Every Push popped, every Begin ended: ReaImGui fails otherwise.
    function fake:AssertBalanced()
        for stack, depth in pairs(self.stacks) do
            assert(depth == 0, "unbalanced " .. stack .. " stack: " .. depth)
        end
        assert(#self.ids == 0, "unbalanced PushID")
        assert(#self.disabled == 0, "unbalanced BeginDisabled")
    end

    return fake

end

return FakeImGui
