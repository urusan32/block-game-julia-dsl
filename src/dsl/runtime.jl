# The runtime: game state, the event loop entry points and the engine verbs.

"One drawing instruction. Backends turn these into pixels."
struct DrawOp
    kind::Symbol      # :rect, :block or :text
    x::Int
    y::Int
    w::Int            # for :text, the pixel scale
    h::Int
    color::RGB
    text::String
    tag::Symbol       # what the op belongs to, e.g. :play_area
end

struct ScoreEntry
    initials::String
    score::Int
    level::Int
end

"A piece on the board. Pieces never change: moving one makes a new one."
struct ActivePiece
    shape::Int
    cells::BitMatrix          # the rotation box
    at::CartesianIndex{2}     # box cell `c` covers board cell `at + c`
end

"""
A running game session. Fields are runtime state; game variables declared
with `@state` are stored in `vars` but read and written like fields
(`game.score`).
"""
Base.@kwdef mutable struct Game
    spec::GameSpec
    rng::AbstractRNG
    scores_path::String
    high_scores::Vector{ScoreEntry}
    screen::Symbol = :none
    board::Matrix{Int} = zeros(Int, spec.height, spec.width)  # 0 = empty, otherwise the index of the shape
    piece::Union{Nothing,ActivePiece} = nothing
    bag::Vector{Int} = []       # upcoming pieces from the randomizer
    forced::Vector{Int} = []    # pieces dealt before the randomizer (for tests)
    held::Set{Symbol} = Set()
    repeat_key::Union{Nothing,Symbol} = nothing
    repeat_in::Int = 0          # ms until the held key repeats
    timers::Dict{Symbol,Int} = Dict()
    menu_index::Int = 1
    vars::Dict{Symbol,Any} = spec.state()
    sounds::Vector{Symbol} = [] # sound effects waiting to be played
    music::Union{Nothing,Symbol} = nothing
    music_on::Bool = true
    music_volume::Int = 7       # 0-10
    sfx_on::Bool = true
    ops::Vector{DrawOp} = []    # the last frame drawn
    running::Bool = true
end

"The game variables, checked to include `s`."
function vars_with(g::Game, s::Symbol)
    vars = getfield(g, :vars)
    haskey(vars, s) || error("unknown game variable '$s' (declare it with @state)")
    vars
end

Base.getproperty(g::Game, s::Symbol) = hasfield(Game, s) ? getfield(g, s) : vars_with(g, s)[s]
Base.setproperty!(g::Game, s::Symbol, v) =
    hasfield(Game, s) ? setfield!(g, s, convert(fieldtype(Game, s), v)) : (vars_with(g, s)[s] = v)

"""
    new_session(spec; scores_path, rng)

Create a game session and enter the start screen.
"""
function new_session(spec::GameSpec; scores_path = "scores.txt", rng = Random.default_rng())
    g = Game(; spec, rng, scores_path, high_scores = load_scores(scores_path))
    goto(g, spec.start_screen)
    g
end

current_screen(g::Game) = g.spec.screens[g.screen]

# ---------------------------------------------------------------------------
# Events. Backends (and tests) drive the game only through these functions.

"A key went down. Keys are symbols: :left, :enter, :space, :a, ..."
function key_down!(g::Game, key::Symbol)
    key in g.held && return          # ignore auto-repeat from the OS
    push!(g.held, key)
    scr = current_screen(g)
    haskey(scr.presses, key) || return scr.anykey(g, key)
    if haskey(scr.repeats, key)
        g.repeat_key = key
        g.repeat_in = scr.repeats[key][1]
    end
    scr.presses[key](g)
end

"A key went up."
function key_up!(g::Game, key::Symbol)
    delete!(g.held, key)
    g.repeat_key === key && (g.repeat_key = nothing)
end

"Release every held key (for example when the window loses focus)."
release_all!(g::Game) = foreach(k -> key_up!(g, k), collect(g.held))

"Advance the game clock by `dt` milliseconds."
function update!(g::Game, dt::Integer)
    scr = current_screen(g)
    g.repeat_in -= dt
    while (k = g.repeat_key) !== nothing && g.repeat_in <= 0
        g.repeat_in += scr.repeats[k][2]
        scr.presses[k](g)
    end
    for (name, interval, body) in scr.timers
        g.screen === scr.name || break
        iv = interval(g)
        elapsed = get(g.timers, name, 0) + dt
        # Fire at most once per update; keep the remainder so timing stays exact.
        g.timers[name] = elapsed < iv ? elapsed : min(elapsed - iv, iv - 1)
        elapsed < iv || body(g)
    end
end

"Draw the current screen. Returns the list of draw operations."
function render!(g::Game)
    empty!(g.ops)
    current_screen(g).draw(g)
    g.ops
end

# ---------------------------------------------------------------------------
# Verbs: flow and audio

"Switch to another screen and run its `@on enter` handler."
@verb function goto(name::Symbol)
    screen = game.spec.screens[name]
    game.screen = name
    game.repeat_key = nothing
    screen.enter(game)
end

"End the program."
@verb quit() = (game.running = false)

"Is `key` being held down?"
@verb held(key::Symbol) = key in game.held

"Play a sound effect (unless sound effects are switched off)."
@verb function sfx(name::Symbol)
    haskey(game.spec.sounds, name) || error("no sound called $name")
    game.sfx_on && push!(game.sounds, name)
