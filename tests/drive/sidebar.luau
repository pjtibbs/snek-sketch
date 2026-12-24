-- The sidebar by mouse: a page added, a section added and named where it stands, pages moved into it, the sections
-- swapped, and a page renamed. Points are for a 1600 x 900 window and a new notebook: pass --notebooks=<an empty folder>.
return {
    {wait = 5},
    {command = "new_page"},
    {command = "new_section"},
    {wait = 20},
    {text = "Faces"},
    {wait = 10},
    {press = {900, 500}}, {release = {900, 500}},
    {wait = 10},
    -- The first page under the new section's own.
    {press = {120, 164}}, {drag = {130, 335}, frames = 10}, {wait = 30}, {release = {130, 335}},
    {wait = 20},
    -- The new section over the first.
    {press = {100, 209}}, {drag = {110, 110}, frames = 10}, {wait = 30}, {release = {110, 110}},
    {wait = 20},
    -- The page that's left into the new section, by its name.
    {press = {120, 314}}, {drag = {130, 119}, frames = 10}, {wait = 30}, {release = {130, 119}},
    {wait = 20},
    {press = {120, 224}, clicks = 2}, {release = {120, 224}},
    {wait = 10},
    {text = "Moon"},
    {wait = 20},
    {press = {900, 500}}, {release = {900, 500}},
    {wait = 20},
}
