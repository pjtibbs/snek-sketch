--!strict
-- Small pictures of pages for the sidebar. A page that's open draws its own; another is opened for a few frames with
-- little memory, drawn small, and closed again. One is made at a time, and only for pages the sidebar shows.
local Book = require("./book")
local Tools = require("./tools")

local Thumbnails = {}

Thumbnails.WIDTH, Thumbnails.HEIGHT = 72, 48

--- Frames a page is drawn for before it counts as loaded: tiles come in over a few.
local FRAMES = 12
local LIMITS: SnekSketchLimits = {tile_memory = 32 * 2 ^ 20, undo_memory = 0}
--- Seconds after a page changed before its picture follows.
local SETTLE = 0.6

type Thumb = { target: RenderTexture, ready: boolean, stale: boolean, changed: number }

local thumbs: { [string]: Thumb } = {}
local wanted: { string } = {}
local job: { id: string, page: SketchPage, own: boolean, left: number }? = nil
local place = Transform2D.new()

--- The page's picture, or nil until there is one. Asking for it puts it in line.
function Thumbnails.get(id: string): RenderTexture?
    local thumb = thumbs[id]
    if not thumb or thumb.stale then
        if not table.find(wanted, id) then
            table.insert(wanted, id)
        end
    end
    return if thumb and thumb.ready then thumb.target else nil
end

function Thumbnails.pageChanged(id: string)
    local thumb = thumbs[id]
    if thumb then
        thumb.stale = true
        thumb.changed = snek.getTime()
    end
end

local function drawSmall(thumb: Thumb, page: SketchPage)
    thumb.target:start({clear = true})
    snek.drawRect(0, 0, Thumbnails.WIDTH, Thumbnails.HEIGHT, Tools.PAPER)
    local x, y, width, height = page:getBounds()
    if x and y and width and height then
        local zoom = math.min((Thumbnails.WIDTH - 6) / width, (Thumbnails.HEIGHT - 6) / height, 0.25)
        place:setPose(Thumbnails.WIDTH / 2 - (x + width / 2) * zoom, Thumbnails.HEIGHT / 2 - (y + height / 2) * zoom, 0)
        place:setScale(Vector2.new(zoom, zoom))
        snek.setTransform(place)
        page:draw()
        snek.setTransform()
    end
    thumb.target:finish()
end

local function startNext()
    local notebook = Book.notebook
    for i, id in wanted do
        local thumb = thumbs[id]
        if notebook and not (thumb and snek.getTime() - thumb.changed < SETTLE) then
            table.remove(wanted, i)
            local page = Book.openPage(id)
            local own = page ~= nil
            if not page then
                page = snek.loadSketchPage(notebook:pagePath(id), LIMITS)
            end
            if not thumb then
                thumb = {target = snek.newRenderTexture({size = Vector2.new(Thumbnails.WIDTH, Thumbnails.HEIGHT),
                    pixel_scale = 2}), ready = false, stale = false, changed = -math.huge}
                thumbs[id] = thumb
            end
            thumb.stale = false
            if page then
                job = {id = id, page = page, own = own, left = FRAMES}
            end
            return
        end
    end
end

--- Draws the next bit of work. Call it in _draw, before the UI. idle is false while the pen is down.
function Thumbnails.draw(idle: boolean)
    if not idle then
        return
    end
    if not job then
        startNext()
    end
    local now = job
    if now then
        -- An open page may have been closed meanwhile.
        if now.own and Book.openPage(now.id) ~= now.page then
            job = nil
            thumbs[now.id].stale = true
            return
        end
        drawSmall(thumbs[now.id], now.page)
        now.left -= 1
        if now.left <= 0 then
            thumbs[now.id].ready = true
            if not now.own then
                now.page:release()
            end
            job = nil
        end
    end
    table.clear(wanted)
end

--- Forgets every picture, for another notebook.
function Thumbnails.reset()
    if job and not job.own then
        job.page:release()
    end
    job = nil
    for _, thumb in thumbs do
        thumb.target:destroy()
    end
    thumbs = {}
    table.clear(wanted)
end

return Thumbnails
