# Snek Sketch

A sketchbook: open it, draw, close it, and everything is where it was. It is made with [Snek](https://github.com/pjtibbs/snek_luau), which is the `snek_luau/` submodule. It is planned beside Snek Studio, in that repo's `todo/7_sketch.md`.

## Drawing

| | |
| --- | --- |
| **B**, **P**, **E**, **L**, **H** | Pencil, pen, eraser, lasso, hand. The pen's other end always erases |
| **[**, **]** | Smaller, larger |
| **Space** and drag, middle or right drag | Move the page |
| Wheel, **Shift** and wheel | Zoom, turn |
| **Home**, **R** | The whole page, straighten |
| **Page Up**, **Page Down**, **Ctrl+N** | Turn pages, new page |
| **Tab** | Show or hide the notebook |

With the lasso, draw around something, then drag it, turn it by the handle on top (**Shift**: 15 degrees at a time), or scale it by a corner. **Enter** or **Escape** puts it down, **Delete** removes it, and **Ctrl+Z** puts it back.

## Notebooks

They are folders in `Documents/Snek Sketches`. Each has a readable `notebook.luau` with its sections and pages, a file for each page in `pages/`, and deleted pages in `trash/`. Pages save themselves a second after the pen stops. A notebook opens in one window at a time, so that two never save over each other.

## Setup on a new machine

Needs Windows with [w64devkit](https://github.com/skeeto/w64devkit) (GCC and Make) and CMake on PATH, Python 3.10 or later, Aseprite, and VS Code with the Luau LSP extension.

```sh
git clone --recursive <this repository>
cd <this folder>
python snek_luau/tools/new_project.py --setup
```

`--setup` checks the toolchain, creates `venv/`, and builds and runs the game once. The first engine build compiles every dependency and takes several minutes.

## Everyday tasks

Open the folder in VS Code and use the tasks: **[Debug] Compile, Build Resources, and Run** after engine or resource changes, **[Debug] Run** for script changes (or F5 in the running game), and **[Test] Run** for the specs.

**[Release] Install** puts the committed version in Windows as an app: see [desktop apps](snek_luau/docs/desktop_apps.md). Debug builds keep notebooks of their own, in `%LOCALAPPDATA%/snek-sketch-debug/notebooks`.
