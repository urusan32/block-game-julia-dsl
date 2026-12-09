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

mutable struct ActivePiece
    shape::Int
    cells::BitMatrix
    row::Int   # board row of the top-left of the rotation box (may be < 1)
    col::Int   # board column of the top-left of the rotation box
end

"""
A running game session. Fields are runtime state; game variables declared
with `@state` are stored in `vars` but read and written like fields
(`game.score`).
"""
mutable struct Game
    spec::GameSpec
    screen::Symbol
    board::Matrix{Int}          # 0 = empty, otherwise the index of the shape
    piece::Union{Nothing,ActivePiece}
    bag::Vector{Int}            # upcoming pieces from the randomizer
    forced::Vector{Int}         # pieces dealt before the randomizer (for tests)
    rng::AbstractRNG
    held::Set{Symbol}
    repeat_key::Union{Nothing,Symbol}
    repeat_elapsed::Int
    repeat_next::Int
    timers::Dict{Symbol,Int}
    menu_index::Dict{Symbol,Int}
    vars::Dict{Symbol,Any}
    sounds::Vector{Symbol}      # sound effects waiting to be played
    music::Union{Nothing,Symbol}
    music_on::Bool
    music_volume::Int           # 0-10
    sfx_on::Bool
    ops::Vector{DrawOp}         # the last frame drawn
    running::Bool
    scores_path::String
    high_scores::Vector{ScoreEntry}
end

function Base.getproperty(g::Game, s::Symbol)
    hasfield(Game, s) && return getfield(g, s)
    vars = getfield(g, :vars)
    haskey(vars, s) || error("unknown game variable '$s' (declare it with @state)")
    vars[s]
end

function Base.setproperty!(g::Game, s::Symbol, v)
    hasfield(Game, s) && return setfield!(g, s, convert(fieldtype(Game, s), v))
    vars = getfield(g, :vars)
    haskey(vars, s) || error("unknown game variable '$s' (declare it with @state)")
    vars[s] = v
end

"""
    new_session(spec; scores_path, rng)

Create a game session and enter the start screen.
"""
function new_session(spec::GameSpec; scores_path::AbstractString = "scores.txt",
                     rng::AbstractRNG = Random.default_rng())
    g = Game(spec, :none, zeros(Int, spec.height, spec.width), nothing, Int[], Int[], rng,
             Set{Symbol}(), nothing, 0, 0, Dict(), Dict(),
             Dict{Symbol,Any}(k => f() for (k, f) in spec.state),
             Symbol[], nothing, true, 7, true, DrawOp[], true,
             String(scores_path), ScoreEntry[])
    g.high_scores = load_scores(g.scores_path)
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
    if haskey(scr.presses, key)
        if haskey(scr.repeats, key)
            g.repeat_key = key
            g.repeat_elapsed = 0
            g.repeat_next = scr.repeats[key][1]
        end
        scr.presses[key](g)
    elseif scr.anykey !== nothing
        scr.anykey(g, key)
    end
    nothing
end

"A key went up."
function key_up!(g::Game, key::Symbol)
    key in g.held || return
    delete!(g.held, key)
    g.repeat_key === key && (g.repeat_key = nothing)
    scr = current_screen(g)
    haskey(scr.releases, key) && scr.releases[key](g)
    nothing
end

"Release every held key (for example when the window loses focus)."
release_all!(g::Game) = foreach(k -> key_up!(g, k), collect(g.held))

"Advance the game clock by `dt` milliseconds."
function update!(g::Game, dt::Integer)
    scr = current_screen(g)
    if (k = g.repeat_key) !== nothing
        delay, every = scr.repeats[k]
        g.repeat_elapsed += dt
        while g.repeat_key === k && g.screen === scr.name && g.repeat_elapsed >= g.repeat_next
            g.repeat_next += every
            scr.presses[k](g)
        end
    end
    for (name, interval, body) in scr.timers
        g.screen === scr.name || break
        iv = interval(g)
        acc = get(g.timers, name, 0) + dt
        if acc >= iv
            # Fire at most once per update; keep the remainder so timing stays exact.
            g.timers[name] = min(acc - iv, iv - 1)
            body(g)
        else
            g.timers[name] = acc
        end
    end
    nothing
end

"Draw the current screen. Returns the list of draw operations."
function render!(g::Game)
    empty!(g.ops)
    scr = current_screen(g)
    scr.draw === nothing || scr.draw(g)
    g.ops
end

# ---------------------------------------------------------------------------
# Verbs: flow and audio

"Switch to another screen and run its `@on enter` handlers."
@verb function goto(name::Symbol)
    haskey(game.spec.screens, name) || error("no screen called $name")
    game.screen = name
    game.repeat_key = nothing
    for f in game.spec.screens[name].enter
        f(game)
        game.screen === name || break
    end
    nothing
end

"End the program."
@verb quit() = (game.running = false; nothing)

"Is `key` being held down?"
@verb held(key::Symbol) = key in game.held

"Play a sound effect (unless sound effects are switched off)."
@verb function sfx(name::Symbol)
    haskey(game.spec.sounds, name) || error("no sound called $name")
    game.sfx_on && push!(game.sounds, name)
    nothing
end

"Start looping a tune. Does nothing if it is already playing."
@verb function play_music(name::Symbol)
    haskey(game.spec.tunes, name) || error("no tune called $name")
    game.music = name
    nothing
end

@verb stop_music() = (game.music = nothing; nothing)

