package nightrun

import "core:os"

// A repeatable input recording for visual tests. Uses the same 120 Hz physics as play.
Replay :: struct { drive:Drive, tick:int }
run_to :: proc(replay:^Replay, t:f32) {
    target:=int(t*120+.5)
    for replay.tick<target {
        u:=f32(replay.tick)/120
        a:=fract((u-.38)/3.48)*3.48
        input:=Controls{
            gas=!(u>3.18 && u<3.53),
            right=(a<.68)||(a>=2.61 && a<3.29),
            left=(a>=.87 && a<1.55)||(a>=1.74 && a<2.42),
            hand=(a<.65)||(a>=.87 && a<1.52)||(a>=1.74 && a<2.39)||(a>=2.61 && a<3.26),
            nitro=u>4.1 && u<6.4,
        }
        if u>3.79 && u<6.9 { input.right=false; input.left=false; input.hand=false }
        advance(&replay.drive,input,1.0/120)
        replay.tick+=1
    }
}
write_all :: proc(pixels:[]u8) {
    for offset:=0;offset<len(pixels); {
        written,err:=os.write(os.stdout,pixels[offset:])
        if err!=nil || written==0 { panic("output failed") }
        offset+=written
    }
}
replay_audio :: proc(seconds:f32) {
    replay:=Replay{drive=start(.Chase)}
    m:Motor
    data:[400]f32
    for i in 0..<int(seconds*120) {
        run_to(&replay,f32(i)/120)
        motor_update(&m,replay.drive,false)
        synthesize(&m,data[:])
        write_all((cast([^]u8)&data)[:size_of(data)])
    }
}
