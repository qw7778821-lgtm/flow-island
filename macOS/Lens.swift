import AppKit

extension IslandView {
    static func lens(_ path:NSBezierPath,_ bounds:R){
        let w=bounds.width,h=bounds.height,small=h>36 && h<74
        let opaque=NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
        if opaque {color(0x101116).setFill();path.fill()}
        else {
            let stops:[NSColor]=small
                ? [color(0x010206,0.99),color(0x030408,0.98),color(0x131219,0.90),color(0x695f58,0.35),color(0xddd4c3,0.17),color(0xffecd5,0.48)]
                : [color(0x030405,0.93),color(0x0a0b10,0.84),color(0x19191e,0.67),color(0x25242a,0.55),color(0x292830,0.55),color(0x564e48,0.52)]
            NSGradient(colors:stops,atLocations:[0,0.35,0.53,0.66,0.89,1],colorSpace:.sRGB)?.draw(from:.zero,to:NSPoint(x:0,y:h),options:[])
        }
        if small {
            let edge=IslandGeometry.outline(bounds,inset:0.5)
            color(0xf6f3ff,0.2).setStroke();edge.lineWidth=0.7;edge.stroke()
        }
        guard h>36 else{return}
        let y=small ? h*0.60:h-2
        let spread=small ? w*0.48:w*0.36
        // Spectral caustic focused at the equator, tapering into the smoked glass.
        func flare(_ x:CGFloat,_ cy:CGFloat,_ width:CGFloat,_ height:CGFloat,_ c:Int,_ alpha:CGFloat){
            let ctx=NSGraphicsContext.current!.cgContext
            ctx.saveGState()
            ctx.translateBy(x:x,y:cy);ctx.scaleBy(x:width,y:height)
            NSGradient(starting:color(c,alpha),ending:color(c,0))?.draw(fromCenter:.zero,radius:0,toCenter:.zero,radius:1,options:[])
            ctx.restoreGState()
        }
        if small {
            flare(w*0.18,h*0.79,w*0.13,h*0.36,0xffe7c6,0.39)
            flare(w*0.82,h*0.79,w*0.13,h*0.36,0xd7e5ff,0.31)
            flare(w*0.5,h-1,w*0.36,2.5,0xfff9dc,0.85)
            let rim=NSBezierPath();rim.move(to:NSPoint(x:0.5,y:h/2))
            rim.curve(to:NSPoint(x:w-0.5,y:h/2),controlPoint1:NSPoint(x:w*0.26,y:y+(y-h/2)/3),controlPoint2:NSPoint(x:w*0.74,y:y+(y-h/2)/3))
            rim.lineWidth=0.55;color(0xfffaff,0.43).setStroke();rim.stroke()
        }
        let intensity:CGFloat=small ? 1:0.56
        flare(w*0.5,y,spread,small ? 5:6,0xfff7ec,0.45*intensity)
        for (i,hue) in [0x70ffff,0xff7192,0xffe582,0x639aff,0xaa7eff].enumerated() {
            flare(w*0.5+CGFloat(i-2)*spread*0.22,y,spread*0.42,small ? 2.6:2.2,hue,0.92*intensity)
        }
        flare(w*0.5,y,spread*0.66,1.2,0xffffff,intensity)
        flare(w*0.5,y,spread*0.28,2.7,0xffffff,intensity)
    }
}

extension IslandView {
    static func lensImage(_ size:NSSize)->CGImage? {
        guard let rep=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:Int(size.width*2),pixelsHigh:Int(size.height*2),bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0),let ctx=NSGraphicsContext(bitmapImageRep:rep) else{return nil}
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current=ctx
        ctx.cgContext.translateBy(x:0,y:size.height*2)
        ctx.cgContext.scaleBy(x:2,y:-2)
        let box=R(origin:.zero,size:size),shape=IslandGeometry.outline(box)
        shape.addClip()
        color(0x665953).setFill();shape.fill()
        lens(shape,box)
        NSGraphicsContext.restoreGraphicsState()
        return rep.cgImage
    }
}
