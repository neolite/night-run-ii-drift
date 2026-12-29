package nightrun

import "core:fmt"
import NS "vendor:darwin/AppKit"
import CA "vendor:darwin/QuartzCore"
import MTL "vendor:darwin/Metal"

foreign import libc "system:c"
foreign libc {
    // Match the grain texture of the original Darwin implementation.
    rand :: proc() -> i32 ---
}

Renderer :: struct {
    w,h: int,
    gpu: ^MTL.Device,
    queue: ^MTL.CommandQueue,
    raster, trails, dash: ^MTL.RenderPipelineState,
    post, isolate, integrate: ^MTL.ComputePipelineState,
    depth_state, overlay: ^MTL.DepthStencilState,
    meshes: [3]^MTL.Buffer,
    maps: [4]^MTL.Texture,
    hdr, merged, depth, accumulator, output, hot, lut, font: ^MTL.Texture,
}

texture :: proc(gpu: ^MTL.Device, format: MTL.PixelFormat, w,h: int, mip: bool, usage: MTL.TextureUsage) -> ^MTL.Texture {
    d := MTL.TextureDescriptor.texture2DDescriptorWithPixelFormat(format,NS.UInteger(w),NS.UInteger(h),mip)
    d->setUsage(usage)
    return gpu->newTextureWithDescriptor(d)
}
region :: proc(w,h: int) -> MTL.Region {
    return {{0,0,0},{NS.UInteger(w),NS.UInteger(h),1}}
}
load_texture :: proc(gpu: ^MTL.Device, path: ^NS.String, width: int) -> ^MTL.Texture {
    t := texture(gpu,.RGBA8Unorm,width,width,true,{.ShaderRead})
    data := NS.Data.dataWithContentsOfFile(path)
    assert(data!=nil && int(data->length())==width*width*4)
    t->replaceRegion(region(width,width),0,data->bytes(),NS.UInteger(width*4))
    return t
}
make_grain :: proc(gpu: ^MTL.Device) -> ^MTL.Texture {
    tex := texture(gpu,.RGBA8Unorm,1024,1024,true,{.ShaderRead})
    pixels := make([]u8,1024*4096)
    defer delete(pixels)
    for y in 0..<1024 {
        for x in 0..<1024 {
            n := (y*1024+x)*4
            pixels[n] = u8(rand()%256)
            pixels[n+1] = u8(rand()%256)
            if x%8==0 || y%8==0 { pixels[n+2]=u8(rand()%256) }
            else { pixels[n+2]=u8((int(pixels[n-2])+int(pixels[n-4094]))/2) }
        }
    }
    tex->replaceRegion(region(1024,1024),0,raw_data(pixels),4096)
    return tex
}

make_lut :: proc(gpu:^MTL.Device) -> ^MTL.Texture {
    lut:=texture(gpu,.RGBA8Unorm,289,17,false,{.ShaderRead})
    data: [17*17*17*4]u8
    for b in 0..<17 { for g in 0..<17 { for r in 0..<17 {
        i:=4*((17*g+b)*17+r)
        rgb:=V3{f32(r),f32(g),f32(b)}/16
        l:=rgb.x*.22+rgb.y*.71+rgb.z*.07
        shadows:=V3{-.008,.018,.036}*(1-ramp(.06,.48,l))
        gold:=V3{.032,.006,-.036}*ramp(.38,.93,l)
        rgb+=(rgb-l)*.052+shadows+gold
        for v,j in rgb { data[i+j]=u8(clamp(v,0,1)*255+.5) }
        data[i+3]=255
    } } }
    lut->replaceRegion(region(289,17),0,&data,289*4)
    return lut
}

