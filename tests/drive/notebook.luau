--!strict
-- Works the sidebar by mouse: adds pages, drags the first one down, folds a section, zooms and turns the page with the
-- wheel, and opens the page menu. Points are for a 1600 x 900 window.
return {
    {wait = 5},
    {command = "pen"},
    {pen = {{600, 300, 0.5}, {1000, 600, 0.9}}, rate = 1},
    {press = {186, 83}}, {release = {186, 83}},
    {wait = 3},
    {pen = {{600, 600, 0.9}, {1000, 300, 0.5}}, rate = 1},
    {press = {186, 83}}, {release = {186, 83}},
    {wait = 3},
    {pen = {{600, 450, 0.9}, {1000, 450, 0.9}}, rate = 1},
    {wait = 90},
    -- The first page goes under the last.
    {press = {120, 165}}, {drag = {120, 305}, frames = 10}, {release = {120, 305}},
    {wait = 4},
    {move = {900, 450}}, {wait = 2},
    {wheel = {900, 450}, steps = 3},
    {wheel = {900, 450}, steps = 2, mods = {shift = true}},
    {wait = 20},
    {press = {120, 226}, button = "right"}, {release = {120, 226}, button = "right"},
    {wait = 40},
}