end

"Start looping a tune. Does nothing if it is already playing."
@verb function play_music(name::Symbol)
    haskey(game.spec.tunes, name) || error("no tune called $name")
    game.music = name
end

@verb stop_music() = (game.music = nothing)

"The tune actually audible now, or `nothing`."
@verb music_playing() = game.music_on && game.music_volume > 0 ? game.music : nothing

"Restart a timer declared with `@every`."
@verb restart_timer(name::Symbol) = (game.timers[name] = 0)

# ---------------------------------------------------------------------------
# Verbs: rules from the declarations

"Gravity interval in milliseconds for a level (from `@gravity`)."
@verb gravity_ms(level::Integer) = last(ms for (from, ms) in game.spec.gravity if from <= level)

"Base points for clearing `n` lines at once (from `@line_points`)."
@verb line_points(n::Integer) = get(game.spec.line_points, n, 0)

# ---------------------------------------------------------------------------
# Verbs: the board and pieces

"Remove every block from the board."
@verb clear_board() = (fill!(game.board, 0); game.piece = nothing)

"Forget the upcoming pieces and start a fresh randomizer bag."
@verb reset_randomizer() = empty!(game.bag)

"""
The queue the next piece comes from. Every 7 pieces (one for each shape) are
a shuffled bag holding each shape once.
"""
function upcoming!(g::Game)
    isempty(g.forced) || return g.forced
    isempty(g.bag) && (g.bag = shuffle(g.rng, eachindex(g.spec.shapes)))
    g.bag
end

"Take the next piece kind from the queue."
deal!(g::Game) = popfirst!(upcoming!(g))

"The kind of piece that comes next (as a Symbol)."
@verb next_shape() = game.spec.shapes[first(upcoming!(game))].name

"The kind of the falling piece, or `nothing`."
@verb current_shape() = game.piece === nothing ? nothing : game.spec.shapes[game.piece.shape].name

"The top-left and bottom-right corners of the blocks in `cells`."
bounds(cells) = reduce(min, findall(cells)), reduce(max, findall(cells))

"The board cells a piece covers."
covered(p::ActivePiece) = [p.at + c for c in findall(p.cells)]

"The piece shifted by (rows, columns), and optionally turned."
shifted(p::ActivePiece, dr, dc; cells = p.cells) = ActivePiece(p.shape, cells, p.at + CartesianIndex(dr, dc))

"Would the piece fit on the board? Everything outside the board counts as solid."
fits(g::Game, p::ActivePiece) = all(c -> get(g.board, Tuple(c), 1) == 0, covered(p))

"The board with the falling piece stamped onto it."
function with_piece(g::Game)
    board = copy(g.board)
    g.piece === nothing || (board[covered(g.piece)] .= g.piece.shape)
    board
end

"""
Put the falling piece in the first of these places that fits. Returns whether
one did. Moving, rotating and spawning are all this search.
"""
function place_first!(g::Game, places)
    for p in places
        fits(g, p) && (g.piece = p; return true)
    end
    false
end

"""
Release the next piece at the top: its blocks touch the top row and are
horizontally centred (rounding to the left). If that position is blocked, try
column offsets 0, -1, +1, -2, +2, ... until every column has been tried.
Returns `false` if the piece could not be placed anywhere.
"""
@verb function spawn_piece()
    shape = deal!(game)
    cells = game.spec.shapes[shape].cells
    lo, hi = bounds(cells)
    w = size(game.board, 2)
    left = 1 + (w - (hi[2] - lo[2] + 1)) ÷ 2
    start = ActivePiece(shape, cells, CartesianIndex(1, left) - lo)
    game.piece = nothing
    place_first!(game, (shifted(start, 0, dc) for dc in sort(collect(-w:w); by = abs)))
end

"Move the falling piece by (rows, columns) if it fits. Returns whether it moved."
@verb move_piece(dr::Integer, dc::Integer) =
    game.piece !== nothing && place_first!(game, (shifted(game.piece, dr, dc),))

"""
Rotate the falling piece `:cw` or `:ccw`. If it does not fit, try the `@kicks`
column offsets in order. Returns whether it rotated.
"""
@verb function rotate_piece(dir::Symbol)
    p = game.piece
    p === nothing && return false
    cells = dir === :cw ? rotr90(p.cells) : rotl90(p.cells)
    place_first!(game, (shifted(p, 0, dc; cells) for dc in game.spec.kicks))
end

"Where the falling piece would end up if dropped straight down, or `nothing`."
function landing(g::Game)
    p = g.piece
    p === nothing && return nothing
    while (below = shifted(p, 1, 0); fits(g, below))
        p = below
    end
    p
end

"Move the falling piece straight down as far as it goes. Returns the rows moved."
@verb function drop_to_floor()
    from, to = game.piece, landing(game)
    to === nothing && return 0
    game.piece = to
    to.at[1] - from.at[1]
end

"""
Fix the falling piece into the stack, clear full rows (rows above move down)
and return the number of rows cleared.
"""
@verb function lock_piece()
    board = with_piece(game)
    h, w = size(board)
    kept = board[any.(==(0), eachrow(board)), :]
    cleared = h - size(kept, 1)
    game.board = [zeros(Int, cleared, w); kept]
    game.piece = nothing
    cleared
end
