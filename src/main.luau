--!strict
-- Snek Sketch's entry point. Snek runs this file, then calls _init() once, _update() and _draw() every frame, and
-- _quit() when the app closes. F5 in a debug build reloads the scripts.
local ResourceCatalog = require("@core/resource_catalog")
local Cursor = require("@core/cursor")
local Desk = require("@core/desk")
local Drive = require("@core/drive")
local Localization = require("@core/localization")
local UI = require("@core/ui")
local WindowState = require("@core/window_state")

-- RES is the resource catalog that Build Resources generates from resources.cfg. It survives F5, so a reload doesn't
-- load every font again; wrapping it again gives its objects the reloaded methods.
rawset(_G, "RES", ResourceCatalog.wrap(rawget(_G, "RES") or require("./resources")))

local GameSettings = require("./settings")
local Book = require("./book")
local Canvas = require("./canvas")
local Commands = require("./commands")
local Notebook = require("./notebook")
local Sidebar = require("./sidebar")
local Thumbnails = require("./thumbnails")
local Tools = require("./tools")

local OUTLINE: ShapeOptions = {antialias = true}

local desk: Desk.App
local drive: Drive.Drive?
local title = ""
local shown_notebook: any = nil
local size_field: any
local laid_out = false
--- Whether the notebooks are somewhere else than usual, for this run only.
local own_root = false

local function theme(): Desk.Theme
    return Desk.theme({mode = if GameSettings.values.theme_mode == "light" then "light" else "dark"})
end

--- The colors, as dots to click.
local function colorDots(): UI.Node
    local count, size = #Tools.COLORS, 24
    local function at(x: number): number
        return math.clamp(math.floor(x / size) + 1, 1, count)
    end
    return UI.custom({width = count * size, height = 28, highlight = false, draw = function(rect: UI.Rect)
        local roles = desk:getTheme().roles
        local tool = Tools.drawing()
        local chosen = if tool and tool ~= "eraser" then Tools.getColor(tool) else 0
        for i, color in Tools.COLORS do
            local x, y = rect.x + (i - 0.5) * size, rect.y + rect.height / 2
            snek.drawCircle(x, y, 8, color, roles.border, 1, nil, OUTLINE)
            if i == chosen then
                snek.drawCircle(x, y, 10.5, nil, roles.text, 1.5, nil, OUTLINE)
            end
        end
    end, on_pointer = function(event: UI.PointerEvent): boolean
        if event.kind == "press" and event.button == "left" then
            Book.settle()
            Tools.setColor(at(event.local_position.x))
            return true
        end
        return false
    end})
end

local function layout(): UI.Node
    size_field = desk:numberField({value = 3.4, min = 0.5, max = 400, step = 0.1, log = true, width = 120,
        label = UI.key("MAIN_SIZE"),
        on_change = Tools.setSize} :: any)
    local page = UI.split({fill_x = true, fill_y = true, collapsible = true, size = GameSettings.values.sidebar_width,
        collapsed = not GameSettings.values.sidebar_open, min_first = 180, min_second = 400,
        first = Sidebar.new(desk), second = Canvas.new(desk),
        on_resize = function(size: number) GameSettings.values.sidebar_width = size end,
        on_collapse = function(collapsed: boolean) GameSettings.values.sidebar_open = not collapsed end} :: any)
    Commands.sidebar = page
    return UI.column({fill_x = true, fill_y = true}, {
        UI.column({fill_x = true, padding = {left = 4, right = 4, top = 2, bottom = 2}}, {
            desk:menuBar(Commands.menus()),
            desk:toolbar({"sidebar", "-", "pencil", "pen", "eraser", "lasso", "hand", "-", size_field.node, "-",
                colorDots(), "-", "undo", "redo", "-", "fit", "turn_back"}),
        }),
        page,
        desk:statusBar({
            left = {
                desk:label({font = "small", color = "dim", text = function(): string
                    local status, bad = Book.saveStatus()
                    return if bad then "" else status
                end}),
                desk:label({font = "small", color = "danger", text = function(): string
                    local status, bad = Book.saveStatus()
                    return if bad then status else ""
                end}),
            },
            right = {
                desk:label({font = "small", color = "dim", figures = true, text = function(): string
                    local view = Book.view
                    local angle = math.round(math.deg(view.angle))
                    return `{math.round(view.zoom * 100)}%` .. (if angle ~= 0 then ` · {angle}°` else "")
                end}),
            },
        }),
    })
