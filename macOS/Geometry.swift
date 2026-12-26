import AppKit

struct IslandGeometry {
    let idle:NSSize,orb:NSSize
    init(_ screen:NSSize){
        let scale=min(1.22,max(0.9,min(screen.width/1440,screen.height/900)))
        func even(_ n:CGFloat)->CGFloat {2*(n*scale/2).rounded()}
        idle=NSSize(width:even(120),height:even(34))
        orb=NSSize(width:even(60),height:even(56))
    }
    static let inset:CGFloat=16
    static let button:CGFloat=36
    static let corner=inset+button/2
    static func radius(_ size:NSSize)->CGFloat {min(corner,min(size.height,size.width)/2)}
    static func outline(_ box:R,inset:CGFloat=0)->NSBezierPath {
        let r=max(0,radius(box.size)-inset)
        return NSBezierPath(roundedRect:box.insetBy(dx:inset,dy:inset),xRadius:r,yRadius:r)
    }
    static func control(_ column:Int)->R {
        R(x:inset+CGFloat(column)*48,y:inset,width:button,height:button)
    }
}
