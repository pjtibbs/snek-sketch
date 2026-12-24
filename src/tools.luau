--!strict
-- The drawing tools: which one is chosen, and each one's own size and color.
local Sketch = require("@core/sketch")
local GameSettings = require("./settings")

local Tools = {}

export type Tool = "pencil" | "pen" | "eraser" | "lasso" | "hand"

Tools.PAPER = Color.rgba(247, 243, 233)
Tools.COLORS = {
    Color.rgba(44, 42, 50), Color.rgba(120, 116, 122), Color.rgba(38, 60, 120), Color.rgba(70, 130, 180),
    Color.rgba(52, 110, 70), Color.rgba(176, 52, 40), Color.rgba(214, 120, 40), Color.rgba(122, 78, 56),
} :: { Color }

local SIZES: { [string]: number } = {pencil = 3.4, pen = 5, eraser = 34}
local LARGEST = 400

function Tools.current(): Tool
    return GameSettings.values.tool :: any
end

--- A tool with a size of its own: the one chosen, or nothing for the lasso and the hand.
function Tools.drawing(): string?
    local tool = Tools.current()
    return if SIZES[tool] then tool else nil
end

function Tools.choose(tool: Tool)
    GameSettings.values.tool = tool
end

function Tools.getSize(tool: string): number
    local size = GameSettings.values.sizes[tool]
    return if type(size) == "number" then size else SIZES[tool]
end

--- Sets the chosen tool's size, in page pixels at full pressure.
function Tools.setSize(size: number)
    local tool = Tools.drawing()
    if tool then
        local sizes = table.clone(GameSettings.values.sizes)
        sizes[tool] = math.clamp(size, 0.5, LARGEST)
        GameSettings.values.sizes = sizes
    end
end

--- The next size up or down, by a quarter.
function Tools.stepSize(step: number)
    local tool = Tools.drawing()
    if tool then
        Tools.setSize(math.round(Tools.getSize(tool) * 1.25 ^ step * 10) / 10)
    end
end

function Tools.getColor(tool: string): number
    local color = GameSettings.values.colors[tool]
    return if type(color) == "number" and Tools.COLORS[color] then color else 1
end

--- Picks a color for the pencil or the pen. From any other tool, that goes back to the pencil.
function Tools.setColor(color: number)
    local tool = Tools.current()
    if tool ~= "pen" then
        tool = "pencil"
        Tools.choose("pencil")
    end
    local colors = table.clone(GameSettings.values.colors)
    colors[tool] = color
    GameSettings.values.colors = colors
end

--- The brush for a stroke that begins now, and the one for the pen's other end.
function Tools.brushes(): (Sketch.Brush, Sketch.Brush)
    local eraser = Sketch.eraser({size = Tools.getSize("eraser")})
    local tool = Tools.drawing()
    if tool == "pencil" then
        return Sketch.pencil({size = Tools.getSize("pencil"), color = Tools.COLORS[Tools.getColor("pencil")]}), eraser
    elseif tool == "pen" then
        return Sketch.pen({size = Tools.getSize("pen"), color = Tools.COLORS[Tools.getColor("pen")]}), eraser
    end
    return eraser, eraser
end

return Tools
