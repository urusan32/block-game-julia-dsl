"""
    BlockDSL

A small domain specific language for writing falling-block puzzle games.

The DSL has three layers:

* **Declarations** describe the fixed parts of a game: the board (`@board`),
  the pieces drawn as ASCII art (`@piece`), the randomizer (`@randomizer`),
  rotation kicks (`@kicks`), the gravity table (`@gravity`), line-clear points
  (`@line_points`), colours (`@palette`), game variables (`@state`) and audio
  (`@tune`, `@sound`).
* **Behaviour** is written as screens (`@screen`, `@menu`) that react to events
  with `@on` (key presses, releases, entering, drawing) and `@every` (timers).
* **Verbs** (`move_piece`, `rotate_piece`, `lock_piece`, `goto`, `sfx`, `text`,
  ...) are the actions available inside behaviour code. Inside any DSL block the
  current game is implicit: writing `move_piece(1, 0)` really calls
  `move_piece(game, 1, 0)`. Games can add their own verbs with `@verb`.

The runtime is headless: it never touches the screen or speakers directly.
Drawing produces a list of draw operations and sound effects are queued, so a
backend (see `src/backend/sdl.jl`) or a test can consume them.
"""
module BlockDSL

using Random

include("context.jl")
include("synth.jl")
include("spec.jl")
include("font.jl")
include("runtime.jl")
include("canvas.jl")
include("highscores.jl")
include("screens.jl")
include("mixer.jl")

# Every runtime verb is part of the public language.
for v in VERBS
    @eval export $v
end

export Game, GameSpec, new_session, key_down!, key_up!, update!, render!,
       @blockgame, @palette, @board, @piece, @randomizer, @kicks, @gravity,
       @line_points, @state, @verb, @screen, @menu, @tune, @sound, @start_screen,
       Mixer, sync_audio!, render_audio!

end # module
