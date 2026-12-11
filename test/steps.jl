# Step definitions for the Block Game features.
#
# Board pictures: one line per row, '.' empty, '#' a locked block, '@' a block
# of the falling piece, '+' a block of the ghost piece (in the ghost steps).
# Rows and columns are counted from 0, top-left.

using Random
using BlockGame
using BlockGame.BlockDSL
using BlockGame.BlockDSL: deal!, covered, fits, ActivePiece, shape_index,
                          Mixer, sync_audio!, render_audio!

const SPEC = BlockGame.spec()

function new_world()
    w = World()
    w.dir = mktempdir()
    w.scores = joinpath(w.dir, "scores.txt")
    w.rng = Xoshiro(20261209)
    w.game = nothing        # created lazily so Given steps can prepare the scores file
    w
end

"The game for this scenario, created on first use (at the main menu)."
function game(w::World)
    w.game === nothing && (w.game = new_session(SPEC; scores_path = w.scores, rng = w.rng))
    w.game
end

const KEY_NAMES = Dict("Left" => :left, "Right" => :right, "Up" => :up, "Down" => :down,
                       "Space" => :space, "Enter" => :enter, "Esc" => :escape,
                       "Backspace" => :backspace)

function key(name::AbstractString)
    haskey(KEY_NAMES, name) && return KEY_NAMES[name]
    length(name) == 1 && isletter(name[1]) && return Symbol(lowercase(name))
    error("unknown key name '$name'")
end

"Advance the game clock one millisecond at a time."
advance!(g, ms) = for _ in 1:ms
    update!(g, 1)
end

"Actions start with a clean list of sounds, so Then steps see only theirs."
action!(g) = empty!(g.sounds)

shape(name) = shape_index(SPEC, Symbol(name))

function picture(g)
    h, wd = size(g.board)
    rows = [[g.board[r, c] == 0 ? '.' : '#' for c in 1:wd] for r in 1:h]
    if g.piece !== nothing
        for c in covered(g.piece)
            rows[c[1]][c[2]] = '@'
        end
    end
    String.(rows)
end

pic_lines(doc) = [strip(l) for l in split(doc, '\n') if !isempty(strip(l))]

function set_rows!(g, lines, first_row)
    for (i, line) in enumerate(lines)
        length(line) == size(g.board, 2) || error("row '$line' should be $(size(g.board, 2)) wide")
        for (c, ch) in enumerate(line)
            ch in ".#" || error("use '.' and '#' to set up the board")
            g.board[first_row + i - 1, c] = ch == '#' ? shape(:T) : 0
        end
    end
    p = g.piece
    p === nothing || fits(g, p) ||
        error("the board set up overlaps the falling piece")
end

function compare_rows(actual, expected, what)
    expect(actual == expected,
           () -> "$what differ.\n  expected:\n    " * join(expected, "\n    ") *
                 "\n  actual:\n    " * join(actual, "\n    "))
end

"Rows (0-based) covered by the falling piece."
function piece_cells(g)
    expect(g.piece !== nothing, "there is no falling piece")
    [(r - 1, c - 1) for (r, c) in Tuple.(covered(g.piece))]
end

texts(g) = (render!(g); [op.text for op in g.ops if op.kind === :text])
screen_name(s) = Symbol(replace(lowercase(s), " " => "_"))

# ---------------------------------------------------------------------------
# Setting up

@step "the game is running" w -> game(w)

@step "the game is at the main menu" w -> expect(game(w).screen === :main_menu, "not at the main menu")

@step "the piece sequence is (.+)" (w, list) -> begin
    append!(game(w).forced, [shape(strip(s)) for s in split(list, ",")])
end

@step "the starting level is (\\d+)" (w, n) -> (game(w).start_level = parse(Int, n))

@step "a new game has started" w -> begin
    g = game(w)
    BlockGame.start_game(g)
    action!(g)
end

@step "the player has cleared (\\d+) lines" (w, n) -> begin
    g = game(w)
    g.lines = parse(Int, n)
    g.level = g.start_level + g.lines ÷ 10
end

@step "the player has (\\d+) points" (w, n) -> (game(w).score = parse(Int, n))

