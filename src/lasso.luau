--!strict
-- The lasso: an outline drawn around part of a page, and the piece it picked up, floating over the page until it's put
-- down. The piece can be moved, turned, scaled, and flipped around its own middle meanwhile. Undo sees one step.
local Lasso = {}
Lasso.__index = Lasso

export type Place = { x: number, y: number, scale: number, flip: boolean, angle: number }
--- What Copy keeps: a piece as it was placed.
export type Clip = { piece: SketchPage, middle_x: number, middle_y: number, width: number, height: number, place: Place }
export type Handle = "move" | "scale" | "turn"

type Data = {
    --- The outline being drawn, in page pixels: {x1, y1, x2, y2, ...}.
    outline: { number }?,
    piece: SketchPage?,
    --- The piece's own middle and size, before it's placed.
    middle_x: number,
    middle_y: number,
    width: number,
    height: number,
    --- Where it is now: how far its middle moved, and how it's scaled, flipped, and turned around it.
    place: Place,
    --- Whether the piece was cut from this page, so putting it down joins that undo step.
    cut: boolean,
    drag: { handle: Handle, x: number, y: number, place: Place }?,
    transform: Transform2D,
}

export type Lasso = typeof(setmetatable({} :: Data, Lasso))

local function newPlace(): Place
    return {x = 0, y = 0, scale = 1, flip = false, angle = 0}
end

function Lasso.new(): Lasso
    local data: Data = {outline = nil, piece = nil, middle_x = 0, middle_y = 0, width = 0, height = 0,
        place = newPlace(), cut = false, drag = nil, transform = Transform2D.new()}
    return setmetatable(data, Lasso)
end

function Lasso.isFloating(self: Lasso): boolean
    return self.piece ~= nil
end

--- A place on the page for a point of the piece given from its middle.
function Lasso.placed(self: Lasso, dx: number, dy: number): (number, number)
    local place = self.place
    dx *= if place.flip then -place.scale else place.scale
    dy *= place.scale
    local c, s = math.cos(place.angle), math.sin(place.angle)
    return self.middle_x + place.x + dx * c - dy * s, self.middle_y + place.y + dx * s + dy * c
end

--- The piece's corners on the page, clockwise from the top left as it was picked up.
function Lasso.corners(self: Lasso): { Vector2 }
    local w, h = self.width / 2, self.height / 2
    local corners = {}
    for i, corner in {{-w, -h}, {w, -h}, {w, h}, {-w, h}} do
        corners[i] = Vector2.new(self:placed(corner[1], corner[2]))
    end
    return corners
end

--- Where the piece's own (0, 0) lands, with the rest of what page:paste takes.
function Lasso.pasteOptions(self: Lasso): (number, number, { [string]: any })
    local place = self.place
    local x, y = self:placed(-self.middle_x, -self.middle_y)
    return x, y, {angle = place.angle, scale_x = if place.flip then -place.scale else place.scale, scale_y = place.scale,
        join = self.cut}
end

--- The transform that draws the piece in page pixels.
function Lasso.getTransform(self: Lasso): Transform2D
    local x, y, options = self:pasteOptions()
    self.transform:setPose(x, y, options.angle)
    self.transform:setScale(Vector2.new(options.scale_x, options.scale_y))
    return self.transform
end

local function float(self: Lasso, piece: SketchPage, cut: boolean): boolean
    local x, y, width, height = piece:getBounds()
    if x == nil or y == nil or width == nil or height == nil then
        return false
    end
    self.piece, self.cut = piece, cut
    self.middle_x, self.middle_y = x + width / 2, y + height / 2
    self.width, self.height = width, height
    self.place = newPlace()
    return true
end

--- Picks up what an outline goes around. False when nothing is there.
function Lasso.pick(self: Lasso, page: SketchPage, outline: { number }): boolean
    self:drop(page)
    if #outline < 6 then
        return false
    end
    return float(self, page:cut(outline), true)
end

--- Picks up the whole page.
function Lasso.pickAll(self: Lasso, page: SketchPage): boolean
    self:drop(page)
    local x, y, width, height = page:getBounds()
    if x == nil or y == nil or width == nil or height == nil then
        return false
    end
    return self:pick(page, {x, y, x + width, y, x + width, y + height, x, y + height})
