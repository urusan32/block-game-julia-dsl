"""
    BlockGame

An original falling-block puzzle game. The rules, screens and music are written
in the BlockDSL language (see `src/dsl/`) in the files under `game/`. The
SDL backend in `src/backend/sdl.jl` shows it in a window and plays the audio.
"""
module BlockGame

include("dsl/BlockDSL.jl")
using .BlockDSL

# The game, written in the DSL.
const GAME_DIR = joinpath(@__DIR__, "..", "game")

@blockgame title = "Block Game" window = (640, 720)
include(joinpath(GAME_DIR, "pieces.jl"))
include(joinpath(GAME_DIR, "rules.jl"))
include(joinpath(GAME_DIR, "audio.jl"))
include(joinpath(GAME_DIR, "screens.jl"))

"The game's specification, built from the declarations above."
spec() = __SPEC__

include("backend/sdl.jl")

"""
    main(; scores_path)

Open the game window and play until the player exits.
"""
function main(; scores_path::AbstractString = joinpath(pwd(), "scores.txt"))
    game = new_session(__SPEC__; scores_path)
    SDLBackend.run(game)
end

# Play a little while the package is precompiled, so that everything is already
# compiled when a real game first needs it.
let game = new_session(__SPEC__; scores_path = ""), mixer = Mixer()
    for key in (:enter, :left, :z, :x, :down, :space, :p, :p)
        key_down!(game, key)
        update!(game, 1000)
        key_up!(game, key)
        render!(game)
        sync_audio!(mixer, game)
        render_audio!(mixer, zeros(Float32, 735), 1)
    end
end

end # module
