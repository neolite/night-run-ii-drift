package nightrun

import "core:fmt"
import MTL "vendor:darwin/Metal"
import NS "vendor:darwin/AppKit"

Item :: struct { rect, color, style: V4 }
Dash :: struct { items:[224]Item, n:int }
white :: V4{.99,.99,.97,1}
ice :: V4{.33,.925,1,1}
gold :: V4{1,.72,.24,1}
faint :: V4{.91,.955,1,.42}

rect :: proc(h:^Dash,x,y,w,height:f32, color:V4, code:f32 = -1, shear:f32=0) {
    h.items[h.n]={{x,y,w,height},color,{code,shear,0,0}}
    h.n+=1
}
label :: proc(h:^Dash,x,y,size:f32, msg:string, color:V4, align:f32=0, digits:bool=false) {
    advance_px:=size*(digits ? .523 : .508)
    span:f32
    for ch in msg {
        span+=digits ? advance_px : ch=='I' ? .26*size : ch==' ' ? .34*size : ch=='M'||ch=='W' ? .64*size : advance_px
    }
    left:=x-span*align
    for ch in msg {
        w:=digits ? advance_px : ch=='I' ? .26*size : ch==' ' ? .34*size : ch=='M'||ch=='W' ? .64*size : advance_px
        cx:=left+.5*w
        left+=w
        if ch==' ' { continue }
        rect(h,cx-size*.5,y-size*.5,size,size,color,f32(ch)+(digits ? 128 : 0),digits ? size*.138 : 0)
    }
}
dashboard :: proc(r:^Renderer, cmd:^MTL.CommandBuffer, d:Drive) {
    if d.mode==.Film { return }
    h:Dash
    label(&h,43,43,22,"NIGHT RUN",white)
    rect(&h,147,35,4,15,ice,-1,5)
    rect(&h,155,35,4,15,ice,-1,5)
    label(&h,173,43,22,"DRIFT",ice)
    rect(&h,44,68,192,3,faint)
    rect(&h,44,68,192*d.distance/1280,3,ice)
    label(&h,43,91,19,fmt.tprintf("%d M",int(1280-d.distance)),white)

    label(&h,1236,42,21,"SCORE",ice,1)
    label(&h,1236,79,49,fmt.tprintf("%06d",int(d.score)),white,1,true)
    if d.pending>=1 {
        label(&h,1236,125,31,fmt.tprintf("+%d   X%.1f",int(d.pending),d.chain),gold,1,true)
        rect(&h,1082,148,154,3,faint)
        rect(&h,1082,148,154*d.grace/1.45,3,gold)
    }
    label(&h,43,623,91,fmt.tprintf("%03d",int(d.speed*3.6)),white,0,true)
    label(&h,200,636,22,"KM/H",ice)
    rect(&h,45,665,198,5,faint,-1,2)
    rect(&h,45,665,198*d.speed/61,5,white,-1,2)
    label(&h,1236,634,24,"NITRO   E",d.boost>.25 ? gold : ice,1)
    for i in 0..<12 {
        x:=1040+f32(i)*16.4
        rect(&h,x,656,12,14,faint,-1,5)
        fill:=clamp(12*d.charge-f32(i),0,1)
        if fill>0 { rect(&h,x,656,12*fill,14,d.boost>.25 ? gold : ice,-1,5) }
    }
    if d.finished || d.paused {
        rect(&h,0,0,1280,720,{.017,.026,.067,.67})
        label(&h,640,269,29,d.finished ? "FINISH   /   1.28 KM" : "PAUSED",ice,.5)
        label(&h,640,350,112,fmt.tprintf("%06d",int(d.score)),white,.5,true)
        msg:=d.finished ? fmt.tprintf("%.2f S    /    R   RESTART",d.time) : "SPACE   RESUME"
        label(&h,640,437,26,msg,white,.5)
    } else if d.notice>0 {
        msg:=""
        switch d.event {
        case .Near: msg="NEAR MISS"
        case .Crash: msg="IMPACT"
        case .Tap: msg="WALL TAP"
        case .Bank: msg="BANKED"
        case .None:
        }
        if d.award>=1 { msg=fmt.tprintf("%s   +%d",msg,int(d.award)) }
        label(&h,640,108,32,msg,d.event==.Crash ? V4{1,.32,.18,1} : gold,.5)
    } else if d.slip>.06 {
        label(&h,640,112,28,fmt.tprintf("DRIFT   %d DEG",int(abs(d.yaw-d.lateral/d.speed)*57.296)),gold,.5)
    } else if d.time<3.5 {
        label(&h,640,65,21,"WASD    /    SHIFT   HANDBRAKE",white,.5)
    }
    pass:=MTL.RenderPassDescriptor.renderPassDescriptor()
    a:=pass->colorAttachments()->objectAtIndexedSubscript(0)
    a->setTexture(r.output)
    a->setLoadAction(.Load)
    a->setStoreAction(.Store)
    enc:=cmd->renderCommandEncoderWithDescriptor(pass)
    enc->setRenderPipelineState(r.dash)
    enc->setFragmentTexture(r.font,0)
    for i:=0;i<h.n;i+=80 {
        n:=NS.UInteger(min(80,h.n-i))
        enc->setVertexBytes(&h.items[i],n*size_of(Item),0)
        enc->drawPrimitives(.Triangle,0,6,n)
    }
    enc->endEncoding()
}
