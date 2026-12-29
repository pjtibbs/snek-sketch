--!strict
-- A notebook: a folder with a readable index (notebook.luau) of its sections and pages, and a file for each page in
-- pages/. Every change writes the index at once. Nothing here deletes a drawing: a deleted page's file moves to trash/,
-- and page files the index doesn't know come back in a section of their own.
local Localization = require("@core/localization")
local Notebook = {}
Notebook.__index = Notebook

export type Page = { id: string, name: string }
export type Section = { id: string, name: string, pages: { Page } }
--- A page in trash/, and where it was.
export type Trashed = { id: string, name: string, section: string, deleted: number }

type Data = {
    --- The notebook's folder, without a slash at its end.
    folder: string,
    name: string,
    sections: { Section },
    trash: { Trashed },
    --- Why the index couldn't be written, until it could.
    problem: string?,
}

export type Notebook = typeof(setmetatable({} :: Data, Notebook))

Notebook.INDEX = "notebook.luau"
--- Why a notebook can't be opened while another window of the app has it.
Notebook.OPEN_ELSEWHERE = Localization.get("NOTEBOOK_ALREADY_OPEN_ANOTHER_SNEK")
-- There while a window has the notebook open. OneDrive skips names like this, and would otherwise wait for the file.
local LOCK = "~$open.tmp"
local FORMAT = 1
local ID_LETTERS = "abcdefghijkmnpqrstuvwxyz23456789"
local FOUND = Localization.get("NOTEBOOK_FOUND_PAGES")

--- What a page is called until the user names it. nextName gives a pattern for the number, to find the ones taken.
local function pageName(number: number | string): string
    return Localization.get("NOTEBOOK_PAGE", {variables = {number = number}})
end

