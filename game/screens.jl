# Block Game: screens and controls.

@palette begin
    background = "#12132a"
    panel      = "#1d1f40"
    well       = "#0a0b1c"
    frame      = "#4a4f8c"
    text       = "#e8e9f7"
    dim        = "#8489b8"
    accent     = "#ffd23f"
    title      = "#6fe3c9"
end

const BOARD_X = 40
const BOARD_Y = 40
const CELL = 32
const SIDE_X = 400

# ---------------------------------------------------------------------------
# Menus

@menu main_menu begin
    title = "BLOCK GAME"
    music = :menu_theme
    "START"       => start_game()
    "HIGH SCORES" => goto(:high_scores)
    "OPTIONS"     => goto(:options)
    "EXIT"        => quit()
end

@menu options begin
    title = "OPTIONS"
    music = :menu_theme
    "MUSIC"          => toggle(game.music_on)
    "MUSIC VOLUME"   => choose(game.music_volume, 0:10)
    "SOUND EFFECTS"  => toggle(game.sfx_on)
    "STARTING LEVEL" => choose(game.start_level, 0:9)
    "BACK"           => goto(:main_menu)
    back = goto(:main_menu)
end

@start_screen main_menu

# ---------------------------------------------------------------------------
# Playing

"The play area (unless hidden), the next piece, score, level and lines."
@verb function draw_game(show_play_area::Bool)
    clear_screen()
    rect(BOARD_X - 6, BOARD_Y - 6, 10CELL + 12, 20CELL + 12; color = :frame)
    if show_play_area
        draw_board(BOARD_X, BOARD_Y; cell = CELL)
    else
        rect(BOARD_X, BOARD_Y, 10CELL, 20CELL; color = :well)
    end

    text("NEXT", SIDE_X, BOARD_Y; size = 3, color = :dim)
    rect(SIDE_X, BOARD_Y + 34, 200, 120; color = :panel)
    show_play_area && draw_shape(next_shape(), SIDE_X + 100, BOARD_Y + 94; cell = 28)

    for (i, (label, value)) in enumerate((("SCORE", game.score), ("LEVEL", game.level), ("LINES", game.lines)))
        y = BOARD_Y + 200 + (i - 1) * 100
        text(label, SIDE_X, y; size = 3, color = :dim)
        text(string(value), SIDE_X, y + 34; size = 4)
    end
end

@screen playing begin
    @on enter play_music(:game_theme)

    @on press(:left;  repeat = (SHIFT_DELAY_MS, SHIFT_REPEAT_MS)) shift(-1)
    @on press(:right; repeat = (SHIFT_DELAY_MS, SHIFT_REPEAT_MS)) shift(+1)
    @on press(:z) turn(:ccw)
    @on press(:x, :up) turn(:cw)
    @on press(:space) hard_drop()
    @on press(:escape, :p) goto(:paused)

    @every gravity tick_interval() gravity_tick()

    @on draw draw_game(true)
end

@screen paused begin
    @on press(:escape, :p) goto(:playing)
    @on press(:q) goto(:main_menu)

    @on draw begin
        draw_game(false)
        rect(BOARD_X + 20, 260, 10CELL - 40, 180; color = :panel)
        text("PAUSED", BOARD_X + 5CELL, 290; size = 5, color = :accent, align = :center)
        text("ESC OR P: RESUME", BOARD_X + 5CELL, 360; size = 2, align = :center)
        text("Q: QUIT TO MENU", BOARD_X + 5CELL, 390; size = 2, align = :center)
    end
end

# ---------------------------------------------------------------------------
# Game over and high scores

@screen game_over begin
    @on enter begin
        game.entering = qualifies_for_high_score(game.score)
        game.initials = ""
    end

    @on key(k) begin
        if !game.entering
            k in (:enter, :escape) && goto(:main_menu)
        elseif length(string(k)) == 1 && 'a' <= string(k)[1] <= 'z'
            length(game.initials) < 3 && (game.initials *= uppercase(string(k)))
        elseif k === :backspace
            game.initials = chop(game.initials)
        elseif k === :enter && length(game.initials) == 3
            game.highlight = record_high_score(game.initials, game.score, game.level)
            goto(:high_scores)
        end
    end

    @on draw begin
        draw_game(true)
        cx = BOARD_X + 5CELL
        rect(BOARD_X, 200, 10CELL, 300; color = :panel)
        text("GAME OVER", cx, 230; size = 4, color = :accent, align = :center)
        text("SCORE", cx, 290; size = 2, color = :dim, align = :center)
        text(string(game.score), cx, 315; size = 3, align = :center)
        if game.entering
            text("NEW HIGH SCORE!", cx, 370; size = 2, color = :title, align = :center)
            text("ENTER INITIALS", cx, 395; size = 2, color = :dim, align = :center)
            text(rpad(game.initials, 3, '_'), cx, 425; size = 4, color = :accent, align = :center)
        else
            text("PRESS ENTER", cx, 420; size = 2, color = :dim, align = :center)
        end
    end
end

@screen high_scores begin
    @on enter play_music(:menu_theme)
    @on press(:enter, :escape) begin
        game.highlight = 0
        goto(:main_menu)
    end

    @on draw begin
        clear_screen()
        w = game.spec.window[1]
        text("HIGH SCORES", w ÷ 2, 70; size = 5, color = :title, align = :center)
        cols = (110, 190, 440, 530)
        y = 160
        for (x, h) in zip(cols, ("#", "NAME", "SCORE", "LEVEL"))
            text(h, x, y; size = 2, color = :dim, align = :right)
        end
        for i in 1:10
            y = 160 + 40i
            color = i == game.highlight ? :accent : :text
            text(string(i), cols[1], y; size = 3, color = color, align = :right)
            if i <= length(game.high_scores)
                e = game.high_scores[i]
                text(e.initials, cols[2], y; size = 3, color = color, align = :right)
                text(string(e.score), cols[3], y; size = 3, color = color, align = :right)
                text(string(e.level), cols[4], y; size = 3, color = color, align = :right)
            else
                text("---", cols[2], y; size = 3, color = :dim, align = :right)
            end
        end
        text("ENTER OR ESC: MAIN MENU", w ÷ 2, 660; size = 2, color = :dim, align = :center)
    end
end
