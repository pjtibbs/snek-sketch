--!strict
-- Specs run headless with **[Test] Run** (project_tasks.py test): every *.spec.luau in tests/, after the engine's.
-- See snek_luau/docs/api/scripts.md.
local Spec = require("@core/spec")
local Localization = require("@core/localization")

Spec.test("the app has a title", function()
    Spec.truthy(Localization.get("GAME_TITLE") ~= "GAME_TITLE", "text.csv has GAME_TITLE")
end)
