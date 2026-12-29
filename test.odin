package nightrun

import "core:testing"
import la "core:math/linalg"

@(test)
test_camera :: proc(t: ^testing.T) {
    d := start()
    for i in 0..<1200 {
        d.time = f32(i)/30
        scene := plan(d)
        f := scene.forward.xyz
        u := scene.up.xyz
        testing.expect(t, abs(la.length(f)-1)<0.00001)
        testing.expect(t, abs(la.length(u)-1)<0.00001)
        testing.expect(t, abs(la.dot(f,u))<0.00001)
    }
}

@(test)
test_driving :: proc(t:^testing.T) {
    d:=start(.Chase)
    for _ in 0..<76 { advance(&d,{right=true,gas=true,hand=true},1.0/120) }
    testing.expect(t,d.yaw>.5 && d.slip>.4 && d.braking>.95 && d.pending>0)
    testing.expect(t,plan(d).cars[0].w==d.yaw)
    d.paused=true
    before:=d.distance
    advance(&d,{},0.05)
    testing.expect(t,before==d.distance)
    d.paused=false
    d.distance=1279.99
    advance(&d,{},0.06)
    testing.expect(t,d.finished && d.score>0 && d.distance==1280)
    testing.expect(t,d.pending==0)
}

@(test)
test_contact :: proc(t:^testing.T) {
    d:=start(.Chase)
    d.lane=4.8
    d.lateral=5
    d.pending=320
    advance(&d,{},1.0/120)
    testing.expect(t,d.event==.Crash && d.lateral<0 && d.speed<32 && d.pending==0 && d.spark>0)
    d=start(.Chase)
    d.distance=27.4
    d.lane=3.45
    advance(&d,{},.01)
    testing.expect(t,d.touched[0] && d.speed<22 && d.impact>.9)
    d=start(.Chase)
    d.distance=35.6
    d.lane=1.35
    advance(&d,{},.01)
    testing.expect(t,d.event==.Near && d.pending==350)
    for _ in 0..<185 { advance(&d,{},1.0/120) }
    testing.expect(t,d.score==350 && d.pending==0)
    d=start(.Chase)
    d.lane=4.24
    d.yaw=.58
    d.lateral=2
    advance(&d,{right=true,hand=true},.01)
    testing.expect(t,d.event==.Tap && d.pending>=200)
}

@(test)
test_boost :: proc(t:^testing.T) {
    d:=start(.Road)
    for _ in 0..<120 { advance(&d,{gas=true,nitro=true},1.0/120) }
    testing.expect(t,d.speed>46 && d.charge<.8 && d.boost>.97)
    testing.expect(t,plan(d).eye.w<plan(start(.Road)).eye.w)
    for _ in 0..<180 { advance(&d,{left=true,brake=true},.02) }
    testing.expect(t,d.speed==8 && abs(d.lane)<4.8)
}

@(test)
test_audio :: proc(t:^testing.T) {
    m:Motor
    samples:[2048]f32
    motor_update(&m,start(.Chase),false)
    synthesize(&m,samples[:])
    power:f32
    for v in samples { power+=v*v }
    testing.expect(t,power>1 && power<1024)
    motor_update(&m,start(.Chase),true)
    synthesize(&m,samples[:])
    testing.expect(t,abs(samples[2047])<.001)
}

@(test)
test_replay :: proc(t:^testing.T) {
    r:=Replay{drive=start(.Chase)}
    for i in 1..=240 {
        run_to(&r,f32(i)/4)
        d:=r.drive
        testing.expect(t,abs(d.lane)<4.8 && d.speed>=8 && d.speed<=61 && d.pending>=0)
        if i==24 { testing.expect(t,d.score>=3000 && d.boost>.95) }
    }
    testing.expect(t,r.drive.finished)
}

@(test)
test_shutter :: proc(t: ^testing.T) {
    cuts :: [?]f32{5.7,11.63,18,22.79,27.8,34.81}
    for cut in cuts {
        d:=start()
        d.time=cut
        testing.expect(t,sample_scene(d,0,10,1920,1080).exposure.x==cut)
        testing.expect(t,sample_scene(d,9,10,1920,1080).exposure.x==cut)
    }
}
