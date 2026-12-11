# Block Game

An original falling-block puzzle game, written in Julia through a small
domain specific language (BlockDSL) made for it. `design.txt` is the game
design; this file covers setting up, playing and the code layout.

## Setting up

You need Julia 1.10 or newer (developed with 1.13). Everything else comes
from the project environment in this directory:

| File           | Purpose                                              |
|----------------|------------------------------------------------------|
| `Project.toml` | The `BlockGame` package and its dependencies         |
| `Manifest.toml`| Exact versions of every dependency (reproducible)    |

Dependencies:

- **SimpleDirectMediaLayer.jl**: Julia bindings to SDL2 for the window, the
  keyboard and audio output. SDL2 itself is downloaded by Julia as a binary
  artifact (`SDL2_jll`), so no system SDL install is needed.
- **Random** (Julia standard library): shuffles the piece bag.

Install them once:

```sh
julia --project=. -e 'using Pkg; Pkg.instantiate()'
```

To add a dependency later, use `julia --project=. -e 'using Pkg; Pkg.add("Name")'`;
this updates both `Project.toml` and `Manifest.toml`.

## Playing

```sh
julia --project=. blockgame.jl
# or
./blockgame
```

The first start takes a little longer while Julia precompiles the game.
If no audio device is available the game runs silently.

Controls: Left/Right move, Down soft drop, Space hard drop, Z / X (or Up)
rotate, Esc or P pause (Q quits to the menu while paused). In menus, Up/Down
choose, Enter selects, Esc goes back; Left/Right change option values.

While a piece falls, a ghost piece (an outline in the piece's color) shows
where a hard drop would land it.

High scores are saved in `scores.txt` next to `blockgame.jl` (ignored by git).

## Tests

The tests are Gherkin scenarios in `features/*.feature`, run by a small
Gherkin runner in `test/gherkin.jl` with step definitions in `test/steps.jl`:

```sh
julia --project=. test/runtests.jl            # all scenarios
julia --project=. test/runtests.jl Pausing    # only scenarios whose name contains "Pausing"
```

`julia --project=. -e 'using Pkg; Pkg.test()'` runs the same suite. The game
runtime is headless, so the tests need no display or sound card.

## Code layout

```
blockgame.jl, blockgame   launchers
src/BlockGame.jl          the package: loads the DSL, the game and the backend
src/dsl/                  BlockDSL, the language and its runtime
  context.jl                implicit `game` context and @verb
  spec.jl                   declarations: @board @piece @kicks @gravity ...
  runtime.jl                game state, events, board and piece verbs
  screens.jl                @screen / @on / @every, @menu
  canvas.jl, font.jl        drawing verbs and the built-in pixel font
  synth.jl, mixer.jl        @tune / @sound notation and the chiptune synth
  highscores.jl             scores.txt reading and writing
src/backend/sdl.jl        SDL2 window, input, drawing and audio
game/                     the game, written in BlockDSL
  pieces.jl                 board, pieces, kicks
  rules.jl                  gravity table, scoring, locking, levels
  screens.jl                menus, playing, paused, game over, high scores
  audio.jl                  the two themes and the sound effects
features/                 Gherkin scenarios
test/                     Gherkin runner and step definitions
```

## BlockDSL in brief

A game is a set of declarations plus screens that react to events. Inside DSL
code the current game is implicit: `move_piece(0, -1)` is really
`move_piece(game, 0, -1)`, and game variables are `game.score` and so on.

```julia
@piece T "#b388eb" """
    .#.
    ###
    ...
"""

@kicks 0 -1 +1 -2 +2

@verb function hard_drop()
    rows = drop_to_floor()
    game.score += 2 * rows
    settle()
end

@screen playing begin
    @on press(:left; repeat = (170, 50)) shift(-1)
    @on press(:space) hard_drop()
    @on press(:escape, :p) goto(:paused)
    @every gravity tick_interval() gravity_tick()
    @on draw draw_game(true)
end

@menu options begin
    title = "OPTIONS"
    "MUSIC"          => toggle(game.music_on)
    "STARTING LEVEL" => choose(game.start_level, 0:9)
    back = goto(:main_menu)
end

@tune menu_theme bpm = 100 begin
    square("f5/4 a5 c6/2 ...", gain = 0.15)
    triangle("f3/4 c4 a3 c4 ...", gain = 0.35)
end
```

A verb must be defined (with `@verb`) before DSL code that calls it, because
calls are rewritten when the macro expands. The docstrings in `src/dsl/` have
the details of each construct.