@step "the bottom rows of the board are:" w -> begin
    g = game(w)
    lines = pic_lines(w.arg)
    set_rows!(g, lines, size(g.board, 1) - length(lines) + 1)
end

@step "the top rows of the board are:" w -> set_rows!(game(w), pic_lines(w.arg), 1)

@step "the bottom (\\d+) rows are full except column 0" (w, n) -> begin
    g = game(w)
    set_rows!(g, fill("." * "#"^(size(g.board, 2) - 1), parse(Int, n)), size(g.board, 1) - parse(Int, n) + 1)
end

@step "there is no falling piece" w -> (game(w).piece = nothing)

@step "an? (\\w) piece is falling" (w, s) -> begin
    g = game(w)
    g.piece = nothing
    pushfirst!(g.forced, shape(s))
    expect(spawn_piece(g), "could not place the piece")
end

@step "an I piece is falling upright in column 0" w -> begin
    g = game(w)
    cells = rotr90(SPEC.shapes[shape(:I)].cells)   # blocks in box column 3
    g.piece = ActivePiece(shape(:I), cells, CartesianIndex(0, -2))
    expect(fits(g, g.piece), "the upright I piece does not fit")
end

@step "the piece is moved down until it rests on the stack" w -> begin
    g = game(w)
    drop_to_floor(g)
    restart_timer(g, :gravity)
end

@step "the scores file contains:" w -> write(w.scores, w.arg * "\n")

@step "there is no scores file" w -> rm(w.scores; force = true)

# ---------------------------------------------------------------------------
# Actions

@step "the player presses (\\w+)" (w, k) -> begin
    g = game(w)
    action!(g)
    key_down!(g, key(k))
    key_up!(g, key(k))
end

@step "the player presses (\\w+) (\\d+) times" (w, k, n) -> begin
    g = game(w)
    action!(g)
    for _ in 1:parse(Int, n)
        key_down!(g, key(k))
        key_up!(g, key(k))
    end
end

@step "the player holds (\\w+)" (w, k) -> (action!(game(w)); key_down!(game(w), key(k)))

@step "the player releases (\\w+)" (w, k) -> key_up!(game(w), key(k))

@step "the player holds (\\w+) for (\\d+) ms" (w, k, ms) -> begin
    g = game(w)
    action!(g)
    key_down!(g, key(k))
    advance!(g, parse(Int, ms))
    key_up!(g, key(k))
end

@step "the player types \"(\\w+)\"" (w, s) -> begin
    g = game(w)
    for ch in s
        key_down!(g, Symbol(lowercase(ch)))
        key_up!(g, Symbol(lowercase(ch)))
    end
end

@step "(\\d+) ms pass(?:es)?" (w, ms) -> (action!(game(w)); advance!(game(w), parse(Int, ms)))

@step "the piece falls until it locks" w -> begin
    g = game(w)
    action!(g)
    board = copy(g.board)
    for _ in 1:100_000
        (g.board != board || g.screen !== :playing) && return
        update!(g, 1)
    end
    error("the piece never locked")
end

@step "the next piece is released" w -> begin
    g = game(w)
    action!(g)
    spawn_piece(g) || BlockGame.end_game(g)
end

@step "the game ends with a score of (\\d+) at level (\\d+)" (w, s, l) -> begin
    g = game(w)
    BlockGame.start_game(g)
    g.score = parse(Int, s)
    g.level = parse(Int, l)
    action!(g)
    BlockGame.end_game(g)
end

@step "(\\d+) pieces are dealt" (w, n) -> (w.dealt = [deal!(game(w)) for _ in 1:parse(Int, n)])

# ---------------------------------------------------------------------------
# Checks: board and pieces

@step "the board is (\\d+) columns wide and (\\d+) rows tall" (w, c, r) ->
    expect(size(game(w).board) == (parse(Int, r), parse(Int, c)), "board is $(size(game(w).board))")

@step "the board has no locked blocks" w -> expect(all(==(0), game(w).board), "the board has blocks")

@step "the bottom rows are:" w -> begin
    exp = pic_lines(w.arg)
    act = picture(game(w))
    compare_rows(act[end-length(exp)+1:end], exp, "bottom rows")
end

@step "the top rows are:" w -> begin
    exp = pic_lines(w.arg)
    compare_rows(picture(game(w))[1:length(exp)], exp, "top rows")
