# A small Gherkin runner.
#
# Supports: Feature, Background, Scenario, Scenario Outline / Template with
# Examples, the step keywords Given/When/Then/And/But/*, doc strings (""")
# data tables (| a | b |), tags (ignored) and # comments.
#
# Step definitions are registered with
#
#     @step "the player presses (\\w+)" (w, key) -> ...
#
# The pattern must match the whole step text. Captures are passed as strings
# after the world `w`. A doc string or table is available as `w.arg`.

module Gherkin

export @step, World, StepFailure, expect, run_features

struct Step
    keyword::String
    text::String
    arg::Any            # nothing, a doc string, or a table (Vector{Vector{String}})
    line::Int
end

struct Scenario
    name::String
    steps::Vector{Step}
    line::Int
end

struct Feature
    name::String
    file::String
    background::Vector{Step}
    scenarios::Vector{Scenario}
end

# ---------------------------------------------------------------------------
# Parsing

const STEP_RE = r"^(Given|When|Then|And|But|\*)\s+(.*)$"

table_row(line) = [strip(c) for c in split(strip(line)[2:end-1], '|')]

function parse_feature(file::AbstractString)
    lines = readlines(file)
    name = ""
    background = Step[]
    scenarios = Scenario[]
    current = nothing           # Vector{Step} being filled
    outline = nothing           # (name, steps, line) of a Scenario Outline
    examples = nothing
    i = 1
    function flush_outline!()
        outline === nothing && return
        oname, osteps, oline = outline
        examples === nothing && error("$file:$oline: Scenario Outline without Examples")
        header = examples[1]
        for (n, row) in enumerate(examples[2:end])
            sub(s) = foldl((acc, (k, v)) -> replace(acc, "<$k>" => v), zip(header, row); init = s)
            subarg(a) = a isa String ? sub(a) : a isa Vector ? [sub.(r) for r in a] : a
            steps = [Step(s.keyword, sub(s.text), subarg(s.arg), s.line) for s in osteps]
            push!(scenarios, Scenario("$oname (example $n: $(join(row, ", ")))", steps, oline))
        end
        outline = nothing
        examples = nothing
    end
    while i <= length(lines)
        raw = lines[i]
        line = strip(raw)
        if isempty(line) || startswith(line, "#") || startswith(line, "@")
            i += 1
            continue
        end
        if (m = match(r"^Feature:\s*(.*)$", line)) !== nothing
            name = m[1]
            current = nothing
        elseif startswith(line, "Background:")
            current = background
        elseif (m = match(r"^Scenario (?:Outline|Template):\s*(.*)$", line)) !== nothing
            flush_outline!()
            outline = (m[1], Step[], i)
            current = outline[2]
        elseif (m = match(r"^(?:Scenario|Example):\s*(.*)$", line)) !== nothing
            flush_outline!()
            s = Scenario(m[1], Step[], i)
            push!(scenarios, s)
            current = s.steps
        elseif startswith(line, "Examples:")
            examples = Vector{String}[]
            current = nothing
        elseif startswith(line, "|")
            if examples !== nothing && current === nothing
                push!(examples, table_row(line))
            else
                current === nothing && error("$file:$i: table outside a step")
                last = current[end]
                tbl = last.arg === nothing ? Vector{String}[] : last.arg
                push!(tbl, table_row(line))
                current[end] = Step(last.keyword, last.text, tbl, last.line)
            end
        elseif startswith(line, "\"\"\"")
            indent = length(raw) - length(lstrip(raw))
            body = String[]
            i += 1
            while !startswith(strip(lines[i]), "\"\"\"")
                l = lines[i]
                push!(body, l[min(indent, length(l) - length(lstrip(l))) + 1:end])
                i += 1
            end
            last = current[end]
            current[end] = Step(last.keyword, last.text, join(body, "\n"), last.line)
        elseif (m = match(STEP_RE, line)) !== nothing
            current === nothing && error("$file:$i: step outside a scenario")
            push!(current, Step(m[1], m[2], nothing, i))
        else
            # Free text (descriptions) is allowed after Feature/Scenario lines.
        end
        i += 1
    end
    flush_outline!()
    Feature(name, file, background, scenarios)
end

# ---------------------------------------------------------------------------
# Step definitions

struct StepDef
    pattern::Regex
    fn::Function
    source::String
end

const STEPS = StepDef[]

macro step(pattern, fn)
    src = "$(__source__.file):$(__source__.line)"
    :(push!(STEPS, StepDef(Regex("^" * $(esc(pattern)) * "\$"), $(esc(fn)), $src)))
end

"Per-scenario state. Steps can store anything as properties."
mutable struct World
    data::Dict{Symbol,Any}
    arg::Any
end
World() = World(Dict{Symbol,Any}(), nothing)
Base.getproperty(w::World, s::Symbol) = s in (:data, :arg) ? getfield(w, s) : getfield(w, :data)[s]
Base.setproperty!(w::World, s::Symbol, v) = s in (:data, :arg) ? setfield!(w, s, v) : (getfield(w, :data)[s] = v)
Base.haskey(w::World, s::Symbol) = haskey(getfield(w, :data), s)

struct StepFailure <: Exception
    msg::String
end
Base.showerror(io::IO, e::StepFailure) = print(io, e.msg)

expect(cond::Bool, msg) = cond || throw(StepFailure(msg isa Function ? msg() : msg))

function run_step(w::World, step::Step)
    found = [(d, m) for d in STEPS for m in (match(d.pattern, step.text),) if m !== nothing]
    isempty(found) && throw(StepFailure("no step definition matches: $(step.text)"))
    length(found) > 1 && throw(StepFailure("ambiguous step '$(step.text)': " *
                                           join((d.source for (d, _) in found), ", ")))
    d, m = found[1]
    w.arg = step.arg
    d.fn(w, (c === nothing ? "" : String(c) for c in m.captures)...)
end

"""
    run_features(files; new_world, filter) -> Bool

Run every scenario in `files`. `new_world()` makes the World for a scenario.
Prints a report and returns whether all scenarios passed.
"""
function run_features(files; new_world = World, filter = "")
    passed = failed = 0
    for file in files
        f = parse_feature(file)
        println("\nFeature: ", f.name, "  (", basename(file), ")")
        for sc in f.scenarios
            occursin(filter, sc.name) || continue
            w = new_world()
            err = nothing
            failed_step = nothing
            for st in vcat(f.background, sc.steps)
                try
                    run_step(w, st)
                catch e
                    err = e
                    failed_step = st
                    bt = catch_backtrace()
                    e isa StepFailure || (err = sprint(showerror, e, bt; context = :limit => true))
                    break
                end
            end
            if err === nothing
                passed += 1
                println("  ✓ ", sc.name)
            else
                failed += 1
                println("  ✗ ", sc.name)
                println("      at $(basename(file)):$(failed_step.line): $(failed_step.keyword) $(failed_step.text)")
                msg = err isa StepFailure ? err.msg : first(split(string(err), "\n"; limit = 12), 12)
                for l in (msg isa AbstractString ? split(msg, '\n') : msg)
                    println("      ", l)
                end
            end
        end
    end
    println("\n$(passed + failed) scenarios: $passed passed, $failed failed")
    failed == 0
end

end # module
