--!strict
-- Every command: menus, the toolbar, and shortcuts, and the dialogs they open.
local ActionManager = require("@core/action_manager")
local Desk = require("@core/desk")
local Localization = require("@core/localization")
local UI = require("@core/ui")
local Book = require("./book")
local GameSettings = require("./settings")
local Notebook = require("./notebook")
local Tools = require("./tools")

local Commands = {}

--- The pane with the notebook, for the command that hides it.
Commands.sidebar = nil :: UI.Node?
--- Set by the sidebar: edits a page's or section's name in place, by its ID.
Commands.on_rename = nil :: any

local desk: Desk.App
local key = ActionManager.key

--- Says that something didn't work. nil says nothing.
local function report(title: string, problem: string?)
    if problem then
        desk:message({title = title, message = problem, choices = {{text = UI.key("COMMON_OK")}}})
    end
end

--- Asks for a name.
local function askName(title: string, name: string, done: (name: string) -> ())
    local popup: UI.Popup
    local field: UI.Node
    local function finish()
        local text = field:getText()
        popup:close()
        if string.match(text, "%S") then
            done(text)
        end
    end
    field = UI.textField({text = name, width = 280, max_length = 80, select_on_focus = true, default_focus = true,
        sticky = true, on_submit = finish, on_cancel = function() popup:close() end})
    popup = desk:dialog(UI.column({gap = 12}, {
        field,
        UI.row({gap = 8, fill_x = true, items_x = "end"}, {
            desk:button({text = UI.key("COMMON_CANCEL"), on_click = function() popup:close() end}),
            desk:button({text = UI.key("COMMON_OK"), primary = true, on_click = finish}),
        }),
    }), {title = title})
end

local function currentPage(): (Notebook.Page?, Notebook.Section?)
    local notebook = Book.notebook
    if notebook then
        local page, section = notebook:find(Book.currentId())
        return page, section
    end
    return nil, nil
end

local function newPage(section_id: string, after: string?)
    local notebook = Book.notebook
    if notebook then
        local page = notebook:addPage(section_id, after)
        Book.structureChanged()
        Book.turnTo(page.id)
    end
end

