package nightrun

import "core:math"
import la "core:math/linalg"

V3 :: [3]f32
V4 :: [4]f32
// Match the 15 float4 uniforms consumed by night.metal.
Scene :: struct #align(16) {
    eye, forward, right, up, exposure: V4,
    cars: [7]V4,
    dynamics, effects, contact: V4,
}
#assert(size_of(Scene) == 240)

fract :: proc(x: f32) -> f32 { return x-math.floor(x) }
sin :: math.sin_f32
cos :: math.cos_f32
ramp :: proc(a, b, t: f32) -> f32 {
    u := clamp((t-a)/(b-a), 0, 1)
    return u*u*(3-2*u)
}
pulse :: proc(t, a, b: f32) -> f32 {
    return ramp(a,a+0.26,t) * (1-ramp(b-0.24,b,t))
}
world :: proc(x,y,z: f32) -> V3 {
    return {x + (17*sin(0.011*z) + 8*sin(0.019*z+2.1)), y+1.69*sin(0.016*z), z}
}
car :: proc(x,z: f32, brake: f32 = 0, yaw: f32 = 0) -> V4 {
    return {x,z,brake,yaw}
}
plan :: proc(d: Drive) -> Scene {

    t := d.time
    z := t * 32.0
    bx := 1.62 - 2.95*ramp(2.0,5.0,t) + 1.15*sin(t*0.731) + 3.42*ramp(12.0,15.0,t) -
        4.9*ramp(22.0,25.0,t) - 0.34*ramp(28.0,31.0,t) + 0.95*ramp(34.0,37.0,t)
    bz := z + 9.0 + 4.0*sin(0.84*t+0.2) + 10.0*ramp(11.0,15.0,t) + 6.0*ramp(15.0,18.0,t) -
        16.0*ramp(19.0,25.0,t) + 14.0*ramp(32.4,39.4,t)
    kx := 3.47 + 0.28*sin(0.8*t) - 0.62*ramp(24.0,27.0,t) + 1.26*ramp(27.0,28.5,t) - 1.91*ramp(34.0,37.0,t)
    kz := z - 2.9 + 10.9*ramp(5.0,11.8,t) + 8.0*ramp(12.0,16.0,t) - 18.0*ramp(16.0,18.3,t) +
        13.33*ramp(18.9,24.5,t) - 5.67*ramp(25.0,28.5,t) + 10.0*ramp(30.8,34.8,t) + 19.0*ramp(35.0,40.0,t)
    blue_brake := pulse(t,3.54,4.24)+pulse(t,13.42,14.24)+pulse(t,24.17,25.9)+pulse(t,31.56,32.06)
    black_brake := pulse(t,26.29,28.42)+pulse(t,30.23,31.24)+pulse(t,34.0,34.76)
    blue := car(bx,bz,blue_brake,0.025*cos(0.731*t))
    black := car(kx,kz,black_brake,0.0)
    traffic1 := car(-3.56,93.0+t*26.8)
    traffic2 := car(0.08,247.0+t*27.4)
    traffic3 := car(3.48,183.0+t*28.5)
    traffic4 := car(-3.47,376.0+t*23.64)
    x: f32 = 0.0
    y: f32 = 1.19
    tx: f32 = 0.0
    ty: f32 = 1.08
    tz := bz
    fov: f32 = 38.0
    roll: f32 = 0.008
    focus: f32 = 0.0
    light: f32 = 0.91
    film := d.mode == .Film
    if !film {
        z = d.distance
        black,traffic1,traffic2,traffic3,traffic4=traffic(t,0),traffic(t,1),traffic(t,2),traffic(t,3),traffic(t,4)
        blue=car(d.lane,z+5.6,d.braking,d.yaw)
        x=d.lane
        tx=x*.87+d.lateral*.22+d.yaw*1.12
        tz=z+15
        fov=45+13*ramp(14,55,d.speed)+6*d.boost
        roll=d.roll*.29+.031*d.impact*sin(t*79)
        light=1.03
        if d.mode==.Chase {
            x=clamp(x-.84*d.yaw,-5.1,5.1)
            z-=.84+.25*d.slip
            y=1.84+.12*d.slip
            ty=1.04
        } else {
            // Place the road camera just ahead of the hood. Hide the player mesh.
            z+=5.6
            blue=car(0,-500)
            tx+=d.yaw*1.8
            y=1.22
            ty=1.06
        }
        x+=.065*d.impact*sin(121*t)
        y+=.041*d.impact*sin(99*t)
    } else if t < 5.7 {
        x = 0.61+0.83*sin(t*0.77)
        y = 1.24
        fov = 28.0+10.0*ramp(2.4,5.6,t)
        tx = bx*0.91+0.127
        ty = 1.292
    } else if t < 11.63 {
        x = -0.597+0.25*sin(t*1.6)
        tx = kx
        ty = 0.824
        tz = kz+0.59*cos(t+0.43)
        fov = 32.0-8.0*ramp(8.0,11.0,t)
        light = 0.82
        y = 1.05
        roll = -0.009
    } else if t < 18.0 {
        x = -0.97
        tx = bx*0.69
        ty = 1.39
        fov = 18.6
        focus = pulse(t,14.89,16.28)*1.1 + 0.26*pulse(t,16.38,16.84)
        roll = 0.033
    } else if t < 22.79 {
        x = -1.124+0.32*cos(t*1.39)
        tx = kx
        tz = kz+0.63*sin(t*1.8)
        ty = 1.025
        fov = 26.1
        y = 1.08
        roll = -0.011
    } else if t < 27.8 {
        x = -0.53
        tx = bx*0.36+kx*0.47
        tz = (kz+bz)*0.5
        ty = 1.85
        fov = 30.0+5.0*ramp(24.0,27.0,t)
        roll = 0.014
        y = 1.32
        focus = 0.42*pulse(t,23.01,23.74)
    } else if t < 34.81 {
        x = -0.41
        tx = kx*0.875+bx*0.125
        ty = 1.205
        tz = kz
        fov = 33.0-11.0*ramp(28.0,32.0,t)
        roll = -0.009
        focus = 0.47*pulse(t,28.27,28.91)
    } else {
        blue = car(-3.89,kz-16.5)
        x = -1.283+0.23*sin(t*2.7)
        tx = kx
        z = kz-6.49+9.84*ramp(34.84,40.5,t)
        tz = kz+0.49*sin(t*2.16)
        ty = 0.874
        fov = 32.4+5.0*ramp(36.0,39.0,t)
        light = 0.49
        focus = 0.81*pulse(t,35.47,36.28)
        y = 1.069
        roll = 0.016
    }

    shake := 0.0026*sin(t*8.15)+0.0023*sin(t*12.89)+0.00116*sin(t*34.8)+0.00086*sin(t*62.0)
    if film {
        handheld := sin(t*3.1)*sin(t*1.01)
        road := sin(t*7.61)*sin(t*4.76)
        bump := fract((z+3.0)/25.0)*25.0/32.0
        shake += 0.009*handheld+0.0024*road+0.006*math.exp(-15.0*bump)*sin(46.0*bump)
        tx += 0.074*cos(t*4.99)+0.162*sin(1.71*t)+0.18*handheld
        roll += 0.019*sin(t*2.7)+0.008*road
        light *= 0.954+0.079*sin(1.311*t)+0.059*cos(4.621*t)
    }
    eye := world(x,y+0.016*sin(14.0*t)+0.012*sin(t*23.14),z)
    delta := world(tx,ty,tz)-eye
    drift := V3{0.009*sin(4.4*t)+0.38*shake,shake+0.005*sin(2.4*t),0.002*cos(5.0*t)}
    forward := la.normalize(delta + la.length(delta)*drift)
    side := la.normalize(la.cross(V3{0,1,0},forward))
    roll += 0.008*sin(t*3.1)+shake
    right := side*cos(roll)+la.cross(forward,side)*sin(roll)
    up := la.cross(forward,right)
    fade: f32 = film ? ramp(0,0.35,t)*(1-ramp(39.45,40,t)) : 1
    return Scene{
        eye = {eye.x,eye.y,eye.z,1 / math.tan(fov*0.008726646)},
        forward = {forward.x,forward.y,forward.z,light},
        right = {right.x,right.y,right.z,0},
        up = {up.x,up.y,up.z,0},
        exposure = {t,film ? 32 : d.speed,focus,fade},
        dynamics = {d.steering*.4-.91*d.yaw,d.roll,d.pitch,d.slip},
        effects = {ramp(12,58,d.speed),d.boost,d.impact,d.mode==.Chase ? 1 : 0},
        contact = {d.spark,d.wall_side,d.flash,film ? 0 : d.lateral},
        cars = {blue,black,traffic1,traffic2,traffic3,traffic4,car(x,z,film ? 0 : 1)},
    }
}

sample_scene :: proc(d: Drive, index,count,w,h: int) -> Scene {
    i := f32(index)
    shift := ((i+0.5)/f32(count)-0.5)/57
    cuts :: [?]f32{5.7,11.63,18,22.79,27.8,34.81}
    for cut in cuts {
        if (d.time-cut)*(d.time+shift-cut) <= 0 { shift = 0 }
    }
    pose := d
    pose.time += shift
    if pose.mode != .Film { pose.distance += pose.speed*shift; pose.lane+=pose.lateral*shift; pose.yaw+=pose.spin*shift }
    scene := plan(pose)
    if count > 1 { scene.exposure.y *= count <= 3 ? 0.51 : 0.24 }
    if index != 0 {
        scene.right.w = 2*(fract(i*0.618034)-0.5)/f32(w)
        scene.up.w = 2*(fract(i*0.41421)-0.5)/f32(h)
    }
    return scene
}
