# Declarations: the static description of a game.

const RGB = NTuple{3,UInt8}

function parse_color(s::AbstractString)
    m = match(r"^#([0-9a-fA-F]{2})([0-9a-fA-F]{2})([0-9a-fA-F]{2})$", s)
    m === nothing && error("colours are written \"#rrggbb\", got \"$s\"")
    Tuple(parse(UInt8, x; base = 16) for x in m.captures)::RGB
end

struct Shape
    name::Symbol
    color::RGB
    cells::BitMatrix   # the starting rotation, in a square box
end

"Handlers for one screen. Built by `@screen` and `@menu`."
mutable struct Screen
    name::Symbol
    enter::Vector{Function}
    presses::Dict{Symbol,Function}
    repeats::Dict{Symbol,Tuple{Int,Int}}   # key => (delay ms, interval ms)
    releases::Dict{Symbol,Function}
    anykey::Union{Nothing,Function}
    timers::Vector{Tuple{Symbol,Function,Function}}  # (name, interval, body)
    draw::Union{Nothing,Function}
end
Screen(name::Symbol) = Screen(name, Function[], Dict(), Dict(), Dict(), nothing, [], nothing)

mutable struct GameSpec
    title::String
    window::Tuple{Int,Int}
    width::Int
    height::Int
    shapes::Vector{Shape}
    randomizer::Symbol
    kicks::Vector{Int}
    gravity::Vector{Pair{UnitRange{Int},Int}}
    line_points::Dict{Int,Int}
    palette::Dict{Symbol,RGB}
    state::Vector{Pair{Symbol,Function}}
    screens::Dict{Symbol,Screen}
    start_screen::Symbol
    tunes::Dict{Symbol,Tune}
    sounds::Dict{Symbol,Sound}
    menus::Dict{Symbol,Any}      # menu definitions, by screen name
end

GameSpec(title, window) = GameSpec(title, window, 10, 20, Shape[], :bag, [0], [], Dict(),
                                   Dict(), [], Dict(), :none, Dict(), Dict(), Dict())

function shape_index(spec::GameSpec, name::Symbol)
    i = findfirst(s -> s.name === name, spec.shapes)
    i === nothing && error("no piece called $name")
    i
end

add_tune!(spec::GameSpec, name, t) = (spec.tunes[name] = t; nothing)
add_sound!(spec::GameSpec, name, s) = (spec.sounds[name] = s; nothing)
add_screen!(spec::GameSpec, s::Screen) = (spec.screens[s.name] = s; nothing)

"""
    @blockgame title = "My Game" window = (640, 720)

Start a game definition. Must come before any other declaration in the module.
`window` is the logical size of the drawing area in pixels.
"""
macro blockgame(args...)
    d = kwdict(args)
    :(const $(esc(:__SPEC__)) = GameSpec($(esc(d[:title])), $(esc(get(d, :window, :((640, 480)))))))
end

"""
    @board width = 10 height = 20
"""
macro board(args...)
    d = kwdict(args)
    quote
        $(spec_ref()).width = $(esc(d[:width]))
        $(spec_ref()).height = $(esc(d[:height]))
        nothing
    end
end

function parse_shape(name::Symbol, color::AbstractString, art::AbstractString)
    rows = [strip(l) for l in split(art, '\n') if !isempty(strip(l))]
    n = length(rows)
    all(length(r) == n for r in rows) || error("piece $name must be drawn in a square box")
    cells = BitMatrix([rows[i][j] == '#' for i in 1:n, j in 1:n])
    any(cells) || error("piece $name has no blocks")
    Shape(name, parse_color(color), cells)
end

"""
    @piece T "#c77dff" \"\"\"
        .#.
        ###
        ...
    \"\"\"

Declare a piece. The drawing is its starting rotation inside its rotation box
(`#` is a block, `.` is empty). Rotating turns the whole box a quarter turn.
"""
macro piece(name, color, art)
    :(push!($(spec_ref()).shapes, parse_shape($(QuoteNode(name)), $(esc(color)), $(esc(art)))))
end

"""
    @randomizer bag

How the piece order is chosen. `bag`: every group of N consecutive pieces
(N = number of piece kinds) holds each kind once, in shuffled order.
"""
macro randomizer(kind)
    kind === :bag || error("only the bag randomizer is supported")
    :($(spec_ref()).randomizer = $(QuoteNode(kind)))
end

"""
    @kicks 0 -1 +1 -2 +2

Column offsets tried, in order, when a rotated piece does not fit.
"""
macro kicks(offsets...)
    :($(spec_ref()).kicks = Int[$(map(esc, offsets)...)])
end

"""
    @gravity begin
        0 => 800
        10:12 => 80
        16 => 50
    end

Milliseconds per gravity tick by level. Levels past the end of the table use
the last entry.
"""
macro gravity(block)
    pairs = map(statements(block)) do st
        st isa Expr && st.head === :call && st.args[1] === :(=>) || error("expected level => ms")
        :(to_range($(esc(st.args[2]))) => $(esc(st.args[3])))
    end
    :($(spec_ref()).gravity = Pair{UnitRange{Int},Int}[$(pairs...)])
end
to_range(x::Integer) = x:x
to_range(r::UnitRange) = r

"""
    @line_points 1 => 100 2 => 300

Base points for clearing a number of lines at once.
"""
macro line_points(pairs...)
    :($(spec_ref()).line_points = Dict{Int,Int}($(map(esc, pairs)...)))
end

"""
    @palette begin
        background = "#000000"
        text = "#ffffff"
    end

Named colours, usable as `color = :text` in drawing verbs.
"""
macro palette(block)
    sets = map(statements(block)) do st
        :($(spec_ref()).palette[$(QuoteNode(st.args[1]))] = parse_color($(esc(st.args[2]))))
    end
    Expr(:block, sets..., nothing)
end

"""
    @state begin
        score = 0
        name = ""
    end

Game variables with their starting values. They are read and written in DSL
code as `game.score`. Defaults are evaluated each time a session starts.
"""
macro state(block)
    sets = map(statements(block)) do st
        st isa Expr && st.head === :(=) || error("expected name = default")
        :(push!($(spec_ref()).state, $(QuoteNode(st.args[1])) => () -> $(esc(st.args[2]))))
    end
    Expr(:block, sets..., nothing)
end

"`@start_screen name`: the screen shown when the game starts."
macro start_screen(name)
    :($(spec_ref()).start_screen = $(QuoteNode(name)))
end