end

"The board cells where the ghost piece is drawn, read from the draw operations."
function ghost_cells(g)
    render!(g)
    ghost = filter(op -> op.tag === :ghost, g.ops)
    isempty(ghost) && return []
    area = g.ops[findfirst(op -> op.tag === :play_area, g.ops)]
    cell = area.w ÷ size(g.board, 2)
    unique(((op.y - area.y) ÷ cell + 1, (op.x - area.x) ÷ cell + 1) for op in ghost)
end

@step "the bottom rows with the ghost piece are:" w -> begin
    g = game(w)
    rows = collect.(picture(g))
    for (r, c) in ghost_cells(g)
        expect(rows[r][c] == '.', "the ghost piece is drawn over a block at row $(r - 1), column $(c - 1)")
        rows[r][c] = '+'
    end
    exp = pic_lines(w.arg)
    compare_rows(String.(rows)[end-length(exp)+1:end], exp, "bottom rows")
end

@step "no ghost piece is shown" w -> expect(isempty(ghost_cells(game(w))), "a ghost piece is drawn")

@step "the ghost piece is drawn in the falling piece's color" w -> begin
    g = game(w)
    render!(g)
    i = findfirst(op -> op.tag === :ghost, g.ops)
    expect(i !== nothing, "no ghost piece is drawn")
    expect(g.ops[i].color == SPEC.shapes[g.piece.shape].color, "the ghost piece is another color")
end

@step "the falling piece is an? (\\w) piece" (w, s) ->
    expect(current_shape(game(w)) === Symbol(s), "the falling piece is $(current_shape(game(w)))")

@step "the next piece is an? (\\w) piece" (w, s) ->
    expect(next_shape(game(w)) === Symbol(s), "the next piece is $(next_shape(game(w)))")

@step "the next piece is shown beside the play area" w -> begin
    g = game(w)
    render!(g)
    expect(any(op -> op.tag === :preview, g.ops), "no next piece is drawn")
end

@step "the next piece is hidden" w -> begin
    g = game(w)
    render!(g)
    expect(!any(op -> op.tag === :preview, g.ops), "the next piece is drawn")
end

@step "the falling piece's top row is (\\d+)" (w, r) -> begin
    top = minimum(first, piece_cells(game(w)))
    expect(top == parse(Int, r), "the falling piece's top row is $top")
end

@step "the falling piece covers columns (\\d+)-(\\d+)" (w, a, b) -> begin
    cols = extrema(last, piece_cells(game(w)))
    expect(cols == (parse(Int, a), parse(Int, b)), "the falling piece covers columns $(cols[1])-$(cols[2])")
end

@step "every group of 7 pieces contains each shape once" w -> begin
    for (i, group) in enumerate(Iterators.partition(w.dealt, 7))
        expect(sort(group) == 1:7, "group $i was $([SPEC.shapes[k].name for k in group])")
    end
end

@step "the pieces are not always in the same order" w -> begin
    groups = collect(Iterators.partition(w.dealt, 7))
    expect(length(unique(groups)) > 1, "every group came out in the same order")
end

# ---------------------------------------------------------------------------
# Checks: scoring and speed

@step "the score is (\\d+)" (w, n) -> expect(game(w).score == parse(Int, n), "the score is $(game(w).score)")
@step "the level is (\\d+)" (w, n) -> expect(game(w).level == parse(Int, n), "the level is $(game(w).level)")
@step "the lines cleared count is (\\d+)" (w, n) ->
    expect(game(w).lines == parse(Int, n), "the lines cleared count is $(game(w).lines)")

@step "the gravity interval is (\\d+) ms" (w, n) -> begin
    iv = BlockGame.tick_interval(game(w))
    expect(iv == parse(Int, n), "the gravity interval is $iv ms")
end

# ---------------------------------------------------------------------------
# Checks: screens

@step "the screen is \"(.+)\"" (w, s) ->
    expect(game(w).screen === screen_name(s), "the screen is $(game(w).screen)")

@step "the screen shows \"(.+)\"" (w, s) -> begin
    t = texts(game(w))
    expect(any(x -> occursin(s, x), t), "\"$s\" is not shown. Shown: $(join(t, " | "))")
end

