# Snek Sketch

A sketchbook app made with the Snek engine, which lives in the `snek_luau/` submodule. [README.md](README.md) says how it's used. Its plan is in Snek Studio's repo, `../snek-studio/todo/7_sketch.md`.

The rules every Snek project shares are in [snek_luau/docs/project_guide.md](snek_luau/docs/project_guide.md): what to read first, how to build and check, and when to test and commit. Claude Code loads it through the line below. Anything else should open it before changing code.

@snek_luau/docs/project_guide.md

## Layout

- `src/main.luau` is the entry point; `src/config.luau` sets the viewport; `src/settings.luau` holds the app's settings.
- `src/notebook.luau` is a notebook on disk: it never deletes a drawing, and its lock keeps a second window from opening it. `src/book.luau` is the open one: turning pages, saving, and the page in view. `src/lasso.luau` moves parts of a page.
- `src/canvas.luau` draws and takes the pen, `src/sidebar.luau` and `src/thumbnails.luau` show the notebook, `src/tools.luau` has the brushes, and `src/commands.luau` every menu and shortcut.
- **All text that shows goes in `text.csv`**, as whole phrases with their values as insertions, never put together from pieces: `UI.key` for buttons, menus, and tooltips, and `Localization.get` where a plain string is needed (the status line, file dialogs, `Desk.drawText`).
- `tests/` holds the app's specs (`*.spec.luau`), and `tests/drive/` scripted input for looking at it: see [app tools](snek_luau/docs/api/app_tools.md#coredrive-scripted-input).

## Checks

- For something to look at in a hidden run, add `--drive=tests/drive/lasso.luau`, or another script in that folder.
- **Never test on the real notebooks.** `--notebooks=<folder>` picks another folder for one run. Hidden runs without it use `user://hidden_run`, and always their own settings. Other debug runs use `user://notebooks`, and only the installed app uses the ones in Documents: see [desktop apps](snek_luau/docs/desktop_apps.md). A debug build's settings are a copy of the installed app's, so they name the real notebook that was open, which `openLast` in `src/main.luau` refuses.