local function deleteSection(section: Notebook.Section)
    desk:confirm({title = UI.key("DIALOG_DELETE_SECTION"), yes = UI.key("COMMON_DELETE"), no = UI.key("COMMON_CANCEL"),
        danger = true,
        message = UI.key("DIALOG_MOVE_PAGE_NOTEBOOKS_TRASH",
            {variables = {section = section.name, count = #section.pages}}),
        on_confirm = function()
            report(Localization.get("DIALOG_CANT_DELETE_THE_SECTION"), Book.deleteSection(section.id))
        end})
end

function Commands.sectionMenu(section: Notebook.Section): { any }
    return {
        {label = Localization.get("MENU_NEW_PAGE"), icon = RES.icons.lucide.file_plus,
            run = function() newPage(section.id) end},
        {label = Localization.get("COMMON_RENAME"), run = function() Commands.on_rename(section.id) end},
        "-",
        {label = Localization.get("MENU_DELETE"), icon = RES.icons.lucide.trash_2,
            run = function() deleteSection(section) end},
    }
end

Commands.page_menu = {"rename_page", "new_page", "-", "delete_page"} :: { any }

local function hasPage(): boolean
    return Book.page() ~= nil
end

local function floating(): boolean
    return Book.lasso:isFloating()
end

--- Does something with the page once nothing floats over it, then notes the change.
local function change(run: (page: SketchPage) -> ()): () -> ()
    return function()
        local page = Book.page()
        if page and not page:isDrawing() then
            run(page)
            Book.touch()
        end
    end
end

--- The menu of notebooks, filled again when one is opened or made.
local notebook_items: { any } = {}

function Commands.refreshNotebooks()
    local items = notebook_items
    table.clear(items)
    for _, found in Notebook.list(Book.root) do
        table.insert(items, {label = found.name, checked = function(): boolean
            return Book.notebook ~= nil and Book.notebook.folder == found.folder
        end, run = function()
            report(Localization.get("DIALOG_CANT_OPEN_THE_NOTEBOOK"), Book.openNotebook(found.folder))
        end})
    end
    if #items == 0 then
        table.insert(items, {label = Localization.get("MENU_NO_NOTEBOOKS_YET"), enabled = function() return false end})
    end
end

--- The menu bar's menus.
function Commands.menus(): { any }
    Commands.refreshNotebooks()
    return {
        {label = Localization.get("MENU_FILE"), items = {"new_notebook",
            {label = Localization.get("MENU_NOTEBOOKS"), icon = RES.icons.lucide.notebook,
            submenu = notebook_items}, "open_notebook", "-", "new_section", "new_page", "-", "rename_page",
            "delete_page", "restore_page", "-", "quit"}},
        {label = Localization.get("MENU_EDIT"), items = {"undo", "redo", "-", "cut", "copy", "paste", "duplicate",
            "delete", "flip", "-",
            "select_all", "drop", "-", "clear"}},
        {label = Localization.get("MENU_TOOL"), items = {"pencil", "pen", "eraser", "lasso", "hand", "-", "larger",
            "smaller"}},
        {label = Localization.get("MENU_VIEW"), items = {"zoom_in", "zoom_out", "zoom_full", "fit", "turn_back", "-",
            "previous_page",
            "next_page", "-", "sidebar", "light", "fullscreen", "-", "shortcuts"}},
    }
end

function Commands.register(app: Desk.App)
    desk = app
    local icons = RES.icons.lucide
    local function command(id: string, label: string, options: { [string]: any })
        options.id, options.label = id, label
        app:command(options :: any)
    end
    local function tool(id: Tools.Tool, label: string, icon: string, shortcut: number)
        command(id, label, {icon = icon, shortcut = key(shortcut), run = function()
            if id ~= "lasso" and id ~= "hand" then
                Book.settle()
            end
            Tools.choose(id)
        end, checked = function(): boolean return Tools.current() == id end})
    end
    tool("pencil", Localization.get("COMMAND_PENCIL"), icons.pencil, KEY.B)
    tool("pen", Localization.get("COMMAND_PEN"), icons.pen_tool, KEY.P)
    tool("eraser", Localization.get("COMMAND_ERASER"), icons.eraser, KEY.E)
    tool("lasso", Localization.get("COMMAND_LASSO"), icons.lasso, KEY.L)
    tool("hand", Localization.get("COMMAND_HAND"), icons.hand, KEY.H)
    command("larger", Localization.get("COMMAND_LARGER"),
        {icon = icons.plus, shortcut = key(KEY.RIGHT_BRACKET), repeats = true,
        run = function() Tools.stepSize(1) end})
    command("smaller", Localization.get("COMMAND_SMALLER"),
        {icon = icons.minus, shortcut = key(KEY.LEFT_BRACKET), repeats = true,
        run = function() Tools.stepSize(-1) end})

    -- The notebook.
    command("new_notebook", Localization.get("COMMAND_NEW_NOTEBOOK"), {icon = icons.notebook, run = function()
        askName(Localization.get("DIALOG_NEW_NOTEBOOK"), Localization.get("DIALOG_NOTEBOOK"), function(name)
            report(Localization.get("DIALOG_CANT_MAKE_THE_NOTEBOOK"), Book.newNotebook(name))
        end)
    end})
    command("open_notebook", Localization.get("COMMAND_OPEN_NOTEBOOK"), {icon = icons.folder_open, run = function()
        app:openFolder({title = Localization.get("DIALOG_OPEN_A_NOTEBOOKS_FOLDER")}, function(paths: any, problem: string?)
            local folder = if type(paths) == "table" then paths[1] else paths
            if folder then
                report(Localization.get("DIALOG_CANT_OPEN_THE_NOTEBOOK"),
                    Book.openNotebook((string.gsub(folder, "\\", "/"))))
            elseif problem then
                report(Localization.get("DIALOG_CANT_OPEN_THE_NOTEBOOK"), problem)
            end
        end)
    end})
    command("new_section", Localization.get("COMMAND_NEW_SECTION"), {icon = icons.folder_plus, run = function()
        local notebook = Book.notebook
        if notebook then
            local section = notebook:addSection(Localization.get("DIALOG_SECTION"))
            Book.structureChanged()
            Book.turnTo(section.pages[1].id)
            Commands.on_rename(section.id)
        end
    end})
    command("new_page", Localization.get("COMMAND_NEW_PAGE"),
        {icon = icons.file_plus, shortcut = key(KEY.N, {ctrl = true}), run = function()
        local page, section = currentPage()
        local notebook = Book.notebook
        if page and section then
            newPage(section.id, page.id)
        elseif notebook then
            newPage(notebook.sections[1].id)
        end
    end})
    command("rename_page", Localization.get("COMMAND_RENAME_PAGE"), {shortcut = key(KEY.F2), run = function()
        local page = currentPage()
        if page then
            Commands.on_rename(page.id)
        end
    end})
    command("delete_page", Localization.get("COMMAND_DELETE_PAGE"), {icon = icons.trash_2, run = function()
        local id = Book.currentId()
        if id then
            report(Localization.get("DIALOG_CANT_DELETE_THE_PAGE"), Book.deletePage(id))
        end
    end})
    command("restore_page", Localization.get("COMMAND_RESTORE_PAGE"), {
        enabled = function(): boolean return Book.notebook ~= nil and #Book.notebook.trash > 0 end,
        run = function()
            local notebook = Book.notebook
            if notebook then
                local page, problem = notebook:restoreLast()
                report(Localization.get("DIALOG_CANT_BRING_PAGE_BACK"), problem)
                Book.structureChanged()
                if page then
                    Book.turnTo(page.id)
                end
            end
        end})
    local function turn(step: number): () -> ()
        return function()
            local notebook, id = Book.notebook, Book.currentId()
            local page = if notebook and id then notebook:neighbor(id, step) else nil
            if page then
                Book.turnTo(page.id)
            end
        end
    end
    command("previous_page", Localization.get("COMMAND_PREVIOUS_PAGE"),
        {icon = icons.chevron_up, shortcut = key(KEY.PAGE_UP), run = turn(-1)})
    command("next_page", Localization.get("COMMAND_NEXT_PAGE"),
        {icon = icons.chevron_down, shortcut = key(KEY.PAGE_DOWN), run = turn(1)})

    -- The drawing.
    command("undo", Localization.get("COMMAND_UNDO"),
        {icon = icons.undo_2, shortcut = key(KEY.Z, {ctrl = true}), repeats = true,
        enabled = function(): boolean
            local page = Book.page()
            return floating() or (page ~= nil and page:getUndoCounts() > 0)
        end, run = change(function(page)
            -- A floating piece goes back, which is what undoing its pick-up means.
            if floating() then
                Book.lasso:cancel(page)
            else
                page:undo()
            end
        end)})
    command("redo", Localization.get("COMMAND_REDO"), {icon = icons.redo_2, repeats = true,
        shortcut = {key(KEY.Y, {ctrl = true}), key(KEY.Z, {ctrl = true, shift = true})},
        enabled = function(): boolean
            local page = Book.page()
            return not floating() and page ~= nil and select(2, page:getUndoCounts()) > 0
        end, run = change(function(page) page:redo() end)})
    command("cut", Localization.get("COMMAND_CUT"),
        {icon = icons.scissors, shortcut = key(KEY.X, {ctrl = true}), enabled = floating,
        run = change(function()
            Book.clip = Book.lasso:copy()
            Book.lasso:clear()
        end)})
    command("copy", Localization.get("COMMAND_COPY"),
        {icon = icons.copy, shortcut = key(KEY.C, {ctrl = true}), enabled = floating,
        run = function() Book.clip = Book.lasso:copy() end})
    local function paste(page: SketchPage, clip: any, x: number?, y: number?)
        Book.saveNow()
        Book.lasso:paste(page, clip, x, y)
        Tools.choose("lasso")
    end
    command("paste", Localization.get("COMMAND_PASTE"), {icon = icons.clipboard_paste, shortcut = key(KEY.V, {ctrl = true}),
        enabled = function(): boolean return Book.clip ~= nil and hasPage() end,
        run = change(function(page)
            if Book.clip then
                paste(page, Book.clip, Book.view.x, Book.view.y)
            end
        end)})
    command("duplicate", Localization.get("COMMAND_DUPLICATE"), {shortcut = key(KEY.D, {ctrl = true}), enabled = floating,
        run = change(function(page)
            local clip = Book.lasso:copy()
            if clip then
                local shift = 24 / Book.view.zoom
                paste(page, clip, clip.middle_x + clip.place.x + shift, clip.middle_y + clip.place.y + shift)
            end
        end)})
    command("delete", Localization.get("COMMAND_DELETE"),
        {icon = icons.trash_2, shortcut = {key(KEY.DELETE), key(KEY.BACKSPACE)}, enabled = floating,
        run = change(function() Book.lasso:clear() end)})
    command("flip", Localization.get("COMMAND_FLIP"),
        {icon = icons.flip_horizontal_2, enabled = floating, run = function() Book.lasso:flip() end})
    command("select_all", Localization.get("COMMAND_SELECT_ALL"), {shortcut = key(KEY.A, {ctrl = true}), enabled = hasPage,
        run = change(function(page)
            Book.settle()
            Book.saveNow()
            Tools.choose("lasso")
            Book.lasso:pickAll(page)
        end)})
    command("drop", Localization.get("COMMAND_DROP"),
        {icon = icons.check, shortcut = {key(KEY.ENTER), key(KEY.ESCAPE)}, enabled = floating,
        run = Book.settle})
    command("clear", Localization.get("COMMAND_CLEAR"), {enabled = hasPage, run = change(function(page)
        Book.settle()
        page:clear()
    end)})

    -- The view.
    local function zoom(by: number): () -> ()
        return function() Book.view:setZoom(Book.view.zoom * by) end
    end
    command("zoom_in", Localization.get("COMMAND_ZOOM_IN"),
        {icon = icons.zoom_in, shortcut = key(KEY.EQUAL, {ctrl = true}), repeats = true,
        run = zoom(1.25)})
    command("zoom_out", Localization.get("COMMAND_ZOOM_OUT"),
        {icon = icons.zoom_out, shortcut = key(KEY.MINUS, {ctrl = true}), repeats = true,
        run = zoom(0.8)})
    command("zoom_full", Localization.get("COMMAND_ZOOM_FULL"),
        {shortcut = key(KEY.ONE, {ctrl = true}), run = function() Book.view:setZoom(1) end})
    command("fit", Localization.get("COMMAND_FIT"), {icon = icons.maximize, shortcut = key(KEY.HOME), run = Book.fitPage})
    command("turn_back", Localization.get("COMMAND_TURN_BACK"), {icon = icons.rotate_ccw, shortcut = key(KEY.R),
        run = function() Book.view:setAngle(0) end})
    command("sidebar", Localization.get("COMMAND_SIDEBAR"), {icon = icons.panel_left, shortcut = key(KEY.TAB),
        checked = function(): boolean return Commands.sidebar ~= nil and not Commands.sidebar:isSplitCollapsed() end,
        run = function()
            local pane = Commands.sidebar
            if pane then
                pane:setSplitCollapsed(not pane:isSplitCollapsed())
                GameSettings.values.sidebar_open = not pane:isSplitCollapsed()
            end
        end})
    command("light", Localization.get("COMMAND_LIGHT"), {icon = icons.sun,
        checked = function(): boolean return GameSettings.values.theme_mode == "light" end,
        run = function()
            GameSettings.values.theme_mode = if GameSettings.values.theme_mode == "light" then "dark" else "light"
        end})
    command("fullscreen", Localization.get("COMMAND_FULLSCREEN"),
        {shortcut = {key(KEY.F1), key(KEY.F11)}, in_text = true, checked = snek.isFullscreen,
        run = function() snek.setFullscreen(not snek.isFullscreen()) end})
    command("shortcuts", Localization.get("COMMAND_SHORTCUTS"), {icon = icons.settings, run = function()
        app:dialog(UI.column({width = 640}, {app:shortcutsPage()}), {title = UI.key("DIALOG_SHORTCUTS")})
    end})
    command("quit", Localization.get("COMMAND_QUIT"), {shortcut = key(KEY.Q, {ctrl = true}), run = function()
        Commands.close()
    end})
end

--- Saves and quits, or asks what to do when something can't be saved.
function Commands.close()
    local problem = Book.saveAll()
    if not problem then
        snek.quit()
        return
    end
    desk:message({title = UI.key("DIALOG_NOT_EVERYTHING_IS_SAVED"),
        message = UI.key("DIALOG_QUITTING_NOW_LOSES_WHAT", {variables = {problem = tostring(problem)}}),
        choices = {
            {text = UI.key("DIALOG_TRY_AGAIN"), on_choose = Commands.close},
            {text = UI.key("DIALOG_QUIT_ANYWAY"), danger = true, on_choose = function() snek.quit() end},
            {text = UI.key("DIALOG_KEEP_DRAWING")},
        }, cancel = 3})
end

return Commands
