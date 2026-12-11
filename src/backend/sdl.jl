"""
SDL2 backend: a window, keyboard input, drawing and audio for a BlockDSL game.
It only talks to the game through `key_down!`, `key_up!`, `update!`,
`render!` and the audio mixer.
"""
module SDLBackend

using SimpleDirectMediaLayer
using SimpleDirectMediaLayer.LibSDL2
using ..BlockDSL
using ..BlockDSL: Game, DrawOp, FONT, glyph, release_all!

const AUDIO_RATE = 44100
const AUDIO_AHEAD = 0.07      # seconds of audio kept queued

const KEYS = Dict{Int,Symbol}(Int(c) => Symbol(c) for c in 'a':'z')
merge!(KEYS, Dict(
    Int(LibSDL2.SDLK_LEFT) => :left, Int(LibSDL2.SDLK_RIGHT) => :right,
    Int(LibSDL2.SDLK_UP) => :up, Int(LibSDL2.SDLK_DOWN) => :down,
    Int(LibSDL2.SDLK_SPACE) => :space, Int(LibSDL2.SDLK_RETURN) => :enter, Int(LibSDL2.SDLK_KP_ENTER) => :enter,
    Int(LibSDL2.SDLK_ESCAPE) => :escape, Int(LibSDL2.SDLK_BACKSPACE) => :backspace))

# ---------------------------------------------------------------------------
# Drawing

function fillrects!(ren, rects, color)
    SDL_SetRenderDrawColor(ren, color..., 0xff)
    isempty(rects) || SDL_RenderFillRects(ren, rects, length(rects))
end

shade(c, f) = map(v -> round(UInt8, clamp(v * f, 0, 255)), c)

function draw_op!(ren, op::DrawOp)
    (; x, y, w, h, color) = op
    if op.kind === :rect
        fillrects!(ren, [SDL_Rect(x, y, w, h)], color)
    elseif op.kind === :block
        x, y, w = x + 1, y + 1, w - 2          # leave a gap around the block
        b = max(2, op.w ÷ 10)                  # bevel width
        fillrects!(ren, [SDL_Rect(x, y, w, w)], color)
        fillrects!(ren, [SDL_Rect(x, y, w, b), SDL_Rect(x, y, b, w)], shade(color, 1.35))
        fillrects!(ren, [SDL_Rect(x, y + w - b, w, b), SDL_Rect(x + w - b, y, b, w)], shade(color, 0.6))
    elseif op.kind === :text
        fillrects!(ren, [SDL_Rect(x + (6i - 6 + gx) * w, y + gy * w, w, w)
                         for (i, ch) in enumerate(op.text) for (gx, gy) in glyph(ch)], color)
    end
end

# ---------------------------------------------------------------------------
# Audio

function open_audio()
    want = Ref(SDL_AudioSpec(AUDIO_RATE, AUDIO_F32SYS, 1, 0, 1024, 0, 0, C_NULL, C_NULL))
    have = Ref{SDL_AudioSpec}()
    dev = SDL_OpenAudioDevice(C_NULL, 0, want, have, 0)
    if dev == 0
        @warn "No audio device; playing without sound" reason = unsafe_string(SDL_GetError())
        return nothing
    end
    SDL_PauseAudioDevice(dev, 0)
    dev
end

function feed_audio!(dev, mixer, game)
    dev === nothing && return empty!(game.sounds)
    sync_audio!(mixer, game)
    n = round(Int, AUDIO_RATE * AUDIO_AHEAD) - SDL_GetQueuedAudioSize(dev) ÷ sizeof(Float32)
    n <= 0 && return
    buf = render_audio!(mixer, zeros(Float32, n), game.music_volume)
    SDL_QueueAudio(dev, buf, sizeof(buf))
end

# ---------------------------------------------------------------------------

"Run the game in a window until it quits."
function run(game::Game)
    SDL_Init(SDL_INIT_VIDEO | SDL_INIT_AUDIO) == 0 ||
        error("SDL could not start: $(unsafe_string(SDL_GetError()))")
    w, h = game.spec.window
    flags = UInt32(SDL_WINDOW_SHOWN) | UInt32(SDL_WINDOW_RESIZABLE)
    win = SDL_CreateWindow(game.spec.title, SDL_WINDOWPOS_CENTERED, SDL_WINDOWPOS_CENTERED, w, h, flags)
    win == C_NULL && error("could not open a window: $(unsafe_string(SDL_GetError()))")
    ren = SDL_CreateRenderer(win, -1, UInt32(SDL_RENDERER_ACCELERATED) | UInt32(SDL_RENDERER_PRESENTVSYNC))
    ren == C_NULL && (ren = SDL_CreateRenderer(win, -1, UInt32(SDL_RENDERER_SOFTWARE)))
    SDL_RenderSetLogicalSize(ren, w, h)

    dev = open_audio()
    mixer = Mixer(AUDIO_RATE)
    event = Ref{SDL_Event}()
    last = time_ns()
    carry = 0
    try
        while game.running
            GC.@preserve event begin
                p = Base.unsafe_convert(Ptr{SDL_Event}, event)
                while SDL_PollEvent(event) != 0
                    t = unsafe_load(p.type)
                    if t == UInt32(SDL_QUIT)
                        game.running = false
                    elseif t == UInt32(SDL_KEYDOWN) || t == UInt32(SDL_KEYUP)
                        k = unsafe_load(p.key)
                        key = get(KEYS, k.keysym.sym, nothing)
                        key === nothing && continue
                        if t == UInt32(SDL_KEYDOWN)
                            k.repeat == 0 && key_down!(game, key)
                        else
                            key_up!(game, key)
                        end
                    elseif t == UInt32(SDL_WINDOWEVENT)
                        unsafe_load(p.window).event == UInt8(SDL_WINDOWEVENT_FOCUS_LOST) && release_all!(game)
                    end
                end
            end

            now = time_ns()
            dt, carry = divrem(carry + Int(now - last), 1_000_000)
            last = now
            update!(game, min(dt, 250))

            foreach(op -> draw_op!(ren, op), render!(game))
            feed_audio!(dev, mixer, game)
            frame_start = time_ns()
            SDL_RenderPresent(ren)
            # Without vsync, don't spin: aim for about 60 frames a second.
            spent = (time_ns() - now) ÷ 1_000_000
            spent < 15 && (time_ns() - frame_start) < 2_000_000 && SDL_Delay(UInt32(15 - spent))
            yield()   # let other Julia tasks run
        end
    finally
        dev === nothing || SDL_CloseAudioDevice(dev)
        SDL_DestroyRenderer(ren)
        SDL_DestroyWindow(win)
        SDL_Quit()
    end
    nothing
end

end # module
