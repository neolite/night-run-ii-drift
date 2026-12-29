package nightrun

import "core:fmt"
import "core:os"
import "core:strconv"
import NS "vendor:darwin/AppKit"
import CA "vendor:darwin/QuartzCore"

integer :: proc(arg: string) -> int {
    n,ok := strconv.parse_int(arg,10)
    if !ok { panic("expected integer") }
    return n
}
real_arg :: proc(arg: string) -> f32 {
    n,ok := strconv.parse_f32(arg)
    if !ok { panic("expected number") }
    return n
}
mode_arg :: proc(arg: string) -> Mode {
    mode := integer(arg)
    if mode < 0 || mode > 2 { panic("mode must be 0, 1 or 2") }
    return Mode(mode)
}
render_at :: proc(r: ^Renderer, t: f32, mode: Mode, samples: int) {
    d := start(mode)
    d.time = t
    d.distance = 32*t
    render(r,d,samples)
}

// The benchmark times GPU completion. No readback or console I/O in this loop.
benchmark :: proc(r: ^Renderer, args: []string) {
    demo:=args[1]=="3"
    samples, mode := integer(args[0]),demo ? Mode.Chase : mode_arg(args[1])
    replay:=Replay{drive=start(.Chase)}
    frames, warm := integer(args[2]),integer(args[3])
    assert(samples>0 && samples<=64 && frames>0 && warm>=0)
    times := make([]f64,frames+1)
    defer delete(times)
    for i in -warm..<frames {
        if i >= 0 { times[i]=CA.CurrentMediaTime() }
        NS.scoped_autoreleasepool()
        j := i<0 ? i+warm : i
        n := i<0 ? warm : frames
        t := 40*(f32(j)+0.5)/f32(n)
        if demo {
            if i==0 { replay=Replay{drive=start(.Chase)} }
            run_to(&replay,12*(f32(j)+.5)/f32(n))
            render(r,replay.drive,samples)
        } else { render_at(r,t,mode,samples) }
        free_all(context.temp_allocator)
    }
    times[frames] = CA.CurrentMediaTime()
    for i in 0..<frames { fmt.printf("%.8f\n",1000*(times[i+1]-times[i])) }
}

export_frames :: proc(args: []string) {
    w,samples,n := integer(args[0]),integer(args[1]),integer(args[2])
    if w<16 || w>8192 || samples<1 || samples>64 || n<1 { panic("invalid dimensions or sample count") }
    t,step := real_arg(args[3]),real_arg(args[4])
    demo:=len(args)>5 && args[5]=="3"
    mode := len(args)>5 && !demo ? mode_arg(args[5]) : Mode.Film
    replay:=Replay{drive=start(.Chase)}
    r := setup(w,w*9/16)
    defer destroy(&r)
    pixels := make([]u8,r.w*r.h*4)
    defer delete(pixels)
    for i in 0..<n {
        NS.scoped_autoreleasepool()
        when_at:=t+step*f32(i)
        if demo {
            run_to(&replay,when_at)
            render(&r,replay.drive,samples)
        } else { render_at(&r,when_at,mode,samples) }
        read_frame(&r,pixels)
        write_all(pixels)
        free_all(context.temp_allocator)
    }
}

main :: proc() {
    NS.scoped_autoreleasepool()
    root := NS.Bundle.mainBundle()->resourcePath()->odinString()
    if os.exists(fmt.tprintf("%s/night.metal",root)) {
        if os.chdir(root)!=nil { panic("missing resource directory") }
    } else if os.exists("assets/night.metal") {
        if os.chdir("assets")!=nil { panic("missing assets directory") }
    }
    args := os.args[1:]
    if len(args)==2 && args[0]=="--demo-audio" { replay_audio(real_arg(args[1])); return }
    if len(args)>=5 { export_frames(args); return }
    r := setup(1280,720)
    defer destroy(&r)
    if len(args)==4 { benchmark(&r,args); return }
    audio := NS.Sound.alloc()->initWithContentsOfFile(NS.AT("asphalt.wav"),false)
    assert(audio!=nil)
    defer audio->release()
    if len(args)==0 { play(&r,audio,false) }
    else if args[0]=="--test" { verify(&r,audio) }
    else if args[0]=="--window-test" { play(&r,audio,true) }
    else { fmt.eprintln("NightRun [--test | --window-test | WIDTH SAMPLES FRAMES START STEP [0|1|2|3]]") }
}
