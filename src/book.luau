--!strict
-- The open notebook and its pages in memory: turning pages, saving them, and the lasso's piece on the page in view.
-- A page left behind stays open until it's saved, and a few stay a while longer with their undo.
local CanvasView = require("@core/canvas_view")
local Localization = require("@core/localization")
local GameSettings = require("./settings")
local Lasso = require("./lasso")
local Notebook = require("./notebook")

local Book = {}

type OpenPage = {
    id: string,
    path: string,
    page: SketchPage,
    --- Seconds since it last changed or failed to save.
    still: number,
    problem: string?,
    --- When it was last in view, for closing the oldest.
    seen: number,
}

--- Seconds without drawing before a page saves itself, and before a failed save is tried again.
local SAVE_AFTER, RETRY_AFTER = 1, 5
--- Pages kept open with their undo steps, the one in view included.
local KEEP_OPEN = 4
local LIMITS: SnekSketchLimits = {tile_memory = 96 * 2 ^ 20, undo_memory = 96 * 2 ^ 20}

--- Where new notebooks go.
Book.root = ""
Book.notebook = nil :: Notebook.Notebook?
Book.view = CanvasView.new({min_zoom = 0.02, max_zoom = 32})
Book.lasso = Lasso.new()
Book.clip = nil :: Lasso.Clip?
--- Goes up when the notebook's sections or pages change.
Book.version = 0
--- Why the page in view can't be opened, for the canvas to say.
Book.page_problem = nil :: string?
--- Called with a page's ID when its drawing changed.
Book.on_changed = nil :: ((id: string) -> ())?

local current: string? = nil
local open: { [string]: OpenPage } = {}
local clock = 0
local index_retry = 0

function Book.currentId(): string?
    return current
end

local function currentPage(): OpenPage?
    return if current then open[current] else nil
end

--- The page in view, or nil when it can't be opened.
function Book.page(): SketchPage?
    local entry = currentPage()
    return if entry then entry.page else nil
end

--- A page that's open now, for its thumbnail.
function Book.openPage(id: string): SketchPage?
    return if open[id] then open[id].page else nil
end

--- Notes that the page in view changed, so that it saves and its thumbnail follows.
function Book.touch()
    local entry = currentPage()
    if entry then
        entry.still = 0
        if Book.on_changed then
            Book.on_changed(entry.id)
        end
    end
end

local function changed()
    Book.version += 1
end
Book.structureChanged = changed

--- Puts the lasso's piece down, before anything else happens to the page.
function Book.settle()
    local page = Book.page()
    if page then
        if page:isDrawing() then
            page:endStroke()
            Book.touch()
        end
        if Book.lasso:isFloating() then
            Book.lasso:drop(page)
            Book.touch()
        end
    end
    Book.lasso:clear()
end

local function startSave(entry: OpenPage)
    entry.page:save(entry.path)
    entry.still = 0
end

--- Saves the page in view now, before the lasso takes a piece out of it: it isn't saved while a piece floats.
function Book.saveNow()
    local entry = currentPage()
    if entry and entry.page:getSaveState() == "unsaved" then
        startSave(entry)
    end
end

local function rememberView()
    if current then
        local views = table.clone(GameSettings.values.views)
        views[current] = Book.view:getState()
        GameSettings.values.views = views
    end
end

--- Shows everything on the page, or some empty paper at its real size.
function Book.fitPage()
    local page = Book.page()
    local x, y, width, height
    if page then
        x, y, width, height = page:getBounds()
    end
    if x and y and width and height then
        Book.view:fit(x, y, width, height, 40, 1)
    else
        Book.view:setState({x = 0, y = 0, zoom = 1, angle = 0})
    end
end

--- Turns to a page.
function Book.turnTo(id: string)
    local notebook = Book.notebook
    if not notebook or id == current then
        return
    end
    Book.settle()
    rememberView()
    current = id
    Book.page_problem = nil
    clock += 1
    local entry = open[id]
    if entry then
        entry.seen = clock
    else
        local path = notebook:pagePath(id)
        local page, problem = snek.loadSketchPage(path, LIMITS)
        if not page and problem == "not_found" then
            page = snek.newSketchPage(LIMITS)
        end
        if page then
            open[id] = {id = id, path = path, page = page, still = 0, problem = nil, seen = clock}
        else
            Book.page_problem = problem
        end
    end
    GameSettings.values.page = id
    if not Book.view:setState(GameSettings.values.views[id]) then
        Book.fitPage()
    end
    changed()
end

--- Waits until every open page is saved. nil, or why one isn't.
local function finishSaves(only: string?): string?
    local failed: string? = nil
    for id, entry in open do
        if only == nil or only == id then
            local state, problem = entry.page:finishSave()
            if state == "unsaved" or state == "failed" then
                entry.page:save(entry.path)
                state, problem = entry.page:finishSave()
            end
            if state ~= "saved" and entry.page:getBounds() ~= nil then
                failed = problem or Localization.get("SAVE_IT_COULDNT_BE_WRITTEN")
            end
        end
    end
    return failed
end

--- Saves everything now and waits for it. nil when that worked, or why not.
function Book.saveAll(): string?
    Book.settle()
    rememberView()
    local problem = finishSaves()
    local notebook = Book.notebook
    if notebook and notebook.problem and not notebook:save() then
        problem = notebook.problem
    end
    return problem
