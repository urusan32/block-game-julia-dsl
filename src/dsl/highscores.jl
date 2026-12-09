# The high score list and its file.
#
# One entry per line: INITIALS SCORE LEVEL, e.g. "ABC 12400 7".
# Unreadable lines are skipped; a missing or unreadable file is an empty list.

const MAX_SCORES = 10

function parse_scores(text::AbstractString)
    entries = ScoreEntry[]
    for line in split(text, '\n')
        m = match(r"^\s*([A-Z]{3})\s+(\d+)\s+(\d+)\s*$", line)
        m === nothing && continue
        score = tryparse(Int, m[2])
        level = tryparse(Int, m[3])
        (score === nothing || level === nothing) && continue
        push!(entries, ScoreEntry(m[1], score, level))
    end
    sort!(entries; by = e -> e.score, rev = true, alg = MergeSort)  # stable
    length(entries) > MAX_SCORES && resize!(entries, MAX_SCORES)
    entries
end

function load_scores(path::AbstractString)
    try
        isfile(path) ? parse_scores(read(path, String)) : ScoreEntry[]
    catch
        ScoreEntry[]
    end
end

format_scores(entries) = join(("$(e.initials) $(e.score) $(e.level)\n" for e in entries))

function save_scores(path::AbstractString, entries)
    try
        write(path, format_scores(entries))
    catch err
        @warn "Could not save high scores to $path" exception = err
    end
    nothing
end

"Would `score` get onto the list? (Ties go below existing entries.)"
@verb qualifies_for_high_score(score::Integer) =
    length(game.high_scores) < MAX_SCORES || score > game.high_scores[end].score

"""
Add an entry to the high score list, save the file and return the entry's
rank (1-10), or 0 if it did not make the list.
"""
@verb function record_high_score(initials::AbstractString, score::Integer, level::Integer)
    list = game.high_scores
    i = something(findfirst(e -> e.score < score, list), length(list) + 1)
    i > MAX_SCORES && return 0
    insert!(list, i, ScoreEntry(initials, score, level))
    length(list) > MAX_SCORES && resize!(list, MAX_SCORES)
    save_scores(game.scores_path, list)
    i
end
