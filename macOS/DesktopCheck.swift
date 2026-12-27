import AppKit
import QuartzCore

// Exercise the actual view handlers and window frame, including the first frames
// *after* the animated mask is detached. Never send events to other applications.
final class DesktopProbe:NSObject {
    let c:Controller
    var link:CADisplayLink!
    var reference=NSPoint.zero
    var stage="idle", ticks=0, errors=0, maxError:CGFloat=0
    var last=NSSize.zero
    var first=true
    var observed=Set<String>()
    init(_ owner:Controller){c=owner}
    @objc func sample(_ link:CADisplayLink){
        let frame=c.panel.frame
        var point=NSPoint(x:frame.midX,y:frame.maxY)
        var size=frame.size
        if c.animation != nil && c.root.layer?.mask?.presentation()==nil {return}
        if let path=c.root.layer?.mask?.presentation(){
            point.x=frame.minX+path.position.x
            point.y=frame.minY+path.position.y
            size=path.bounds.size
            observed.insert(stage)
        }
        let delta=hypot(point.x-reference.x,point.y-reference.y)
        if delta>0.6 && delta>maxError {print("anchor changed",stage,point,reference)}
        maxError=max(maxError,delta)
        if !first && stage.hasPrefix("close") && c.animation != nil && observed.contains(stage+"-sampled") && size.height>last.height+2 {
            print("height jumped",stage,last,size);errors+=1
        }
        if c.animation != nil {observed.insert(stage+"-sampled")}
        if !c.panel.isVisible {errors+=1}
        first=false;last=size;ticks+=1
    }
    func click(_ p:NSPoint) {
        let q=c.view.convert(p,to:nil)
        for type in [NSEvent.EventType.leftMouseDown,.leftMouseUp] {
            let event=NSEvent.mouseEvent(with:type,location:q,modifierFlags:[],timestamp:ProcessInfo.processInfo.systemUptime,windowNumber:c.panel.windowNumber,context:nil,eventNumber:1,clickCount:1,pressure:1)!
            if type == .leftMouseDown { c.view.mouseDown(with:event) }else{c.view.mouseUp(with:event)}
        }
    }
    func wait(_ t:Double,_ action:@escaping ()->Void){DispatchQueue.main.asyncAfter(deadline:.now()+t,execute:action)}
    func begin(){
        c.screen=NSScreen.screens.first
        c.layout(false)
        let frame=c.panel.frame
        reference=NSPoint(x:frame.midX,y:frame.maxY)
        print("standalone",c.standalone,"screen",c.display!.frame,"rest",frame)
        guard c.standalone && frame.size==c.geometry.idle else{exit(10)}
        link=c.display!.displayLink(target:self,selector:#selector(sample(_:)))
        link.add(to:.main,forMode:.common)
        wait(0.42){self.run(0)}
    }
    func run(_ i:Int) {
        guard !c.expanded,c.panel.frame.size==c.geometry.idle,c.animation==nil else{print("bad rest",i,c.panel.frame,c.expanded,c.animation as Any,c.motionGoal as Any,observed,ticks,c.root.layer?.mask?.presentation()?.bounds as Any);exit(11)}
        guard c.surface === c.compactSurface, !c.expandedSurface.panel.isVisible,
              c.compactSurface.panel.isVisible, c.expandedSurface.root.layer?.mask==nil else {exit(15)}
        if i>0 {
            let large=c.expandedSurface.panel.frame
            print("handoff",i,"hidden",large.size,"visible",c.panel.frame.size)
            guard large.width==404,large.height==254 else {exit(16)}
        }
        if i==3 {
            link.invalidate()
            print("screen-space ticks",ticks,"max drift",maxError,"jumps",errors,"animated",observed.sorted())
            guard ticks>40,maxError<=0.6,errors==0,observed.count>=12 else{exit(12)}
            print("PASS desktop");exit(0)
        }
        stage="open\(i)"
        click(NSPoint(x:c.view.bounds.midX,y:c.view.bounds.midY))
        wait(i==2 ? 0.19:0.82){[self] in
            guard c.expanded,c.surface === c.expandedSurface,!c.compactSurface.panel.isVisible else {print("did not expand");exit(13)}
            stage="close\(i)"
            if i==0 {
                let b=IslandGeometry.control(7)
                click(NSPoint(x:b.midX,y:b.midY))
            }else { c.outsideClick() }
            guard !c.expanded else{print("did not close");exit(14)}
            c.recheck()
            wait(0.90){self.run(i+1)}
        }
    }
}
