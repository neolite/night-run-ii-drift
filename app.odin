package nightrun

import "core:fmt"
import NS "vendor:darwin/AppKit"
import CA "vendor:darwin/QuartzCore"

Player :: struct {
    drive: Drive,
    held: [256]bool,
    muted, hq, running, first: bool,
}

make_layer :: proc(r: ^Renderer) -> ^CA.MetalLayer {
    layer := CA.MetalLayer.layer()
    layer->setDevice(cast(^CA.MTLDevice)r.gpu)
    layer->setPixelFormat(.BGRA8Unorm)
    layer->setFramebufferOnly(false)
    layer->setDrawableSize({f64(r.w),f64(r.h)})
    return layer
}

key_event :: proc(p: ^Player, key: int, down,repeated: bool, audio: ^NS.Sound) {
    if key<0 || key>=len(p.held) { return }
    p.held[key]=down
    if !down || repeated { return }
    switch key {
    case 53,12: p.running=false
    case 21: p.hq = !p.hq
    case 46:
        p.muted = !p.muted
        audio->setVolume(p.muted ? 0 : 0.58)
    case 49:
        p.drive.paused = !p.drive.paused
        if p.drive.mode == .Film {
            if p.drive.paused { audio->pause() } else { audio->resume() }
        }
    case 15,18,19,20:
        mode := key==15 ? p.drive.mode : Mode(key-18)
        if key==15 || mode==.Film || p.drive.mode==.Film {
            audio->stop()
            p.first=true
            p.drive=start(mode)
        } else {
            p.drive.mode=mode
            p.drive.paused=false
        }
    }
}

poll :: proc(app: ^NS.Application, p: ^Player, audio: ^NS.Sound) {
    limit := NS.Date.distantPast()
    for {
        ev := app->nextEventMatchingMask(transmute(NS.EventMask)(~u64(0)),limit,NS.DefaultRunLoopMode,true)
        if ev==nil { break }
        kind := ev->type()
        if kind==.KeyDown || kind==.KeyUp {
            key_event(p,int(ev->keyCode()),kind==.KeyDown,ev->isARepeat(),audio)
        } else if kind==.FlagsChanged {
            p.held[56]=.Shift in ev->modifierFlags()
        } else {
            app->sendEvent(ev)
        }
    }
    if !app->isActive() { p.held={} }
}

caption :: proc(win: ^NS.Window, p: ^Player) {
    state := "Пауза"
    if !p.drive.paused {
        if p.drive.mode==.Film { state=fmt.tprintf("00:%02d / 00:40",int(p.drive.time)) }
        else { state="Shift  Ручник    E  Нитро" }
    }
    quality := p.hq ? "HQ" : "Быстро"
    title := fmt.tprintf("NIGHT RUN II   /   DRIFT     %s       1  Кино    2  С дороги    3  За машиной    4  %s    R  Заново    Пробел  Пауза",state,quality)
    label := NS.String.alloc()->initWithBytes(raw_data(title),NS.UInteger(len(title)),4)
    win->setTitle(label)
    label->release()
}

play :: proc(r: ^Renderer, audio: ^NS.Sound, smoke: bool) {
    app := NS.Application.sharedApplication()
    app->setActivationPolicy(smoke ? .Accessory : .Regular)
    bounds := NS.Screen.mainScreen()->visibleFrame()
    width := min(1280.0,bounds.size.width*0.91,(bounds.size.height-72)*16/9)
    rect := NS.Rect{{0,0},{width,width*9/16}}
    win := NS.Window.alloc()->initWithContentRect(rect,{.Titled,.Closable,.Miniaturizable},.Buffered,false)
    win->setReleasedWhenClosed(false)
    defer win->release()
    layer := make_layer(r)
    win->contentView()->setWantsLayer(true)
    win->contentView()->setLayer(layer)
    layer->setDrawableSize({f64(r.w),f64(r.h)})
    win->center()
    if !smoke { win->makeKeyAndOrderFront(nil) }
    app->finishLaunching()
    if !smoke { app->activateIgnoringOtherApps(true) }
    audio->setVolume(smoke ? 0 : 0.58)
    p := Player{drive=start(smoke ? .Film : .Chase), hq=true, running=true, first=true}
    engine:Motor
    if !motor_open(&engine) { fmt.eprintln("Audio output unavailable") }
    defer motor_close(&engine)
    last := CA.CurrentMediaTime()
    title_time: f64 = -1
    tick := 0
    for p.running {
        NS.scoped_autoreleasepool()
        defer free_all(context.temp_allocator)
        poll(app,&p,audio)
        if smoke {
            switch tick {
            case 2: key_event(&p,19,true,false,audio)
            case 3: key_event(&p,126,true,false,audio)
            case 4: key_event(&p,20,true,false,audio)
            case 5: key_event(&p,21,true,false,audio)
            case 6: key_event(&p,49,true,false,audio)
            }
            if tick==7 {
                assert(p.drive.mode==.Chase && p.drive.paused && !p.hq && p.drive.speed>32)
                break
            }
            tick+=1
        }
        if !p.running || (!smoke && !win->isVisible() && !win->isMiniaturized()) { break }
        now := CA.CurrentMediaTime()
        dt := min(f32(now-last),0.06)
        last=now
        input := Controls{p.held[123]||p.held[0],p.held[124]||p.held[2],p.held[126]||p.held[13],p.held[125]||p.held[1],p.held[56]||p.held[3],p.held[14]}
        if (p.drive.mode==.Film || !win->isMiniaturized()) && advance(&p.drive,input,dt) {
            audio->stop()
            p.first=true
        }
        motor_update(&engine,p.drive,p.muted || smoke || win->isMiniaturized())
        if smoke || now-title_time>0.17 {
            title_time=now
            caption(win,&p)
        }
        if win->isMiniaturized() { NS.Thread.sleepForTimeInterval(0.03); continue }
        samples := p.hq ? 3 : 1
        if frame := layer->nextDrawable(); frame!=nil {
            render(r,p.drive,samples,frame)
            if p.first && !p.drive.paused {
                p.first=false
                if p.drive.mode==.Film { audio->play() }
                last=CA.CurrentMediaTime()
            }
        }
        if p.drive.paused || p.drive.finished { NS.Thread.sleepForTimeInterval(0.024) }
    }
    audio->stop()
    win->orderOut(nil)
}

verify :: proc(r: ^Renderer, audio: ^NS.Sound) {
    assert(abs(f64(audio->duration())-40)<0.01)
    layer := make_layer(r)
    pixels := make([]u8,r.w*r.h*4)
    defer delete(pixels)
    for i in 0..<3 {
        NS.scoped_autoreleasepool()
        d := start(Mode(i))
        d.time=3.21+f32(i)
        d.distance=f32(i)*292
        surface := layer->nextDrawable()
        assert(surface!=nil)
        render(r,d,i==1 ? 1 : 3,surface)
        read_frame(r,pixels)
        green: int
        for n in 0..<r.w*r.h { green += int(pixels[n*4+1]) }
        mean := green/(r.w*r.h)
        assert(mean>1 && mean<220)
        fmt.printf("Mode %d OK, avg %d\n",i,mean)
    }
}
