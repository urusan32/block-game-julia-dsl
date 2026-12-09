# Drawing verbs. They append DrawOps to `game.ops`; a backend paints them.

colorof(g::Game, c::Symbol) = get(g.spec.palette, c) do
    error("no palette colour called $c")
end
colorof(::Game, c::AbstractString) = parse_color(c)
colorof(::Game, c::RGB) = c

"Fill the whole window."
@verb function clear_screen(color = :background)
    w, h = game.spec.window
    push!(game.ops, DrawOp(:rect, 0, 0, w, h, colorof(game, color), "", :background))
    nothing
end

"A filled rectangle."
@verb function rect(x, y, w, h; color = :panel, tag::Symbol = :ui)
    push!(game.ops, DrawOp(:rect, round(Int, x), round(Int, y), round(Int, w), round(Int, h),
                           colorof(game, color), "", tag))
    nothing
end

"One square block of a piece (backends add shading)."
@verb function block(x, y, size, color; tag::Symbol = :ui)
    push!(game.ops, DrawOp(:block, round(Int, x), round(Int, y), round(Int, size), round(Int, size),
                           colorof(game, color), "", tag))
    nothing
end

"""
    text(s, x, y; size = 2, color = :text, align = :left)

Draw text with the built-in pixel font. `size` is the pixel scale (a character
is 6*size wide). With `align = :center`, `x` is the centre of the text.
"""
@verb function text(s, x, y; size::Integer = 2, color = :text, align::Symbol = :left, tag::Symbol = :ui)
    s = uppercase(string(s))
    x0 = align === :center ? x - text_width(s, size) ÷ 2 :
         align === :right ? x - text_width(s, size) : x
    push!(game.ops, DrawOp(:text, round(Int, x0), round(Int, y), size, text_height(size),
                           colorof(game, color), s, tag))
    nothing
end

"Draw the board's blocks and the falling piece with the top-left corner at (x, y)."
@verb function draw_board(x, y; cell::Integer = 32, background = :well)
    h, w = size(game.board)
    rect(x, y, w * cell, h * cell; color = background, tag = :play_area)
    for r in 1:h, c in 1:w
        k = game.board[r, c]
        k == 0 && continue
        block(x + (c - 1) * cell, y + (r - 1) * cell, cell, game.spec.shapes[k].color; tag = :play_area)
    end
    p = game.piece
    if p !== nothing
        col = game.spec.shapes[p.shape].color
        for (r, c) in covered(p.cells, p.row, p.col)
            r >= 1 && block(x + (c - 1) * cell, y + (r - 1) * cell, cell, col; tag = :play_area)
        end
    end
    nothing
end

"Draw a piece in its starting rotation, centred on (cx, cy)."
@verb function draw_shape(name::Symbol, cx, cy; cell::Integer = 24, tag::Symbol = :preview)
    s = game.spec.shapes[shape_index(game.spec, name)]
    rows = findall(any(s.cells; dims = 2)[:])
    cols = findall(any(s.cells; dims = 1)[:])
    x0 = cx - length(cols) * cell / 2
    y0 = cy - length(rows) * cell / 2
    for i in rows, j in cols
        s.cells[i, j] || continue
        block(x0 + (j - cols[1]) * cell, y0 + (i - rows[1]) * cell, cell, s.color; tag = tag)
    end
    nothing
end