end

--- Opens a notebook's folder at the page it was left on. nil, or why it can't; the old notebook stays open then.
function Book.openNotebook(folder: string, page: string?): string?
    folder = string.gsub(folder, "/+$", "")
    local before = Book.notebook
    if before and string.lower(before.folder) == string.lower(folder) then
        return nil
    end
    local problem = Book.saveAll()
    if problem then
        return Localization.get("SAVE_OPEN_NOTEBOOK_CANT_SAVED", {variables = {problem = tostring(problem)}})
    end
    local locked = Notebook.lock(folder)
    if locked then
        return locked
    end
    local notebook, open_problem = Notebook.open(folder)
    if not notebook then
        Notebook.unlock(folder)
        return open_problem
    end
    if before then
        Notebook.unlock(before.folder)
    end
    for _, entry in open do
        entry.page:release()
    end
    open, current = {}, nil
    Book.notebook = notebook
    GameSettings.values.notebook = folder
    local first = (notebook:find(page)) or notebook:firstPage()
    if first then
        Book.turnTo(first.id)
    end
    changed()
    return nil
end

--- Makes a notebook and opens it. nil, or why it can't.
function Book.newNotebook(name: string): string?
    local notebook, problem = Notebook.create(Book.root, name)
    if not notebook then
        return problem
    end
    return Book.openNotebook(notebook.folder)
end

--- Deletes a page (into the notebook's trash folder), and turns to one beside it.
function Book.deletePage(id: string): string?
    local notebook = Book.notebook
    if not notebook then
        return nil
    end
    if id == current then
        Book.settle()
    end
    local problem = finishSaves(id)
    if problem then
        return problem
    end
    local beside = notebook:neighbor(id, 1) or notebook:neighbor(id, -1)
    local entry = open[id]
    if entry then
        entry.page:release()
        open[id] = nil
    end
    local ok, delete_problem = notebook:deletePage(id)
    if id == current then
        current = nil
        if not ok then
            Book.turnTo(id)
        elseif beside then
            Book.turnTo(beside.id)
        elseif notebook.sections[1] then
            Book.turnTo(notebook:addPage(notebook.sections[1].id).id)
        end
    end
    changed()
    return if ok then nil else delete_problem
end

--- Deletes a section and its pages, page by page.
function Book.deleteSection(id: string): string?
    local notebook = Book.notebook
    if not notebook then
        return nil
    elseif #notebook.sections == 1 then
        return Localization.get("SAVE_NOTEBOOK_KEEPS_LEAST_ONE")
    end
    local section = notebook:findSection(id)
    if section then
        -- Turn away first, so that deleting doesn't turn through every page of the section.
        if select(2, notebook:find(current)) == section then
            for _, other in notebook.sections do
                if other ~= section then
                    Book.turnTo((other.pages[1] or notebook:addPage(other.id)).id)
                    break
                end
            end
        end
        while section.pages[1] do
            local problem = Book.deletePage(section.pages[1].id)
            if problem then
                return problem
            end
        end
        notebook:deleteSection(id)
        changed()
    end
    return nil
end

--- What the status bar says about saving, and whether it's a problem.
function Book.saveStatus(): (string, boolean)
    local notebook = Book.notebook
    if notebook and notebook.problem then
        return Localization.get("SAVE_NOTEBOOKS_INDEX_CANT_SAVED", {variables = {problem = tostring(notebook.problem)}}),
            true
    end
    if Book.lasso:isFloating() then
        return Localization.get("SAVE_SAVES_ONCE_PIECE_PUT"), false
    end
    local waiting = false
    for _, entry in open do
        if entry.problem then
            return Localization.get("SAVE_CANT_SAVE_TRYING_AGAIN", {variables = {problem = tostring(entry.problem)}}), true
        end
        waiting = waiting or entry.page:getSaveState() ~= "saved" and entry.page:getBounds() ~= nil
    end
    return if waiting then Localization.get("SAVE_SAVING") else Localization.get("SAVE_SAVED"), false
end

--- Saves what's been still for a moment, and closes pages left behind. Call it every frame.
function Book.update(dt: number)
    local count, oldest = 0, nil :: OpenPage?
    for id, entry in open do
        count += 1
        local state, problem = entry.page:getSaveState()
        entry.problem = if state == "failed" then problem or "unknown" elseif state == "saved" then nil else entry.problem
        local busy = id == current and (entry.page:isDrawing() or Book.lasso:isFloating())
        entry.still = if busy then 0 else entry.still + dt
        -- A page left behind saves at once.
        local wait = if state == "failed" then RETRY_AFTER elseif id == current then SAVE_AFTER else 0
        if not busy and entry.still >= wait and (state == "unsaved" or state == "failed") then
            startSave(entry)
        elseif id ~= current and state == "saved" and (not oldest or entry.seen < oldest.seen) then
            oldest = entry
        end
    end
    if oldest and count > KEEP_OPEN then
        oldest.page:release()
        open[oldest.id] = nil
    end
    local notebook = Book.notebook
    if notebook and notebook.problem then
        index_retry += dt
        if index_retry > RETRY_AFTER then
            index_retry = 0
            notebook:save()
        end
    end
end

return Book
