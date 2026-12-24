--!strict
-- The lasso (src/lasso.luau): picking up, placing, and undo.
local Spec = require("@core/spec")
local Lasso = require("@src/lasso")

local INK: SnekSketchBrush = {kind = "pen", color = Color.rgba(0, 0, 0), size = 20}

local function newPage(): SketchPage
    local page = snek.newSketchPage()
    page:beginStroke(INK, 0, 0)
    page:moveStroke(100, 0)
    page:endStroke()
    return page
end

local function dark(page: SketchPage, x: number, y: number): boolean
    local _, _, _, alpha = page:getPixel(x, y)
    return alpha > 200
end

local AROUND = {-50, -50, 150, -50, 150, 50, -50, 50}

Spec.test("a piece moves in one undo step", function()
    local page, lasso = newPage(), Lasso.new()
    Spec.truthy(lasso:pick(page, AROUND))
    Spec.falsy(dark(page, 50, 0))
    Spec.equal(lasso:hit(50, 0, 5, 20), "move")
    Spec.equal(lasso:hit(50, 300, 5, 20), nil)
    lasso:beginDrag("move", 50, 0)
    lasso:dragTo(50, 200)
    lasso:endDrag()
    lasso:drop(page)
    Spec.truthy(dark(page, 50, 200))
    Spec.falsy(lasso:isFloating())
    page:undo()
    Spec.truthy(dark(page, 50, 0))
    Spec.falsy(dark(page, 50, 200))
end)

Spec.test("cancelling puts it back, and clearing deletes it", function()
    local page, lasso = newPage(), Lasso.new()
    lasso:pickAll(page)
    lasso:cancel(page)
    Spec.truthy(dark(page, 50, 0))
    lasso:pickAll(page)
    lasso:clear()
    Spec.falsy(dark(page, 50, 0))
    page:undo()
    Spec.truthy(dark(page, 50, 0))
    Spec.falsy(lasso:pick(page, {500, 500, 600, 500, 600, 600}))
    Spec.falsy(lasso:pick(page, {0, 0, 10, 10}))
end)

Spec.test("turning and scaling keep the middle, and the handles follow", function()
    local page, lasso = newPage(), Lasso.new()
    lasso:pick(page, AROUND)
    local x, y = lasso:turnHandle(20)
    Spec.equal(lasso:hit(x, y, 5, 20), "turn")
    lasso:beginDrag("turn", 50, -30)
    lasso:dragTo(81, 1, true)
    Spec.near(lasso.place.angle, math.pi / 2, 1e-6)
    lasso:endDrag()
    lasso:beginDrag("scale", 50, 50)
    lasso:dragTo(50, 100)
    Spec.near(lasso.place.scale, 2, 0.01)
    lasso:flip()
    local corner = lasso:corners()[1]
    Spec.equal(lasso:hit(corner.x, corner.y, 5, 20), "scale")
    lasso:drop(page)
    Spec.truthy(dark(page, 50, 90))
    Spec.truthy(dark(page, 50, -90))
    Spec.falsy(dark(page, 90, 0))
end)

Spec.test("a copy can be pasted again and again", function()
    local page, lasso = newPage(), Lasso.new()
    lasso:pick(page, AROUND)
    local clip = assert(lasso:copy())
    lasso:drop(page)
    lasso:paste(page, clip, 50, 300)
    lasso:paste(page, clip, 50, 600)
    lasso:drop(page)
    Spec.truthy(dark(page, 50, 0) and dark(page, 50, 300) and dark(page, 50, 600))
    lasso:paste(page, clip)
    lasso:cancel(page)
    Spec.truthy(dark(page, 50, 0) and dark(page, 50, 600))
end)
