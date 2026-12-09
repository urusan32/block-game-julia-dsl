# Block Game: original chiptune music and sound effects.
#
# Notation: "d5/8" is D in octave 5, an eighth note. A token without a length
# reuses the previous length; "r" is a rest; a "." after the length dots it.
# Sound effects give lengths in milliseconds ("c5:40") and may glide ("c5~c6:80").

# Menus: an unhurried tune in F major.
@tune menu_theme bpm = 100 begin
    square("""
        f5/4 a5 c6/2
        bb5/4 a5/8 g5 a5/2
        g5/4 bb5 d6 c6
        a5/2. r/4
        f5/4 a5 c6 f6
        e6/8 d6 c6/4 bb5 a5
        g5/4 e5 c5 e5
        f5/1
    """, gain = 0.15, duty = 0.5)
    triangle("""
        f3/4 c4 a3 c4
        bb2 f3 d3 f3
        g2 d3 bb2 d3
        f2 c3 a2 c3
        f3 c4 a3 c4
        c3 g3 e3 g3
        c3 g3 e3 bb3
        f2 c3 f3 r
    """, gain = 0.35)
end

# Gameplay: a driving tune in D dorian over a pulsing bass.
@tune game_theme bpm = 144 begin
    square("""
        d5/8 f5 a5 f5 g5 a5 c6/4
        a5/8 g5 f5 e5 d5/4 r/4
        c5/8 e5 g5 e5 f5 g5 a5/4
        g5/8 f5 e5 c5 d5/2
        d5/8 f5 a5 d6 c6 a5 b5 g5
        a5/8 f5 g5 e5 f5/4 d5/4
        e5/8 f5 g5 a5 b5 c6 d6/4
        c6/8 a5 g5 e5 d5/2
    """, gain = 0.14, duty = 0.25)
    triangle("""
        d3/8 a3 d3 a3 d3 a3 d3 a3
        bb2 f3 bb2 f3 bb2 f3 bb2 f3
        c3 g3 c3 g3 c3 g3 c3 g3
        d3 a3 d3 a3 d3 a3 d3 a3
        d3 a3 d3 a3 d3 a3 d3 a3
        bb2 f3 bb2 f3 bb2 f3 bb2 f3
        c3 g3 c3 g3 c3 g3 c3 g3
        d3 a3 d3 a3 d3/4 r/4
    """, gain = 0.35)
end

@sound move square("a5:18", gain = 0.10)

@sound rotate square("e5~a5:35", gain = 0.12, duty = 0.25)

@sound lock begin
    noise("c4:70", gain = 0.22, decay = true)
    triangle("c3~g2:60", gain = 0.30, decay = true)
end

@sound line_clear square("c5:45 e5:45 g5:45 c6:90", gain = 0.18, duty = 0.25)

@sound quad_clear begin
    square("c5:50 e5:50 g5:50 c6:50 e6:50 g6:50 c7:240", gain = 0.18, duty = 0.25)
    triangle("c4:150 g4:150 c5:290", gain = 0.30)
end

@sound level_up square("g5:60 a5:60 b5:60 d6:60 g6:200", gain = 0.16, duty = 0.125)

@sound game_over begin
    triangle("g4:220 f#4:220 f4:220 e4:600", gain = 0.40)
    square("g3:220 f#3:220 f3:220 e3:600", gain = 0.08, decay = true)
end
