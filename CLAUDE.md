# Block Game

An original falling-block puzzle game.
`design.txt` is the spec. When a game rule changes, update `design.txt` and the
feature files along with the code.

## Working with the user

- Don't install system packages. Tell the user what to run (e.g. `sudo apt install ...`).
  Julia dependencies go in the project environment (`Project.toml`/`Manifest.toml`);
  ask before adding one, and document it in README.md.
- Tests are high-level Gherkin scenarios. Add or change scenarios for any rule change.
- Commit only when asked.
- Keep it original: no "Tetris" name and no recognizable existing music or artwork.

## Commands

- Set up: `julia --project=. -e 'using Pkg; Pkg.instantiate()'`
- Play: `julia --project=. blockgame.jl`
- Tests: `julia --project=. test/runtests.jl [name filter]`

## Architecture

- `src/dsl/` is BlockDSL (language + headless runtime). `game/` is the game,
  written in the DSL. Game rules belong in `game/`, not in the DSL runtime;
  only add a runtime verb when the game needs a new generic capability.
- `src/backend/sdl.jl` is the only code that touches SDL. The game talks to it
  through `key_down!`, `key_up!`, `update!`, `render!` (a list of `DrawOp`s)
  and the mixer (`sync_audio!`, `render_audio!`).

## Gotchas

- `@verb` rewrites calls at macro-expansion time, so a verb must be defined
  before any DSL code that calls it (a forward call fails with
  `MethodError: no method matching name()`). Order of `include`s in
  `src/BlockGame.jl` and of definitions within a file matters.
- Game variables declared with `@state` are accessed as `game.name`; audio
  settings (`music_on`, `music_volume`, `sfx_on`) are real `Game` fields.
- Step definitions match the step text only (not Given/When/Then), so a Given
  and a Then must not share wording (e.g. Given "the player has N points" vs
  Then "the score is N").
- Feature files: board pictures use `.` empty, `#` locked, `@` falling piece,
  `+` ghost piece (only in the ghost steps);
  rows and columns are 0-based from the top-left. Tests advance time 1 ms at a
  time so timings are exact; action steps clear `game.sounds` first.
- SimpleDirectMediaLayer does not export key codes: use `LibSDL2.SDLK_...`.
- The SDL loop calls `yield()` each frame, so an `@async` task can drive the
  real game (inject events with `SDL_PushEvent`). `Threads.@spawn` drivers hung.
- There is no ImageMagick or xdotool here. To check visuals, render to a hidden
  SDL window with the software renderer, `SDL_RenderReadPixels`, and save with
  `IMG_SavePNG`; then view the PNG.
