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

const KEYS = Dict{Int,Symbol}(
    Int(LibSDL2.SDLK_LEFT) => :left, Int(LibSDL2.SDLK_RIGHT) => :right,
    Int(LibSDL2.SDLK_UP) => :up, Int(LibSDL2.SDLK_DOWN) => :down,
    Int(LibSDL2.SDLK_SPACE) => :space, Int(LibSDL2.SDLK_RETURN) => :enter, Int(LibSDL2.SDLK_KP_ENTER) => :enter,
    Int(LibSDL2.SDLK_ESCAPE) => :escape, Int(LibSDL2.SDLK_BACKSPACE) => :backspace,
)

function keysym(sym::Integer)
    haskey(KEYS, sym) && return KEYS[sym]
    Int('a') <= sym <= Int('z') && return Symbol(Char(sym))
    nothing
end

# ---------------------------------------------------------------------------
# Drawing

function fillrect!(ren, x, y, w, h, c)
    SDL_SetRenderDrawColor(ren, c[1], c[2], c[3], 0xff)
    SDL_RenderFillRect(ren, Ref(SDL_Rect(x, y, w, h)))
end

shade(c, f) = map(v -> round(UInt8, clamp(v * f, 0, 255)), c)

function draw_op!(ren, op::DrawOp, rects::Vector{SDL_Rect})
    if op.kind === :rect
        fillrect!(ren, op.x, op.y, op.w, op.h, op.color)
    elseif op.kind === :block
        x, y, s = op.x, op.y, op.w
        b = max(2, s ÷ 10)
        fillrect!(ren, x + 1, y + 1, s - 2, s - 2, op.color)
        light, dark = shade(op.color, 1.35), shade(op.color, 0.6)
        fillrect!(ren, x + 1, y + 1, s - 2, b, light)
        fillrect!(ren, x + 1, y + 1, b, s - 2, light)
        fillrect!(ren, x + 1, y + s - 1 - b, s - 2, b, dark)
        fillrect!(ren, x + s - 1 - b, y + 1, b, s - 2, dark)
    elseif op.kind === :text
        empty!(rects)
        px = op.w
        for (i, ch) in enumerate(op.text)
            x0 = op.x + (i - 1) * 6px
            for (gx, gy) in glyph(ch)
                push!(rects, SDL_Rect(x0 + gx * px, op.y + gy * px, px, px))
            end
        end
        c = op.color
        SDL_SetRenderDrawColor(ren, c[1], c[2], c[3], 0xff)
        isempty(rects) || SDL_RenderFillRects(ren, rects, length(rects))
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

function feed_audio!(dev, mixer, game, buf)
    dev === nothing && return empty!(game.sounds)
    sync_audio!(mixer, game)
    target = round(Int, AUDIO_RATE * AUDIO_AHEAD)
    queued = SDL_GetQueuedAudioSize(dev) ÷ sizeof(Float32)
    n = target - queued
    n <= 0 && return
    length(buf) < n && resize!(buf, n)
    v = view(buf, 1:n)
    render_audio!(mixer, v, game.music_volume)
    SDL_QueueAudio(dev, buf, n * sizeof(Float32))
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
    audio_buf = Float32[]
    rects = SDL_Rect[]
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
                        key = keysym(k.keysym.sym)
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
            carry += Int(now - last)
            last = now
            dt = carry ÷ 1_000_000
            carry -= dt * 1_000_000
            update!(game, min(dt, 250))

            for op in render!(game)
                draw_op!(ren, op, rects)
            end
            feed_audio!(dev, mixer, game, audio_buf)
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
