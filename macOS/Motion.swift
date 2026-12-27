import AppKit
import QuartzCore

// One continuous curve. The height is still moving when the width reverses.
struct IslandMorph {
    let a:NSSize,b:NSSize,orb:NSSize
    var opening:Bool { b.height>a.height || (b.height==a.height && b.width>a.width) }
    var staged:Bool {min(a.height,b.height)<=42 && max(a.height,b.height)>74}
    var duration:Double { staged ? (opening ? 0.40:0.34):(opening ? 0.30:0.25) }
    // Recover position from the displayed mask, including the narrow waist.
    func nearest(_ size:NSSize)->Double {
        var best=Double.infinity,position=0.0
        for i in 0...240 {
            let u=Double(i)/240
            let point=self.size(u)
            let d=hypot(point.width-size.width,point.height-size.height)
            if d<best {best=d;position=u}
        }
        // Refine only the winning interval. Keep endpoints exact, including
        // when Core Animation presents a point between two sampled frames.
        if best == 0 { return position }
        var lo=max(0,position-1.0/240), hi=min(1,position+1.0/240)
        func error(_ t:Double)->Double {
            let p=self.size(t)
            return hypot(p.width-size.width,p.height-size.height)
        }
        for _ in 0..<20 {
            let d=(hi-lo)/3
            if error(lo+d)<error(hi-d) {hi-=d} else {lo+=d}
        }
        let mid=(lo+hi)/2
        return error(mid)<best ? mid:position
    }
    func size(_ time:Double)->NSSize {
        if time<=0 {return a}
        if time>=1 {return b}
        let small=opening ? a:b,large=opening ? b:a
        let t=opening ? time:1-time
        let pivot=staged ? 0.22:0
        let base=staged ? orb:small
        let verticalSpeed=staged ? (orb.height-small.height)*1.36/pivot:0
        if t<pivot {
            let u=t/pivot
            let w=small.width+(orb.width-small.width)*u*u*(3-2*u)
            let h=small.height+(orb.height-small.height)*u*u*(3-2*u)+verticalSpeed*pivot*u*u*(u-1)
            return NSSize(width:w,height:h)
        }
        let u=(t-pivot)/(1-pivot)
        // Critically eased travel with a small, smooth settling deflection.
        func distance(_ u:Double,_ n:Double)->Double {
            1-pow(1-u,n)*(1+n*u)
        }
        let flex=pow(sin(.pi*u),2)*exp(-pow((u-0.72)/0.13,2))
        let x=distance(u,5.6)-0.018*flex
        let y=distance(u,4.9)-0.012*flex
        return NSSize(width:base.width+(large.width-base.width)*x,
                      height:base.height+(large.height-base.height)*y+verticalSpeed*(1-pivot)*u*pow(1-u,6))
    }
}

