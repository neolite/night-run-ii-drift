package nightrun

Mode :: enum { Film, Road, Chase }
Event :: enum { None, Near, Tap, Crash, Bank }
Drive :: struct {
    mode: Mode,
    time, distance, speed, lane, lateral: f32,
    paused, finished: bool,
    yaw, spin, steering, roll, pitch, braking, slip, grip_loss: f32,
    boost, charge, impact, freeze, wall_lock, traffic_lock, spark, flash, throttle: f32,
    wall_side: f32,
    score, pending, chain, grace, notice, award: f32,
    event: Event,
    passed, touched: [5]bool,
    tracks: [48]V4,
    track_clock: f32,
    head: int,
}
Controls :: struct { left, right, gas, brake, hand, nitro: bool }
start :: proc(mode: Mode = .Film) -> Drive {
    return {mode=mode, speed=32, charge=1, chain=1}
}

// Each car moves in road coordinates independently of player speed.
traffic :: proc(t:f32, i:int) -> V4 {
    lanes := [?]f32{3.44,-3.56,0.07,3.54,-3.45}
    ahead := [?]f32{37,81,161,256,348}
    speed := [?]f32{23,21,24,19,21}
    return car(lanes[i]+.13*sin(t*.71+f32(i)),ahead[i]+speed[i]*t,pulse(t,4+f32(i)*2,5+f32(i)*2))
}
notice :: proc(d:^Drive,event:Event,award:f32) {
    d.event=event
    d.notice=1.05
    d.award=award
}
bank :: proc(d:^Drive) {
    if d.pending>=1 {
        notice(d,.Bank,d.pending)
        d.score+=d.pending
    }
    d.pending,d.grace,d.chain=0,0,1
}
hit :: proc(d:^Drive, amount:f32) {
    d.impact=amount
    d.freeze=.031
    d.speed=max(8,d.speed*(1-.38*amount))
    d.pending,d.grace,d.chain=0,0,1
    d.spin*=-.33
    d.boost=0
    notice(d,.Crash,0)
}
step_drive :: proc(d:^Drive,c:Controls,dt:f32) {
    d.time+=dt
    d.impact=max(0,d.impact-2.65*dt)
    d.notice=max(0,d.notice-dt)
    d.wall_lock=max(0,d.wall_lock-dt)
    d.traffic_lock=max(0,d.traffic_lock-dt)
    d.spark=max(0,d.spark-3.1*dt)
    d.flash=max(0,d.flash-6.5*dt)
    if d.throttle>.85 && !c.gas && d.speed>31 { d.flash=1 }
    d.throttle+=(f32(int(c.gas))-d.throttle)*dt*14
    turn:=f32(int(c.right)-int(c.left))
    d.steering+=(turn-d.steering)*dt*12
    hand:=f32(int(c.hand))*ramp(10,22,d.speed)
    d.grip_loss+=(hand-d.grip_loss)*dt*(c.hand ? 9 : 2.9)
    pushing:=c.nitro && !c.brake && !c.hand && d.charge>0 && d.impact<.1
    if pushing { d.charge=max(0,d.charge-.32*dt) }
    else if !c.nitro { d.charge=min(1,d.charge+dt*(.036+.22*d.slip)) }
    d.boost+=(f32(int(pushing))-d.boost)*dt*7
    d.braking+=(f32(int(c.brake||c.hand))-d.braking)*dt*19
    accel:=.085*(32-d.speed)
    if c.gas || c.brake { accel=7.8*f32(int(c.gas))-17*f32(int(c.brake)) }
    accel+=d.boost*13-hand*6.8-3.6*d.slip-max(0,d.speed-50)*1.95
    d.speed=clamp(d.speed+accel*dt,8,61)
    d.pitch+=(clamp(accel*.0021,-.034,.024)-d.pitch)*dt*7

    // The handbrake drops rear grip. Yaw integrates independently of travel;
    // countersteering restores grip and arrests the rotation.
    target:=d.steering*(.084+.63*d.grip_loss)*ramp(3,19,d.speed)
    d.spin+=((target-d.yaw)*52-d.spin*(13-5.6*d.grip_loss))*dt
    d.yaw=clamp(d.yaw+d.spin*dt,-.84,.84)
    grip:=7.4-5.15*d.grip_loss
    want:=d.speed*(.102*d.steering+(.255-.19*d.grip_loss)*sin(d.yaw))
    side_accel:=(want-d.lateral)*grip
    d.lateral+=side_accel*dt
    d.roll+=(clamp(side_accel*.0029+d.yaw*.052,-.066,.066)-d.roll)*dt*8
    d.slip=ramp(.105,.57,abs(d.yaw-d.lateral/d.speed))*ramp(10,20,d.speed)
    d.lane+=d.lateral*dt
    d.distance+=d.speed*dt

    extent:=.85*cos(d.yaw)+1.85*abs(sin(d.yaw))
    edge:=5.62-extent
    if abs(d.lane)>edge {
        side:f32=d.lane<0 ? -1 : 1
        d.lane=edge*side
        if d.wall_lock==0 {
            d.wall_side=side
            d.spark=1
            if d.slip>.18 && abs(d.lateral)<4.4 {
                d.pending+=200*d.chain
                d.grace=1.45
                d.impact=.26
                notice(d,.Tap,200*d.chain)
            } else { hit(d,.68) }
            d.lateral=-side*max(2,abs(d.lateral)*.64)
            d.wall_lock=.86
        } else if side*d.lateral>0 { d.lateral=0 }
    }
    for i in 0..<5 {
        other:=traffic(d.time,i)
        dx:=d.lane-other.x
        dz:=d.distance+5.6-other.y
        width:=extent+.87
        if abs(dz)<4.1 && abs(dx)<width {
            d.touched[i]=true
            if d.traffic_lock==0 {
                hit(d,1)
                d.traffic_lock=.9
            }
            if dz< -3.2 {
                d.distance=other.y-5.6-4.11
                d.speed=min(d.speed,18)
            } else {
                side:f32=dx<0 ? -1 : 1
                if abs(other.x+side*width)>edge { side= -side }
                d.lane=clamp(other.x+side*width,-edge,edge)
                d.lateral=side*3.1
            }
        }
        if dz>4.1 && !d.passed[i] {
            d.passed[i]=true
            if !d.touched[i] && abs(dx)<width+.87 && d.speed>29 {
                d.pending+=350*d.chain
                d.grace=1.45
                notice(d,.Near,350*d.chain)
            }
        }
    }
    if d.slip>.05 && d.impact<.45 && d.wall_lock<.7 {
        d.chain=min(10,d.chain+dt*(.45+d.slip))
        d.pending+=d.slip*d.speed*dt*14*d.chain
        d.grace=1.45
    } else {
        d.grace=max(0,d.grace-dt)
        if d.grace==0 && d.pending>0 { bank(d) }
    }
    d.track_clock+=dt
    if d.track_clock>=.022 {
        d.track_clock-=.022
        d.tracks[d.head]={d.lane,d.distance+5.6,d.yaw,d.slip}
        d.head=(d.head+1)%len(d.tracks)
    }
    if d.distance>=1280 { d.distance=1280; bank(d); d.finished=true }
}
advance :: proc(d:^Drive, input:Controls, dt:f32) -> bool {
    if d.paused || d.finished { return false }
    if d.mode==.Film {
        d.time+=dt
        if d.time>=40 { d^=start(.Film); return true }
    } else {
        left:=dt
        for left>0 && !d.finished {
            delta:=min(left,1.0/120)
            left-=delta
            if d.freeze>0 { d.freeze=max(0,d.freeze-delta); continue }
            step_drive(d,input,delta)
        }
    }
    return false
}
