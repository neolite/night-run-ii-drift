package nightrun

import "base:runtime"
import AT "vendor:darwin/AudioToolbox"
import "core:sync"
import "core:math"

Motor :: struct {
    queue: AT.QueueRef,
    // Snapshot packed in one atomic word so the callback can run without locks.
    params:u64,
    phase, wheel, hz, gain, low, turbine, slide, blow, hit, wind, drive:f32,
    noise:u32,
}
motor_update :: proc(m:^Motor, d:Drive, muted:bool) {
    value:u64
    if !muted && d.mode!=.Film && !d.paused && !d.finished {
        value=u64(d.speed*100) | u64(d.throttle*255)<<16 | u64(d.slip*255)<<24 |
            u64(d.boost*255)<<32 | u64(d.impact*255)<<40 | u64(d.flash*255)<<48
    }
    sync.atomic_store(&m.params,value)
}
synthesize :: proc(m:^Motor, data:[]f32) {
    p:=sync.atomic_load(&m.params)
    speed:=f32(p&65535)*.01
    gas:=f32((p>>16)&255)/255
    slip:=f32((p>>24)&255)/255
    boost:=f32((p>>32)&255)/255
    hit:=f32((p>>40)&255)/255
    vent:=f32((p>>48)&255)/255
    gear:=math.floor(speed/14)
    freq:=40+speed*2.39-gear*15+gas*15+boost*9
    for &sample in data {
        m.noise=m.noise*1664525+1013904223
        noise:=f32(m.noise>>8)/8388608-1
        m.low+=.045*(noise-m.low)
        m.wind+=.19*(noise-m.wind)
        m.hz+=.00062*(freq-m.hz)
        m.phase=fract(m.phase+m.hz/48000)
        m.wheel=fract(m.wheel+(863+117*slip+220*m.low)/48000)
        m.turbine=fract(m.turbine+(1220+350*gas+320*boost)/48000)
        m.gain+=.004*(f32(int(p!=0))-m.gain)
        m.drive+=.002*(gas-m.drive)
        m.slide+=.002*(slip-m.slide)
        m.hit+=.01*(hit-m.hit)
        m.blow+=.005*(vent-m.blow)
        phi:=m.phase*6.283185
        rumble:=sin(phi)+.49*sin(2*phi+.42)+.24*sin(3*phi)+.11*sin(6*phi)
        engine:=rumble*(.071+.075*m.drive+.042*m.low)+m.low*(.09+.18*m.drive)
        road:=m.wind*speed*.0029
        tires:=m.slide*(.086*sin(m.wheel*6.283185)+.3*m.wind+.069*noise)
        turbo:=boost*(.024*sin(m.turbine*6.283185)+.07*noise)+m.blow*(noise-m.wind)*.115
        knock:=m.hit*m.hit*(m.low*1.76+.15*noise)
        sample=clamp((engine+road+tires+turbo+knock)*m.gain,-.94,.94)
    }
}
fill_audio :: proc "c" (user:rawptr,q:AT.QueueRef,b:AT.QueueBufferRef) {
    context=runtime.default_context()
    buffer:=cast([^]f32)b.mAudioData
    synthesize(cast(^Motor)user,buffer[:int(b.mAudioDataBytesCapacity/4)])
    b.mAudioDataByteSize=b.mAudioDataBytesCapacity
    AT.QueueEnqueueBuffer(q,b,0,nil)
}
motor_open :: proc(m:^Motor) -> bool {
    format:=AT.StreamBasicDescription{mSampleRate=48000,mFormatID=.LinearPCM,mFormatFlags=.NativeFloatPacked,
        mBytesPerPacket=4,mFramesPerPacket=1,mBytesPerFrame=4,mChannelsPerFrame=1,mBitsPerChannel=32}
    if AT.QueueNewOutput(&format,fill_audio,m,nil,nil,0,&m.queue)!=0 { return false }
    for _ in 0..<3 {
        b:AT.QueueBufferRef
        if AT.QueueAllocateBuffer(m.queue,2048,&b)!=0 { motor_close(m); return false }
        fill_audio(m,m.queue,b)
    }
    if AT.QueueStart(m.queue,nil)!=0 { motor_close(m); return false }
    return true
}
motor_close :: proc(m:^Motor) {
    if m.queue!=nil { AT.QueueDispose(m.queue,true); m.queue=nil }
}
