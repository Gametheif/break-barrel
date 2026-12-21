# Break Barrel

A western first-person shooter with break-action shotguns, made in Godot 4.8. Every run is a new canyon.

## Set up a new computer (once)

1. Install [Godot 4.8](https://godotengine.org/download) (the standard version, not .NET).
   On Windows you can run `winget install GodotEngine.GodotEngine` instead.
2. Install [GitHub Desktop](https://desktop.github.com) and sign in with the GitHub account that owns this repository.
3. In GitHub Desktop: **File > Clone repository**, pick `break-barrel`, press **Clone**.

## Play

- **Windows:** double-click `play.bat` in the project folder. It gets the newest version if Git is installed,
  prepares the files the first time, then starts the game.
- **Mac or Linux (or if play.bat can't find Godot):** open Godot, press **Import**, choose `project.godot`
  in the project folder, then press F5.

**Slow computer?** On the title screen (or press Esc while playing) pick **Low** or **Ultra low** next to GRAPHICS. The game
restarts by itself when you change to or from High, and remembers your choice.

## Get the newest version

In GitHub Desktop press **Fetch origin**, then **Pull origin**.

## Save changes you made on another computer

In GitHub Desktop write a short summary, press **Commit to main**, then **Push origin**. Pull before you start
working, so two computers don't change the same thing at the same time.

## What is in here

- `scripts/`, `shaders/`, `sounds/`, `audio/`: the game. `CLAUDE.md` explains how it is built and tested.
- `docs/PROJECT_NOTES.md`: what has been made so far, what is planned, and the wishes the game is built on.
- `web/index.html`: the first version of the game, plays in a browser.
- `sounds/CREDITS.txt`: where the library sounds come from.
