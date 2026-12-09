# Runs the Gherkin feature files in features/.
#
#     julia --project=. test/runtests.jl            # all scenarios
#     julia --project=. test/runtests.jl spawn      # scenarios whose name contains "spawn"

include("gherkin.jl")
using .Gherkin
include("steps.jl")

const FEATURES = joinpath(@__DIR__, "..", "features")
files = sort(filter(endswith(".feature"), readdir(FEATURES; join = true)))
ok = run_features(files; new_world, filter = isempty(ARGS) ? "" : ARGS[1])
ok || exit(1)
