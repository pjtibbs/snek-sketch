--!strict
-- The notebook at the left: its sections and their pages, each with a small picture. Click a page to turn to it, drag
-- one to move it, and right-click for the rest.
local Desk = require("@core/desk")
local UI = require("@core/ui")
local Book = require("./book")
local Commands = require("./commands")
local Notebook = require("./notebook")
local Thumbnails = require("./thumbnails")

local Sidebar = {}

local ROW, HEADER = Thumbnails.HEIGHT + 12, 30
--- Where the names start in their rows.
local PAGE_NAME, SECTION_NAME = Thumbnails.WIDTH + 18, 24
--- Between the panel's edges and the rows.
local MARGIN = 4
local OUTLINE: RoundedRectOptions = {antialias = true}

local desk: Desk.App
local tree: Desk.Tree
local seen_version = -1
--- Sections shown without their pages, by ID.
local closed: { [string]: boolean } = {}

--- Puts a dropped page or section where the tree says.
local function move(ids: { string }, place: Desk.TreePlace)
    local notebook = Book.notebook
    if not notebook then
        return
    end
    local id = ids[1]
    local section = if place.parent then notebook:findSection(place.parent) else nil
    if section then
        local _, _, before = notebook:find(place.before)
        notebook:movePage(id, section.id, before or #section.pages + 1)
    else
        local _, before = notebook:findSection(place.before or "")
        notebook:moveSection(id, if place.before then before else #notebook.sections + 1)
    end
    Book.structureChanged()
end

--- Edits a page's or section's name in its row.
local function rename(id: string)
    local notebook = Book.notebook
    if not notebook then
        return
    end
    local page, section = notebook:find(id)
    local thing: any = page or notebook:findSection(id)
    if not thing then
        return
    end
    local pane = Commands.sidebar
    if pane and pane:isSplitCollapsed() then
        pane:setSplitCollapsed(false)
    end
    if section then
        closed[section.id] = nil
    end
    seen_version = -1
    Sidebar.update()
    tree:rename(id, {
        text = thing.name, left = if page then PAGE_NAME else SECTION_NAME, right = if page then 6 else 40, max_length = 200,
        on_rename = function(name: string)
            if Book.notebook == notebook then
                notebook:rename(thing, name)
                Book.structureChanged()
            end
        end,
    })
end

local function pageRow(page: Notebook.Page): UI.Node
    return UI.custom({
        fill_x = true, height = ROW, highlight = false,
        drag_source = {payload = function() return {page = page.id} :: any end},
        draw = function(rect: UI.Rect, state: UI.VisualState)
            local theme = desk:getTheme()
            local roles = theme.roles
            local current = page.id == Book.currentId()
            if current or state.hovered then
                snek.drawRoundedRect(rect.x, rect.y + 1, rect.width, rect.height - 2, 4,
                    if current then roles.selection else roles.raised, nil, nil, OUTLINE)
            end
            local x, y = rect.x + 8, rect.y + (rect.height - Thumbnails.HEIGHT) / 2
            snek.drawRect(x, y, Thumbnails.WIDTH, Thumbnails.HEIGHT, Color.rgba(247, 243, 233))
            local picture = Thumbnails.get(page.id)
            if picture then
                picture:draw(x, y)
            end
            snek.drawRect(x, y, Thumbnails.WIDTH, Thumbnails.HEIGHT, nil, if current then roles.accent else roles.border, 1)
            Desk.drawText(page.name, theme.fonts.body, roles.text, rect.x + PAGE_NAME, rect.y,
                rect.width - PAGE_NAME - 6, rect.height)
        end,
        on_pointer = function(event: UI.PointerEvent): boolean
            if event.kind == "press" and event.button == "left" then
                Book.turnTo(page.id)
            elseif event.kind == "double_click" then
                rename(page.id)
                return true
            elseif event.kind == "press" and event.button == "right" then
                Book.turnTo(page.id)
                desk:contextMenu(Commands.page_menu, event.position)
                return true
            end
            -- Not handled, so that a drag can start.
            return false
        end,
    })
end

local function sectionRow(section: Notebook.Section): UI.Node
    return UI.custom({
        fill_x = true, height = HEADER, highlight = false,
        drag_source = {payload = function() return {section = section.id} :: any end},
        draw = function(rect: UI.Rect, state: UI.VisualState)
            local theme = desk:getTheme()
            local roles = theme.roles
            if state.hovered then
                snek.drawRoundedRect(rect.x, rect.y, rect.width, rect.height, 4, roles.raised, nil, nil, OUTLINE)
            end
            local icons = theme.chevrons
            local icon = if closed[section.id] then icons.right else icons.down
            if icon then
                Desk.drawIcon(theme, icon, rect.x + 2, rect.y, 20, rect.height, roles.dim_text)
            end
            Desk.drawText(section.name, theme.fonts.strong, roles.text, rect.x + SECTION_NAME, rect.y, rect.width - 60, rect.height)
            Desk.drawText(tostring(#section.pages), theme.fonts.small, roles.dim_text, rect.x + rect.width - 36, rect.y,
                28, rect.height, "right")
        end,
        on_pointer = function(event: UI.PointerEvent): boolean
            if event.kind == "double_click" and event.local_position.x >= SECTION_NAME then
                rename(section.id)
                return true
            elseif event.kind == "press" and event.button == "left" and event.local_position.x < SECTION_NAME then
                closed[section.id] = not closed[section.id]
                seen_version = -1
                return true
            elseif event.kind == "press" and event.button == "right" then
                desk:contextMenu(Commands.sectionMenu(section), event.position)
                return true
            end
            return false
        end,
    })
end

function Sidebar.new(app: Desk.App): UI.Node
    desk = app
    Commands.on_rename = rename
    tree = app:tree({
        fill_x = true, fill_y = true, padding = {left = MARGIN, right = MARGIN, bottom = 12}, inset = MARGIN, indent = 8,
        dragged = function(payload: any): { string }?
            local id = if type(payload) == "table" then payload.page or payload.section else nil
            return if id then {id} else nil
        end,
        -- Pages go in sections, and sections between each other.
        holds = function(ids: { string }, parent: string?): boolean
            local notebook = Book.notebook
            return notebook ~= nil and (notebook:findSection(ids[1]) == nil) == (parent ~= nil)
        end,
        on_move = move,
    })
    return UI.column({fill_x = true, fill_y = true}, {
        UI.row({fill_x = true, items_y = "center", gap = 2, padding = {left = 8, right = 4, top = 4, bottom = 4}}, {
            app:label({fill_x = true, font = "heading", text = function(): string
                return if Book.notebook then Book.notebook.name else ""
            end} :: any),
            app:toolbar({"new_section", "new_page"}),
        }),
        tree.node,
    })
end

--- Follows the notebook. Call it before the UI's update.
function Sidebar.update()
    if Book.version == seen_version then
        return
    end
    seen_version = Book.version
    local rows: { Desk.TreeRow } = {}
    local notebook = Book.notebook
    if notebook then
        for _, section in notebook.sections do
            table.insert(rows, {id = section.id, node = sectionRow(section), depth = 0, group = true})
            if not closed[section.id] then
                for _, page in section.pages do
                    table.insert(rows, {id = page.id, node = pageRow(page), depth = 1})
                end
            end
        end
    end
    tree:setRows(rows)
end

return Sidebar
