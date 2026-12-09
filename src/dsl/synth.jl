# Chiptune notation.
#
# Music (`@tune`) is written as note strings with musical durations:
#
#     "e5/8 g5 a5/4 r/4 c6/2."
#
# Each token is a note name (a-g), optional sharp `#` or flat `b`, and an
# octave, or `r` for a rest. `/n` gives the length as a fraction of a whole
# note (4 = quarter, 8 = eighth); a trailing `.` makes it dotted. A token
# without a length reuses the previous one.
#
# Sound effects (`@sound`) use lengths in milliseconds and may glide:
#
#     "c5:40 e5:40 g5~c6:120"
#
# Waves: `square` (with a duty cycle), `triangle` and `noise`.

struct Note
    f0::Float64    # start frequency in Hz (0 for a rest)
    f1::Float64    # end frequency (same as f0 unless the note glides)
    len::Float64   # beats for tunes, milliseconds for sounds
end

struct Voice
    wave::Symbol
    notes::Vector{Note}
    gain::Float64
    duty::Float64
    decay::Bool    # fade out over each note (percussive)
end

struct Tune
    bpm::Float64
    voices::Vector{Voice}
end

struct Sound
    voices::Vector{Voice}
end

const WAVES = (:square, :triangle, :noise)
const SEMITONES = Dict('c' => 0, 'd' => 2, 'e' => 4, 'f' => 5, 'g' => 7, 'a' => 9, 'b' => 11)

"Frequency in Hz of a note name like `c#5` or `bb3`, or 0.0 for `r`."
function note_freq(name::AbstractString)
    name == "r" && return 0.0
    m = match(r"^([a-g])([#b]?)(-?\d)$", name)
    m === nothing && error("bad note name '$name'")
    semi = SEMITONES[m[1][1]] + (m[2] == "#" ? 1 : m[2] == "b" ? -1 : 0)
    midi = 12 * (parse(Int, m[3]) + 1) + semi
    440.0 * 2.0^((midi - 69) / 12)
end

"Parse a tune string into notes with lengths in beats (quarter note = 1 beat)."
function parse_tune_notes(s::AbstractString)
    notes = Note[]
    beats = 1.0
    for tok in split(s)
        m = match(r"^(r|[a-g][#b]?-?\d)(?:/(\d+)(\.?))?$", tok)
        m === nothing && error("bad tune token '$tok'")
        if m[2] !== nothing
            beats = 4 / parse(Int, m[2]) * (m[3] == "." ? 1.5 : 1.0)
        end
        f = note_freq(m[1])
        push!(notes, Note(f, f, beats))
    end
    notes
end

"Parse a sound effect string into notes with lengths in milliseconds."
function parse_sound_notes(s::AbstractString)
    notes = Note[]
    for tok in split(s)
        m = match(r"^(r|[a-g][#b]?-?\d)(?:~([a-g][#b]?-?\d))?:(\d+)$", tok)
        m === nothing && error("bad sound token '$tok'")
        f0 = note_freq(m[1])
        f1 = m[2] === nothing ? f0 : note_freq(m[2])
        push!(notes, Note(f0, f1, parse(Float64, m[3])))
    end
    notes
end

function make_voice(wave::Symbol, notes::AbstractString, parser;
                    gain = 0.25, duty = 0.5, decay = false)
    wave in WAVES || error("unknown wave $wave (use $(join(WAVES, ", ")))")
    Voice(wave, parser(notes), Float64(gain), Float64(duty), decay)
end

"Turn `square(\"...\", gain=0.3)` lines into voice constructors."
function voice_exprs(block, parser)
    exprs = Any[]
    for st in statements(block)
        st isa Expr && st.head === :call && st.args[1] in WAVES ||
            error("expected a voice like square(\"c5/4 ...\"), got $st")
        args = st.args[2:end]
        params = filter(a -> a isa Expr && a.head === :parameters, args)
        rest = filter(a -> !(a isa Expr && a.head === :parameters), args)
        push!(exprs, Expr(:call, make_voice, params..., QuoteNode(st.args[1]), rest[1], parser, rest[2:end]...))
    end
    exprs
end

beats(v::Voice) = sum(n.len for n in v.notes)

function make_tune(name, bpm, voices)
    lens = unique(round.(beats.(voices); digits = 6))
    length(lens) == 1 || error("tune $name: voices have different lengths $(beats.(voices)) (in beats)")
    Tune(Float64(bpm), voices)
end

"""
    @tune name bpm=120 begin
        square("c5/4 e5 g5 c6")
        triangle("c3/2 g2")
    end

Declare a looping piece of music. All voices must have the same length.
"""
macro tune(name, bpm, block)
    bpm isa Expr && bpm.head === :(=) && bpm.args[1] === :bpm || error("@tune needs bpm = N")
    voices = voice_exprs(block, parse_tune_notes)
    :(add_tune!($(spec_ref()), $(QuoteNode(name)),
                make_tune($(QuoteNode(name)), $(esc(bpm.args[2])), Voice[$(map(esc, voices)...)])))
end

"""
    @sound name square("c5:40 e5:40", gain=0.2)
    @sound name begin
        square("...")
        noise("...")
    end

Declare a one-shot sound effect.
"""
macro sound(name, block)
    voices = voice_exprs(block, parse_sound_notes)
    :(add_sound!($(spec_ref()), $(QuoteNode(name)), Sound(Voice[$(map(esc, voices)...)])))
end
