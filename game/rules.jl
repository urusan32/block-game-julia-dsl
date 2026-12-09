# Block Game: scoring, speed and the life of a piece.

# Milliseconds per gravity tick, by level.
@gravity begin
    0 => 800
    1 => 720
    2 => 630
    3 => 550
    4 => 470
    5 => 380
    6 => 300
    7 => 220
    8 => 130
    9 => 100
    10:12 => 80
    13:15 => 70
    16 => 50          # and every level above
end

# Points for clearing lines at once, before the level multiplier.
@line_points 1 => 100 2 => 300 3 => 500 4 => 800

const SOFT_DROP_MS = 50
const SHIFT_DELAY_MS = 170
const SHIFT_REPEAT_MS = 50

@state begin
    score = 0
    level = 0
    lines = 0
    start_level = 0     # option
    initials = ""       # being typed on the game over screen
    entering = false    # typing initials for a new high score?
    highlight = 0       # rank of the newest high score, to highlight it
end

@verb function end_game()
    stop_music()
    sfx(:game_over)
    goto(:game_over)
end

@verb function shift(dc)
    move_piece(0, dc) && sfx(:move)
end

@verb function turn(dir)
    rotate_piece(dir) && sfx(:rotate)
end

"Lock the piece, score any cleared lines and release the next piece."
@verb function settle()
    cleared = lock_piece()
    if cleared == 0
        sfx(:lock)
    else
        # Scored at the level before the clear.
        game.score += line_points(cleared) * (game.level + 1)
        game.lines += cleared
        sfx(cleared == 4 ? :quad_clear : :line_clear)
        new_level = game.start_level + game.lines ÷ 10
        if new_level > game.level
            game.level = new_level
            sfx(:level_up)
        end
    end
    restart_timer(:gravity)
    spawn_piece() || end_game()
end

"One gravity tick: fall a row, or lock if the piece cannot fall."
@verb function gravity_tick()
    if move_piece(1, 0)
        held(:down) && (game.score += 1)     # soft drop: 1 point per row
    else
        settle()
    end
end

@verb function hard_drop()
    rows = drop_to_floor()
    game.score += 2 * rows                  # hard drop: 2 points per row
    settle()
end

"Time between gravity ticks right now. Holding Down makes it a soft drop."
@verb function tick_interval()
    normal = gravity_ms(game.level)
    held(:down) ? min(SOFT_DROP_MS, normal) : normal
end

"Begin a new game at the starting level."
@verb function start_game()
    clear_board()
    reset_randomizer()
    game.score = 0
    game.lines = 0
    game.level = game.start_level
    restart_timer(:gravity)
    goto(:playing)
    spawn_piece() || end_game()
end
