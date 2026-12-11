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
Base.@kwdef mutable struct Screen
    name::Symbol
    enter::Function = Returns(nothing)
    draw::Function = Returns(nothing)
    anykey::Function = Returns(nothing)
    presses::Dict{Symbol,Function} = Dict()
    repeats::Dict{Symbol,Tuple{Int,Int}} = Dict()   # key => (delay ms, interval ms)
    timers::Vector{Tuple{Symbol,Function,Function}} = []  # (name, interval, body)
end

Base.@kwdef mutable struct GameSpec
    title::String
    window::Tuple{Int,Int} = (640, 480)
    width::Int = 10
    height::Int = 20
    shapes::Vector{Shape} = []
    kicks::Vector{Int} = [0]
    gravity::Vector{Pair{Int,Int}} = []      # from this level => ms per tick
    line_points::Dict{Int,Int} = Dict()
    palette::Dict{Symbol,RGB} = Dict()
    state::Function = () -> Dict{Symbol,Any}()  # makes the starting game variables
    screens::Dict{Symbol,Screen} = Dict()
    start_screen::Symbol = :none
    tunes::Dict{Symbol,Track} = Dict()
    sounds::Dict{Symbol,Track} = Dict()
    menus::Dict{Symbol,Any} = Dict()         # menu items, by screen name
end

function shape_index(spec::GameSpec, name::Symbol)
    i = findfirst(s -> s.name === name, spec.shapes)
    i === nothing && error("no piece called $name")
    i
end

# Declarations fill in the `__SPEC__` of the module that is using the DSL.

"""
    @blockgame title = "My Game" window = (640, 720)

Start a game definition. Must come before any other declaration in the module.
`window` is the logical size of the drawing area in pixels.
"""
macro blockgame(args...)
    esc(:(const __SPEC__ = $GameSpec(; $((Expr(:kw, a.args...) for a in args)...))))
end

"""
    @board width = 10 height = 20
"""
macro board(args...)
    esc(Expr(:block, (:(__SPEC__.$(a.args[1]) = $(a.args[2])) for a in args)...))
end

function parse_shape(name::Symbol, color::AbstractString, art::AbstractString)
    rows = split(art)
    n = length(rows)
    all(length(r) == n for r in rows) || error("piece $name must be drawn in a square box")
    cells = [rows[i][j] == '#' for i in 1:n, j in 1:n]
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
    esc(:(push!(__SPEC__.shapes, $parse_shape($(QuoteNode(name)), $color, $art))))
end

"""
    @kicks 0 -1 +1 -2 +2

Column offsets tried, in order, when a rotated piece does not fit.
"""
macro kicks(offsets...)
    esc(:(__SPEC__.kicks = [$(offsets...)]))
end

"""
    @gravity(0 => 800, 10 => 80, 16 => 50)

Milliseconds per gravity tick. Each entry applies from its level up to the
next entry, and the last one to every level above.
"""
macro gravity(pairs...)
    esc(:(__SPEC__.gravity = [$(pairs...)]))
end

"""
    @line_points 1 => 100 2 => 300

Base points for clearing a number of lines at once.
"""
macro line_points(pairs...)
    esc(:(__SPEC__.line_points = Dict($(pairs...))))
end

"""
    @palette begin
        background = "#000000"
        text = "#ffffff"
    end

Named colours, usable as `color = :text` in drawing verbs.
"""
macro palette(block)
    esc(:(__SPEC__.palette = Dict($(named_pairs(v -> :($parse_color($v)), block)...))))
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
    esc(:(__SPEC__.state = () -> Dict{Symbol,Any}($(named_pairs(identity, block)...))))
end

"`@start_screen name`: the screen shown when the game starts."
macro start_screen(name)
    esc(:(__SPEC__.start_screen = $(QuoteNode(name))))
end
