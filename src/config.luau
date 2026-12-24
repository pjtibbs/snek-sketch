--!strict
-- The engine reads this before main.luau runs. See snek_luau/docs/api/configuration.md.
-- A desktop app: a free viewport at the window's own pixels, made larger by the UI scale, which main.luau sets from the
-- settings ("auto" follows the system's display scaling) before the first frame.
return {
    viewport_type = "free",
    texture_filter = "linear",
    font_filter = "linear",
    palette_mode = false,
    resolution = {x = 1600, y = 900, scale = "auto"},
    window = {width = 1600, height = 900, min_width = 800, min_height = 500},
}
