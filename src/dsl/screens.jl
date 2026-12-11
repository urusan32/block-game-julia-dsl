# Screens: behaviour as event handlers.

"""
    @screen name begin
        @on enter            expr      # when the screen is entered
        @on press(:a, :b)    expr      # when one of these keys goes down
        @on press(:left; repeat = (170, 50)) expr  # ...and repeats while held
        @on key(k)           expr      # any other key; `k` is the key symbol
        @on draw             expr      # draw the screen
        @every timer_name interval_ms expr   # run expr every interval_ms
    end

Inside handlers, `game` is the current game and verbs need no game argument.
Timers only run while their screen is shown. The interval is re-evaluated
every frame, so it may depend on the game state.
"""
macro screen(name, block)
    body = map(statements(block)) do st
        Meta.isexpr(st, :macrocall) || error("screen $name: expected @on or @every, got $st")
        kind, args = st.args[1], filter(a -> !(a isa LineNumberNode), st.args[2:end])
        if kind === Symbol("@on") && length(args) == 2
            on_handler(args...)
        elseif kind === Symbol("@every") && length(args) == 3
            :(push!(scr.timers, ($(QuoteNode(args[1])), $(handler(args[2])), $(handler(args[3])))))
        else
            error("screen $name: expected `@on trigger action` or `@every name interval action`, got $st")
        end
    end
    esc(quote
        let scr = $Screen(; name = $(QuoteNode(name)))
            $(body...)
            __SPEC__.screens[scr.name] = scr
        end
    end)
end

function on_handler(trigger, action)
    trigger in (:enter, :draw) && return :(scr.$trigger = $(handler(action)))
    kind = Meta.isexpr(trigger, :call) ? trigger.args[1] : nothing
    kind === :press ? call_with(trigger, on_press!, :scr, handler(action)) :
    kind === :key ? :(scr.anykey = $(handler(action, trigger.args[2]))) :
    error("unknown @on trigger $trigger")
end

function on_press!(scr::Screen, action, keys...; repeat = nothing)
    for k in keys
        scr.presses[k] = action
        repeat === nothing || (scr.repeats[k] = repeat)
    end
end

# ---------------------------------------------------------------------------
# Menus

struct MenuItem
    label::String
    show::Function   # game -> the text to draw
    use::Function    # (game, step, entered): Enter (entered, step 1), Left or Right was pressed
end

action_item(label, action) = MenuItem(label, _ -> label, (g, step, entered) -> entered && action(g))

"A setting held in game variable `name`. On/off settings have the range 0:1."
function setting_item(label, name, range)
    function use(g, step, entered)
        v = getproperty(g, name)
        wrap = entered || v isa Bool
        setproperty!(g, name, oftype(v, (wrap ? mod : clamp)(v + step, range)))
    end
    show_value(v) = v isa Bool ? (v ? "ON" : "OFF") : v
    MenuItem(label, g -> "$label: $(show_value(getproperty(g, name)))", use)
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
    settings, items = [], []
    for st in statements(block)
        if Meta.isexpr(st, :(=))
            k, v = st.args
            push!(settings, Expr(:kw, k, k === :back ? handler(v) : v))
        elseif Meta.isexpr(st, :call, 3) && st.args[1] === :(=>)
            push!(items, menu_item(st.args[2], st.args[3]))
        else
            error("menu $name: expected \"LABEL\" => action, got $st")
        end
    end
    esc(:($build_menu!(__SPEC__, $(QuoteNode(name)), [$(items...)]; $(settings...))))
end

function menu_item(label, action)
    kind = Meta.isexpr(action, :call) ? action.args[1] : nothing
    kind in (:toggle, :choose) || return :($action_item($label, $(handler(action))))
    name = action.args[2].args[2]       # the :name in `game.name`
    :($setting_item($label, $name, $(kind === :toggle ? :(0:1) : action.args[3])))
end

function build_menu!(spec::GameSpec, name::Symbol, items; title = "", music = nothing, back = nothing)
    enter(g) = (g.menu_index = 1; music === nothing || play_music(g, music))
    move(step) = g -> (g.menu_index = mod1(g.menu_index + step, length(items)))
    use(step, entered) = g -> items[g.menu_index].use(g, step, entered)
    presses = Dict(:up => move(-1), :down => move(+1),
                   :left => use(-1, false), :right => use(+1, false), :enter => use(+1, true))
    back === nothing || (presses[:escape] = back)
    spec.menus[name] = items
    spec.screens[name] = Screen(; name, enter, presses, draw = g -> draw_menu(g, title, items))
end

"The label of the selected menu item on the current screen."
@verb selected_item() = game.spec.menus[game.screen][game.menu_index].label

@verb function draw_menu(title, items)
    w, h = game.spec.window
    cx = w ÷ 2
    clear_screen()
    text(title, cx, 120; size = 6, color = :title, align = :center)
    for (i, item) in enumerate(items)
        chosen = i == game.menu_index
        label = chosen ? "> $(item.show(game)) <" : item.show(game)
        text(label, cx, 228 + 52i; size = 3, color = chosen ? :accent : :text, align = :center)
    end
    text("UP/DOWN TO CHOOSE   ENTER TO SELECT", cx, h - 60; color = :dim, align = :center)
end
