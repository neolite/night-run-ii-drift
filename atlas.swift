import AppKit
// Build an ASCII mask atlas from macOS fonts, with a second face for numerals.
let width = 1024, height = 1024
let ctx = CGContext(data:nil,width:width,height:height,bitsPerComponent:8,bytesPerRow:width,space:CGColorSpaceCreateDeviceGray(),bitmapInfo:0)!
NSGraphicsContext.current=NSGraphicsContext(cgContext:ctx,flipped:false)
for face in 0...1 {
    let font = face == 0 ? NSFont.systemFont(ofSize:44,weight:.bold) : NSFont.monospacedDigitSystemFont(ofSize:50,weight:.heavy)
    let attrs:[NSAttributedString.Key:Any] = [.font:font,.foregroundColor:NSColor.white]
    for code in 32...126 {
        let c = String(UnicodeScalar(code)!) as NSString
        let cx = code%16*64+32, cy = 1024 - (face*8+code/16)*64-32
        c.draw(at:NSPoint(x:Double(cx)-c.size(withAttributes:attrs).width/2,y:Double(cy)-Double(font.ascender+font.descender)/2+Double(font.descender)),withAttributes:attrs)
    }
}
try Data(bytes:ctx.data!,count:width*height).write(to:URL(fileURLWithPath:"assets/dash.bin"))