@step "the screen does not show \"(.+)\"" (w, s) ->
    expect(!any(x -> occursin(s, x), texts(game(w))), "\"$s\" is shown")

@step "the play area is (shown|hidden)" (w, s) -> begin
    g = game(w)
    render!(g)
    shown = any(op -> op.tag === :play_area, g.ops)
    expect(shown == (s == "shown"), "the play area is $(shown ? "shown" : "hidden")")
end

@step "the selected menu item is \"(.+)\"" (w, s) ->
    expect(selected_item(game(w)) == s, "the selected item is $(selected_item(game(w)))")

@step "the game has exited" w -> expect(!game(w).running, "the game is still running")

@step "music is (on|off)" (w, s) -> expect(game(w).music_on == (s == "on"), "music is $(game(w).music_on ? "on" : "off")")
@step "sound effects are (on|off)" (w, s) -> expect(game(w).sfx_on == (s == "on"), "sound effects are $(game(w).sfx_on)")
@step "the music volume is (\\d+)" (w, n) ->
    expect(game(w).music_volume == parse(Int, n), "the music volume is $(game(w).music_volume)")

# ---------------------------------------------------------------------------
# Checks: high scores

@step "the high score list is empty" w -> expect(isempty(game(w).high_scores), "the list has $(length(game(w).high_scores)) entries")

@step "the high score list is:" w -> begin
    rows = w.arg[2:end]
    act = [[e.initials, string(e.score), string(e.level)] for e in game(w).high_scores]
    expect(act == rows, () -> "the high score list is:\n    " * join(join.(act, " "), "\n    "))
end

@step "place (\\d+) is highlighted" (w, n) ->
    expect(game(w).highlight == parse(Int, n), "the highlighted place is $(game(w).highlight)")

@step "the initials entered so far are \"(\\w*)\"" (w, s) ->
    expect(game(w).initials == s, "the initials are \"$(game(w).initials)\"")

@step "the scores file contains exactly:" w -> begin
    exp = pic_lines(w.arg)
    act = isfile(w.scores) ? pic_lines(read(w.scores, String)) : String[]
    compare_rows(act, exp, "scores file lines")
end

# ---------------------------------------------------------------------------
# Checks: audio

@step "the sound \"(\\w+)\" plays" (w, s) ->
    expect(Symbol(s) in game(w).sounds, "sounds played: $(game(w).sounds)")

@step "the sound \"(\\w+)\" does not play" (w, s) ->
    expect(!(Symbol(s) in game(w).sounds), "sounds played: $(game(w).sounds)")

@step "no sound plays" w -> expect(isempty(game(w).sounds), "sounds played: $(game(w).sounds)")

@step "the music playing is \"(\\w+)\"" (w, s) ->
    expect(music_playing(game(w)) === Symbol(s), "the music playing is $(music_playing(game(w)))")

@step "no music is playing" w -> expect(music_playing(game(w)) === nothing, "$(music_playing(game(w))) is playing")

@step "the tune \"(\\w+)\" uses only square and triangle waves" (w, s) -> begin
    waves = [v.wave for v in SPEC.tunes[Symbol(s)].voices]
    expect(all(in((:square, :triangle)), waves), "the tune uses $waves")
end

@step "the tune \"(\\w+)\" makes sound without clipping" (w, s) -> begin
    g = game(w)
    play_music(g, Symbol(s))
    g.music_on = true
    g.music_volume = 10
    m = Mixer(44100)
    sync_audio!(m, g)
    buf = zeros(Float32, 44100 * 4)
    render_audio!(m, buf, 10)
    peak = maximum(abs, buf)
    expect(0.1 < peak < 1.0, "peak level of $s is $peak")
end

@step "every sound effect makes sound without clipping" w -> begin
    for (name, _) in SPEC.sounds
        g = game(w)
        g.sfx_on = true
        stop_music(g)
        empty!(g.sounds)
        sfx(g, name)
        m = Mixer(44100)
        sync_audio!(m, g)
        buf = zeros(Float32, 2 * 44100)
        render_audio!(m, buf, 0)
        peak = maximum(abs, buf)
        expect(0.05 < peak < 1.0, "peak level of sound $name is $peak")
        expect(isempty(m.effects), "sound $name lasts more than two seconds")
    end
end