end

--- Where notebooks are kept: --notebooks=<folder>, or Snek Sketches in Documents. Without the option, debug builds and
--- hidden runs use folders of their own, so that they never touch the real one.
local function findRoot(): string
    local hidden = false
    for _, argument in snek.getArguments() do
        local folder = string.match(argument, "^%-%-notebooks=(.+)$")
        if folder then
            own_root = true
            return (string.gsub(folder, "\\", "/"))
        end
        hidden = hidden or argument == "--hidden"
    end
    own_root = hidden or snek.isDebugBuild()
    if own_root then
        return if hidden then "user://hidden_run" else "user://notebooks"
    end
    local documents = snek.getUserFolder("documents")
    return if documents then documents .. "/Snek Sketches" else "user://notebooks"
end

--- The notebook that was open, else any there is, else a new one. None when another window has it: the user chooses then,
--- since a notebook that's opened here is also the one that the next start opens.
local function openLast()
    local values = GameSettings.values
    local problem: string? = nil
    -- With a root of its own, a run only opens notebooks there.
    local allowed = not own_root or string.sub(values.notebook, 1, #Book.root + 1) == Book.root .. "/"
    if values.notebook ~= "" and allowed then
        problem = Book.openNotebook(values.notebook, values.page)
    end
    if not Book.notebook and problem ~= Notebook.OPEN_ELSEWHERE then
        local found = Notebook.list(Book.root)[1]
        local other = if found then Book.openNotebook(found.folder)
            else Book.newNotebook(Localization.get("MAIN_SKETCHBOOK"))
        problem = problem or other
    end
    if problem == Notebook.OPEN_ELSEWHERE then
        desk:message({title = UI.key("MAIN_ALREADY_OPEN"), message = UI.key("MAIN_YOUR_NOTEBOOK_OPEN_ANOTHER"), choices = {
            {text = UI.key("MAIN_CLOSE_THIS_WINDOW"), on_choose = Commands.close},
            {text = UI.key("MAIN_CHOOSE_ANOTHER")},
        }, cancel = 2})
    elseif problem then
        desk:message({title = UI.key("MAIN_CANT_OPEN_THE_NOTEBOOK"), message = problem,
            choices = {{text = UI.key("COMMON_OK")}}})
    end
end

function _init()
    WindowState.restore(GameSettings.values)
    desk = Desk.app({theme = theme(), settings = GameSettings})
    Commands.register(desk)
    Book.on_changed = Thumbnails.pageChanged
    Book.root = findRoot()
    desk:setContent(layout())
    GameSettings:onChange(function(name: string)
        if name == "theme_mode" then
            desk:setTheme(theme())
        end
    end)
    local steps = Drive.fromArguments()
    drive = if steps then Drive.new(steps, {app = desk}) else nil
end

local function follow()
    if Book.notebook ~= shown_notebook then
        shown_notebook = Book.notebook
        Thumbnails.reset()
        Commands.refreshNotebooks()
    end
    local tool = Tools.drawing()
    size_field.node:setEnabled(tool ~= nil)
    if tool and size_field:getValue() ~= Tools.getSize(tool) then
        size_field:setValue(Tools.getSize(tool))
    end
    local notebook = Book.notebook
    local wanted = Localization.get("GAME_TITLE")
    if notebook then
        local page = notebook:find(Book.currentId())
        wanted = if page then `{page.name} – {notebook.name} – {wanted}` else `{notebook.name} – {wanted}`
    end
    if wanted ~= title then
        title = wanted
        snek.setWindowTitle(title)
    end
end

function _update()
    local dt = snek.timeDelta()
    GameSettings:update(dt)
    WindowState.track(GameSettings.values)
    if drive then
        drive:update()
    end
    if laid_out then
        Canvas.update()
    end
    Sidebar.update()
    follow()
    desk:update(dt)
    Book.update(dt)
end

function _draw()
    Thumbnails.draw(not Canvas.isBusy())
    desk:draw()
    Cursor.draw()
    if not laid_out then
        -- Now the canvas knows its size, so a page can fit it.
        laid_out = true
        openLast()
    end
end

function _closeRequested(): boolean
    Commands.close()
    return false
end

function _quit()
    Book.saveAll()
    GameSettings:save()
end
