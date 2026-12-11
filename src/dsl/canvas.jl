# Drawing verbs. They append DrawOps to `game.ops`; a backend paints them.

colorof(g::Game, c::Symbol) = g.spec.palette[c]
colorof(::Game, c::RGB) = c

draw!(g::Game, kind, x, y, w, h, color, tag; text = "") =
    push!(g.ops, DrawOp(kind, round.(Int, (x, y, w, h))..., colorof(g, color), text, tag))

"Fill the whole window."
@verb clear_screen(color = :background) = draw!(game, :rect, 0, 0, game.spec.window..., color, :background)

"A filled rectangle."
@verb rect(x, y, w, h; color = :panel, tag = :ui) = draw!(game, :rect, x, y, w, h, color, tag)

"One square block of a piece (backends add shading)."
@verb block(x, y, size, color; tag = :ui) = draw!(game, :block, x, y, size, size, color, tag)

"""
    text(s, x, y; size = 2, color = :text, align = :left)

Draw text with the built-in pixel font. `size` is the pixel scale (a character
is 6*size wide). With `align = :center`, `x` is the centre of the text.
"""
@verb function text(s, x, y; size = 2, color = :text, align = :left, tag = :ui)
    s = uppercase(string(s))
    w = text_width(s, size)
    left = align === :center ? x - w ÷ 2 : align === :right ? x - w : x
    draw!(game, :text, left, y, size, text_height(size), color, tag; text = s)
end

"Draw the board's blocks and the falling piece with the top-left corner at (x, y)."
@verb function draw_board(x, y; cell = 32, background = :well)
    board = with_piece(game)
    h, w = size(board)
    rect(x, y, w * cell, h * cell; color = background, tag = :play_area)
    for c in findall(!=(0), board)
        block(x + (c[2] - 1) * cell, y + (c[1] - 1) * cell, cell, game.spec.shapes[board[c]].color; tag = :play_area)
    end
end

"""
Outline the cells where the falling piece would land, for a board drawn at
(x, y) with `draw_board`. Cells the piece already covers are left out.
"""
@verb function draw_ghost(x, y; cell = 32, background = :well)
    game.piece === nothing && return
    color = game.spec.shapes[game.piece.shape].color
    for c in setdiff(covered(landing(game)), covered(game.piece))
        left, top = x + (c[2] - 1) * cell, y + (c[1] - 1) * cell
        rect(left + 2, top + 2, cell - 4, cell - 4; color, tag = :ghost)
        rect(left + 4, top + 4, cell - 8, cell - 8; color = background, tag = :ghost)
    end
end

"Draw a piece in its starting rotation, centred on (cx, cy)."
@verb function draw_shape(name::Symbol, cx, cy; cell = 24, tag = :preview)
    shape = game.spec.shapes[shape_index(game.spec, name)]
    lo, hi = bounds(shape.cells)
    for c in findall(shape.cells)
        dy, dx = Tuple(c) .- Tuple(lo + hi + oneunit(c)) ./ 2    # cells from the centre
        block(cx + dx * cell, cy + dy * cell, cell, shape.color; tag)
    end
end
