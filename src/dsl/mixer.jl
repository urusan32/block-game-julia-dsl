# The mixer turns tunes and sounds into audio samples (mono Float32).
# It is pure Julia: backends only have to send the samples to a device.

mutable struct VoicePlayer
    voice::Voice
    samples_per_unit::Float64   # samples per beat (tunes) or per ms (sounds)
    gate::Float64               # fraction of each note that sounds (articulation)
    idx::Int
    t::Int
    len::Int
    phase::Float64
    lfsr::UInt16
    noise::Float64
end

VoicePlayer(v::Voice, spu, gate) = VoicePlayer(v, spu, gate, 1, 0, 0, 0.0, 0x7ace, 1.0)

mutable struct Mixer
    rate::Int
    tune::Union{Nothing,Symbol}
    music::Vector{VoicePlayer}
    effects::Vector{Vector{VoicePlayer}}
end

Mixer(rate::Integer = 44100) = Mixer(rate, nothing, VoicePlayer[], Vector{VoicePlayer}[])

const MAX_EFFECTS = 6
const SFX_GAIN = 0.8
const MUSIC_GAIN = 0.9

"Bring the mixer in line with the game: change tune, pick up new sound effects."
function sync_audio!(m::Mixer, g::Game)
    want = music_playing(g)
    if want !== m.tune
        m.tune = want
        empty!(m.music)
        if want !== nothing
            t = g.spec.tunes[want]
            spb = m.rate * 60 / t.bpm
            append!(m.music, [VoicePlayer(v, spb, 0.88) for v in t.voices])
        end
    end
    for name in g.sounds
        s = g.spec.sounds[name]
        length(m.effects) >= MAX_EFFECTS && popfirst!(m.effects)
        push!(m.effects, [VoicePlayer(v, m.rate / 1000, 1.0) for v in s.voices])
    end
    empty!(g.sounds)
    nothing
end

function wave_value(p::VoicePlayer)
    w = p.voice.wave
    if w === :square
        p.phase < p.voice.duty ? 1.0 : -1.0
    elseif w === :triangle
        4.0 * abs(p.phase - 0.5) - 1.0
    else
        p.noise
    end
end

"Next sample of a voice. Returns `nothing` when a one-shot voice has finished."
function next_sample!(p::VoicePlayer, rate::Int, loop::Bool)
    notes = p.voice.notes
    if p.idx > length(notes)
        loop || return nothing
        p.idx = 1
    end
    n = notes[p.idx]
    if p.t == 0
        p.len = max(1, round(Int, n.len * p.samples_per_unit))
    end
    v = 0.0
    if n.f0 > 0
        frac = p.t / p.len
        f = n.f0 + (n.f1 - n.f0) * frac
        if p.voice.wave === :noise
            p.phase += 8f / rate
            while p.phase >= 1
                p.phase -= 1
                bit = (p.lfsr ⊻ (p.lfsr >> 1)) & 0x0001
                p.lfsr = (p.lfsr >> 1) | (bit << 14)
                p.noise = (p.lfsr & 0x0001) == 1 ? 1.0 : -1.0
            end
        else
            p.phase += f / rate
            p.phase -= floor(p.phase)
        end
        gate_len = p.gate * p.len
        ramp = 0.004 * rate
        env = p.t < gate_len ? min(1.0, p.t / ramp, (gate_len - p.t) / ramp) : 0.0
        p.voice.decay && (env *= 1 - frac)
        v = wave_value(p) * env * p.voice.gain
    end
    p.t += 1
    if p.t >= p.len
        p.t = 0
        p.idx += 1
    end
    v
end

"Fill `buf` with the next samples, using the game's volume settings."
function render_audio!(m::Mixer, buf::AbstractVector{Float32}, music_volume::Integer)
    mv = MUSIC_GAIN * music_volume / 10
    for i in eachindex(buf)
        s = 0.0
        for p in m.music
            s += mv * something(next_sample!(p, m.rate, true), 0.0)
        end
        for fx in m.effects, p in fx
            s += SFX_GAIN * something(next_sample!(p, m.rate, false), 0.0)
        end
        buf[i] = Float32(clamp(s, -1.0, 1.0))
    end
    filter!(fx -> any(p -> p.idx <= length(p.voice.notes), fx), m.effects)
    buf
end
