--!strict
-- The page on screen: drawing on it with the pen, moving around it, and the lasso. Pen samples do the drawing, because
-- there are more of them than frames; the UI's pointer events do the wheel and the panning.
local Desk = require("@core/desk")
local Localization = require("@core/localization")
local Pen = require("@core/pen")
local Sketch = require("@core/sketch")
local UI = require("@core/ui")
local Book = require("./book")
local Lasso = require("./lasso")
local Tools = require("./tools")

local Canvas = {}

local ACCENT = Color.rgba(214, 92, 84)
local HANDLE_FILL = Color.rgba(255, 255, 255)
local LASSO_LINE: LinesDrawOptions = {line_color = ACCENT, line_width = 1.5, antialias = true}
local FRAME: LinesDrawOptions = {line_color = ACCENT, line_width = 1.5, antialias = true, closed = true, dash = {6, 5}}
local THIN: ShapeOptions = {line_units = "screen", antialias = true}
--- Sizes on the screen: a handle's reach, and how far the turning one is from the piece.
local HANDLE_REACH, TURN_DISTANCE = 12, 28
--- The shortest step of a lasso, on the screen.
local LASSO_STEP = 2

local desk: Desk.App
local pen = Pen.new()
local area: UI.Rect? = nil
--- What the pen is doing since it touched.
local action: "draw" | "outline" | "drag" | "pan" | nil = nil
local brush: Sketch.Brush, eraser: Sketch.Brush = Tools.brushes()
local pan_x, pan_y = 0, 0
local panning = false

local function view()
    return Book.view
end

local function toPage(x: number, y: number): (number, number)
    return Book.view:toPage(x, y)
end

function Canvas.isBusy(): boolean
    return action ~= nil
end

local function panKey(): boolean
    return snek.isKeyDown(KEY.SPACE) and not snek.isTextInputActive()
end

--- Whether a press at a place draws: on the page, with no menu or dialog open.
local function takesPress(x: number, y: number): boolean
    return area ~= nil and view():contains(x, y) and #desk.root:getPopups() == 0 and not desk.root:isDragging()
end

local function beginLasso(page: SketchPage, x: number, y: number)
    local lasso = Book.lasso
    local page_x, page_y = toPage(x, y)
    local handle = lasso:hit(page_x, page_y, HANDLE_REACH / view().zoom, TURN_DISTANCE / view().zoom)
    if handle then
        lasso:beginDrag(handle, page_x, page_y)
        action = "drag"
        return
    end
    if lasso:isFloating() then
        lasso:drop(page)
        Book.touch()
    end
    lasso.outline = {page_x, page_y}
    action = "outline"
end

