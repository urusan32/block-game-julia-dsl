# The implicit game context.
#
# DSL code never mentions the game object when calling a verb. Macros pass
# behaviour code through `with_game`, which rewrites every call to a known verb
# so the game is passed as the first argument:
#
#     move_piece(1, 0)            ->  move_piece(game, 1, 0)
#     text("HI", 10, 10; size=2)  ->  text(game, "HI", 10, 10; size=2)
#
# The variable `game` is bound by the handler functions the macros generate,
# so DSL code may also read and write game variables directly (`game.score`).

"Names of all verbs. Calls to these get the implicit game argument."
const VERBS = Set{Symbol}()

"The call expression `f(extra..., args...; kws...)`, with the arguments of `call`."
function call_with(call::Expr, f, extra...)
    kws = filter(a -> Meta.isexpr(a, :parameters), call.args[2:end])
    Expr(:call, f, kws..., extra..., call.args[2+length(kws):end]...)
end

with_game(ex) = ex
function with_game(ex::Expr)
    ex.head === :quote && return ex
    new = Expr(ex.head, map(with_game, ex.args)...)
    Meta.isexpr(new, :call) && new.args[1] in VERBS ? call_with(new, new.args[1], :game) : new
end

"Build `(game, extra...) -> body` with verb calls in `body` rewritten."
handler(body, extra::Symbol...) = Expr(:->, Expr(:tuple, :game, extra...), with_game(body))

"""
    @verb function name(args...) ... end
    @verb name(args...) = expr

Define a new verb. The function gets the game as an implicit first argument
(available as `game` in its body), and from now on calls to `name` inside DSL
code receive the game automatically. A verb must be defined before the DSL
code that calls it.
"""
macro verb(def)
    Meta.isexpr(def, (:function, :(=))) && Meta.isexpr(def.args[1], :call) ||
        error("@verb expects a function definition")
    sig, body = def.args
    name = sig.args[1]
    push!(VERBS, name)
    esc(Expr(:function, call_with(sig, name, :(game::$Game)), with_game(body)))
end

"Split a block into its statements, dropping line number nodes."
statements(ex) = Meta.isexpr(ex, :block) ? filter(s -> !(s isa LineNumberNode), ex.args) : Any[ex]

"Turn a block of `name = value` lines into `:name => f(value)` expressions."
function named_pairs(f, block)
    map(statements(block)) do st
        Meta.isexpr(st, :(=)) || error("expected name = value, got $st")
        :($(QuoteNode(st.args[1])) => $(f(st.args[2])))
    end
end
