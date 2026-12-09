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

function with_game(ex)
    ex isa Expr || return ex
    ex.head === :quote && return ex
    if ex.head === :call && ex.args[1] isa Symbol && ex.args[1] in VERBS
        f = ex.args[1]
        rest = Any[with_game(a) for a in ex.args[2:end]]
        if !isempty(rest) && rest[1] isa Expr && rest[1].head === :parameters
            return Expr(:call, f, rest[1], :game, rest[2:end]...)
        end
        return Expr(:call, f, :game, rest...)
    end
    return Expr(ex.head, Any[with_game(a) for a in ex.args]...)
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
    def isa Expr && def.head in (:function, :(=)) && def.args[1] isa Expr && def.args[1].head === :call ||
        error("@verb expects a function definition")
    sig, body = def.args
    name = sig.args[1]
    push!(VERBS, name)
    params = sig.args[2:end]
    G = GlobalRef(@__MODULE__, :Game)
    newsig = if !isempty(params) && params[1] isa Expr && params[1].head === :parameters
        Expr(:call, name, params[1], :(game::$G), params[2:end]...)
    else
        Expr(:call, name, :(game::$G), params...)
    end
    esc(Expr(:function, newsig, with_game(body)))
end

"Split a block into its statements, dropping line number nodes."
statements(ex) = ex isa Expr && ex.head === :block ?
    [s for s in ex.args if !(s isa LineNumberNode)] : Any[ex]

"Split the arguments of a call into (positional, keyword pairs)."
function call_args(ex::Expr)
    pos = Any[]
    kws = Pair{Symbol,Any}[]
    for a in ex.args[2:end]
        if a isa Expr && a.head === :parameters
            for p in a.args
                push!(kws, p.args[1] => p.args[2])
            end
        elseif a isa Expr && a.head in (:kw, :(=))
            push!(kws, a.args[1] => a.args[2])
        else
            push!(pos, a)
        end
    end
    pos, kws
end

"Turn `a = 1 b = 2` macro arguments into a Dict."
function kwdict(args)
    d = Dict{Symbol,Any}()
    for a in args
        a isa Expr && a.head === :(=) || error("expected name = value, got $a")
        d[a.args[1]] = a.args[2]
    end
    d
end

"The game specification of the module that is using the DSL."
spec_ref() = esc(:__SPEC__)