extension Controller {
    func warmLens(){
        let s=geometry.orb
        if lensSize != s {lensBitmap=IslandView.lensImage(s);lensSize=s}
    }
    func morph(_ a:R,_ b:R,_ dismiss:Bool,prior:IslandMorph?=nil){
        // Reverse the same path. Never treat a partly revealed panel as a new endpoint.
        var curve=IslandMorph(a:a.size,b:b.size,orb:geometry.orb)
        var start=0.0
        if let old=prior, old.a==b.size, old.orb==geometry.orb {
            curve=IslandMorph(a:old.b,b:old.a,orb:old.orb)
            start=curve.nearest(a.size)
        }
        travel=curve
        let duration=max(0.085,curve.duration*(1-start))
        let width=max(curve.a.width,b.width).rounded(.up),height=max(curve.a.height,b.height).rounded(.up)
        let large=R(x:b.midX-width/2,y:b.maxY-height,width:width,height:height)
        let token=UUID();animation=token;motionGoal=b;motionStart=a.size
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        panel.hasShadow=false
        frame(large)
        // Keep the presentation layer alive when a click reverses the motion.
        let clip=root.layer?.mask ?? CALayer()
        phaseLayer?.removeFromSuperlayer();phaseLayer=nil
        clip.anchorPoint=CGPoint(x:0.5,y:1)
        clip.position=CGPoint(x:width/2,y:height)
        clip.backgroundColor=NSColor.black.cgColor
        clip.bounds=R(origin:.zero,size:b.size)
        clip.cornerRadius=IslandGeometry.radius(b.size)
        if root.layer?.mask !== clip {root.layer?.mask=clip}
        let times=(0...60).map{start+(1-start)*Double($0)/60}
        var sizes=times.map{curve.size($0)}
        sizes[0]=a.size
        sizes[60]=b.size
        let rects=sizes.map{NSValue(rect:R(origin:.zero,size:$0))}
        func animate(_ layer:CALayer,_ key:String,_ values:[Any],_ times:[NSNumber]?=nil){
            let motion=CAKeyframeAnimation(keyPath:key)
            motion.values=values;motion.duration=duration;motion.keyTimes=times
            motion.timingFunction=CAMediaTimingFunction(name:.linear)
            motion.isRemovedOnCompletion=false;motion.fillMode = .both
            layer.add(motion,forKey:key)
        }
        CATransaction.setCompletionBlock{[weak self] in
            guard let self,self.animation==token else{return}
            self.animation=nil
            CATransaction.begin();CATransaction.setDisableActions(true)
            if dismiss {self.panel.orderOut(nil)}
            if self.separateCompact(b) {
                // Keep the last masked frame until the resting panel is ready.
                let outgoing=self.surface
                self.present(self.compactSurface,at:b)
                self.finishMorph(on:outgoing)
            }else{
                self.finishMorph()
                if self.panel.frame != b {self.frame(b)}
                self.root.layoutSubtreeIfNeeded()
                self.panel.displayIfNeeded()
            }
            CATransaction.commit()
            if !self.expanded {self.releasePlacement()}
            if !self.testing {self.fitPage()}
        }
        animate(clip,"bounds",rects)
        animate(clip,"cornerRadius",sizes.map{IslandGeometry.radius($0)})
        func fade(_ layer:CALayer,_ stops:[Double],_ values:[Double]){
            let alpha:[NSNumber]=times.map{ u in
                let j=stops.indices.dropFirst().first(where:{stops[$0]>=u}) ?? (stops.count-1)
                let f=(u-stops[j-1])/(stops[j]-stops[j-1])
                return NSNumber(value:values[j-1]+(values[j]-values[j-1])*f)
            }
            animate(layer,"opacity",alpha)
        }
        if min(curve.a.height,b.height)<74 {
            warmLens()
            let face=CALayer()
            face.frame=root.bounds;face.zPosition=100;face.backgroundColor=NSColor.black.cgColor
            let light=CALayer()
            light.anchorPoint=clip.anchorPoint;light.position=clip.position
            light.contents=lensBitmap
            face.addSublayer(light);root.layer?.addSublayer(face);phaseLayer=face
            animate(light,"bounds",rects)
            let ascending=curve.opening
            let resting=min(curve.a.height,b.height)<=42
            if resting {
                fade(light,ascending ? [0,0.09,0.21,1]:[0,0.79,0.91,1],ascending ? [0,0.34,1,1]:[1,1,0.34,0])
                let small=ascending ? curve.a:b.size
                if small==geometry.idle {
                    let badge=CALayer()
                    badge.frame=R(x:(width-small.width)/2,y:height-small.height,width:small.width,height:small.height)
                    badge.contents=view.statusImage(small)
                    face.addSublayer(badge)
                    fade(badge,ascending ? [0,0.10,1]:[0,0.90,1],ascending ? [1,0,0]:[0,0,1])
                }
            }
            if curve.staged {
                fade(face,ascending ? [0,0.22,0.30,0.46,0.57,1]:[0,0.43,0.54,0.70,0.78,1],
                     ascending ? [1,1,0.80,0.18,0,0]:[0,0,0.18,0.80,1,1])
            }else{
                fade(face,ascending ? [0,0.16,0.48,1]:[0,0.52,0.84,1],ascending ? [1,0.68,0,0]:[0,0,0.68,1])
            }
        }
        CATransaction.commit()
    }
    func finishMorph(on source:IslandSurface?=nil){
        (source ?? surface).root.layer?.mask=nil
        phaseLayer?.removeFromSuperlayer();phaseLayer=nil
        motionGoal=nil;motionStart=nil;travel=nil
    }
}