local function newId(): string
    local letters = {}
    for i = 1, 8 do
        local at = math.random(#ID_LETTERS)
        letters[i] = string.sub(ID_LETTERS, at, at)
    end
    return table.concat(letters)
end

local function isId(value: any): boolean
    return type(value) == "string" and string.match(value, "^[%w_%-]+$") ~= nil
end

local function isIndex(data: any): boolean
    if type(data) ~= "table" or type(data.name) ~= "string" or type(data.sections) ~= "table" then
        return false
    end
    for _, section in data.sections do
        if type(section) ~= "table" or not isId(section.id) or type(section.name) ~= "string"
            or type(section.pages) ~= "table" then
            return false
        end
        for _, page in section.pages do
            if type(page) ~= "table" or not isId(page.id) or type(page.name) ~= "string" then
                return false
            end
        end
    end
    return true
end

--- A folder name for a notebook's name: without the characters Windows refuses.
function Notebook.folderName(name: string): string
    local clean = string.gsub(name, '[%c<>:"/\\|?*]', " ")
    clean = string.gsub(clean, "%s+", " ")
    clean = string.gsub(string.gsub(clean, "^%s+", ""), "[%s%.]+$", "")
    clean = string.sub(clean, 1, 60)
    -- Names Windows keeps for devices.
    local upper = string.upper(clean)
    if clean == "" or string.match(upper, "^CO[NM]%d?$") or string.match(upper, "^LPT%d$") or upper == "PRN"
        or upper == "AUX" or upper == "NUL" then
        return "Notebook " .. clean
    end
    return clean
end

function Notebook.pagePath(self: Notebook, id: string): string
    return `{self.folder}/pages/{id}.page`
end

--- Writes the index. False, with self.problem saying why, when it couldn't be; the next change or retry writes it all.
function Notebook.save(self: Notebook): boolean
    local ok, problem = snek.writeLuau(`{self.folder}/{Notebook.INDEX}`,
        {format = FORMAT, name = self.name, sections = self.sections, trash = self.trash})
    self.problem = if ok then nil else tostring(problem)
    return ok
end

--- Makes a notebook in a new folder of a parent folder, with one section and one page. nil and why when it can't.
function Notebook.create(parent: string, name: string): (Notebook?, string?)
    local base = Notebook.folderName(name)
    local folder = `{parent}/{base}`
    local number = 2
    while snek.pathInfo(folder) do
        folder = `{parent}/{base} {number}`
        number += 1
    end
    local made, problem = snek.makeFolder(folder .. "/pages")
    if not made then
        return nil, tostring(problem)
    end
    local data: Data = {folder = folder, name = name, sections = {}, trash = {}, problem = nil}
    local self = setmetatable(data, Notebook)
    self.sections = {{id = newId(), name = Localization.get("NOTEBOOK_SKETCHES"),
        pages = {{id = newId(), name = pageName(1)}}}}
    if not self:save() then
        return nil, self.problem
    end
    return self, nil
end

local function adoptUnknownPages(self: Notebook): boolean
    local known: { [string]: boolean } = {}
    for _, section in self.sections do
        for _, page in section.pages do
            known[page.id] = true
        end
    end
    local found: { Page } = {}
    for _, path in snek.list(self.folder .. "/pages", {folders = false}) or {} do
        local id = string.match(path, "([%w_%-]+)%.page$")
        if id and not known[id] then
            table.insert(found, {id = id, name = pageName(#found + 1)})
        end
    end
    if #found > 0 then
        table.insert(self.sections, {id = newId(), name = FOUND, pages = found})
    end
    return #found > 0
end

--- Keeps other windows of the app from opening a notebook, since each would save its own pages over the other's. Lasts
--- until unlock, or until the app ends in any way. nil, or why the notebook can't be opened.
function Notebook.lock(folder: string): string?
    -- Locking would make a folder that isn't there.
    if not snek.pathInfo(folder) then
        return Localization.get("NOTEBOOK_THERE_NO_NOTEBOOK_FOLDER")
    end
    local _, problem = snek.lockFile(`{folder}/{LOCK}`)
    -- Any other problem is no reason to keep the drawings from being seen.
    return if problem == "in_use" then Notebook.OPEN_ELSEWHERE else nil
end

function Notebook.unlock(folder: string)
    snek.unlockFile(`{folder}/{LOCK}`)
end

--- Opens a notebook's folder. An index that can't be understood is kept as notebook.broken.luau, and the pages are
--- listed again from their files. nil and why when the folder has no notebook, or can't be read.
function Notebook.open(folder: string): (Notebook?, string?)
    local index = `{folder}/{Notebook.INDEX}`
    local data, problem, details = snek.readLuau(index)
    local broken = false
    if data == nil then
        -- No index is no problem to readLuau, nor here when there are pages to list.
        if problem == "invalid_data" then
            broken = true
        elseif problem then
            return nil, details or tostring(problem)
        elseif not snek.pathInfo(folder .. "/pages") then
            return nil, Localization.get("NOTEBOOK_THERE_NO_NOTEBOOK_FOLDER")
        end
    elseif type(data) == "table" and type(data.format) == "number" and data.format > FORMAT then
        return nil, Localization.get("NOTEBOOK_MADE_BY_NEWER_SNEK")
    elseif not isIndex(data) then
        data = nil
        broken = true
    end
    if broken then
        local moved, move_problem = snek.move(index, `{folder}/notebook.broken.luau`, {replace = true})
        if not moved then
            return nil, tostring(move_problem)
        end
    end
    local from = data or {name = string.match(folder, "([^/]+)$") or Localization.get("NOTEBOOK_NOTEBOOK"), sections = {},
        trash = {}}
    local fields: Data = {folder = folder, name = from.name, sections = from.sections,
        trash = if type(from.trash) == "table" then from.trash else {}, problem = nil}
    local self = setmetatable(fields, Notebook)
    local changed = adoptUnknownPages(self)
    if #self.sections == 0 then
        self.sections = {{id = newId(), name = Localization.get("NOTEBOOK_SKETCHES"),
            pages = {{id = newId(), name = pageName(1)}}}}
        changed = true
    end
    if changed or data == nil then
        self:save()
    end
    return self, nil
end

--- The notebooks in a folder, by name.
function Notebook.list(parent: string): { { name: string, folder: string } }
    local result = {}
    for _, folder in snek.list(parent, {files = false}) or {} do
        if snek.pathInfo(`{folder}/{Notebook.INDEX}`) then
            table.insert(result, {name = string.match(folder, "([^/]+)$") or folder, folder = folder})
        end
    end
    table.sort(result, function(a, b)
        return string.lower(a.name) < string.lower(b.name)
    end)
    return result
end

--- A page by ID, with its section and the places of both.
function Notebook.find(self: Notebook, id: string?): (Page?, Section?, number, number)
    for s, section in self.sections do
        for p, page in section.pages do
            if page.id == id then
                return page, section, p, s
            end
        end
    end
    return nil, nil, 0, 0
end

function Notebook.findSection(self: Notebook, id: string): (Section?, number)
    for i, section in self.sections do
        if section.id == id then
            return section, i
        end
    end
    return nil, 0
end

function Notebook.firstPage(self: Notebook): Page?
    for _, section in self.sections do
        if section.pages[1] then
            return section.pages[1]
        end
    end
    return nil
end

--- The page a number of pages after another, across sections, or nil past the ends.
function Notebook.neighbor(self: Notebook, id: string, step: number): Page?
    local all: { Page } = {}
    local at: number? = nil
    for _, section in self.sections do
        for _, page in section.pages do
            table.insert(all, page)
            if page.id == id then
                at = #all
            end
        end
    end
    return if at then all[at + step] else nil
end

local function nextName(section: Section): string
    local most, taken = 0, `^{pageName("(%d+)")}$`
    for _, page in section.pages do
        most = math.max(most, tonumber(string.match(page.name, taken) or "") or 0)
    end
    return pageName(most + 1)
end

--- Adds an empty page after another, or at the end of a section.
function Notebook.addPage(self: Notebook, section_id: string, after: string?): Page
    local section = assert((self:findSection(section_id)), "no such section")
    local page = {id = newId(), name = nextName(section)}
    local at = #section.pages + 1
    for i, other in section.pages do
        if other.id == after then
            at = i + 1
        end
    end
    table.insert(section.pages, at, page)
    self:save()
    return page
end

--- Adds a section with one empty page.
function Notebook.addSection(self: Notebook, name: string): Section
    local section: Section = {id = newId(), name = name, pages = {{id = newId(), name = pageName(1)}}}
    table.insert(self.sections, section)
    self:save()
    return section
end

--- Moves a page into a section, before the page at a place (one past the last for the end).
function Notebook.movePage(self: Notebook, id: string, section_id: string, before: number)
    local page, from, at = self:find(id)
    local to = self:findSection(section_id)
    if not page or not from or not to then
        return
    end
    if from == to and at < before then
        before -= 1
    end
    table.remove(from.pages, at)
    table.insert(to.pages, math.clamp(before, 1, #to.pages + 1), page)
    self:save()
end

function Notebook.moveSection(self: Notebook, id: string, before: number)
    local section, at = self:findSection(id)
    if section then
        if at < before then
            before -= 1
        end
        table.remove(self.sections, at)
        table.insert(self.sections, math.clamp(before, 1, #self.sections + 1), section)
        self:save()
    end
end

function Notebook.rename(self: Notebook, thing: Page | Section, name: string)
    if string.match(name, "%S") then
        (thing :: any).name = name
        self:save()
    end
end

--- Takes a page out of the notebook and moves its file to trash/. The caller has saved and released the page. False and
--- why when the file couldn't be moved; the page stays then.
function Notebook.deletePage(self: Notebook, id: string): (boolean, string?)
    local page, section, at = self:find(id)
    if not page or not section then
        return false, Localization.get("NOTEBOOK_NO_SUCH_PAGE")
    end
    local path = self:pagePath(id)
    if snek.pathInfo(path) then
        local moved, problem = snek.move(path, `{self.folder}/trash/{id}.page`)
        if not moved then
            return false, tostring(problem)
        end
        table.insert(self.trash, {id = id, name = page.name, section = section.name, deleted = os.time()})
    end
    table.remove(section.pages, at)
    self:save()
    return true, nil
end

--- Deletes a section and its pages, as deletePage does. Stops at the first page that can't be moved.
function Notebook.deleteSection(self: Notebook, id: string): (boolean, string?)
    local section, at = self:findSection(id)
    if not section then
        return false, Localization.get("NOTEBOOK_NO_SUCH_SECTION")
    end
    while section.pages[1] do
        local ok, problem = self:deletePage(section.pages[1].id)
        if not ok then
            return false, problem
        end
    end
    table.remove(self.sections, at)
    self:save()
    return true, nil
end

--- Puts the page deleted last back in its section, or the first one when that's gone.
function Notebook.restoreLast(self: Notebook): (Page?, string?)
    local entry = self.trash[#self.trash]
    if not entry then
        return nil, Localization.get("NOTEBOOK_THE_TRASH_IS_EMPTY")
    end
    local moved, problem = snek.move(`{self.folder}/trash/{entry.id}.page`, self:pagePath(entry.id))
    if not moved then
        return nil, tostring(problem)
    end
    table.remove(self.trash)
    local target = self.sections[1]
    for _, section in self.sections do
        if section.name == entry.section then
            target = section
        end
    end
    if not target then
        target = {id = newId(), name = entry.section, pages = {}}
        table.insert(self.sections, target)
    end
    local page = {id = entry.id, name = entry.name}
    table.insert(target.pages, page)
    self:save()
    return page, nil
end

return Notebook
