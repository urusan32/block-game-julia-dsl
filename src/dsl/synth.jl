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
# Sound effects (`@sound`) have no tempo, so they use lengths in milliseconds.
# Notes may glide:
#
#     "c5:40 e5:40 g5~c6:120"
#
# Waves: `square` (with a duty cycle), `triangle` and `noise`.

struct Note
    f0::Float64    # start frequency in Hz (0 for a rest)
    f1::Float64    # end frequency (same as f0 unless the note glides)
    ms::Float64    # length in milliseconds
end

struct Voice
    wave::Symbol
    notes::Vector{Note}
    gain::Float64
    duty::Float64
    decay::Bool    # fade out over each note (percussive)
end

"A tune or a sound effect: voices that play together."
struct Track
    voices::Vector{Voice}
    gate::Float64  # fraction of each note that sounds (articulation)
end

const WAVES = (:square, :triangle, :noise)
const OCTAVE = "c.d.ef.g.a.b"   # the piano keys, with "." for a black key
const NOTE = r"^(r|[a-g][#b]?-?\d)(?:~([a-g][#b]?-?\d))?(?:/(\d+)(\.?)|:(\d+))?$"

"Frequency in Hz of a note name like `c#5` or `bb3`, or 0.0 for `r`."
function note_freq(name::AbstractString)
    name == "r" && return 0.0
    accidentals, octave = match(r"^.([#b]?)(.+)$", name)
    semitones = findfirst(name[1], OCTAVE) - findfirst('a', OCTAVE) +
                (accidentals == "#") - (accidentals == "b")
    440 * 2.0^(parse(Int, octave) - 4 + semitones / 12)      # a4 is 440 Hz
end

"Parse a note string. `bpm` (quarter notes a minute) is `nothing` for sound effects."
function parse_notes(s::AbstractString, bpm)
    len = nothing
    map(split(s)) do token
        m = match(NOTE, token)
        m === nothing && error("bad note '$token'")
        from, to, fraction, dot, ms = m
        fraction === nothing || bpm !== nothing || error("'$token': sound effects need lengths in ms")
        len = ms !== nothing ? parse(Int, ms) :
              fraction !== nothing ? 240_000 / bpm / parse(Int, fraction) * (dot == "." ? 1.5 : 1) : len
        len === nothing && error("'$token' needs a length")
        Note(note_freq(from), note_freq(something(to, from)), len)
    end
end

make_voice(wave, bpm, notes; gain = 0.25, duty = 0.5, decay = false) =
    Voice(wave, parse_notes(notes, bpm), gain, duty, decay)

"Turn `square(\"...\", gain=0.3)` lines into voice constructors."
function voice_exprs(block, bpm)
    map(statements(block)) do st
        Meta.isexpr(st, :call) && st.args[1] in WAVES ||
            error("expected a voice like square(\"c5/4 ...\"), got $st")
        call_with(st, make_voice, QuoteNode(st.args[1]), bpm)
    end
end

function make_tune(name, voices)
    lens = [round(Int, sum(n.ms for n in v.notes)) for v in voices]
    allequal(lens) || error("tune $name: voices have different lengths $lens (in ms)")
    Track(voices, 0.88)
end

"""
    @tune name bpm=120 begin
        square("c5/4 e5 g5 c6")
        triangle("c3/2 g2")
    end

Declare a looping piece of music. All voices must have the same length.
"""
macro tune(name, bpm, block)
    Meta.isexpr(bpm, :(=)) && bpm.args[1] === :bpm || error("@tune needs bpm = N")
    key = QuoteNode(name)
    esc(:(__SPEC__.tunes[$key] = $make_tune($key, [$(voice_exprs(block, bpm.args[2])...)])))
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
    esc(:(__SPEC__.sounds[$(QuoteNode(name))] = $Track([$(voice_exprs(block, nothing)...)], 1.0)))
end
