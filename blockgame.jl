# Block Game launcher.
#
#     julia --project=. blockgame.jl
#
# High scores are kept in scores.txt next to this file.
using BlockGame
BlockGame.main(scores_path = joinpath(@__DIR__, "scores.txt"))
