--!strict
-- Notebooks on disk (src/notebook.luau), in the specs' own user folder.
local Spec = require("@core/spec")
local Book = require("@src/book")
local Notebook = require("@src/notebook")

local ROOT = "user://spec_notebooks"

local function fresh(name: string): Notebook.Notebook
    snek.removeTree(ROOT)
    local notebook, problem = Notebook.create(ROOT, name)
    return assert(notebook, problem)
end

local function names(notebook: Notebook.Notebook): string
    local parts = {}
    for _, section in notebook.sections do
        local pages = {}
        for _, page in section.pages do
            table.insert(pages, page.name)
        end
        table.insert(parts, `{section.name}: {table.concat(pages, ", ")}`)
    end
    return table.concat(parts, "; ")
end

local function reopened(notebook: Notebook.Notebook): Notebook.Notebook
    local again, problem = Notebook.open(notebook.folder)
    return assert(again, problem)
end

Spec.test("names become folders Windows takes", function()
    Spec.equal(Notebook.folderName("Faces: day 1/2?"), "Faces day 1 2")
    Spec.equal(Notebook.folderName("..."), "Notebook ")
    Spec.equal(Notebook.folderName("con"), "Notebook con")
    Spec.equal(Notebook.folderName(" Birds. "), "Birds")
end)

Spec.test("a new notebook opens as it was made, and two can share a name", function()
    local notebook = fresh("Birds")
    Spec.equal(names(reopened(notebook)), "Sketches: Page 1")
    local other = assert((Notebook.create(ROOT, "Birds")))
    Spec.truthy(other.folder ~= notebook.folder)
    Spec.equal(#Notebook.list(ROOT), 2)
    Spec.equal((Notebook.open(ROOT .. "/nothing")), nil)
end)

Spec.test("pages and sections are added, moved, and renamed", function()
    local notebook = fresh("Order")
    local first = notebook.sections[1]
    local one = first.pages[1]
    local two = notebook:addPage(first.id)
    notebook:addPage(first.id, one.id)
    Spec.equal(names(notebook), "Sketches: Page 1, Page 3, Page 2")
    notebook:movePage(one.id, first.id, 4)
    Spec.equal(names(notebook), "Sketches: Page 3, Page 2, Page 1")
    local section = notebook:addSection("Ideas")
    notebook:movePage(two.id, section.id, 1)
    notebook:rename(two, "Dog")
    notebook:rename(two, "  ")
    notebook:moveSection(section.id, 1)
    Spec.equal(names(reopened(notebook)), "Ideas: Dog, Page 1; Sketches: Page 3, Page 1")
    Spec.equal(assert(notebook:neighbor(two.id, 2)).name, "Page 3")
    Spec.equal(notebook:neighbor(one.id, 1), nil)
end)

Spec.test("a deleted page goes to the trash and comes back", function()
    local notebook = fresh("Trash")
    local page = notebook.sections[1].pages[1]
    snek.writeFile(notebook:pagePath(page.id), "drawing")
    notebook:rename(page, "Keep me")
    Spec.truthy((notebook:deletePage(page.id)))
    Spec.equal(names(notebook), "Sketches: ")
    Spec.equal(snek.pathInfo(notebook:pagePath(page.id)), nil)
    Spec.equal(snek.readFile(`{notebook.folder}/trash/{page.id}.page`), "drawing")
    local again = reopened(notebook)
    local back = assert(again:restoreLast())
    Spec.equal(back.name, "Keep me")
    Spec.equal(snek.readFile(again:pagePath(page.id)), "drawing")
    Spec.equal((again:restoreLast()), nil)
    -- A section's pages go there too.
    Spec.truthy((again:deleteSection(again.sections[1].id)))
    Spec.equal(#again.trash, 1)
    Spec.equal(names(reopened(again)), "Sketches: Page 1")
end)

Spec.test("pages survive a lost or broken index", function()
    local notebook = fresh("Broken")
    local page = notebook.sections[1].pages[1]
    snek.writeFile(notebook:pagePath(page.id), "drawing")
    snek.writeFile(notebook.folder .. "/notebook.luau", "return {name = ")
    local again = reopened(notebook)
    Spec.equal(names(again), "Found pages: Page 1")
    Spec.equal(again.sections[1].pages[1].id, page.id)
    Spec.equal(snek.readFile(notebook.folder .. "/notebook.broken.luau"), "return {name = ")
    snek.remove(notebook.folder .. "/notebook.luau")
    Spec.equal(names(reopened(notebook)), "Found pages: Page 1")
    -- A newer version's notebook is left alone.
    snek.writeLuau(notebook.folder .. "/notebook.luau", {format = 99, name = "New", sections = {}})
    Spec.equal((Notebook.open(notebook.folder)), nil)
    Spec.equal(snek.readLuau(notebook.folder .. "/notebook.luau").format, 99)
end)

Spec.test("a notebook that a window has open is locked until it lets go", function()
    local notebook = fresh("Locked")
    Spec.equal(Notebook.lock(notebook.folder), nil)
    Spec.equal(Notebook.lock(notebook.folder), Notebook.OPEN_ELSEWHERE)
    -- The lock is no part of the notebook.
    Spec.equal(names(reopened(notebook)), "Sketches: Page 1")
    local other = assert((Notebook.create(ROOT, "Free")))
    Spec.equal(Notebook.lock(other.folder), nil)
    Notebook.unlock(other.folder)
    Notebook.unlock(notebook.folder)
    Spec.equal(Notebook.lock(notebook.folder), nil)
    Notebook.unlock(notebook.folder)
    Spec.equal(#(snek.list(notebook.folder, {folders = false}) or {}), 1)
    -- Asking for a folder that isn't there doesn't make it.
    Spec.truthy(Notebook.lock(ROOT .. "/nothing"))
    Spec.equal(snek.pathInfo(ROOT .. "/nothing"), nil)
end)

Spec.test("the open book holds its notebook's lock, and gives up the one before", function()
    local first = fresh("First")
    local second = assert((Notebook.create(ROOT, "Second")))
    Spec.equal(Book.openNotebook(first.folder), nil)
    Spec.equal(Notebook.lock(first.folder), Notebook.OPEN_ELSEWHERE)
    -- Opening the one that's open already changes nothing.
    local open = Book.notebook
    Spec.equal(Book.openNotebook(string.upper(first.folder) .. "/"), nil)
    Spec.equal(Book.notebook, open)

    -- Another window has the second one, so the first stays open.
    Spec.equal(Notebook.lock(second.folder), nil)
    Spec.equal(Book.openNotebook(second.folder), Notebook.OPEN_ELSEWHERE)
    Spec.equal(Book.notebook, open)
    Notebook.unlock(second.folder)

    Spec.equal(Book.openNotebook(second.folder), nil)
    Spec.equal(Notebook.lock(first.folder), nil)
    Notebook.unlock(first.folder)
    Spec.equal(Notebook.lock(second.folder), Notebook.OPEN_ELSEWHERE)
    Notebook.unlock(second.folder)
end)
