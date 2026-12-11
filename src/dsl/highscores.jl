# The high score list and its file.
#
# One entry per line: INITIALS SCORE LEVEL, e.g. "ABC 12400 7".
# Unreadable lines are skipped; a missing or unreadable file is an empty list.

const MAX_SCORES = 10

function parse_scores(text::AbstractString)
    found = (match(r"^\s*([A-Z]{3})\s+(\d{1,18})\s+(\d{1,18})\s*$", line) for line in split(text, '\n'))
    entries = [ScoreEntry(m[1], parse(Int, m[2]), parse(Int, m[3])) for m in found if m !== nothing]
    first(sort(entries; by = e -> e.score, rev = true), MAX_SCORES)   # the sort is stable
end

function load_scores(path::AbstractString)
    try
        parse_scores(read(path, String))
    catch
        ScoreEntry[]
    end
end

"The place `score` takes on the list, below every entry at least as good."
score_rank(list, score) = 1 + count(e -> e.score >= score, list)

function save_scores(path::AbstractString, entries)
    try
        write(path, ("$(e.initials) $(e.score) $(e.level)\n" for e in entries)...)
    catch err
        @warn "Could not save high scores to $path" exception = err
    end
end

"Would `score` get onto the list? (Ties go below existing entries.)"
@verb qualifies_for_high_score(score::Integer) = score_rank(game.high_scores, score) <= MAX_SCORES

"""
Add an entry to the high score list, save the file and return the entry's
rank (1-10), or 0 if it did not make the list.
"""
@verb function record_high_score(initials::AbstractString, score::Integer, level::Integer)
    qualifies_for_high_score(score) || return 0
    rank = score_rank(game.high_scores, score)
    game.high_scores = first(insert!(game.high_scores, rank, ScoreEntry(initials, score, level)), MAX_SCORES)
    save_scores(game.scores_path, game.high_scores)
    rank
end
