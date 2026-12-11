# The mixer turns tunes and sounds into audio samples (mono Float32).
# It is pure Julia: backends only have to send the samples to a device.
#
# A note is a pure function of time, so each track is synthesized once into an
# array of samples; mixing is then just a weighted sum of arrays.

const MAX_EFFECTS = 6
const SFX_GAIN = 0.8
const MUSIC_GAIN = 0.9
const RAMP_MS = 4        # fade at each end of a note, to avoid clicks

"One period of pseudo-random ±1 noise, from a 15-bit linear feedback shift register."
const NOISE = let bits = 0x7ace
    map(1:2^15-1) do _
        bits = (bits >> 1) | (((bits ⊻ (bits >> 1)) & 0x0001) << 14)
        isodd(bits) ? 1.0 : -1.0
    end
end

"Value of a voice's wave after `cycles` cycles."
wave_value(v::Voice, cycles) =
    v.wave === :square ? (mod(cycles, 1) < v.duty ? 1.0 : -1.0) :
    v.wave === :triangle ? 4 * abs(mod(cycles, 1) - 0.5) - 1 :
    NOISE[mod1(floor(Int, 8cycles), end)]

"The samples of one note."
function synthesize(n::Note, v::Voice, gate, rate)
    map(0:round(Int, n.ms * rate / 1000) - 1) do i
        ms = 1000i / rate
        done = ms / n.ms                                     # 0 to 1 through the note
        cycles = (n.f0 + (n.f1 - n.f0) * done / 2) * i / rate   # the integral of the frequency
        fade = clamp(min(ms, gate * n.ms - ms) / RAMP_MS, 0, 1) * (v.decay ? 1 - done : 1)
        n.f0 == 0 ? 0.0f0 : Float32(v.gain * fade * wave_value(v, cycles))
    end
end

"The samples of a whole track: its notes in sequence, its voices summed."
function synthesize(track::Track, rate)
    voices = [reduce(vcat, [synthesize(n, v, track.gate, rate) for n in v.notes]) for v in track.voices]
    mix = zeros(Float32, maximum(length, voices))
    foreach(s -> mix[eachindex(s)] += s, voices)
    mix
end

mutable struct Player
    samples::Vector{Float32}
    pos::Int                # samples played so far
end

Base.@kwdef mutable struct Mixer
    rate::Int = 44100
    tune::Union{Nothing,Symbol} = nothing
    music::Player = Player([], 0)
    effects::Vector{Player} = []
    cache::Dict{Track,Vector{Float32}} = Dict()
end
Mixer(rate::Integer) = Mixer(; rate)

Player(m::Mixer, track::Track) = Player(get!(() -> synthesize(track, m.rate), m.cache, track), 0)

"Bring the mixer in line with the game: change tune, pick up new sound effects."
function sync_audio!(m::Mixer, g::Game)
    want = music_playing(g)
    if want !== m.tune
        m.tune = want
        m.music = want === nothing ? Player([], 0) : Player(m, g.spec.tunes[want])
    end
    append!(m.effects, [Player(m, g.spec.sounds[name]) for name in g.sounds])
    m.effects = last(m.effects, MAX_EFFECTS)
    empty!(g.sounds)
end

"Add the next `count` samples of `p` to `buf`, looping at the end."
function mix!(buf, p::Player, gain, count)
    for i in 1:count
        p.pos = mod1(p.pos + 1, length(p.samples))
        buf[i] += gain * p.samples[p.pos]
    end
end

"Fill `buf` with the next samples, using the game's volume settings."
function render_audio!(m::Mixer, buf::AbstractVector{Float32}, music_volume::Integer)
    fill!(buf, 0)
    m.tune === nothing || mix!(buf, m.music, MUSIC_GAIN * music_volume / 10, length(buf))
    for p in m.effects
        mix!(buf, p, SFX_GAIN, min(length(buf), length(p.samples) - p.pos))
    end
    filter!(p -> p.pos < length(p.samples), m.effects)
    clamp!(buf, -1, 1)
end
