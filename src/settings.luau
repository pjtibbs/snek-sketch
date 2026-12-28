--!strict
-- The app's settings, saved in user://settings.luau: the window, the theme, the tools, and where you left off. The
-- drawings and their order are in the notebooks instead.
local Settings = require("@core/settings")
local WindowState = require("@core/window_state")

--- Hidden runs and specs start fresh, and leave the user's settings alone.
local path = "user://settings.luau"
local testing = table.find(snek.getArguments(), "--test") ~= nil
if testing or table.find(snek.getArguments(), "--hidden") then
    path = if testing then "user://spec_run/settings.luau" else "user://hidden_run/settings.luau"
    snek.remove(path)
    snek.remove(path .. ".bak")
end

return Settings.new({
    path = path,
    -- Specs have no window to apply them to.
    apply = not testing,
    defaults = {
        gamepads = false,
        window_width = 1600,
        window_height = 900,
        window_maximized = false,
        --- 0 follows the system's display scaling, or 0.75 to 2.
        ui_scale = 0,
        --- "dark" or "light".
        theme_mode = "dark",
        --- The notebook that was open, and its page.
        notebook = "",
        page = "",
        --- How each page was looked at last, by its ID.
        views = {} :: { [string]: any },
        tool = "pencil",
        --- Each drawing tool's size, and its color's place in Tools.COLORS.
        sizes = {} :: { [string]: number },
        colors = {} :: { [string]: number },
        sidebar_width = 240,
        sidebar_open = true,
        last_folder = "",
    },
    rules = WindowState.rules({
        theme_mode = {choices = {"dark", "light"}},
        tool = {choices = {"pencil", "pen", "eraser", "lasso", "hand"}},
    }),
})