end

--- Puts the piece down where it is.
function Lasso.drop(self: Lasso, page: SketchPage)
    self.outline = nil
    self.drag = nil
    local piece = self.piece
    if piece then
        local x, y, options = self:pasteOptions()
        page:paste(piece, x, y, options)
        self.piece = nil
    end
end

--- Puts the piece back where it was, or throws away one that was pasted.
function Lasso.cancel(self: Lasso, page: SketchPage)
    if self.piece and self.cut then
        page:undo()
    end
    self:clear()
end

--- Forgets the piece. One that was cut is gone from the page, as an undo step.
function Lasso.clear(self: Lasso)
    self.piece, self.outline, self.drag = nil, nil, nil
end

function Lasso.copy(self: Lasso): Clip?
    local piece = self.piece
    return if piece then {piece = piece, middle_x = self.middle_x, middle_y = self.middle_y, width = self.width,
        height = self.height, place = table.clone(self.place)} else nil
end

--- Floats a copied piece over the page, with its middle at a place, or where it was copied from.
function Lasso.paste(self: Lasso, page: SketchPage, clip: Clip, x: number?, y: number?)
    self:drop(page)
    self.piece, self.cut = clip.piece, false
    self.middle_x, self.middle_y, self.width, self.height = clip.middle_x, clip.middle_y, clip.width, clip.height
    self.place = table.clone(clip.place)
    if x and y then
        self.place.x, self.place.y = x - clip.middle_x, y - clip.middle_y
    end
end

--- Where the handle that turns the piece is, a distance past the middle of its top edge.
function Lasso.turnHandle(self: Lasso, distance: number): (number, number)
    return self:placed(0, -self.height / 2 - distance / self.place.scale)
end

--- What a press at a place on the page takes hold of, with reach the size of a handle there. nil outside the piece.
function Lasso.hit(self: Lasso, x: number, y: number, reach: number, turn_distance: number): Handle?
    if not self.piece then
        return nil
    end
    local turn_x, turn_y = self:turnHandle(turn_distance)
    if (turn_x - x) ^ 2 + (turn_y - y) ^ 2 <= reach ^ 2 then
        return "turn"
    end
    for _, corner in self:corners() do
        if (corner.x - x) ^ 2 + (corner.y - y) ^ 2 <= reach ^ 2 then
            return "scale"
        end
    end
    -- Back to the piece's own directions.
    local place = self.place
    local dx, dy = x - self.middle_x - place.x, y - self.middle_y - place.y
    local c, s = math.cos(place.angle), math.sin(place.angle)
    local own_x, own_y = (dx * c + dy * s) / place.scale, (dy * c - dx * s) / place.scale
    return if math.abs(own_x) <= self.width / 2 and math.abs(own_y) <= self.height / 2 then "move" else nil
end

function Lasso.beginDrag(self: Lasso, handle: Handle, x: number, y: number)
    self.drag = {handle = handle, x = x, y = y, place = table.clone(self.place)}
end

--- Follows the pointer. steps turns by 15 degrees at a time.
function Lasso.dragTo(self: Lasso, x: number, y: number, steps: boolean?)
    local drag = self.drag
    if not drag then
        return
    end
    local from, place = drag.place, self.place
    if drag.handle == "move" then
        place.x, place.y = from.x + x - drag.x, from.y + y - drag.y
        return
    end
    local middle_x, middle_y = self.middle_x + from.x, self.middle_y + from.y
    if drag.handle == "scale" then
        local before = math.max(math.sqrt((drag.x - middle_x) ^ 2 + (drag.y - middle_y) ^ 2), 1e-3)
        local now = math.sqrt((x - middle_x) ^ 2 + (y - middle_y) ^ 2)
        place.scale = math.clamp(from.scale * now / before, 0.02, 50)
        return
    end
    local angle = from.angle + math.atan2(y - middle_y, x - middle_x) - math.atan2(drag.y - middle_y, drag.x - middle_x)
    if steps then
        local step = math.pi / 12
        angle = math.round(angle / step) * step
    end
    place.angle = angle
end

function Lasso.endDrag(self: Lasso)
    self.drag = nil
end

function Lasso.flip(self: Lasso)
    self.place.flip = not self.place.flip
end

return Lasso
