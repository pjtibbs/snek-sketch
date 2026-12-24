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
local OUTLINE: RoundedRectOptions = {antialias = true}

local desk: Desk.App
local list: UI.Node
local seen_version = -1
--- Sections shown without their pages, by ID.
local closed: { [string]: boolean } = {}

type Dragged = { page: string? , section: string? }

--- Takes a dropped page, or a dropped section, before or after the row it's over.
local function dropTarget(section: Notebook.Section, index: number?, height: number): UI.DropTarget
    return {
        accepts = function(payload: any): boolean
            return type(payload) == "table" and (payload.page ~= nil or (payload.section ~= nil and index == nil))
        end,
        on_drop = function(payload: Dragged, at: Vector2)
            local notebook = Book.notebook
            if not notebook then
                return
            end
            local after = at.y > height / 2
            if payload.page then
                notebook:movePage(payload.page, section.id, if index then index + (if after then 1 else 0) else 1)
            elseif payload.section then
                local _, place = notebook:findSection(section.id)
                notebook:moveSection(payload.section, place + (if after then 1 else 0))
            end
            Book.structureChanged()
        end,
    }
end

local function pageRow(section: Notebook.Section, page: Notebook.Page, index: number): UI.Node
    return UI.custom({
        fill_x = true, height = ROW, highlight = false,
        drag_source = {payload = function() return {page = page.id} :: any end},
        drop_target = dropTarget(section, index, ROW),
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
            Desk.drawText(page.name, theme.fonts.body, roles.text, x + Thumbnails.WIDTH + 10, rect.y,
                rect.width - Thumbnails.WIDTH - 24, rect.height)
            if (state :: any).drop then
                snek.drawRect(rect.x, rect.y, rect.width, rect.height, nil, roles.accent, 2)
            end
        end,
        on_pointer = function(event: UI.PointerEvent): boolean
            if event.kind == "press" and event.button == "left" then
                Book.turnTo(page.id)
            elseif event.kind == "double_click" then
                Commands.renamePage(page)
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
        drop_target = dropTarget(section, nil, HEADER),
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
            Desk.drawText(section.name, theme.fonts.strong, roles.text, rect.x + 24, rect.y, rect.width - 60, rect.height)
            Desk.drawText(tostring(#section.pages), theme.fonts.small, roles.dim_text, rect.x + rect.width - 36, rect.y,
                28, rect.height, "right")
            if (state :: any).drop then
                snek.drawRect(rect.x, rect.y, rect.width, rect.height, nil, roles.accent, 2)
            end
        end,
        on_pointer = function(event: UI.PointerEvent): boolean
            if event.kind == "release" and event.button == "left" and not desk.root:isDragging() then
                closed[section.id] = not closed[section.id]
                seen_version = -1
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
    list = UI.column({fill_x = true, gap = 1}, {})
    return UI.column({fill_x = true, fill_y = true}, {
        UI.row({fill_x = true, items_y = "center", gap = 2, padding = {left = 8, right = 4, top = 4, bottom = 4}}, {
            app:label({fill_x = true, font = "heading", text = function(): string
                return if Book.notebook then Book.notebook.name else ""
            end} :: any),
            app:toolbar({"new_section", "new_page"}),
        }),
        UI.scroll({fill_x = true, fill_y = true, focusable = false, child = UI.column({fill_x = true,
            padding = {left = 4, right = 4, bottom = 12}}, {list})} :: any),
    })
end

--- Follows the notebook. Call it before the UI's update.
function Sidebar.update()
    if Book.version == seen_version then
        return
    end
    seen_version = Book.version
    local rows: { UI.Node } = {}
    local notebook = Book.notebook
    if notebook then
        for _, section in notebook.sections do
            table.insert(rows, sectionRow(section))
            if not closed[section.id] then
                for index, page in section.pages do
                    table.insert(rows, pageRow(section, page, index))
                end
            end
        end
    end
    list:setChildren(rows)
end

return Sidebar