setup :: proc(w,h: int) -> (r: Renderer) {
    NS.scoped_autoreleasepool()
    r.w, r.h = w,h
    gpu := MTL.CreateSystemDefaultDevice()
    assert(gpu!=nil,"Metal is not available")
    r.gpu = gpu
    r.queue = gpu->newCommandQueue()
    source := NS.String.stringWithContentsOfFile_encoding_error(NS.AT("night.metal"),4,nil)
    assert(source!=nil,"Missing night.metal")
    lib,err := gpu->newLibraryWithSource(source,nil)
    if lib==nil { panic(err->localizedDescription()->odinString()) }
    defer lib->release()
    v := lib->newFunctionWithName(NS.AT("vs"))
    f := lib->newFunctionWithName(NS.AT("fs"))
    film := lib->newFunctionWithName(NS.AT("film"))
    defer v->release()
    defer f->release()
    defer film->release()
    pd := MTL.RenderPipelineDescriptor.alloc()->init()
    defer pd->release()
    pd->setVertexFunction(v)
    pd->setFragmentFunction(f)
    pd->colorAttachments()->objectAtIndexedSubscript(0)->setPixelFormat(.RGBA16Float)
    pd->setDepthAttachmentPixelFormat(.Depth32Float)
    r.raster,err = gpu->newRenderPipelineStateWithDescriptor(pd)
    if r.raster==nil { panic(err->localizedDescription()->odinString()) }
    tv:=lib->newFunctionWithName(NS.AT("trail_vs"))
    tf:=lib->newFunctionWithName(NS.AT("trail_fs"))
    defer tv->release()
    defer tf->release()
    pd->setVertexFunction(tv)
    pd->setFragmentFunction(tf)
    r.trails,err=gpu->newRenderPipelineStateWithDescriptor(pd)
    if r.trails==nil { panic(err->localizedDescription()->odinString()) }
    dv:=lib->newFunctionWithName(NS.AT("dash_vs"))
    df:=lib->newFunctionWithName(NS.AT("dash_fs"))
    defer dv->release()
    defer df->release()
    pd->setVertexFunction(dv)
    pd->setFragmentFunction(df)
    pd->setDepthAttachmentPixelFormat(.Invalid)
    pd->colorAttachments()->objectAtIndexedSubscript(0)->setPixelFormat(.BGRA8Unorm)
    r.dash,err=gpu->newRenderPipelineStateWithDescriptor(pd)
    if r.dash==nil { panic(err->localizedDescription()->odinString()) }
    r.font=texture(gpu,.R8Unorm,1024,1024,true,{.ShaderRead})
    mask:=NS.Data.dataWithContentsOfFile(NS.AT("dash.bin"))
    assert(mask!=nil && mask->length()==1024*1024)
    r.font->replaceRegion(region(1024,1024),0,mask->bytes(),1024)
    combine:=lib->newFunctionWithName(NS.AT("integrate"))
    defer combine->release()
    r.integrate,err=gpu->newComputePipelineStateWithFunction(combine)
    if r.integrate==nil { panic(err->localizedDescription()->odinString()) }
    r.merged=texture(gpu,.RGBA16Float,w,h,true,{.ShaderRead,.ShaderWrite})
    r.post,err = gpu->newComputePipelineStateWithFunction(film)
    if r.post==nil { panic(err->localizedDescription()->odinString()) }
    isolate:=lib->newFunctionWithName(NS.AT("isolate"))
    defer isolate->release()
    r.isolate,err=gpu->newComputePipelineStateWithFunction(isolate)
    if r.isolate==nil { panic(err->localizedDescription()->odinString()) }
    r.lut=make_lut(gpu)
    r.hot=texture(gpu,.RGBA16Float,(w+1)/2,(h+1)/2,true,{.ShaderRead,.ShaderWrite})
    z := MTL.DepthStencilDescriptor.alloc()->init()
    defer z->release()
    z->setDepthCompareFunction(.Less)
    z->setDepthWriteEnabled(true)
    r.depth_state = gpu->newDepthStencilStateWithDescriptor(z)
    z->setDepthWriteEnabled(false)
    r.overlay=gpu->newDepthStencilStateWithDescriptor(z)
    paths := [3]^NS.String{NS.AT("route.bin"), NS.AT("hatch.bin"), NS.AT("glass.bin")}
    for path,i in paths {
        data := NS.Data.dataWithContentsOfFile(path)
        assert(data!=nil && data->length()%108==0)
        r.meshes[i] = gpu->newBufferWithBytes(data->bytes(),data->length(),{})
    }
    r.hdr = texture(gpu,.RGBA16Float,w,h,true,{.ShaderRead,.RenderTarget})
    r.depth = texture(gpu,.Depth32Float,w,h,false,{.RenderTarget})
    r.accumulator = texture(gpu,.RGBA16Float,w,h,false,{.ShaderRead,.ShaderWrite})
    r.output = texture(gpu,.BGRA8Unorm,w,h,false,{.ShaderRead,.ShaderWrite,.RenderTarget})
    r.maps[0] = load_texture(gpu,NS.AT("signs.bin"),1024)
    r.maps[1] = make_grain(gpu)
    r.maps[2] = load_texture(gpu,NS.AT("clean_asphalt.bin"),2048)
    r.maps[3] = load_texture(gpu,NS.AT("dirty_concrete.bin"),2048)
    cmd := r.queue->commandBuffer()
    b := cmd->blitCommandEncoder()
    b->generateMipmapsForTexture(r.font)
    for t in r.maps { b->generateMipmapsForTexture(t) }
    b->endEncoding()
    cmd->commit()
    return
}

destroy :: proc(r: ^Renderer) {
    for mesh in r.meshes { mesh->release() }
    for tex in r.maps { tex->release() }
    r.font->release()
    r.dash->release()
    r.overlay->release()
    r.merged->release()
    r.integrate->release()
    r.trails->release()
    r.hot->release()
    r.lut->release()
    r.isolate->release()
    r.output->release()
    r.accumulator->release()
    r.hdr->release()
    r.depth->release()
    r.depth_state->release()
    r.post->release()
    r.raster->release()
    r.queue->release()
}