local function moveLasso(x: number, y: number)
    local lasso = Book.lasso
    local page_x, page_y = toPage(x, y)
    if action == "drag" then
        lasso:dragTo(page_x, page_y, snek.getModifiers().shift)
        return
    end
    local outline = lasso.outline
    if outline then
        local last_x, last_y = outline[#outline - 1], outline[#outline]
        if (page_x - last_x) ^ 2 + (page_y - last_y) ^ 2 >= (LASSO_STEP / view().zoom) ^ 2 then
            table.insert(outline, page_x)
            table.insert(outline, page_y)
        end
    end
end

local function endLasso(page: SketchPage)
    local lasso = Book.lasso
    if action == "drag" then
        lasso:endDrag()
        return
    end
    local outline = lasso.outline
    lasso.outline = nil
    if outline then
        Book.saveNow()
        lasso:pick(page, outline)
    end
end

local function begin(page: SketchPage, sample: Pen.Sample)
    local tool = Tools.current()
    if tool == "hand" or panKey() then
        action = "pan"
        pan_x, pan_y = sample.x, sample.y
    elseif tool == "lasso" and not sample.eraser then
        beginLasso(page, sample.x, sample.y)
    else
        if Book.lasso:isFloating() then
            Book.settle()
        end
        brush, eraser = Tools.brushes()
        action = "draw"
        Sketch.stroke(page, sample, brush, eraser, toPage)
    end
end

--- Takes the frame's pen samples. Call it every frame before the UI's update, which moves panels around.
function Canvas.update()
    local page = Book.page()
    for _, sample in pen:update() do
        if sample.phase == "begin" then
            if page and takesPress(sample.x, sample.y) and not panning then
                begin(page, sample)
            end
        elseif not page then
            action = nil
        elseif action == "pan" then
            view():pan(sample.x - pan_x, sample.y - pan_y)
            pan_x, pan_y = sample.x, sample.y
        elseif action == "draw" then
            Sketch.stroke(page, sample, brush, eraser, toPage)
            Book.touch()
        elseif action and sample.phase == "move" then
            moveLasso(sample.x, sample.y)
        end
        if sample.phase == "end" then
            if page and (action == "outline" or action == "drag") then
                endLasso(page)
            end
            action = nil
        end
    end
end

local function onPointer(event: UI.PointerEvent): boolean
    local x, y = event.position.x, event.position.y
    if event.kind == "wheel" and event.wheel then
        if event.modifiers.shift then
            view():setAngle(view().angle + event.wheel.y * math.pi / 24, x, y)
        else
            view():setZoom(view().zoom * 1.2 ^ event.wheel.y, x, y)
        end
        return true
    elseif event.kind == "press" and (event.button == "middle" or event.button == "right") and action == nil then
        panning = true
        pan_x, pan_y = x, y
        return true
    elseif event.kind == "drag" and panning then
        view():pan(x - pan_x, y - pan_y)
        pan_x, pan_y = x, y
        return true
    elseif event.kind == "release" and panning then
        panning = false
        return true
    end
    -- The left button is the pen's, which update reads.
    return event.kind == "press"
end

local function cursorAt(at: Vector2): string?
    if panning or action == "pan" or Tools.current() == "hand" or panKey() then
        return "move"
    elseif Tools.current() == "lasso" and area then
        local page_x, page_y = toPage(area.x + at.x, area.y + at.y)
        local handle = Book.lasso:hit(page_x, page_y, HANDLE_REACH / view().zoom, TURN_DISTANCE / view().zoom)
        return if handle == "move" then "move" elseif handle then "pointer" else "crosshair"
    end
    return "crosshair"
end

local function drawLasso()
    local lasso, look = Book.lasso, view()
    local outline = lasso.outline
    if outline and #outline >= 4 then
        local points = {}
        for i = 1, #outline, 2 do
            table.insert(points, Vector2.new(look:toScreen(outline[i], outline[i + 1])))
        end
        snek.drawLines(points, LASSO_LINE)
    end
    if not lasso:isFloating() then
        return
    end
    local corners = {}
    for i, corner in lasso:corners() do
        corners[i] = Vector2.new(look:toScreen(corner.x, corner.y))
    end
    snek.drawLines(corners, FRAME)
    local turn_x, turn_y = look:toScreen(lasso:turnHandle(TURN_DISTANCE / look.zoom))
    snek.drawLines({Vector2.new((corners[1].x + corners[2].x) / 2, (corners[1].y + corners[2].y) / 2),
        Vector2.new(turn_x, turn_y)}, LASSO_LINE)
    snek.drawCircle(turn_x, turn_y, 5, HANDLE_FILL, ACCENT, 1.5, nil, THIN)
    for _, corner in corners do
        snek.drawCircle(corner.x, corner.y, 5, HANDLE_FILL, ACCENT, 1.5, nil, THIN)
    end
end

local function draw(rect: UI.Rect)
    area = rect
    local look = view()
    look:setRect(rect.x, rect.y, rect.width, rect.height)
    snek.setClipRect(rect.x, rect.y, rect.width, rect.height)
    snek.drawRect(rect.x, rect.y, rect.width, rect.height, Tools.PAPER)
    local page = Book.page()
    if page then
        snek.setTransform(look:getTransform())
        page:draw()
        local piece = Book.lasso.piece
        if piece then
            local place = Book.lasso:getTransform()
            place:setParent(look:getTransform())
            snek.setTransform(place)
            piece:draw()
        end
        snek.setTransform()
        drawLasso()
    elseif Book.page_problem then
        Desk.drawText(Localization.get("CANVAS_PAGE_CANT_OPENED", {variables = {problem = tostring(Book.page_problem)}}),
            desk:getTheme().fonts.body, Tools.COLORS[1],
            rect.x + 24, rect.y, rect.width - 48, rect.height, "center")
    end
    snek.setClipRect()
end

--- The canvas for the window. Its first layout decides how much of a new page shows.
function Canvas.new(app: Desk.App): UI.Node
    desk = app
    return UI.custom({fill_x = true, fill_y = true, highlight = false, draw = draw, on_pointer = onPointer,
        cursor_at = cursorAt})
end

return Canvas
