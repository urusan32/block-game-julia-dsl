# Screens: behaviour as event handlers.

"""
    @screen name begin
        @on enter            expr      # when the screen is entered
        @on press(:a, :b)    expr      # when one of these keys goes down
        @on press(:left; repeat = (170, 50)) expr  # ...and repeats while held
        @on release(:down)   expr      # when a key goes up
        @on key(k)           expr      # any other key; `k` is the key symbol
        @on draw             expr      # draw the screen
        @every timer_name interval_ms expr   # run expr every interval_ms
    end

Inside handlers, `game` is the current game and verbs need no game argument.
Timers only run while their screen is shown. The interval is re-evaluated
every frame, so it may depend on the game state.
"""
macro screen(name, block)
    body = Any[]
    for st in statements(block)
        st isa Expr && st.head === :macrocall ||
            error("screen $name: expected @on or @every, got $st")
        m = st.args[1]
        args = [a for a in st.args[2:end] if !(a isa LineNumberNode)]
        if m === Symbol("@on")
            length(args) == 2 || error("screen $name: @on needs a trigger and an action")
            append!(body, on_handler(args[1], args[2]))
        elseif m === Symbol("@every")
            length(args) == 3 || error("screen $name: @every needs a name, an interval and an action")
            tname = args[1] isa QuoteNode ? args[1] : QuoteNode(args[1])
            push!(body, :(push!(scr.timers, ($tname, $(handler(args[2])), $(handler(args[3]))))))
        else
            error("screen $name: unknown statement $m")
        end
    end
    esc(quote
        let scr = $Screen($(QuoteNode(name)))
            $(body...)
            $add_screen!(__SPEC__, scr)
        end
    end)
end

function on_handler(trigger, action)
    trigger === :enter && return [:(push!(scr.enter, $(handler(action))))]
    trigger === :draw && return [:(scr.draw = $(handler(action)))]
    trigger isa Expr && trigger.head === :call || error("unknown @on trigger $trigger")
    kind = trigger.args[1]
    keys, kws = call_args(trigger)
    out = Any[]
    if kind === :press
        for k in keys
            push!(out, :(scr.presses[$k] = $(handler(action))))
            for (kw, v) in kws
                kw === :repeat || error("unknown press option $kw")
                push!(out, :(scr.repeats[$k] = $v))
            end
        end
    elseif kind === :release
        for k in keys
            push!(out, :(scr.releases[$k] = $(handler(action))))
        end
    elseif kind === :key
        length(keys) == 1 && keys[1] isa Symbol || error("use @on key(k) with a variable name")
        push!(out, :(scr.anykey = $(handler(action, keys[1]))))
    else
        error("unknown @on trigger $kind")
    end
    out
end

# ---------------------------------------------------------------------------
# Menus

struct MenuItem
    label::String
    kind::Symbol                 # :action, :toggle or :choose
    action::Union{Nothing,Function}
    get::Union{Nothing,Function}
    set::Union{Nothing,Function}
    range::UnitRange{Int}
end

struct Menu
    title::String
    items::Vector{MenuItem}
    back::Union{Nothing,Function}
end

"""
    @menu name begin
        title = "OPTIONS"
        music = :menu_theme                 # optional
        "START"        => start_game()      # an action
        "MUSIC"        => toggle(game.music_on)          # an on/off setting
        "VOLUME"       => choose(game.music_volume, 0:10) # a number setting
        back = goto(:main_menu)             # what Esc does (optional)
    end

A screen with a vertical list. Up/Down choose (wrapping), Enter selects.
Settings change with Left/Right; Enter also flips on/off settings and steps
number settings upward, wrapping round at the end.
"""
macro menu(name, block)
    title = ""
    music = nothing
    back = nothing
    items = Any[]
    for st in statements(block)
        if st isa Expr && st.head === :(=)
            k, v = st.args
            k === :title ? (title = v) :
            k === :music ? (music = v) :
            k === :back ? (back = handler(v)) : error("menu $name: unknown setting $k")
        elseif st isa Expr && st.head === :call && st.args[1] === :(=>)
            push!(items, menu_item(st.args[2], st.args[3]))
        else
            error("menu $name: expected \"LABEL\" => action, got $st")
        end
    end
    esc(:($build_menu!(__SPEC__, $(QuoteNode(name)), $title, $music,
                       $MenuItem[$(items...)], $back)))
end

function menu_item(label, action)
    setter(lv) = Expr(:->, Expr(:tuple, :game, :v), with_game(:($lv = v)))
    if action isa Expr && action.head === :call && action.args[1] === :toggle
        lv = action.args[2]
        :($MenuItem($label, :toggle, nothing, $(handler(lv)), $(setter(lv)), 0:1))
    elseif action isa Expr && action.head === :call && action.args[1] === :choose
        lv, range = action.args[2], action.args[3]
        :($MenuItem($label, :choose, nothing, $(handler(lv)), $(setter(lv)), $range))
    else
        :($MenuItem($label, :action, $(handler(action)), nothing, nothing, 0:0))
    end
end

function adjust!(g::Game, item::MenuItem, step::Int, wrap::Bool)
    if item.kind === :toggle
        item.set(g, !item.get(g))
    elseif item.kind === :choose
        v = item.get(g) + step
        lo, hi = first(item.range), last(item.range)
        v = wrap ? (v > hi ? lo : v < lo ? hi : v) : clamp(v, lo, hi)
        item.set(g, v)
    end
end

menu_value(g::Game, item::MenuItem) =
    item.kind === :toggle ? (item.get(g) ? "ON" : "OFF") :
    item.kind === :choose ? string(item.get(g)) : ""

function build_menu!(spec::GameSpec, name::Symbol, title, music, items, back)
    menu = Menu(title, items, back)
    spec.menus[name] = menu
    scr = Screen(name)
    sel(g) = get(g.menu_index, name, 1)
    push!(scr.enter, g -> begin
        g.menu_index[name] = 1
        music === nothing || play_music(g, music)
    end)
    n = length(items)
    scr.presses[:up] = g -> (g.menu_index[name] = mod1(sel(g) - 1, n))
    scr.presses[:down] = g -> (g.menu_index[name] = mod1(sel(g) + 1, n))
    scr.presses[:left] = g -> adjust!(g, items[sel(g)], -1, false)
    scr.presses[:right] = g -> adjust!(g, items[sel(g)], +1, false)
    scr.presses[:enter] = g -> begin
        item = items[sel(g)]
        item.kind === :action ? item.action(g) : adjust!(g, item, +1, true)
    end
    back === nothing || (scr.presses[:escape] = back)
    scr.draw = g -> draw_menu(g, menu, sel(g))
    add_screen!(spec, scr)
end

"The label of the selected menu item on the current screen."
@verb function selected_item()
    menu = game.spec.menus[game.screen]
    menu.items[get(game.menu_index, game.screen, 1)].label
end

function draw_menu(g::Game, menu::Menu, sel::Int)
    w, h = g.spec.window
    cx = w ÷ 2
    clear_screen(g)
    text(g, menu.title, cx, 120; size = 6, color = :title, align = :center)
    y = 280
    for (i, item) in enumerate(menu.items)
        label = item.kind === :action ? item.label : "$(item.label): $(menu_value(g, item))"
        if i == sel
            label = "> " * label * " <"
        end
        text(g, label, cx, y; size = 3, color = i == sel ? :accent : :text, align = :center)
        y += 52
    end
    text(g, "UP/DOWN TO CHOOSE   ENTER TO SELECT", cx, h - 60; size = 2, color = :dim, align = :center)
    nothing
end