encode :: proc(r: ^Renderer, cmd: ^MTL.CommandBuffer, s: ^Scene,d:Drive,index,count:int) {
    pass := MTL.RenderPassDescriptor.renderPassDescriptor()
    a := pass->colorAttachments()->objectAtIndexedSubscript(0)
    a->setTexture(r.hdr)
    a->setLoadAction(.Clear)
    a->setStoreAction(.Store)
    a->setClearColor({0.009,0.0065,0.013,460})
    z := pass->depthAttachment()
    z->setTexture(r.depth)
    z->setLoadAction(.Clear)
    z->setStoreAction(.DontCare)
    z->setClearDepth(1)
    enc := cmd->renderCommandEncoderWithDescriptor(pass)
    enc->setRenderPipelineState(r.raster)
    enc->setDepthStencilState(r.depth_state)
    enc->setVertexBytes(s,size_of(Scene),1)
    enc->setFragmentBytes(s,size_of(Scene),1)
    for tex,i in r.maps { enc->setFragmentTexture(tex,NS.UInteger(i)) }
    // Draw the roadway, opaque car bodies and finally the tinted windows.
    for mesh,i in r.meshes {
        enc->setVertexBuffer(mesh,0,0)
        enc->drawPrimitives(.Triangle,0,mesh->length()/36,i==0 ? 1 : 6)
    }
    if d.mode==.Chase && (d.slip>0 || d.spark>0 || d.flash>0 || d.boost>.01 || d.tracks[(d.head+43)%48].w>0) {
        history:[48]V4
        for i in 0..<48 { history[i]=d.tracks[(d.head+47-i)%48] }
        enc->setRenderPipelineState(r.trails)
        enc->setDepthStencilState(r.overlay)
        enc->setVertexBytes(&history,size_of(history),2)
        enc->drawPrimitives(.Triangle,0,6,219)
    }
    enc->endEncoding()
    src:=r.hdr
    if d.mode!=.Film && count>1 {
        mix:=cmd->computeCommandEncoder()
        n:=u32(index)
        mix->setComputePipelineState(r.integrate)
        mix->setTexture(r.hdr,0)
        mix->setTexture(r.merged,1)
        mix->setBytes(&n,4,0)
        mix->dispatchThreads({NS.UInteger(r.w),NS.UInteger(r.h),1},{16,16,1})
        mix->endEncoding()
        if index+1<count { return }
        src=r.merged
        s.right.w=0
        s.up.w=0
    }
    if s.cars[6].z>0 {
        extract:=cmd->computeCommandEncoder()
        extract->setComputePipelineState(r.isolate)
        extract->setTexture(src,0)
        extract->setTexture(r.hot,1)
        extract->dispatchThreads({r.hot->width(),r.hot->height(),1},{16,16,1})
        extract->endEncoding()
    }
    blit := cmd->blitCommandEncoder()
    if s.cars[6].z>0 { blit->generateMipmapsForTexture(r.hot) }
    blit->generateMipmapsForTexture(src)
    blit->endEncoding()
    post := cmd->computeCommandEncoder()
    post->setComputePipelineState(r.post)
    post->setTexture(src,0)
    post->setTexture(r.accumulator,1)
    post->setTexture(r.output,2)
    post->setTexture(r.hot,3)
    post->setTexture(r.lut,4)
    post->setBytes(s,size_of(Scene),0)
    post->dispatchThreads({NS.UInteger(r.w),NS.UInteger(r.h),1},{16,16,1})
    post->endEncoding()
}

render :: proc(r: ^Renderer, d: Drive, samples: int, drawable: ^CA.MetalDrawable = nil) {
    cmd := r.queue->commandBuffer()
    for i in 0..<samples {
        s := sample_scene(d,i,samples,r.w,r.h)
        encode(r,cmd,&s,d,i,samples)
    }
    dashboard(r,cmd,d)
    if drawable!=nil {
        b := cmd->blitCommandEncoder()
        b->copyFromTexture(r.output,cast(^MTL.Texture)drawable->texture())
        b->endEncoding()
        cmd->presentDrawable(cast(^MTL.Drawable)drawable)
    }
    cmd->commit()
    cmd->waitUntilCompleted()
    if cmd->status()!=.Completed { panic(cmd->error()->localizedDescription()->odinString()) }
}
read_frame :: proc(r: ^Renderer, pixels: []u8) {
    assert(len(pixels)==r.w*r.h*4)
    r.output->getBytes(raw_data(pixels),NS.UInteger(r.w*4),region(r.w,r.h),0)
}
