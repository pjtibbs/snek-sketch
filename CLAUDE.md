# Snek Sketch

A sketchbook app made with the Snek engine, which lives in the `snek_luau/` submodule. [README.md](README.md) says how it's used. Its plan is in Snek Studio's repo, `../snek-studio/todo/7_sketch.md`. Read these before changing code:

- [snek_luau/CLAUDE.md](snek_luau/CLAUDE.md): how the engine is built, tested, and changed. Follow it for any change in `snek_luau/`.
- [snek_luau/docs/style.md](snek_luau/docs/style.md): naming and code style for Luau, C, and Python, in the game too.
- [snek_luau/API.md](snek_luau/API.md): the script API, one page per area in `snek_luau/docs/api/`.
- [snek_luau/testbed/](snek_luau/testbed/README.md): one short demo per engine feature. Read and copy from it to learn how a feature is used.

## Layout

- `src/main.luau` is the entry point; `src/config.luau` sets the viewport; `src/settings.luau` holds the app's settings.
- `src/notebook.luau` is a notebook on disk: it never deletes a drawing. `src/book.luau` is the open one: turning pages, saving, and the page in view. `src/lasso.luau` moves parts of a page.
- `src/canvas.luau` draws and takes the pen, `src/sidebar.luau` and `src/thumbnails.luau` show the notebook, `src/tools.luau` has the brushes, and `src/commands.luau` every menu and shortcut.
- `res/` holds source art, audio, fonts, stories, and translations. `resources.cfg` says what Build Resources makes from it, and the result is the global `RES` catalog. `text.csv` holds the default-language UI strings, read with `Localization.get("KEY")`.
- `tests/` holds the app's specs (`*.spec.luau`), and `tests/drive/` scripted input for looking at it: see [app tools](snek_luau/docs/api/app_tools.md#coredrive-scripted-input).
- `project.json` sets the executable name, version, title, and feature switches such as `enable_box2d` and `enable_dynamic_fonts`. See [snek_luau/docs/api/configuration.md](snek_luau/docs/api/configuration.md).
- `build/` holds builds and intermediates, and `venv/` the Python tools' environment. Both are ignored by git.

## Build, run, and verify

The VS Code tasks in `.vscode/tasks.json` run `snek_luau/tools/project_tasks.py` (or `compile.py`) with `venv/Scripts/python.exe`. From a shell in the project root:

| Change | Command |
| --- | --- |
| Luau only | Nothing to build: press F5 in a running game, or `project_tasks.py run` |
| Resources or `text.csv` | `project_tasks.py build-resources`, then `run` |
| Engine C, shaders, CMake, or a feature switch in `project.json` | `compile.py debug`, then the above |
| Any logic in `src/` | `project_tasks.py test` |
| Anything in `snek_luau/` | `project_tasks.py testbed`, then rebuild this project |

- Check Luau types with the analyzer command in the engine's `CLAUDE.md`. It must report no type errors.
- After any engine change, run `project_tasks.py testbed` (**[Test] Testbed**). It builds and runs the engine's testbed in its own folder and must pass before the engine change is committed.
- For anything visible, run the game and look at the window, or run `build/debug/snek-sketch.exe --frames=120 --fixed-dt --hidden --screenshot=120:<path>.png` and look at the PNG. Any output or a non-zero exit is a failure. Add `--drive=tests/drive/lasso.luau` for something to look at.
- **Never test on the real notebooks.** `--notebooks=<folder>` picks another folder for one run. Hidden runs without it use `user://hidden_run`, and always their own settings.
- Other projects change the engine too. To move this one to a newer engine commit, use the `snek-update` skill (`snek_luau/tools/claude/snek-update/SKILL.md`), which works from the [upgrade log](snek_luau/docs/upgrades.md).
- `snek_luau/tools/new_project.py --refresh` updates the tool-owned files (`.vscode/tasks.json`, the engine's keys in `.vscode/settings.json`, and the Snek block in `.gitignore`) after an engine update.