"The tune actually audible now, or `nothing`."
@verb music_playing() = game.music_on && game.music_volume > 0 ? game.music : nothing

"Restart a timer declared with `@every`."
@verb restart_timer(name::Symbol) = (game.timers[name] = 0; nothing)

# ---------------------------------------------------------------------------
# Verbs: rules from the declarations

"Gravity interval in milliseconds for a level (from `@gravity`)."
@verb function gravity_ms(level::Integer)
    table = game.spec.gravity
    for (levels, ms) in table
        level in levels && return ms
    end
    level > last(table[end].first) ? table[end].second : table[1].second
end

"Base points for clearing `n` lines at once (from `@line_points`)."
@verb line_points(n::Integer) = get(game.spec.line_points, n, 0)

# ---------------------------------------------------------------------------
# Verbs: the board and pieces

"Remove every block from the board."
@verb clear_board() = (fill!(game.board, 0); game.piece = nothing; nothing)

"Forget the upcoming pieces and start a fresh randomizer bag."
@verb reset_randomizer() = (empty!(game.bag); nothing)

function refill!(g::Game)
    isempty(g.bag) && append!(g.bag, shuffle(g.rng, collect(eachindex(g.spec.shapes))))
end

"Take the next piece kind from the queue."
function deal!(g::Game)
    isempty(g.forced) || return popfirst!(g.forced)
    refill!(g)
    popfirst!(g.bag)
end

"The kind of piece that comes next (as a Symbol)."
@verb function next_shape()
    isempty(game.forced) || return game.spec.shapes[game.forced[1]].name
    refill!(game)
    game.spec.shapes[game.bag[1]].name
end

"The kind of the falling piece, or `nothing`."
@verb current_shape() = game.piece === nothing ? nothing : game.spec.shapes[game.piece.shape].name

"Board cells (row, col) covered by `cells` placed with its box at (row, col)."
function covered(cells::AbstractMatrix{Bool}, row::Int, col::Int)
    [(row + i - 1, col + j - 1) for i in axes(cells, 1), j in axes(cells, 2) if cells[i, j]]
end

"Would `cells` fit with its box at (row, col)? Walls, floor, top and stack all block."
function fits(g::Game, cells::AbstractMatrix{Bool}, row::Int, col::Int)
    h, w = size(g.board)
    for (r, c) in covered(cells, row, col)
        (1 <= r <= h && 1 <= c <= w && g.board[r, c] == 0) || return false
    end
    true
end

"""
Where a shape starts: its blocks touch the top row and are horizontally
centred (rounding to the left).
"""
function spawn_position(g::Game, cells::BitMatrix)
    rows = findall(any(cells; dims = 2)[:])
    cols = findall(any(cells; dims = 1)[:])
    width = length(cols)
    target = 1 + (size(g.board, 2) - width) ÷ 2
    (1 - (first(rows) - 1), target - (first(cols) - 1))
end

"""
Release the next piece at the top. If the centred position is blocked, try
column offsets 0, -1, +1, -2, +2, ... until every column has been tried.
Returns `false` if the piece could not be placed anywhere.
"""
@verb function spawn_piece()
    k = deal!(game)
    cells = game.spec.shapes[k].cells
    row, col = spawn_position(game, cells)
    w = size(game.board, 2)
    for d in 0:w, off in (d == 0 ? (0,) : (-d, d))
        if fits(game, cells, row, col + off)
            game.piece = ActivePiece(k, copy(cells), row, col + off)
            return true
        end
    end
    game.piece = nothing
    false
end

"Move the falling piece by (rows, columns) if it fits. Returns whether it moved."
@verb function move_piece(dr::Integer, dc::Integer)
    p = game.piece
    p === nothing && return false
    fits(game, p.cells, p.row + dr, p.col + dc) || return false
    p.row += dr
    p.col += dc
    true
end

"""
Rotate the falling piece `:cw` or `:ccw`. If it does not fit, try the `@kicks`
column offsets in order. Returns whether it rotated.
"""
@verb function rotate_piece(dir::Symbol)
    p = game.piece
    p === nothing && return false
    turned = dir === :cw ? rotr90(p.cells) : dir === :ccw ? rotl90(p.cells) : error("rotate :cw or :ccw")
    for dc in game.spec.kicks
        if fits(game, turned, p.row, p.col + dc)
            p.cells = BitMatrix(turned)
            p.col += dc
            return true
        end
    end
    false
end

"Move the falling piece straight down as far as it goes. Returns the rows moved."
@verb function drop_to_floor()
    n = 0
    while move_piece(1, 0)
        n += 1
    end
    n
end

"Can the falling piece move down one more row?"
@verb can_fall() = game.piece !== nothing && fits(game, game.piece.cells, game.piece.row + 1, game.piece.col)

"""
Fix the falling piece into the stack, clear full rows (rows above move down)
and return the number of rows cleared.
"""
@verb function lock_piece()
    p = game.piece
    p === nothing && return 0
    for (r, c) in covered(p.cells, p.row, p.col)
        game.board[r, c] = p.shape
    end
    game.piece = nothing
    clear_full_rows!(game.board)
end

function clear_full_rows!(board::Matrix{Int})
    h = size(board, 1)
    keep = [r for r in 1:h if !all(!=(0), @view board[r, :])]
    cleared = h - length(keep)
    if cleared > 0
        board[(cleared+1):h, :] = board[keep, :]
        board[1:cleared, :] .= 0
    end
    cleared
end
